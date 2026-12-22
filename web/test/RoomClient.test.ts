import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import {
  CLOSE_REPLACED,
  CLOSE_ROOM_NOT_FOUND,
  PING_FRAME,
  PONG_FRAME,
  type ClientMessage,
  type JoinedMessage,
  type RoomInfoResponse,
  type ServerMessage,
} from '../../shared/protocol';
import { ApiError } from '../src/net/api';
import {
  RoomClient,
  buildSocketUrl,
  reconnectDelayMs,
  resolveServerBaseUrl,
  type RoomEvent,
  type SocketLike,
} from '../src/net/RoomClient';
import { FakeSocket } from './fakeSocket';

interface Harness {
  client: RoomClient;
  sockets: FakeSocket[];
  events: RoomEvent[];
}

function makeHarness(
  baseUrl = 'https://app.test',
  lookup: (code: string) => Promise<RoomInfoResponse> = async () => ({
    exists: true,
    players: 1,
    started: false,
  }),
): Harness {
  const sockets: FakeSocket[] = [];
  const events: RoomEvent[] = [];
  const client = new RoomClient({
    baseUrl,
    getRoomInfo: lookup,
    createSocket: (url: string): SocketLike => {
      const socket = new FakeSocket(url);
      sockets.push(socket);
      return socket;
    },
  });
  client.subscribe((event) => events.push(event));
  return { client, sockets, events };
}

function sentMessages(socket: FakeSocket): ClientMessage[] {
  return socket.sentJson() as ClientMessage[];
}

function connectionEvents(events: RoomEvent[]): Array<Extract<RoomEvent, { type: 'connection' }>> {
  return events.filter(
    (event): event is Extract<RoomEvent, { type: 'connection' }> => event.type === 'connection',
  );
}

describe('RoomClient (S11)', () => {
  beforeEach(() => {
    vi.useFakeTimers();
  });

  afterEach(() => {
    vi.useRealTimers();
  });

  it('resolves the server base URL from page origin or ?server=', () => {
    expect(resolveServerBaseUrl({ search: '', origin: 'https://app.test' })).toBe('https://app.test');
    expect(resolveServerBaseUrl({ search: '?server=http://127.0.0.1:8787/', origin: 'https://app.test' })).toBe(
      'http://127.0.0.1:8787',
    );
    expect(resolveServerBaseUrl({ search: '?server=ftp://bad.test', origin: 'https://app.test' })).toBe(
      'https://app.test',
    );
    expect(buildSocketUrl('https://app.test', 'ABC234')).toBe('wss://app.test/api/rooms/ABC234/ws');
    expect(buildSocketUrl('http://127.0.0.1:8787', 'ABC234')).toBe(
      'ws://127.0.0.1:8787/api/rooms/ABC234/ws',
    );
  });

  it('connects, sends join on open and dispatches typed server messages', () => {
    const { client, sockets, events } = makeHarness();
    client.connect('ABC234', 'Ana');
    expect(sockets).toHaveLength(1);
    expect(sockets[0]!.url).toBe('wss://app.test/api/rooms/ABC234/ws');
    expect(connectionEvents(events).map((event) => event.status)).toEqual(['connecting']);

    sockets[0]!.open();
    expect(connectionEvents(events).map((event) => event.status)).toEqual(['connecting', 'connected']);
    expect(sentMessages(sockets[0]!)).toEqual([{ type: 'join', name: 'Ana', caps: ['strokeDelta'] }]);
    expect(client.status).toBe('connected');

    const joined: JoinedMessage = {
      type: 'joined',
      code: 'ABC234',
      playerId: 'p1',
      token: 'tok123',
      you: { id: 'p1', name: 'Ana' },
      hostId: 'p1',
      started: false,
    };
    sockets[0]!.message(joined);
    const serverEvents = events.filter((event): event is ServerMessage =>
      ['joined', 'lobby', 'chat', 'error'].includes(event.type),
    );
    expect(serverEvents).toEqual([joined]);
    expect(client.token).toBe('tok123');
    expect(client.playerId).toBe('p1');

    const lobby: ServerMessage = {
      type: 'lobby',
      code: 'ABC234',
      hostId: 'p1',
      started: false,
      players: [{ id: 'p1', name: 'Ana', connected: true }],
      settings: { mode: 'classic', categories: ['comida'], impostors: 1, hint: true, rounds: 5 },
    };
    sockets[0]!.message(lobby);
    expect(events[events.length - 1]).toEqual(lobby);
  });

  it('resends join with the stored token after reconnecting', () => {
    const { client, sockets, events } = makeHarness();
    client.connect('ABC234', 'Ana');
    sockets[0]!.open();
    const joined: JoinedMessage = {
      type: 'joined',
      code: 'ABC234',
      playerId: 'p1',
      token: 'tok123',
      you: { id: 'p1', name: 'Ana' },
      hostId: 'p1',
      started: false,
    };
    sockets[0]!.message(joined);

    sockets[0]!.serverClose();
    const reconnect = connectionEvents(events).at(-1);
    expect(reconnect).toEqual({ type: 'connection', status: 'reconnecting', attempt: 1, delayMs: 1000 });

    vi.advanceTimersByTime(999);
    expect(sockets).toHaveLength(1);
    vi.advanceTimersByTime(1);
    expect(sockets).toHaveLength(2);
    sockets[1]!.open();
    expect(sentMessages(sockets[1]!)).toEqual([{ type: 'join', name: 'Ana', token: 'tok123', caps: ['strokeDelta'] }]);
  });

  it('uses a supplied token on the first join and backs off 1s -> 10s with a cap', () => {
    const { client, sockets, events } = makeHarness();
    expect([1, 2, 3, 4, 5, 6].map((attempt) => reconnectDelayMs(attempt))).toEqual([
      1000, 2000, 4000, 8000, 10000, 10000,
    ]);

    client.connect('ABC234', 'Ana', 'saved-token');
    sockets[0]!.open();
    expect(sentMessages(sockets[0]!)).toEqual([{ type: 'join', name: 'Ana', token: 'saved-token', caps: ['strokeDelta'] }]);

    const expectedDelays = [1000, 2000, 4000, 8000, 10000, 10000];
    for (let index = 0; index < expectedDelays.length; index++) {
      const socket = sockets[index]!;
      socket.serverClose();
      const reconnect = connectionEvents(events).at(-1);
      expect(reconnect).toMatchObject({
        type: 'connection',
        status: 'reconnecting',
        attempt: index + 1,
        delayMs: expectedDelays[index],
      });
      vi.advanceTimersByTime(expectedDelays[index]! - 1);
      expect(sockets).toHaveLength(index + 1);
      vi.advanceTimersByTime(1);
      expect(sockets).toHaveLength(index + 2);
    }

    // Reset the backoff once a join is acknowledged.
    sockets[sockets.length - 1]!.open();
    sockets[sockets.length - 1]!.message({
      type: 'joined',
      code: 'ABC234',
      playerId: 'p1',
      token: 'saved-token',
      you: { id: 'p1', name: 'Ana' },
      hostId: 'p1',
      started: false,
    } satisfies JoinedMessage);
    sockets[sockets.length - 1]!.serverClose();
    expect(connectionEvents(events).at(-1)).toMatchObject({ attempt: 1, delayMs: 1000 });
  });

  it('sends typed client messages only while connected', () => {
    const { client, sockets } = makeHarness();
    expect(client.send({ type: 'chat', text: 'hola' })).toBe(false);
    client.connect('ABC234', 'Ana');
    expect(client.send({ type: 'chat', text: 'hola' })).toBe(false);
    sockets[0]!.open();
    expect(client.send({ type: 'chat', text: 'hola' })).toBe(true);
    expect(client.send({ type: 'vote', target: 'p2' })).toBe(true);
    expect(sentMessages(sockets[0]!)).toEqual([
      { type: 'join', name: 'Ana', caps: ['strokeDelta'] },
      { type: 'chat', text: 'hola' },
      { type: 'vote', target: 'p2' },
    ]);

  });

  it('stops reconnecting and emits roomClosed when the host closes the room', () => {
    const { client, sockets, events } = makeHarness();
    client.connect('ABC234', 'Ana');
    sockets[0]!.open();
    const roomClosed = {
      type: 'roomClosed',
      reason: 'host_left',
      message: 'El anfitrión cerró la sala.',
    } as const;
    sockets[0]!.message(roomClosed);
    expect(events.at(-1)).toEqual(roomClosed);
    expect(client.token).toBeUndefined();
    expect(client.playerId).toBeNull();
    sockets[0]!.serverClose();
    expect(connectionEvents(events).at(-1)).toEqual({ type: 'connection', status: 'closed' });
    vi.advanceTimersByTime(30_000);
    expect(sockets).toHaveLength(1);
    expect(client.status).toBe('closed');
  });

  it('emits a typed protocolError for malformed server frames without throwing', () => {
    const { client, sockets, events } = makeHarness();
    client.connect('ABC234', 'Ana');
    sockets[0]!.open();
    sockets[0]!.message('not json');
    sockets[0]!.message({ type: 'bogus' });
    const errors = events.filter(
      (event): event is Extract<RoomEvent, { type: 'protocolError' }> => event.type === 'protocolError',
    );
    expect(errors).toHaveLength(2);
    expect(errors[0]!.message).toContain('mensaje');
    expect(client.status).toBe('connected');
  });

  it('closes cleanly without reconnecting and supports unsubscribe', () => {
    const { client, sockets, events } = makeHarness();
    const received: RoomEvent[] = [];
    const unsubscribe = client.subscribe((event) => received.push(event));
    client.connect('ABC234', 'Ana');
    sockets[0]!.open();
    unsubscribe();
    const before = received.length;
    sockets[0]!.message({ type: 'system', text: 'hola', at: 1 });
    expect(received).toHaveLength(before);

    client.close();
    expect(sockets[0]!.closed).toEqual({ code: 1000, reason: 'leave' });
    expect(connectionEvents(events).at(-1)).toEqual({ type: 'connection', status: 'closed' });
    expect(client.status).toBe('closed');
    expect(client.send({ type: 'chat', text: 'tarde' })).toBe(false);
    vi.advanceTimersByTime(60_000);
    expect(sockets).toHaveLength(1);
    expect(sockets[0]!.sent).toHaveLength(1);
  });
});

const JOINED: JoinedMessage = {
  type: 'joined',
  code: 'ABC234',
  playerId: 'p1',
  token: 'tok123',
  you: { id: 'p1', name: 'Ana' },
  hostId: 'p1',
  started: false,
};

describe('RoomClient audit fixes', () => {
  beforeEach(() => {
    vi.useFakeTimers();
  });

  afterEach(() => {
    vi.useRealTimers();
  });

  function joinedHarness(lookup?: (code: string) => Promise<RoomInfoResponse>): Harness {
    const harness = makeHarness('https://app.test', lookup);
    harness.client.connect('ABC234', 'Ana');
    harness.sockets[0]!.open();
    harness.sockets[0]!.message(JOINED);
    return harness;
  }

  it('F4: stops on CLOSE_REPLACED and reconnects this tab on resume', () => {
    const { client, sockets, events } = joinedHarness();
    sockets[0]!.serverClose(CLOSE_REPLACED);
    expect(events.at(-1)).toEqual({ type: 'replaced' });
    vi.advanceTimersByTime(60_000);
    expect(sockets).toHaveLength(1);
    expect(client.status).toBe('closed');
    expect(client.token).toBe('tok123');

    client.resume();
    expect(sockets).toHaveLength(2);
    sockets[1]!.open();
    expect(sentMessages(sockets[1]!)).toEqual([
      { type: 'join', name: 'Ana', token: 'tok123', caps: ['strokeDelta'] },
    ]);
  });

  it('F4: stops when a socket ends before joined and the room does not exist', async () => {
    const asked: string[] = [];
    const { client, sockets, events } = makeHarness('https://app.test', async (code) => {
      asked.push(code);
      throw new ApiError(404, 'not_found', 'No existe esa sala');
    });
    client.connect('ABC234', 'Ana');
    sockets[0]!.serverClose();
    await vi.advanceTimersByTimeAsync(0);
    expect(asked).toEqual(['ABC234']);
    expect(events.at(-1)).toEqual({ type: 'roomNotFound' });
    expect(client.status).toBe('closed');
    await vi.advanceTimersByTimeAsync(60_000);
    expect(sockets).toHaveLength(1);
  });

  it('F4: asks on CLOSE_ROOM_NOT_FOUND and keeps the backoff on any other failure', async () => {
    let calls = 0;
    const { sockets, events } = joinedHarness(async () => {
      calls += 1;
      throw new ApiError(500, 'http_error', 'boom');
    });
    sockets[0]!.serverClose(CLOSE_ROOM_NOT_FOUND);
    await vi.advanceTimersByTimeAsync(1000);
    expect(calls).toBe(1);
    expect(sockets).toHaveLength(2);
    expect(events.some((event) => event.type === 'roomNotFound')).toBe(false);
  });

  it('F4: does not ask when a joined socket drops for another reason', async () => {
    let calls = 0;
    const { sockets } = joinedHarness(async () => {
      calls += 1;
      return { exists: true, players: 1, started: false };
    });
    sockets[0]!.serverClose();
    await vi.advanceTimersByTimeAsync(1000);
    expect(calls).toBe(0);
    expect(sockets).toHaveLength(2);
  });

  it('F11: rewrites server deadlines to the local clock on arrival', () => {
    vi.setSystemTime(1_000_000);
    const { sockets, events } = joinedHarness();
    sockets[0]!.message({
      type: 'phase', phase: 'vote', round: 1, totalRounds: 5,
      voteDeadline: 5_090_000, serverNow: 5_000_000,
    });
    expect(events.at(-1)).toMatchObject({ voteDeadline: 1_090_000 });
    sockets[0]!.message({
      type: 'vote', round: 1, voterId: 'p1', votedIds: ['p1'], total: 3,
      voteDeadline: 5_090_000, serverNow: 5_000_000,
    });
    expect(events.at(-1)).toMatchObject({ voteDeadline: 1_090_000 });
    sockets[0]!.message({
      type: 'phase', phase: 'questioning', round: 1, totalRounds: 5,
      questionDeadline: 5_240_000, serverNow: 5_000_000,
    });
    expect(events.at(-1)).toMatchObject({ questionDeadline: 1_240_000 });
    sockets[0]!.message({
      type: 'phase', phase: 'vote', round: 1, totalRounds: 5, voteDeadline: 1_090_000,
    });
    expect(events.at(-1)).toMatchObject({ voteDeadline: 1_090_000 });
  });

  it('F13: pings every 25 s and reconnects after 10 s of silence once a pong was seen', () => {
    const { client, sockets, events } = joinedHarness();
    vi.advanceTimersByTime(24_999);
    expect(sockets[0]!.sent).toHaveLength(1);
    vi.advanceTimersByTime(1);
    expect(sockets[0]!.sent.at(-1)).toBe(PING_FRAME);
    const before = events.length;
    sockets[0]!.message(PONG_FRAME);
    expect(events).toHaveLength(before);

    vi.advanceTimersByTime(25_000);
    vi.advanceTimersByTime(9_999);
    expect(client.status).toBe('connected');
    vi.advanceTimersByTime(1);
    expect(client.status).toBe('reconnecting');
    expect(sockets[0]!.closed).not.toBeNull();
    vi.advanceTimersByTime(1000);
    expect(sockets).toHaveLength(2);

    // The new socket has not seen a pong yet: silence is tolerated.
    sockets[1]!.open();
    sockets[1]!.message(JOINED);
    vi.advanceTimersByTime(120_000);
    expect(sockets).toHaveLength(2);
    expect(client.status).toBe('connected');
  });

  it('F13: any frame after a ping keeps the socket and close() leaves no timers', () => {
    const { client, sockets } = joinedHarness();
    vi.advanceTimersByTime(25_000);
    sockets[0]!.message(PONG_FRAME);
    vi.advanceTimersByTime(25_000);
    sockets[0]!.message({ type: 'system', text: 'hola', at: 1 });
    vi.advanceTimersByTime(10_000);
    expect(client.status).toBe('connected');
    client.close();
    expect(vi.getTimerCount()).toBe(0);
  });

  it('F20: honours ?server= only in development builds', () => {
    const options = { search: '?server=http://127.0.0.1:8787', origin: 'https://app.test' };
    expect(resolveServerBaseUrl({ ...options, dev: true })).toBe('http://127.0.0.1:8787');
    expect(resolveServerBaseUrl({ ...options, dev: false })).toBe('https://app.test');
  });
});
