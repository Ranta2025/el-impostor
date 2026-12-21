import { afterEach } from 'vitest';
import { env, SELF, evictDurableObject, runDurableObjectAlarm } from 'cloudflare:test';
import type {
  CardMessage,
  ClientMessage,
  GameMode,
  JoinedMessage,
  PhaseMessage,
  ServerMessage,
} from '../../shared/protocol';
import { expect } from 'vitest';

export type MsgOf<T extends ServerMessage['type']> = Extract<ServerMessage, { type: T }>;
export type ClientMsgOf<T extends ClientMessage['type']> = Extract<ClientMessage, { type: T }>;

export const CODE_PATTERN = /^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$/;

const openClients: TestClient[] = [];

afterEach(() => {
  for (const client of openClients) client.closeQuietly();
  openClients.length = 0;
});

let ipCounter = 0;
export function nextIp(): string {
  ipCounter += 1;
  return `10.${Math.floor(ipCounter / 65536) % 256}.${Math.floor(ipCounter / 256) % 256}.${ipCounter % 256}`;
}

export class TestClient {
  readonly ws: WebSocket;
  readonly messages: ServerMessage[] = [];
  closed: { code: number; reason: string } | null = null;
  private cursor = 0;
  private waiters: Array<{
    from: number;
    predicate: (message: ServerMessage) => boolean;
    resolve: (message: ServerMessage, index: number) => void;
    reject: (error: Error) => void;
    timer: ReturnType<typeof setTimeout>;
  }> = [];
  private conditions: Array<{
    check: () => boolean;
    resolve: () => void;
    timer: ReturnType<typeof setTimeout>;
  }> = [];
  private closeWaiters: Array<(value: { code: number; reason: string }) => void> = [];

  constructor(ws: WebSocket) {
    this.ws = ws;
    openClients.push(this);
    ws.addEventListener('message', (event) => {
      const data: unknown = event.data;
      if (typeof data !== 'string') return;
      let parsed: ServerMessage;
      try {
        parsed = JSON.parse(data) as ServerMessage;
      } catch {
        return;
      }
      this.messages.push(parsed);
      this.flush();
    });
    ws.addEventListener('close', (event) => {
      this.closed = { code: event.code, reason: event.reason };
      for (const waiter of this.waiters) {
        clearTimeout(waiter.timer);
        waiter.reject(
          new Error(
            `socket closed (${event.code} ${event.reason}) while waiting; messages=${JSON.stringify(this.messages.slice(-4))}`,
          ),
        );
      }
      this.waiters = [];
      for (const condition of this.conditions) {
        clearTimeout(condition.timer);
        condition.resolve();
      }
      this.conditions = [];
      for (const resolve of this.closeWaiters) resolve(this.closed);
      this.closeWaiters = [];
    });
    ws.addEventListener('error', () => {
      // close event reports the outcome
    });
  }

  private flush(): void {
    for (let i = 0; i < this.waiters.length; ) {
      const waiter = this.waiters[i]!;
      let found = -1;
      for (let j = Math.max(0, waiter.from); j < this.messages.length; j++) {
        if (waiter.predicate(this.messages[j]!)) {
          found = j;
          break;
        }
      }
      if (found >= 0) {
        clearTimeout(waiter.timer);
        this.waiters.splice(i, 1);
        waiter.resolve(this.messages[found]!, found);
      } else {
        i += 1;
      }
    }
    for (let i = 0; i < this.conditions.length; ) {
      const condition = this.conditions[i]!;
      if (condition.check()) {
        clearTimeout(condition.timer);
        this.conditions.splice(i, 1);
        condition.resolve();
      } else {
        i += 1;
      }
    }
  }

  mark(): number {
    return this.messages.length;
  }

  send(message: ClientMessage): void {
    this.ws.send(JSON.stringify(message));
  }

  sendRaw(text: string): void {
    this.ws.send(text);
  }

  close(code = 1000): void {
    try {
      this.ws.close(code, 'test done');
    } catch {
      // already closed
    }
  }

  closeQuietly(): void {
    try {
      this.ws.close(1000, 'test cleanup');
    } catch {
      // already closed
    }
  }

  waitFor(
    predicate: (message: ServerMessage) => boolean,
    options: { from?: number; timeout?: number } = {},
  ): Promise<ServerMessage> {
    return this.waitForIndex(predicate, options).then((found) => found.message);
  }

  private waitForIndex(
    predicate: (message: ServerMessage) => boolean,
    options: { from?: number; timeout?: number } = {},
  ): Promise<{ message: ServerMessage; index: number }> {
    const from = options.from ?? 0;
    const timeout = options.timeout ?? 4000;
    for (let j = Math.max(0, from); j < this.messages.length; j++) {
      const message = this.messages[j]!;
      if (predicate(message)) return Promise.resolve({ message, index: j });
    }
    if (this.closed) {
      return Promise.reject(
        new Error(
          `socket already closed (${this.closed.code}) while waiting; recent=${JSON.stringify(this.messages.slice(-6))}`,
        ),
      );
    }
    return new Promise<{ message: ServerMessage; index: number }>((resolve, reject) => {
      const timer = setTimeout(() => {
        const position = this.waiters.indexOf(waiter);
        if (position >= 0) this.waiters.splice(position, 1);
        reject(
          new Error(
            `timeout waiting for message; seen=${JSON.stringify(this.messages.slice(-8))}`,
          ),
        );
      }, timeout);
      const waiter = {
        from,
        predicate,
        resolve: (message: ServerMessage, index: number) => resolve({ message, index }),
        reject,
        timer,
      };
      this.waiters.push(waiter);
    });
  }

  async waitForType<K extends ServerMessage['type']>(
    type: K,
    predicate: (message: MsgOf<K>) => boolean = () => true,
    options: { from?: number; timeout?: number } = {},
  ): Promise<MsgOf<K>> {
    const message = await this.waitFor(
      (candidate) => candidate.type === type && predicate(candidate as MsgOf<K>),
      options,
    );
    return message as MsgOf<K>;
  }

  async next<K extends ServerMessage['type']>(
    type: K,
    predicate: (message: MsgOf<K>) => boolean = () => true,
    timeout = 4000,
  ): Promise<MsgOf<K>> {
    const found = await this.waitForIndex(
      (candidate) => candidate.type === type && predicate(candidate as MsgOf<K>),
      { from: this.cursor, timeout },
    );
    this.cursor = found.index + 1;
    return found.message as MsgOf<K>;
  }

  waitUntil(check: () => boolean, timeout = 4000): Promise<void> {
    if (check()) return Promise.resolve();
    return new Promise<void>((resolve, reject) => {
      const timer = setTimeout(() => {
        const position = this.conditions.indexOf(condition);
        if (position >= 0) this.conditions.splice(position, 1);
        reject(
          new Error(`timeout waiting for condition; seen=${JSON.stringify(this.messages.slice(-8))}`),
        );
      }, timeout);
      const condition = { check, resolve, timer };
      this.conditions.push(condition);
      if (check()) {
        clearTimeout(timer);
        const position = this.conditions.indexOf(condition);
        if (position >= 0) this.conditions.splice(position, 1);
        resolve();
      }
    });
  }

  waitClose(timeout = 4000): Promise<{ code: number; reason: string }> {
    if (this.closed) return Promise.resolve(this.closed);
    return new Promise((resolve, reject) => {
      const timer = setTimeout(() => reject(new Error('timeout waiting for close')), timeout);
      this.closeWaiters.push((value) => {
        clearTimeout(timer);
        resolve(value);
      });
    });
  }
}

export async function createRoom(ip = nextIp()): Promise<Response> {
  return SELF.fetch('https://impostor.test/api/rooms', {
    method: 'POST',
    headers: { 'content-type': 'application/json', 'cf-connecting-ip': ip },
    body: '{}',
  });
}

export async function createRoomCode(ip?: string): Promise<string> {
  const response = await createRoom(ip);
  expect(response.status, `create room failed: ${response.status} ${await response.clone().text()}`).toBe(201);
  const body = (await response.json()) as { code: string };
  expect(body.code).toMatch(CODE_PATTERN);
  return body.code;
}

export async function roomInfo(code: string): Promise<Response> {
  return SELF.fetch(`https://impostor.test/api/rooms/${code}`);
}

export async function openSocket(code: string): Promise<TestClient> {
  const response = await SELF.fetch(`https://impostor.test/api/rooms/${code}/ws`, {
    headers: { Upgrade: 'websocket' },
  });
  expect(response.status, `ws upgrade failed: ${response.status}`).toBe(101);
  const ws = response.webSocket;
  if (!ws) throw new Error('upgrade response has no webSocket');
  ws.accept();
  return new TestClient(ws);
}

export async function openSocketRaw(code: string): Promise<Response> {
  return SELF.fetch(`https://impostor.test/api/rooms/${code}/ws`, {
    headers: { Upgrade: 'websocket' },
  });
}

export interface Seat {
  client: TestClient;
  id: string;
  name: string;
  token: string;
  joined: JoinedMessage;
}

export async function joinSeat(
  code: string,
  name: string,
  token?: string,
): Promise<Seat> {
  const client = await openSocket(code);
  client.send(token === undefined ? { type: 'join', name } : { type: 'join', name, token });
  const joined = await client.waitForType('joined');
  return { client, id: joined.playerId, name, token: joined.token, joined };
}

export async function seatPlayers(code: string, names: string[]): Promise<Seat[]> {
  const seats: Seat[] = [];
  for (const name of names) seats.push(await joinSeat(code, name));
  return seats;
}

export async function startGame(
  code: string,
  seats: Seat[],
  settings: {
    mode?: GameMode;
    categories?: string[];
    impostors?: number;
    hint?: boolean;
    rounds?: number;
    mrWhite?: boolean;
    bufon?: boolean;
    contrarreloj?: boolean;
  } = {},
): Promise<{ cards: Map<string, CardMessage>; host: Seat }> {
  const host = seats[0]!;
  const settingsMessage: ClientMessage = {
    type: 'settings',
    mode: settings.mode ?? 'classic',
    categories: settings.categories ?? ['comida'],
    impostors: settings.impostors ?? 1,
    hint: settings.hint ?? true,
    rounds: settings.rounds ?? 1,
    ...(settings.mrWhite === undefined ? {} : { mrWhite: settings.mrWhite }),
    ...(settings.bufon === undefined ? {} : { bufon: settings.bufon }),
    ...(settings.contrarreloj === undefined
      ? {}
      : { contrarreloj: settings.contrarreloj }),
  };
  host.client.send(settingsMessage);
  host.client.send({ type: 'start' });
  const cards = new Map<string, CardMessage>();
  for (const seat of seats) {
    const card = await seat.client.waitForType('card', (candidate) => candidate.round === 1);
    cards.set(seat.id, card);
  }
  return { cards, host };
}

export async function allReady(seats: Seat[], host: Seat, round = 1): Promise<PhaseMessage> {
  for (const seat of seats) seat.client.send({ type: 'ready' });
  return host.client.waitForType('phase', (phase) => phase.phase === 'clue' && phase.round === round);
}

export async function skipToVote(host: ClientLike, round = 1): Promise<PhaseMessage> {
  for (let step = 0; step < 25; step++) {
    const mark = host.mark();
    host.send({ type: 'skip' });
    const phase = await host.waitForType(
      'phase',
      (candidate) =>
        candidate.round === round &&
        (candidate.phase === 'clue' || candidate.phase === 'vote'),
      { from: mark },
    );
    if (phase.phase === 'vote') return phase;
  }
  throw new Error('clue round did not reach the vote phase');
}

export interface ClientLike {
  mark(): number;
  send(message: ClientMessage): void;
  waitForType<K extends ServerMessage['type']>(
    type: K,
    predicate?: (message: MsgOf<K>) => boolean,
    options?: { from?: number; timeout?: number },
  ): Promise<MsgOf<K>>;
}

export function sendVotesToEliminate(activeSeats: Seat[], targetId: string): void {
  const fallback = activeSeats.find((seat) => seat.id !== targetId);
  if (!fallback) throw new Error('no fallback voter');
  for (const seat of activeSeats) {
    seat.client.send({
      type: 'vote',
      target: seat.id === targetId ? fallback.id : targetId,
    });
  }
}

export async function voteOut(
  host: ClientLike,
  activeSeats: Seat[],
  targetId: string,
  round = 1,
): Promise<MsgOf<'eliminated'>> {
  const mark = host.mark();
  sendVotesToEliminate(activeSeats, targetId);
  return host.waitForType(
    'eliminated',
    (candidate) => candidate.round === round && candidate.playerId === targetId,
    { from: mark },
  );
}

export async function runRoomAlarm(code: string): Promise<boolean> {
  const stub = env.ROOM.get(env.ROOM.idFromName(code));
  return runDurableObjectAlarm(stub);
}

export async function evictRoom(code: string): Promise<void> {
  const stub = env.ROOM.get(env.ROOM.idFromName(code));
  await evictDurableObject(stub);
}

export function sleep(ms: number): Promise<void> {
  return new Promise((resolve) => setTimeout(resolve, ms));
}
