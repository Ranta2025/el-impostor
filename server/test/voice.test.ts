import { describe, expect, it } from 'vitest';
import type { LobbyMessage, VoiceSignalData } from '../../shared/protocol';
import { createRoomCode, joinSeat, seatPlayers, sleep, startGame, type Seat } from './helpers';

const OFFER: VoiceSignalData = { kind: 'offer', sdp: 'v=0\r\no=- 1 2 IN IP4 127.0.0.1\r\n' };

function voiceOf(lobby: LobbyMessage): string[] {
  return (lobby.voice ?? []).map((member) => `${member.playerId}:${member.muted ? 'm' : 'on'}`);
}

async function lobbyWithVoice(seat: Seat, expected: string[]): Promise<LobbyMessage> {
  return seat.client.waitForType(
    'lobby',
    (lobby) => JSON.stringify(voiceOf(lobby)) === JSON.stringify(expected),
  );
}

describe('voice membership (S45)', () => {
  it('broadcasts join order and mute state to everyone in the lobby message', async () => {
    const code = await createRoomCode();
    const [ana, beto, caro] = await seatPlayers(code, ['Ana', 'Beto', 'Caro']);
    const initial = await caro!.client.waitForType('lobby', (lobby) => lobby.players.length === 3);
    expect(initial.voice).toEqual([]);

    ana!.client.send({ type: 'voiceJoin' });
    await lobbyWithVoice(caro!, [`${ana!.id}:on`]);
    beto!.client.send({ type: 'voiceJoin' });
    await lobbyWithVoice(caro!, [`${ana!.id}:on`, `${beto!.id}:on`]);
    // Joining twice keeps the original position.
    ana!.client.send({ type: 'voiceJoin' });
    ana!.client.send({ type: 'voiceMute', muted: true });
    const muted = await lobbyWithVoice(caro!, [`${ana!.id}:m`, `${beto!.id}:on`]);
    expect(muted.voice).toEqual([
      { playerId: ana!.id, muted: true },
      { playerId: beto!.id, muted: false },
    ]);
    beto!.client.send({ type: 'voiceLeave' });
    await lobbyWithVoice(caro!, [`${ana!.id}:m`]);
  });

  it('rejects a ninth voice member with voice_full and leaves membership unchanged', async () => {
    const code = await createRoomCode();
    const names = ['A1', 'A2', 'A3', 'A4', 'A5', 'A6', 'A7', 'A8', 'A9'];
    const seats = await seatPlayers(code, names);
    for (const seat of seats.slice(0, 8)) seat.client.send({ type: 'voiceJoin' });
    const eight = seats.slice(0, 8).map((seat) => `${seat.id}:on`);
    await lobbyWithVoice(seats[8]!, eight);
    const mark = seats[8]!.client.mark();
    seats[8]!.client.send({ type: 'voiceJoin' });
    const error = await seats[8]!.client.waitForType('error', () => true, { from: mark });
    expect(error).toEqual({ type: 'error', code: 'voice_full', message: 'La voz está llena (máximo 8).' });
    await sleep(100);
    const lobbies = seats[0]!.client.messages.slice(0).filter((m): m is LobbyMessage => m.type === 'lobby');
    expect(voiceOf(lobbies[lobbies.length - 1]!)).toEqual(eight);
  });

  it('rejects mute from a non-member without changing state', async () => {
    const code = await createRoomCode();
    const [ana, beto] = await seatPlayers(code, ['Ana', 'Beto']);
    const mark = beto!.client.mark();
    beto!.client.send({ type: 'voiceMute', muted: true });
    const error = await beto!.client.waitForType('error', () => true, { from: mark });
    expect(error.code).toBe('invalid_voice');
    await sleep(50);
    expect(ana!.client.messages.slice(mark).some((m) => m.type === 'lobby' && (m.voice ?? []).length > 0)).toBe(false);
  });

  it('removes a leaving player from voice', async () => {
    const code = await createRoomCode();
    const [ana, beto, caro] = await seatPlayers(code, ['Ana', 'Beto', 'Caro']);
    ana!.client.send({ type: 'voiceJoin' });
    beto!.client.send({ type: 'voiceJoin' });
    await lobbyWithVoice(caro!, [`${ana!.id}:on`, `${beto!.id}:on`]);
    beto!.client.send({ type: 'leave' });
    await lobbyWithVoice(caro!, [`${ana!.id}:on`]);
  });

  it('keeps voice membership through a reconnect with the token', async () => {
    const code = await createRoomCode();
    const [ana, beto, caro] = await seatPlayers(code, ['Ana', 'Beto', 'Caro']);
    beto!.client.send({ type: 'voiceJoin' });
    await lobbyWithVoice(ana!, [`${beto!.id}:on`]);
    beto!.client.close();
    await sleep(50);
    const again = await joinSeat(code, 'Beto', beto!.token);
    const lobby = await again.client.waitForType('lobby');
    expect(voiceOf(lobby)).toEqual([`${beto!.id}:on`]);
    void caro;
  });

  it('works during a started game too', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Caro']);
    await startGame(code, seats);
    seats[1]!.client.send({ type: 'voiceJoin' });
    await lobbyWithVoice(seats[2]!, [`${seats[1]!.id}:on`]);
  });
});

describe('voice signal relay (S45)', () => {
  it('delivers a signal only to the target voice member, tagged with the sender', async () => {
    const code = await createRoomCode();
    const [ana, beto, caro] = await seatPlayers(code, ['Ana', 'Beto', 'Caro']);
    for (const seat of [ana!, beto!, caro!]) seat.client.send({ type: 'voiceJoin' });
    await lobbyWithVoice(ana!, [ana!, beto!, caro!].map((s) => `${s.id}:on`));
    const caroMark = caro!.client.mark();
    caro!.client.send({ type: 'voiceSignal', to: ana!.id, data: OFFER });
    const got = await ana!.client.waitForType('voiceSignal');
    expect(got).toEqual({ type: 'voiceSignal', from: caro!.id, data: OFFER });
    await sleep(80);
    expect(beto!.client.messages.some((m) => m.type === 'voiceSignal')).toBe(false);
    expect(caro!.client.messages.slice(caroMark).some((m) => m.type === 'voiceSignal')).toBe(false);
  });

  it('rejects signals when sender or target is not in voice, or the data is malformed', async () => {
    const code = await createRoomCode();
    const [ana, beto, caro] = await seatPlayers(code, ['Ana', 'Beto', 'Caro']);
    ana!.client.send({ type: 'voiceJoin' });
    await lobbyWithVoice(caro!, [`${ana!.id}:on`]);

    let mark = beto!.client.mark();
    beto!.client.send({ type: 'voiceSignal', to: ana!.id, data: OFFER });
    expect((await beto!.client.waitForType('error', () => true, { from: mark })).code).toBe('invalid_voice');

    mark = ana!.client.mark();
    ana!.client.send({ type: 'voiceSignal', to: beto!.id, data: OFFER });
    expect((await ana!.client.waitForType('error', () => true, { from: mark })).code).toBe('invalid_voice');

    beto!.client.send({ type: 'voiceJoin' });
    await lobbyWithVoice(caro!, [`${ana!.id}:on`, `${beto!.id}:on`]);
    mark = ana!.client.mark();
    ana!.client.sendRaw(JSON.stringify({ type: 'voiceSignal', to: beto!.id, data: { kind: 'bogus', sdp: 'x' } }));
    expect((await ana!.client.waitForType('error', () => true, { from: mark })).code).toBe('invalid_voice');
    await sleep(80);
    expect(beto!.client.messages.some((m) => m.type === 'voiceSignal')).toBe(false);
  });

  it('accepts a large SDP up to 16 KB but closes the socket above it', async () => {
    const code = await createRoomCode();
    const [ana, beto] = await seatPlayers(code, ['Ana', 'Beto']);
    ana!.client.send({ type: 'voiceJoin' });
    beto!.client.send({ type: 'voiceJoin' });
    await lobbyWithVoice(ana!, [`${ana!.id}:on`, `${beto!.id}:on`]);
    const big: VoiceSignalData = { kind: 'offer', sdp: 'a'.repeat(9000) };
    ana!.client.send({ type: 'voiceSignal', to: beto!.id, data: big });
    expect((await beto!.client.waitForType('voiceSignal')).data.sdp.length).toBe(9000);
    ana!.client.send({ type: 'voiceSignal', to: beto!.id, data: { kind: 'offer', sdp: 'a'.repeat(17000) } });
    expect((await ana!.client.waitClose()).code).toBe(1009);
  });

  it('still closes ordinary messages above 4 KB', async () => {
    const code = await createRoomCode();
    const ana = await joinSeat(code, 'Ana');
    ana.client.send({ type: 'chat', text: 'a'.repeat(5000) });
    expect((await ana.client.waitClose()).code).toBe(1009);
  });
});
