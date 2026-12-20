import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type { ClientMessage, JoinedMessage, ServerMessage } from '../../shared/protocol';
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

function makeHarness(baseUrl = 'https://app.test'): Harness {
  const sockets: FakeSocket[] = [];
  const events: RoomEvent[] = [];
  const client = new RoomClient({
    baseUrl,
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
    expect(sentMessages(sockets[0]!)).toEqual([{ type: 'join', name: 'Ana' }]);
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
    expect(sentMessages(sockets[1]!)).toEqual([{ type: 'join', name: 'Ana', token: 'tok123' }]);
  });

  it('uses a supplied token on the first join and backs off 1s -> 10s with a cap', () => {
    const { client, sockets, events } = makeHarness();
    expect([1, 2, 3, 4, 5, 6].map((attempt) => reconnectDelayMs(attempt))).toEqual([
      1000, 2000, 4000, 8000, 10000, 10000,
    ]);

    client.connect('ABC234', 'Ana', 'saved-token');
    sockets[0]!.open();
    expect(sentMessages(sockets[0]!)).toEqual([{ type: 'join', name: 'Ana', token: 'saved-token' }]);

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

  it('sends typed client messages only while connected and stays ping-free', () => {
    const { client, sockets } = makeHarness();
    expect(client.send({ type: 'chat', text: 'hola' })).toBe(false);
    client.connect('ABC234', 'Ana');
    expect(client.send({ type: 'chat', text: 'hola' })).toBe(false);
    sockets[0]!.open();
    expect(client.send({ type: 'chat', text: 'hola' })).toBe(true);
    expect(client.send({ type: 'vote', target: 'p2' })).toBe(true);
    expect(sentMessages(sockets[0]!)).toEqual([
      { type: 'join', name: 'Ana' },
      { type: 'chat', text: 'hola' },
      { type: 'vote', target: 'p2' },
    ]);

    vi.advanceTimersByTime(60_000);
    expect(sockets).toHaveLength(1);
    expect(sockets[0]!.sent).toHaveLength(3);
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
