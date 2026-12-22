import type {
  ClientMessage,
  PublicPlayer,
  VoiceMember,
  VoiceSignalData,
} from '../../../shared/protocol';

export const VOICE_MIC_DENIED_MESSAGE =
  'No pudimos usar el micrófono. Dale permiso en el navegador.';
export const VOICE_FAILURE_TIMEOUT_MS = 20 * 1000;
export const VOICE_ICE_GATHER_TIMEOUT_MS = 3 * 1000;
export const VOICE_STATS_INTERVAL_MS = 3 * 1000;
/** A `disconnected` connection gets this long to recover by itself (F15). */
export const VOICE_DISCONNECT_GRACE_MS = 5 * 1000;
/** Backoff before each ICE restart; its length is the number of attempts (F15). */
export const VOICE_RESTART_BACKOFF_MS: readonly number[] = [1000, 2000, 4000];
/** How long one ICE restart may take to connect. */
export const VOICE_RESTART_TIMEOUT_MS = 10 * 1000;
/** How long the answering side waits for a restart that succeeds. */
export const VOICE_RESTART_WAIT_MS = 45 * 1000;

/** Public STUN only (S45): no TURN, no secrets. */
export const VOICE_ICE_SERVERS: ReadonlyArray<{ urls: string }> = [
  { urls: 'stun:stun.cloudflare.com:3478' },
  { urls: 'stun:stun.l.google.com:19302' },
];

export type VoicePeerStatus = 'connecting' | 'connected' | 'failed';

export interface VoicePeerView {
  playerId: string;
  name: string;
  status: VoicePeerStatus;
}

export interface VoiceState {
  active: boolean;
  muted: boolean;
  error: string | null;
  peers: VoicePeerView[];
  dataUsageBytes: number;
}

export function createInitialVoiceState(): VoiceState {
  return {
    active: false,
    muted: false,
    error: null,
    peers: [],
    dataUsageBytes: 0,
  };
}

export function voiceFailureMessage(name: string): string {
  return `No se pudo conectar el audio con ${name}`;
}

export function formatVoiceDataUsage(bytes: number): string {
  const mb = Math.max(0, bytes) / (1024 * 1024);
  return `≈ ${mb.toFixed(1)} MB`;
}

/* Minimal WebRTC interfaces so tests can inject fakes without a browser. */

export interface SessionDescriptionLike {
  type: string;
  sdp?: string;
}

export interface MediaStreamTrackLike {
  enabled: boolean;
  stop(): void;
}

export interface MediaStreamLike {
  getTracks(): MediaStreamTrackLike[];
}

export interface VoicePeerConfig {
  iceServers: ReadonlyArray<{ urls: string }>;
}

export interface StatsReportLike {
  forEach(callback: (value: unknown) => void): void;
}

export interface PeerConnectionLike {
  localDescription: SessionDescriptionLike | null;
  remoteDescription: SessionDescriptionLike | null;
  iceGatheringState: string;
  iceConnectionState: string;
  connectionState?: string;
  addEventListener(type: string, listener: (event: unknown) => void): void;
  addTrack(track: MediaStreamTrackLike, stream: MediaStreamLike): void;
  createOffer(options?: { iceRestart?: boolean }): Promise<SessionDescriptionLike>;
  createAnswer(): Promise<SessionDescriptionLike>;
  setLocalDescription(description: SessionDescriptionLike): Promise<void>;
  setRemoteDescription(description: SessionDescriptionLike): Promise<void>;
  getStats(): Promise<StatsReportLike>;
  close(): void;
}

export interface AudioElementLike {
  autoplay: boolean;
  srcObject: unknown;
  play(): Promise<void> | void;
  pause(): void;
  remove(): void;
}

type TimerHandle = unknown;

export interface VoiceControllerOptions {
  send: (message: ClientMessage) => boolean | void;
  createPeerConnection?: (config: VoicePeerConfig) => PeerConnectionLike;
  getUserMedia?: (constraints: MediaStreamConstraints) => Promise<MediaStreamLike>;
  setTimeout?: (handler: () => void, ms: number) => TimerHandle;
  clearTimeout?: (handle: TimerHandle) => void;
  createAudio?: () => AudioElementLike;
}

interface PeerRecord {
  playerId: string;
  name: string;
  pc: PeerConnectionLike;
  audio: AudioElementLike | null;
  status: VoicePeerStatus;
  failTimer: TimerHandle | null;
  /** True when this side sent the offer, so only it restarts ICE (F15). */
  offerer: boolean;
  disconnectTimer: TimerHandle | null;
  /** Pending backoff, restart attempt or wait for the other side's restart. */
  recoveryTimer: TimerHandle | null;
  restarting: boolean;
  restarts: number;
  gatherCancels: Set<() => void>;
  offering: boolean;
  answering: boolean;
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function defaultCreatePeerConnection(config: VoicePeerConfig): PeerConnectionLike {
  return new RTCPeerConnection(config as RTCConfiguration) as unknown as PeerConnectionLike;
}

function defaultGetUserMedia(constraints: MediaStreamConstraints): Promise<MediaStreamLike> {
  return navigator.mediaDevices
    .getUserMedia(constraints)
    .then((stream) => stream as unknown as MediaStreamLike);
}

function defaultCreateAudio(): AudioElementLike {
  const audio = document.createElement('audio');
  audio.autoplay = true;
  audio.style.display = 'none';
  if (typeof document.body?.append === 'function') document.body.append(audio);
  return audio as unknown as AudioElementLike;
}

function extractStatsBytes(report: StatsReportLike): number {
  let pairBytes: number | null = null;
  let transportBytes: number | null = null;
  report.forEach((value) => {
    if (!isRecord(value)) return;
    const type = value.type;
    const sent = typeof value.bytesSent === 'number' ? value.bytesSent : 0;
    const received = typeof value.bytesReceived === 'number' ? value.bytesReceived : 0;
    if (type === 'candidate-pair') {
      const selected =
        value.selected === true ||
        (value.nominated === true && value.state === 'succeeded');
      if (selected) {
        const total = sent + received;
        pairBytes = pairBytes === null ? total : Math.max(pairBytes, total);
      }
    } else if (type === 'transport') {
      const total = sent + received;
      transportBytes = transportBytes === null ? total : Math.max(transportBytes, total);
    }
  });
  return pairBytes ?? transportBytes ?? 0;
}

export class VoiceController {
  private readonly sendMessage: (message: ClientMessage) => boolean | void;
  private readonly createPeerConnection: (config: VoicePeerConfig) => PeerConnectionLike;
  private readonly getUserMedia: (
    constraints: MediaStreamConstraints,
  ) => Promise<MediaStreamLike>;
  private readonly setTimeoutFn: (handler: () => void, ms: number) => TimerHandle;
  private readonly clearTimeoutFn: (handle: TimerHandle) => void;
  private readonly createAudio: () => AudioElementLike;

  private readonly subscribers = new Set<(state: VoiceState) => void>();
  private readonly peers = new Map<string, PeerRecord>();

  private latestMembers: VoiceMember[] = [];
  private names = new Map<string, string>();
  private myPlayerId: string | null = null;

  private localStream: MediaStreamLike | null = null;
  private active = false;
  private muted = false;
  private error: string | null = null;
  private dataUsageBytes = 0;
  private statsTimer: TimerHandle | null = null;
  private joinPromise: Promise<void> | null = null;
  private joinGeneration = 0;
  private disposed = false;

  constructor(options: VoiceControllerOptions) {
    this.sendMessage = options.send;
    this.createPeerConnection =
      options.createPeerConnection ?? defaultCreatePeerConnection;
    this.getUserMedia = options.getUserMedia ?? defaultGetUserMedia;
    const setTimer =
      options.setTimeout ??
      ((handler: () => void, ms: number): TimerHandle => setTimeout(handler, ms));
    const clearTimer =
      options.clearTimeout ??
      ((handle: TimerHandle): void => clearTimeout(handle as ReturnType<typeof setTimeout>));
    this.setTimeoutFn = setTimer;
    this.clearTimeoutFn = clearTimer;
    this.createAudio = options.createAudio ?? defaultCreateAudio;
  }

  get state(): VoiceState {
    const order = new Map(this.latestMembers.map((member, index) => [member.playerId, index]));
    const peers = [...this.peers.values()]
      .map((peer) => ({
        playerId: peer.playerId,
        name: this.names.get(peer.playerId) ?? peer.name,
        status: peer.status,
        order: order.get(peer.playerId) ?? Number.MAX_SAFE_INTEGER,
      }))
      .sort((a, b) => a.order - b.order)
      .map(({ playerId, name, status }) => ({ playerId, name, status }));
    return {
      active: this.active,
      muted: this.muted,
      error: this.error,
      peers,
      dataUsageBytes: this.dataUsageBytes,
    };
  }

  subscribe(listener: (state: VoiceState) => void): () => void {
    this.subscribers.add(listener);
    return () => {
      this.subscribers.delete(listener);
    };
  }

  async join(): Promise<void> {
    if (this.disposed) return;
    if (this.active) return;
    if (this.joinPromise !== null) return this.joinPromise;
    if (this.error !== null) {
      this.error = null;
      this.emit();
    }
    this.joinGeneration += 1;
    const generation = this.joinGeneration;
    const promise = (async (): Promise<void> => {
      try {
        const stream = await this.getUserMedia({
          audio: {
            echoCancellation: true,
            noiseSuppression: true,
            autoGainControl: true,
          },
        });
        if (generation !== this.joinGeneration || this.disposed) {
          for (const track of stream.getTracks()) {
            try {
              track.stop();
            } catch {
              // Track may already be stopped.
            }
          }
          return;
        }
        this.localStream = stream;
        this.muted = false;
        for (const track of stream.getTracks()) track.enabled = true;
        this.active = true;
        this.send({ type: 'voiceJoin' });
        this.startStatsPolling();
        this.emit();
        this.reconcileMembers();
      } catch {
        if (generation !== this.joinGeneration || this.disposed) return;
        this.error = VOICE_MIC_DENIED_MESSAGE;
        this.emit();
      } finally {
        if (this.joinGeneration === generation) this.joinPromise = null;
      }
    })();
    this.joinPromise = promise;
    return promise;
  }

  leave(): void {
    if (this.disposed) return;
    const wasActive = this.active;
    this.joinGeneration += 1;
    this.joinPromise = null;
    this.cleanupLocal();
    if (wasActive) this.send({ type: 'voiceLeave' });
    this.emit();
  }

  dispose(): void {
    if (this.disposed) return;
    this.disposed = true;
    this.joinGeneration += 1;
    this.joinPromise = null;
    this.cleanupLocal();
    this.subscribers.clear();
  }

  setMuted(muted: boolean): void {
    if (!this.active || this.muted === muted) return;
    this.muted = muted;
    if (this.localStream !== null) {
      for (const track of this.localStream.getTracks()) track.enabled = !muted;
    }
    this.send({ type: 'voiceMute', muted });
    this.emit();
  }

  syncMembers(
    members: readonly VoiceMember[],
    myPlayerId: string | null,
    players: readonly PublicPlayer[],
  ): void {
    if (this.disposed) return;
    this.latestMembers = members.map((member) => ({ ...member }));
    this.names = new Map(players.map((player) => [player.id, player.name]));
    this.myPlayerId = myPlayerId;
    if (!this.active) {
      this.removeAllPeers();
      if (
        myPlayerId !== null &&
        this.latestMembers.some((member) => member.playerId === myPlayerId)
      ) {
        this.send({ type: 'voiceLeave' });
      }
      return;
    }
    this.reconcileMembers();
  }

  handleSignal(from: string, data: VoiceSignalData): void {
    if (this.disposed || !this.active) return;
    let peer = this.peers.get(from);
    if (peer === undefined && data.kind === 'offer') {
      const memberIndex = this.latestMembers.findIndex((member) => member.playerId === from);
      const myIndex =
        this.myPlayerId === null
          ? -1
          : this.latestMembers.findIndex((member) => member.playerId === this.myPlayerId);
      if (memberIndex < 0 || myIndex < 0) return;
      peer = this.createPeer(this.latestMembers[memberIndex]!, from);
      this.emit();
    }
    if (peer === undefined) return;
    if (data.kind === 'offer') {
      void this.handleOffer(peer, data.sdp);
    } else {
      void this.handleAnswer(peer, data.sdp);
    }
  }

  private reconcileMembers(): void {
    const myId = this.myPlayerId;
    if (myId === null) {
      if (this.removeAllPeers()) this.emit();
      return;
    }
    const myIndex = this.latestMembers.findIndex((member) => member.playerId === myId);
    if (myIndex < 0) {
      if (this.removeAllPeers()) this.emit();
      return;
    }
    const desired = new Map<string, { member: VoiceMember; index: number }>();
    this.latestMembers.forEach((member, index) => {
      if (member.playerId !== myId) desired.set(member.playerId, { member, index });
    });
    let changed = false;
    for (const playerId of [...this.peers.keys()]) {
      if (!desired.has(playerId)) {
        this.removePeer(playerId);
        changed = true;
      }
    }
    const toOffer: PeerRecord[] = [];
    for (const [playerId, entry] of desired) {
      const existing = this.peers.get(playerId);
      if (existing !== undefined) {
        const name = this.names.get(playerId) ?? existing.name;
        if (name !== existing.name) {
          existing.name = name;
          changed = true;
        }
        continue;
      }
      const peer = this.createPeer(entry.member, playerId);
      changed = true;
      if (myIndex > entry.index) {
        peer.offerer = true;
        toOffer.push(peer);
      }
    }
    if (changed) this.emit();
    for (const peer of toOffer) void this.startOffer(peer);
  }

  private createPeer(member: VoiceMember, playerId: string): PeerRecord {
    const pc = this.createPeerConnection({
      iceServers: VOICE_ICE_SERVERS.map((server) => ({ ...server })),
    });
    const peer: PeerRecord = {
      playerId,
      name: this.names.get(playerId) ?? playerId,
      pc,
      audio: null,
      status: 'connecting',
      failTimer: null,
      offerer: false,
      disconnectTimer: null,
      recoveryTimer: null,
      restarting: false,
      restarts: 0,
      gatherCancels: new Set(),
      offering: false,
      answering: false,
    };
    this.peers.set(playerId, peer);
    if (this.localStream !== null) {
      for (const track of this.localStream.getTracks()) pc.addTrack(track, this.localStream);
    }
    pc.addEventListener('connectionstatechange', () => this.refreshConnectionState(peer));
    pc.addEventListener('iceconnectionstatechange', () => this.refreshConnectionState(peer));
    pc.addEventListener('track', (event) => this.attachRemoteAudio(peer, event));
    peer.failTimer = this.setTimeoutFn(() => {
      peer.failTimer = null;
      if (this.peers.get(playerId) === peer && peer.status !== 'connected') {
        this.updatePeerStatus(peer, 'failed');
      }
    }, VOICE_FAILURE_TIMEOUT_MS);
    return peer;
  }

  private refreshConnectionState(peer: PeerRecord): void {
    if (this.peers.get(peer.playerId) !== peer) return;
    const { connectionState, iceConnectionState } = peer.pc;
    if (connectionState === 'failed' || iceConnectionState === 'failed') {
      this.clearDisconnectTimer(peer);
      this.recoverPeer(peer);
      return;
    }
    if (connectionState === 'disconnected' || iceConnectionState === 'disconnected') {
      if (peer.disconnectTimer !== null || peer.recoveryTimer !== null) return;
      peer.disconnectTimer = this.setTimeoutFn(() => {
        peer.disconnectTimer = null;
        if (this.peers.get(peer.playerId) === peer) this.recoverPeer(peer);
      }, VOICE_DISCONNECT_GRACE_MS);
      return;
    }
    if (
      connectionState === 'connected' ||
      iceConnectionState === 'connected' ||
      iceConnectionState === 'completed'
    ) {
      this.clearRecovery(peer);
      peer.restarts = 0;
      this.updatePeerStatus(peer, 'connected');
    }
  }

  /** Handles one failure: restart ICE as offerer, otherwise wait for the offer (F15). */
  private recoverPeer(peer: PeerRecord): void {
    if (peer.recoveryTimer !== null) {
      // Browsers report one failure twice; only a running attempt can fail again.
      if (!peer.restarting) return;
      this.clearRecovery(peer);
    }
    if (peer.status === 'failed') return;
    const delay = peer.offerer ? VOICE_RESTART_BACKOFF_MS[peer.restarts] : VOICE_RESTART_WAIT_MS;
    if (delay === undefined) {
      this.updatePeerStatus(peer, 'failed');
      return;
    }
    this.updatePeerStatus(peer, 'connecting');
    if (peer.failTimer !== null) {
      this.clearTimeoutFn(peer.failTimer);
      peer.failTimer = null;
    }
    peer.recoveryTimer = this.setTimeoutFn(() => {
      peer.recoveryTimer = null;
      if (this.peers.get(peer.playerId) !== peer) return;
      if (!peer.offerer) {
        this.updatePeerStatus(peer, 'failed');
        return;
      }
      peer.restarts += 1;
      peer.restarting = true;
      peer.recoveryTimer = this.setTimeoutFn(() => {
        peer.recoveryTimer = null;
        peer.restarting = false;
        if (this.peers.get(peer.playerId) === peer) this.recoverPeer(peer);
      }, VOICE_RESTART_TIMEOUT_MS);
      void this.startOffer(peer, true);
    }, delay);
  }

  private clearDisconnectTimer(peer: PeerRecord): void {
    if (peer.disconnectTimer !== null) {
      this.clearTimeoutFn(peer.disconnectTimer);
      peer.disconnectTimer = null;
    }
  }

  private clearRecovery(peer: PeerRecord): void {
    this.clearDisconnectTimer(peer);
    if (peer.recoveryTimer !== null) {
      this.clearTimeoutFn(peer.recoveryTimer);
      peer.recoveryTimer = null;
    }
    peer.restarting = false;
  }

  private updatePeerStatus(peer: PeerRecord, status: VoicePeerStatus): void {
    if (peer.status === status) return;
    peer.status = status;
    if (status !== 'connecting' && peer.failTimer !== null) {
      this.clearTimeoutFn(peer.failTimer);
      peer.failTimer = null;
    }
    this.emit();
  }

  private attachRemoteAudio(peer: PeerRecord, event: unknown): void {
    if (!isRecord(event)) return;
    const streams = Array.isArray(event.streams) ? event.streams : [];
    let stream: unknown = streams[0] ?? null;
    if (stream === null && isRecord(event.track) && typeof MediaStream !== 'undefined') {
      stream = new MediaStream([event.track as unknown as MediaStreamTrack]);
    }
    if (stream === null) return;
    if (peer.audio === null) {
      const audio = this.createAudio();
      audio.autoplay = true;
      peer.audio = audio;
    }
    peer.audio.srcObject = stream;
    try {
      void Promise.resolve(peer.audio.play()).catch(() => {
        // Autoplay may still need a fresh user gesture; the join click covers it.
      });
    } catch {
      // Ignore play errors from detached test elements.
    }
  }

  private async startOffer(peer: PeerRecord, iceRestart = false): Promise<void> {
    if (peer.offering || !this.isPeerCurrent(peer)) return;
    peer.offering = true;
    try {
      const offer = await peer.pc.createOffer(iceRestart ? { iceRestart: true } : undefined);
      if (!this.isPeerCurrent(peer)) return;
      await peer.pc.setLocalDescription(offer);
      await this.waitForIceGathering(peer);
      if (!this.isPeerCurrent(peer)) return;
      const sdp = peer.pc.localDescription?.sdp ?? offer.sdp ?? '';
      if (sdp.length === 0) return;
      this.send({
        type: 'voiceSignal',
        to: peer.playerId,
        data: { kind: 'offer', sdp },
      });
    } catch {
      if (this.isPeerCurrent(peer)) this.updatePeerStatus(peer, 'failed');
    } finally {
      peer.offering = false;
    }
  }

  private async handleOffer(peer: PeerRecord, sdp: string): Promise<void> {
    if (peer.answering || !this.isPeerCurrent(peer)) return;
    peer.answering = true;
    try {
      await peer.pc.setRemoteDescription({ type: 'offer', sdp });
      const answer = await peer.pc.createAnswer();
      if (!this.isPeerCurrent(peer)) return;
      await peer.pc.setLocalDescription(answer);
      await this.waitForIceGathering(peer);
      if (!this.isPeerCurrent(peer)) return;
      const localSdp = peer.pc.localDescription?.sdp ?? answer.sdp ?? '';
      if (localSdp.length === 0) return;
      this.send({
        type: 'voiceSignal',
        to: peer.playerId,
        data: { kind: 'answer', sdp: localSdp },
      });
    } catch {
      if (this.isPeerCurrent(peer)) this.updatePeerStatus(peer, 'failed');
    } finally {
      peer.answering = false;
    }
  }

  private async handleAnswer(peer: PeerRecord, sdp: string): Promise<void> {
    try {
      await peer.pc.setRemoteDescription({ type: 'answer', sdp });
    } catch {
      if (this.isPeerCurrent(peer)) this.updatePeerStatus(peer, 'failed');
    }
  }

  private waitForIceGathering(peer: PeerRecord): Promise<void> {
    const pc = peer.pc;
    // Right after an ICE restart the state can still read `complete` from the
    // previous round, while the new description has no candidates yet.
    const sdp = pc.localDescription?.sdp ?? '';
    const stale = sdp.includes('m=') && !sdp.includes('a=candidate');
    if (pc.iceGatheringState === 'complete' && !stale) return Promise.resolve();
    return new Promise((resolve) => {
      let settled = false;
      let timer: TimerHandle = null;
      const done = (): void => {
        if (settled) return;
        settled = true;
        if (timer !== null) this.clearTimeoutFn(timer);
        peer.gatherCancels.delete(cancel);
        resolve();
      };
      const cancel = (): void => done();
      pc.addEventListener('icegatheringstatechange', () => {
        if (pc.iceGatheringState === 'complete') done();
      });
      peer.gatherCancels.add(cancel);
      timer = this.setTimeoutFn(done, VOICE_ICE_GATHER_TIMEOUT_MS);
    });
  }

  private isPeerCurrent(peer: PeerRecord): boolean {
    return (
      !this.disposed &&
      this.active &&
      this.peers.get(peer.playerId) === peer
    );
  }

  private removePeer(playerId: string): boolean {
    const peer = this.peers.get(playerId);
    if (peer === undefined) return false;
    this.peers.delete(playerId);
    for (const cancel of [...peer.gatherCancels]) cancel();
    peer.gatherCancels.clear();
    this.clearRecovery(peer);
    if (peer.failTimer !== null) {
      this.clearTimeoutFn(peer.failTimer);
      peer.failTimer = null;
    }
    try {
      peer.pc.close();
    } catch {
      // Connection may already be closed.
    }
    if (peer.audio !== null) {
      try {
        peer.audio.pause();
        peer.audio.srcObject = null;
        peer.audio.remove();
      } catch {
        // Ignore audio cleanup errors.
      }
      peer.audio = null;
    }
    return true;
  }

  private removeAllPeers(): boolean {
    let changed = false;
    for (const playerId of [...this.peers.keys()]) {
      if (this.removePeer(playerId)) changed = true;
    }
    return changed;
  }

  private startStatsPolling(): void {
    if (this.statsTimer !== null || this.disposed) return;
    this.scheduleStatsTick();
  }

  private scheduleStatsTick(): void {
    if (this.disposed) return;
    this.statsTimer = this.setTimeoutFn(() => {
      this.statsTimer = null;
      void this.pollStats();
    }, VOICE_STATS_INTERVAL_MS);
  }

  private async pollStats(): Promise<void> {
    if (!this.active || this.disposed) return;
    const values = await Promise.all(
      [...this.peers.values()].map(async (peer) => {
        try {
          return extractStatsBytes(await peer.pc.getStats());
        } catch {
          return 0;
        }
      }),
    );
    if (!this.active || this.disposed) return;
    this.dataUsageBytes = values.reduce((total, bytes) => total + bytes, 0);
    this.emit();
    if (this.statsTimer === null) this.scheduleStatsTick();
  }

  private cleanupLocal(): void {
    if (this.statsTimer !== null) {
      this.clearTimeoutFn(this.statsTimer);
      this.statsTimer = null;
    }
    this.removeAllPeers();
    if (this.localStream !== null) {
      for (const track of this.localStream.getTracks()) {
        try {
          track.stop();
        } catch {
          // Track may already be stopped.
        }
      }
      this.localStream = null;
    }
    this.active = false;
    this.muted = false;
    this.error = null;
    this.dataUsageBytes = 0;
  }

  private send(message: ClientMessage): void {
    try {
      this.sendMessage(message);
    } catch {
      // Sending while disconnected is best-effort; reconnect resyncs presence.
    }
  }

  private emit(): void {
    const snapshot = this.state;
    for (const listener of [...this.subscribers]) listener(snapshot);
  }
}
