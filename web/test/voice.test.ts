import { describe, expect, it } from 'vitest';
import type { ClientMessage, PublicPlayer, VoiceMember } from '../../shared/protocol';
import {
  VOICE_ICE_SERVERS,
  VOICE_MIC_DENIED_MESSAGE,
  VOICE_DISCONNECT_GRACE_MS,
  VOICE_RESTART_WAIT_MS,
  VoiceController,
  formatVoiceDataUsage,
  voiceFailureMessage,
} from '../src/net/voice';
import {
  FakeAudio,
  FakeClock,
  FakePeerConnection,
  FakeStats,
  FakeStream,
  FakeTrack,
  flushPromises,
} from './voiceFakes';

const PLAYERS: PublicPlayer[] = [
  { id: 'p1', name: 'Ana', connected: true },
  { id: 'p2', name: 'Beto', connected: true },
  { id: 'p3', name: 'Carla', connected: true },
];

interface HarnessOptions {
  getUserMedia?: (constraints: MediaStreamConstraints) => Promise<FakeStream>;
  autoCompleteGather?: boolean;
}

function makeHarness(options: HarnessOptions = {}) {
  const clock = new FakeClock();
  const sent: ClientMessage[] = [];
  const tracks = [new FakeTrack()];
  const stream = new FakeStream(tracks);
  const pcs: FakePeerConnection[] = [];
  const configs: unknown[] = [];
  const audios: FakeAudio[] = [];
  const constraints: MediaStreamConstraints[] = [];
  const controller = new VoiceController({
    send: (message) => {
      sent.push(message);
      return true;
    },
    createPeerConnection: (config) => {
      configs.push(config);
      const pc = new FakePeerConnection(config, options.autoCompleteGather ?? true);
      pcs.push(pc);
      return pc;
    },
    getUserMedia: async (value) => {
      constraints.push(value);
      if (options.getUserMedia !== undefined) return options.getUserMedia(value);
      return stream;
    },
    setTimeout: clock.setTimeout,
    clearTimeout: clock.clearTimeout,
    createAudio: () => {
      const audio = new FakeAudio();
      audios.push(audio);
      return audio;
    },
  });
  return { controller, clock, sent, tracks, stream, pcs, configs, audios, constraints };
}

function members(...ids: string[]): VoiceMember[] {
  return ids.map((playerId) => ({ playerId, muted: false }));
}

describe('VoiceController (S45)', () => {
  it('requests processed audio, joins voice and reports denied microphone permission', async () => {
    const harness = makeHarness();
    await harness.controller.join();
    expect(harness.constraints).toEqual([
      {
        audio: {
          echoCancellation: true,
          noiseSuppression: true,
          autoGainControl: true,
        },
      },
    ]);
    expect(harness.sent).toEqual([{ type: 'voiceJoin' }]);
    expect(harness.controller.state.active).toBe(true);
    expect(harness.controller.state.muted).toBe(false);

    const denied = makeHarness({
      getUserMedia: async () => {
        throw new Error('NotAllowedError');
      },
    });
    await denied.controller.join();
    expect(denied.controller.state.active).toBe(false);
    expect(denied.controller.state.error).toBe(VOICE_MIC_DENIED_MESSAGE);
    expect(denied.controller.state.error).toBe(
      'No pudimos usar el micrófono. Dale permiso en el navegador.',
    );
    expect(denied.sent).toEqual([]);
  });

  it('uses the later member as offerer and the earlier member as answerer', async () => {
    expect(VOICE_ICE_SERVERS).toEqual([
      { urls: 'stun:stun.cloudflare.com:3478' },
      { urls: 'stun:stun.l.google.com:19302' },
    ]);

    const later = makeHarness();
    await later.controller.join();
    later.controller.syncMembers(members('p1', 'p2'), 'p2', PLAYERS);
    await flushPromises();
    expect(later.pcs).toHaveLength(1);
    expect(later.configs).toEqual([{ iceServers: VOICE_ICE_SERVERS }]);
    expect(later.pcs[0]?.addedTracks).toHaveLength(1);
    expect(later.pcs[0]?.offers).toBe(1);
    expect(later.sent).toContainEqual({
      type: 'voiceSignal',
      to: 'p1',
      data: { kind: 'offer', sdp: 'fake-offer-1' },
    });
    expect(later.controller.state.peers).toEqual([
      { playerId: 'p1', name: 'Ana', status: 'connecting' },
    ]);

    later.controller.handleSignal('p1', { kind: 'answer', sdp: 'remote-answer' });
    await flushPromises();
    expect(later.pcs[0]?.remoteDescription).toEqual({ type: 'answer', sdp: 'remote-answer' });

    const earlier = makeHarness();
    await earlier.controller.join();
    earlier.controller.syncMembers(members('p1', 'p2'), 'p1', PLAYERS);
    await flushPromises();
    expect(earlier.pcs).toHaveLength(1);
    expect(earlier.pcs[0]?.offers).toBe(0);
    expect(earlier.sent.filter((message) => message.type === 'voiceSignal')).toEqual([]);

    earlier.controller.handleSignal('p2', { kind: 'offer', sdp: 'remote-offer' });
    await flushPromises();
    expect(earlier.pcs[0]?.remoteDescription).toEqual({ type: 'offer', sdp: 'remote-offer' });
    expect(earlier.pcs[0]?.answers).toBe(1);
    expect(earlier.sent).toContainEqual({
      type: 'voiceSignal',
      to: 'p2',
      data: { kind: 'answer', sdp: 'fake-answer-1' },
    });
  });

  it('waits for ICE gathering before sending a signal, bounded at about 3 seconds', async () => {
    const pending = makeHarness({ autoCompleteGather: false });
    await pending.controller.join();
    pending.controller.syncMembers(members('p1', 'p2'), 'p2', PLAYERS);
    await flushPromises();
    expect(pending.sent.filter((message) => message.type === 'voiceSignal')).toEqual([]);
    pending.clock.advance(2999);
    await flushPromises();
    expect(pending.sent.filter((message) => message.type === 'voiceSignal')).toEqual([]);
    pending.pcs[0]?.completeGathering();
    await flushPromises();
    expect(pending.sent).toContainEqual({
      type: 'voiceSignal',
      to: 'p1',
      data: { kind: 'offer', sdp: 'fake-offer-1' },
    });

    const bounded = makeHarness({ autoCompleteGather: false });
    await bounded.controller.join();
    bounded.controller.syncMembers(members('p1', 'p2'), 'p2', PLAYERS);
    await flushPromises();
    bounded.clock.advance(2999);
    await flushPromises();
    expect(bounded.sent.filter((message) => message.type === 'voiceSignal')).toEqual([]);
    bounded.clock.advance(1);
    await flushPromises();
    expect(bounded.sent).toContainEqual({
      type: 'voiceSignal',
      to: 'p1',
      data: { kind: 'offer', sdp: 'fake-offer-1' },
    });
  });

  it('removes peers who leave, reconnects a rejoined member fresh and cleans up on leave', async () => {
    const harness = makeHarness();
    await harness.controller.join();
    harness.controller.syncMembers(members('p1', 'p2'), 'p2', PLAYERS);
    await flushPromises();
    const first = harness.pcs[0]!;
    first.markConnected();
    first.emit('track', { streams: [new FakeStream([new FakeTrack()])], track: new FakeTrack() });
    expect(harness.audios).toHaveLength(1);
    expect(harness.audios[0]?.autoplay).toBe(true);
    expect(harness.audios[0]?.srcObject).toBeInstanceOf(FakeStream);
    expect(harness.audios[0]?.playCalls).toBe(1);

    harness.controller.syncMembers(members('p2'), 'p2', PLAYERS);
    expect(first.closed).toBe(true);
    expect(harness.audios[0]?.removed).toBe(true);
    expect(harness.controller.state.peers).toEqual([]);

    harness.controller.syncMembers(members('p1', 'p2'), 'p2', PLAYERS);
    await flushPromises();
    expect(harness.pcs).toHaveLength(2);
    const second = harness.pcs[1]!;
    expect(second).not.toBe(first);
    expect(second.closed).toBe(false);
    expect(second.offers).toBe(1);

    harness.controller.leave();
    expect(harness.sent).toContainEqual({ type: 'voiceLeave' });
    expect(second.closed).toBe(true);
    expect(harness.tracks.every((track) => track.stopped)).toBe(true);
    expect(harness.controller.state.active).toBe(false);
    expect(harness.controller.state.peers).toEqual([]);
  });

  it('mutes by disabling the local track and announcing voiceMute', async () => {
    const harness = makeHarness();
    await harness.controller.join();
    harness.controller.setMuted(true);
    expect(harness.tracks[0]?.enabled).toBe(false);
    expect(harness.sent).toContainEqual({ type: 'voiceMute', muted: true });
    expect(harness.controller.state.muted).toBe(true);

    harness.controller.setMuted(false);
    expect(harness.tracks[0]?.enabled).toBe(true);
    expect(harness.sent).toContainEqual({ type: 'voiceMute', muted: false });
    expect(harness.controller.state.muted).toBe(false);
  });

  it('marks a peer failed when it does not connect in 20 seconds or ICE fails', async () => {
    const slow = makeHarness();
    await slow.controller.join();
    slow.controller.syncMembers(members('p1', 'p2'), 'p2', PLAYERS);
    await flushPromises();
    slow.clock.advance(19999);
    expect(slow.controller.state.peers[0]?.status).toBe('connecting');
    slow.clock.advance(1);
    expect(slow.controller.state.peers[0]?.status).toBe('failed');
    expect(voiceFailureMessage('Ana')).toBe('No se pudo conectar el audio con Ana');

    const ice = makeHarness();
    await ice.controller.join();
    ice.controller.syncMembers(members('p1', 'p2'), 'p2', PLAYERS);
    await flushPromises();
    ice.pcs[0]?.markConnected();
    expect(ice.controller.state.peers[0]?.status).toBe('connected');
    ice.clock.advance(20000);
    expect(ice.controller.state.peers[0]?.status).toBe('connected');

    ice.controller.syncMembers(members('p1', 'p2', 'p3'), 'p2', PLAYERS);
    await flushPromises();
    expect(ice.pcs).toHaveLength(2);
    ice.pcs[1]?.markIceFailed();
    // F15: as the answerer we wait for a restart offer before giving up.
    expect(ice.controller.state.peers.find((peer) => peer.playerId === 'p3')?.status).toBe('connecting');
    ice.clock.advance(VOICE_RESTART_WAIT_MS);
    expect(ice.controller.state.peers.find((peer) => peer.playerId === 'p3')?.status).toBe('failed');
  });

  it('reports approximate data usage from selected candidate pairs or transport stats', async () => {
    const harness = makeHarness();
    await harness.controller.join();
    harness.controller.syncMembers(members('p1', 'p2', 'p3'), 'p2', PLAYERS);
    await flushPromises();
    harness.pcs[0]!.stats = new FakeStats([
      { type: 'candidate-pair', selected: false, bytesSent: 999999, bytesReceived: 999999 },
      { type: 'candidate-pair', selected: true, bytesSent: 524288, bytesReceived: 524288 },
    ]);
    harness.pcs[1]!.stats = new FakeStats([
      { type: 'transport', bytesSent: 262144, bytesReceived: 262144 },
    ]);
    harness.clock.advance(3000);
    await flushPromises();
    expect(harness.controller.state.dataUsageBytes).toBe(1048576 + 524288);
    expect(formatVoiceDataUsage(1048576)).toBe('≈ 1.0 MB');
    expect(formatVoiceDataUsage(0)).toBe('≈ 0.0 MB');
  });

  it('sends voiceLeave when the server lists me in voice but local voice is inactive', () => {
    const harness = makeHarness();
    harness.controller.syncMembers(members('p1', 'p2'), 'p1', PLAYERS);
    expect(harness.sent).toEqual([{ type: 'voiceLeave' }]);
    expect(harness.pcs).toEqual([]);

    harness.controller.syncMembers(members('p2'), 'p1', PLAYERS);
    const count = harness.sent.length;
    harness.controller.syncMembers(members('p1', 'p2'), 'p1', PLAYERS);
    expect(harness.sent.slice(count)).toEqual([{ type: 'voiceLeave' }]);
  });

  it('keeps peer connections alive across socket reconnects (same lobby membership)', async () => {
    const harness = makeHarness();
    await harness.controller.join();
    harness.controller.syncMembers(members('p1', 'p2'), 'p2', PLAYERS);
    await flushPromises();
    const pc = harness.pcs[0]!;
    pc.markConnected();
    const sentCount = harness.sent.length;

    // RoomClient reconnects, resends join and receives the same lobby again.
    harness.controller.syncMembers(members('p1', 'p2'), 'p2', PLAYERS);
    await flushPromises();

    expect(harness.pcs).toHaveLength(1);
    expect(harness.pcs[0]).toBe(pc);
    expect(pc.closed).toBe(false);
    expect(harness.controller.state.peers[0]?.status).toBe('connected');
    expect(harness.sent.slice(sentCount)).toEqual([]);
  });

  it('cleans everything up on dispose without sending voiceLeave', async () => {
    const harness = makeHarness();
    await harness.controller.join();
    harness.controller.syncMembers(members('p1', 'p2'), 'p2', PLAYERS);
    await flushPromises();
    const pc = harness.pcs[0]!;
    const sentCount = harness.sent.length;
    harness.controller.dispose();
    expect(pc.closed).toBe(true);
    expect(harness.tracks.every((track) => track.stopped)).toBe(true);
    expect(harness.sent).toHaveLength(sentCount);
    expect(harness.controller.state.active).toBe(false);
  });
});

describe('VoiceController ICE restart (F15)', () => {
  async function connectedPair(me: 'p1' | 'p2') {
    const harness = makeHarness();
    await harness.controller.join();
    harness.controller.syncMembers(members('p1', 'p2'), me, PLAYERS);
    await flushPromises();
    harness.pcs[0]!.markConnected();
    return harness;
  }
  const status = (harness: ReturnType<typeof makeHarness>) =>
    harness.controller.state.peers[0]?.status;
  const offers = (harness: ReturnType<typeof makeHarness>) =>
    harness.sent.filter((m) => m.type === 'voiceSignal' && m.data.kind === 'offer').length;

  it('gives a transient disconnection 5 s and forgets it when it recovers', async () => {
    const harness = await connectedPair('p2');
    const pc = harness.pcs[0]!;
    pc.markDisconnected();
    harness.clock.advance(VOICE_DISCONNECT_GRACE_MS - 1);
    expect(status(harness)).toBe('connected');
    pc.markConnected();
    harness.clock.advance(60_000);
    await flushPromises();
    expect(offers(harness)).toBe(1);
    expect(status(harness)).toBe('connected');
  });

  it('restarts ICE on the same connection at most 3 times, then drops the peer', async () => {
    const harness = await connectedPair('p2');
    const pc = harness.pcs[0]!;
    pc.markDisconnected();
    harness.clock.advance(VOICE_DISCONNECT_GRACE_MS);
    expect(status(harness)).toBe('connecting');
    for (let i = 0; i < 100; i += 1) {
      harness.clock.advance(1000);
      await flushPromises();
    }
    expect(offers(harness)).toBe(4);
    expect(pc.restartOffers).toBe(3);
    expect(harness.pcs).toHaveLength(1);
    expect(status(harness)).toBe('failed');
  });

  it('stops retrying once a restart reconnects and counts attempts anew', async () => {
    const harness = await connectedPair('p2');
    const pc = harness.pcs[0]!;
    pc.markIceFailed();
    harness.clock.advance(1000);
    await flushPromises();
    expect(pc.restartOffers).toBe(1);
    pc.markConnected();
    harness.clock.advance(120_000);
    await flushPromises();
    expect(pc.restartOffers).toBe(1);
    expect(status(harness)).toBe('connected');
  });

  it('answers a restart offer on the existing connection and never offers itself', async () => {
    const harness = await connectedPair('p1');
    const pc = harness.pcs[0]!;
    pc.markIceFailed();
    harness.clock.advance(5000);
    await flushPromises();
    harness.controller.handleSignal('p2', { kind: 'offer', sdp: 'restart-offer' });
    await flushPromises();
    expect(harness.pcs).toHaveLength(1);
    expect(pc.offers).toBe(0);
    expect(pc.remoteDescription).toEqual({ type: 'offer', sdp: 'restart-offer' });
    expect(pc.answers).toBe(1);
  });

  it('cancels every retry timer when leaving or when the peer leaves', async () => {
    for (const exit of ['leave', 'peer'] as const) {
      const harness = await connectedPair('p2');
      const pc = harness.pcs[0]!;
      pc.markIceFailed();
      if (exit === 'leave') harness.controller.leave();
      else harness.controller.syncMembers(members('p2'), 'p2', PLAYERS);
      harness.clock.advance(120_000);
      await flushPromises();
      expect(pc.restartOffers).toBe(0);
    }
  });
});
