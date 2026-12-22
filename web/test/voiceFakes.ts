import type {
  AudioElementLike,
  MediaStreamLike,
  MediaStreamTrackLike,
  PeerConnectionLike,
  SessionDescriptionLike,
  StatsReportLike,
  VoicePeerConfig,
} from '../src/net/voice';

export class FakeClock {
  private nextId = 1;
  private now = 0;
  private readonly tasks = new Map<number, { fn: () => void; at: number }>();

  readonly setTimeout = (fn: () => void, ms: number): unknown => {
    const id = this.nextId += 1;
    this.tasks.set(id, { fn, at: this.now + ms });
    return id;
  };

  readonly clearTimeout = (handle: unknown): void => {
    this.tasks.delete(handle as number);
  };

  advance(ms: number): void {
    const target = this.now + ms;
    for (;;) {
      let nextId: number | null = null;
      let nextTask: { fn: () => void; at: number } | null = null;
      for (const [id, task] of this.tasks) {
        if (task.at <= target && (nextTask === null || task.at < nextTask.at)) {
          nextId = id;
          nextTask = task;
        }
      }
      if (nextId === null || nextTask === null) break;
      this.tasks.delete(nextId);
      this.now = nextTask.at;
      nextTask.fn();
    }
    this.now = target;
  }
}

export class FakeTrack implements MediaStreamTrackLike {
  enabled = true;
  stopped = false;
  readonly kind = 'audio';

  stop(): void {
    this.stopped = true;
  }
}

export class FakeStream implements MediaStreamLike {
  constructor(readonly tracks: FakeTrack[]) {}

  getTracks(): FakeTrack[] {
    return this.tracks;
  }
}

export class FakeAudio implements AudioElementLike {
  autoplay = false;
  srcObject: unknown = null;
  playCalls = 0;
  pauseCalls = 0;
  removed = false;

  play(): Promise<void> {
    this.playCalls += 1;
    return Promise.resolve();
  }

  pause(): void {
    this.pauseCalls += 1;
  }

  remove(): void {
    this.removed = true;
    this.srcObject = null;
  }
}

export class FakePeerConnection implements PeerConnectionLike {
  localDescription: SessionDescriptionLike | null = null;
  remoteDescription: SessionDescriptionLike | null = null;
  iceGatheringState = 'new';
  iceConnectionState = 'new';
  connectionState = 'new';
  readonly addedTracks: Array<{ track: MediaStreamTrackLike; stream: MediaStreamLike }> = [];
  offers = 0;
  answers = 0;
  closed = false;
  stats: StatsReportLike = new FakeStats([]);
  private readonly listeners = new Map<string, Array<(event: unknown) => void>>();

  constructor(
    readonly config: VoicePeerConfig,
    readonly autoCompleteGather = true,
  ) {}

  addEventListener(type: string, listener: (event: unknown) => void): void {
    const list = this.listeners.get(type) ?? [];
    list.push(listener);
    this.listeners.set(type, list);
  }

  addTrack(track: MediaStreamTrackLike, stream: MediaStreamLike): void {
    this.addedTracks.push({ track, stream });
  }

  restartOffers = 0;

  createOffer(options?: { iceRestart?: boolean }): Promise<SessionDescriptionLike> {
    this.offers += 1;
    if (options?.iceRestart === true) this.restartOffers += 1;
    return Promise.resolve({ type: 'offer', sdp: `fake-offer-${this.offers}` });
  }

  createAnswer(): Promise<SessionDescriptionLike> {
    this.answers += 1;
    return Promise.resolve({ type: 'answer', sdp: `fake-answer-${this.answers}` });
  }

  setLocalDescription(description: SessionDescriptionLike): Promise<void> {
    this.localDescription = description;
    if (this.autoCompleteGather) {
      this.iceGatheringState = 'complete';
    } else {
      this.iceGatheringState = 'gathering';
      this.emit('icegatheringstatechange', {});
    }
    return Promise.resolve();
  }

  setRemoteDescription(description: SessionDescriptionLike): Promise<void> {
    this.remoteDescription = description;
    return Promise.resolve();
  }

  getStats(): Promise<StatsReportLike> {
    return Promise.resolve(this.stats);
  }

  close(): void {
    this.closed = true;
  }

  emit(type: string, event: unknown = {}): void {
    for (const listener of [...(this.listeners.get(type) ?? [])]) listener(event);
  }

  completeGathering(): void {
    this.iceGatheringState = 'complete';
    this.emit('icegatheringstatechange', {});
  }

  markConnected(): void {
    this.connectionState = 'connected';
    this.iceConnectionState = 'connected';
    this.emit('connectionstatechange', {});
    this.emit('iceconnectionstatechange', {});
  }

  markDisconnected(): void {
    this.connectionState = 'disconnected';
    this.iceConnectionState = 'disconnected';
    this.emit('iceconnectionstatechange', {});
    this.emit('connectionstatechange', {});
  }

  markIceFailed(): void {
    this.iceConnectionState = 'failed';
    this.connectionState = 'failed';
    this.emit('iceconnectionstatechange', {});
  }
}

export class FakeStats implements StatsReportLike {
  constructor(readonly entries: unknown[]) {}

  forEach(callback: (value: unknown) => void): void {
    for (const value of this.entries) callback(value);
  }
}


export async function flushPromises(rounds = 20): Promise<void> {
  for (let i = 0; i < rounds; i += 1) await Promise.resolve();
}
