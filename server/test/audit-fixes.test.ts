import { describe, expect, it } from 'vitest';
import { env, runInDurableObject } from 'cloudflare:test';
import {
  PING_FRAME,
  PONG_FRAME,
  STROKE_DECIMALS,
  TURN_GRACE_MS,
  type CardMessage,
  type ClientCapability,
  type ResultMessage,
} from '../../shared/protocol';
import { Game, GameSettings, seededRandom } from '../src/engine/game';
import type { Env } from '../src/env';
import worker from '../src/index';
import {
  allReady,
  createRoomCode,
  joinSeat,
  openSocket,
  openSocketRaw,
  roomInfo,
  runRoomAlarm,
  seatPlayers,
  skipToVote,
  sleep,
  startGame,
  voteOut,
  type Seat,
  type TestClient,
} from './helpers';

const NAMES = ['Ana', 'Beto', 'Carla', 'Dani', 'Eva'];

async function seatRoom(count: number): Promise<{ code: string; seats: Seat[]; host: Seat }> {
  const code = await createRoomCode();
  const seats = await seatPlayers(code, NAMES.slice(0, count));
  return { code, seats, host: seats[0]! };
}

async function joinWithCaps(code: string, name: string, caps: ClientCapability[]): Promise<Seat> {
  const client = await openSocket(code);
  client.send({ type: 'join', name, caps });
  const joined = await client.waitForType('joined');
  return { client, id: joined.playerId, name, token: joined.token, joined };
}

async function disconnect(observer: Seat, seat: Seat): Promise<void> {
  const mark = observer.client.mark();
  seat.client.close();
  await observer.client.waitForType(
    'lobby',
    (lobby) => lobby.players.find((player) => player.id === seat.id)?.connected === false,
    { from: mark },
  );
}

async function rejoin(code: string, seat: Seat): Promise<TestClient> {
  const client = await openSocket(code);
  client.send({ type: 'join', name: seat.name, token: seat.token });
  await client.waitForType('joined');
  return client;
}

async function leave(observer: Seat, seat: Seat): Promise<void> {
  const mark = observer.client.mark();
  seat.client.send({ type: 'leave' });
  await observer.client.waitForType(
    'lobby',
    (lobby) => !lobby.players.some((player) => player.id === seat.id),
    { from: mark },
  );
}

async function readyToDraw(seats: Seat[]) {
  for (const seat of seats) seat.client.send({ type: 'ready' });
  return seats[0]!.client.waitForType('phase', (phase) => phase.phase === 'draw');
}

function byRole(seats: Seat[], cards: Map<string, CardMessage>, role: CardMessage['role']): Seat {
  return seats.find((seat) => cards.get(seat.id)!.role === role)!;
}

async function hasRoomTable(code: string): Promise<boolean> {
  const stub = env.ROOM.get(env.ROOM.idFromName(code));
  return runInDurableObject(stub, (_instance, state) => {
    return (
      state.storage.sql
        .exec("SELECT name FROM sqlite_master WHERE name = 'room_state'")
        .toArray().length > 0
    );
  });
}

/** Plays a classic one-round game to the result screen with the impostor caught. */
async function toResult(seats: Seat[], cards: Map<string, CardMessage>): Promise<ResultMessage> {
  const host = seats[0]!;
  const impostor = byRole(seats, cards, 'impostor');
  await allReady(seats, host);
  await skipToVote(host.client);
  await voteOut(host.client, seats, impostor.id);
  await host.client.waitForType('phase', (phase) => phase.phase === 'lastChance');
  impostor.client.send({ type: 'guess', word: 'no es' });
  return host.client.waitForType('result');
}

describe('audit fixes', () => {
  it('F1 accepts 500 full-precision points and stores them rounded', async () => {
    const { code, seats } = await seatRoom(4);
    await startGame(code, seats, { mode: 'dibujo' });
    const draw = await readyToDraw(seats);
    const speaker = seats.find((seat) => seat.id === draw.speakerId)!;
    const points = Array.from(
      { length: 500 },
      (_, i): [number, number] => [(i + 1) / 1501, (i + 1) / 1777],
    );
    expect(JSON.stringify({ type: 'drawStroke', points }).length).toBeGreaterThan(16 * 1024);
    const mark = seats[0]!.client.mark();
    speaker.client.send({ type: 'drawStroke', points });
    const next = await seats[0]!.client.waitForType('phase', () => true, { from: mark });
    const stored = next.strokes![0]!.points;
    expect(stored).toHaveLength(500);
    const scale = 10 ** STROKE_DECIMALS;
    expect(stored[0]).toEqual(points[0]!.map((value) => Math.round(value * scale) / scale));
  });

  it('F2 resends the elimination before the lastChance phase on rejoin', async () => {
    const { code, seats, host } = await seatRoom(3);
    const { cards } = await startGame(code, seats);
    const impostor = byRole(seats, cards, 'impostor');
    const observer = seats.find((seat) => seat.id !== impostor.id)!;
    await allReady(seats, host);
    await skipToVote(host.client);
    const eliminated = await voteOut(host.client, seats, impostor.id);
    await disconnect(observer, impostor);
    const back = await rejoin(code, impostor);
    await back.waitForType('phase', (phase) => phase.phase === 'lastChance');
    const types = back.messages.map((message) => message.type);
    expect(back.messages.find((message) => message.type === 'eliminated')).toEqual(eliminated);
    expect(types.indexOf('eliminated')).toBeLessThan(types.indexOf('phase'));
  });

  it('F3 keeps everybody on the final podium when a player leaves', async () => {
    const { code, seats, host } = await seatRoom(3);
    const { cards } = await startGame(code, seats);
    await toResult(seats, cards);
    host.client.send({ type: 'nextRound' });
    await host.client.waitForType('final');
    await sleep(20);
    const mark = host.client.mark();
    await leave(host, seats[1]!);
    await sleep(50);
    expect(host.client.messages.slice(mark).map((message) => message.type).sort()).toEqual([
      'lobby',
      'system',
    ]);
  });

  it('F5 sends the clues given so far on rejoin in clue and vote', async () => {
    const { code, seats, host } = await seatRoom(3);
    await startGame(code, seats);
    const clue = await allReady(seats, host);
    const speaker = seats.find((seat) => seat.id === clue.speakerId)!;
    const observer = seats.find((seat) => seat.id !== speaker.id)!;
    speaker.client.send({ type: 'clue', text: 'rica' });
    await observer.client.waitForType('clue');
    const expected = [{ playerId: speaker.id, name: speaker.name, text: 'rica' }];
    await disconnect(speaker.id === host.id ? observer : host, speaker);
    const back = await rejoin(code, speaker);
    const view = await back.waitForType('phase');
    expect(view.clues).toEqual(expected);
    expect(back.messages.some((message) => message.type === 'clue')).toBe(false);
    const hostClient = speaker.id === host.id ? back : host.client;
    await skipToVote(hostClient);
    await disconnect(speaker.id === observer.id ? host : observer, { ...speaker, client: back });
    const again = await rejoin(code, speaker);
    expect((await again.waitForType('phase')).clues).toEqual(expected);
  });

  it('F7 sends final with a notice when the mode minimum is lost between rounds', async () => {
    const { code, seats, host } = await seatRoom(4);
    host.client.send({
      type: 'settings',
      mode: 'infiltrado',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 2,
    });
    host.client.send({ type: 'start' });
    host.client.send({ type: 'dealCards' });
    await host.client.waitForType('phase', (phase) => phase.phase === 'ready');
    for (const seat of seats) seat.client.send({ type: 'ready' });
    await host.client.waitForType('phase', (phase) => phase.phase === 'questioning');
    expect(await runRoomAlarm(code)).toBe(true);
    await host.client.waitForType('result');
    await leave(host, seats[1]!);
    const mark = host.client.mark();
    host.client.send({ type: 'nextRound' });
    await host.client.waitForType('final', () => true, { from: mark });
    expect(host.client.messages.slice(mark)).toContainEqual(
      expect.objectContaining({
        type: 'system',
        text: 'No quedan jugadores suficientes para otra ronda',
      }),
    );
  });

  it('F7 turns off an optional role that lost its minimum and starts the round', async () => {
    const { code, seats, host } = await seatRoom(5);
    const { cards } = await startGame(code, seats, { mrWhite: true, rounds: 2, contrarreloj: true });
    await allReady(seats, host);
    await skipToVote(host.client);
    expect(await runRoomAlarm(code)).toBe(true);
    await host.client.waitForType('result');
    const leaver = seats.find((seat) => seat !== host && cards.get(seat.id)!.role === 'citizen')!;
    await leave(host, leaver);
    const rest = seats.filter((seat) => seat !== leaver);
    const mark = host.client.mark();
    host.client.send({ type: 'nextRound' });
    for (const seat of rest) {
      const card = await seat.client.waitForType('card', (candidate) => candidate.round === 2);
      expect(card.role).not.toBe('mrWhite');
    }
    expect(host.client.messages.slice(mark)).toContainEqual(
      expect.objectContaining({
        type: 'system',
        text: 'Quedan menos de 5 jugadores: Mr. White queda desactivado',
      }),
    );
  });

  it('F8 trusts the forwarded client IP only with the front door secret', async () => {
    const secretEnv = { ...env, FRONTDOOR_SECRET: 'sesame' };
    const count = async (ip: string): Promise<string | null> => {
      const list = await env.ROOMS_KV.list({ prefix: `rooms:${ip}:` });
      const key = list.keys[0];
      return key === undefined ? null : env.ROOMS_KV.get(key.name);
    };
    const create = (secret: string, forwarded: string, direct: string, bindings: Env = secretEnv) =>
      worker.fetch(
        new Request('https://impostor.test/api/rooms', {
          method: 'POST',
          headers: {
            'content-type': 'application/json',
            'cf-connecting-ip': direct,
            'x-impostor-client-ip': forwarded,
            'x-impostor-proxy-secret': secret,
          },
          body: '{}',
        }),
        bindings,
      );
    expect((await create('sesame', '198.51.100.1', '198.51.100.2')).status).toBe(201);
    expect(await count('198.51.100.1')).toBe('1');
    expect(await count('198.51.100.2')).toBeNull();
    expect((await create('wrong', '198.51.100.3', '198.51.100.4')).status).toBe(201);
    expect(await count('198.51.100.3')).toBeNull();
    expect(await count('198.51.100.4')).toBe('1');
    expect((await create('sesame', '198.51.100.5', '198.51.100.6', { ...env })).status).toBe(201);
    expect(await count('198.51.100.5')).toBeNull();
    expect(await count('198.51.100.6')).toBe('1');
  });

  it('F9 keeps a disconnected speaker turn until the grace alarm', async () => {
    const { code, seats, host } = await seatRoom(4);
    await startGame(code, seats);
    const clue = await allReady(seats, host);
    const order = clue.order!;
    const speaker = seats.find((seat) => seat.id === order[0])!;
    const observer = seats.find((seat) => seat.id !== speaker.id)!;
    const mark = observer.client.mark();
    const before = Date.now();
    await disconnect(observer, speaker);
    await sleep(30);
    expect(observer.client.messages.slice(mark).some((message) => message.type === 'phase')).toBe(false);
    const stub = env.ROOM.get(env.ROOM.idFromName(code));
    const alarm = await runInDurableObject(stub, (_instance, state) => state.storage.getAlarm());
    expect(alarm).toBeGreaterThanOrEqual(before + TURN_GRACE_MS);
    expect(alarm).toBeLessThanOrEqual(Date.now() + TURN_GRACE_MS);
    expect(await runRoomAlarm(code)).toBe(true);
    const next = await observer.client.waitForType('phase', () => true, { from: mark });
    expect(next.speakerId).toBe(order[1]);
    // The skipped player keeps the seat.
    await rejoin(code, speaker);
  });

  it('F9 keeps the turn when the speaker reconnects in time, even if someone else leaves', async () => {
    const { code, seats, host } = await seatRoom(4);
    const { cards } = await startGame(code, seats);
    const clue = await allReady(seats, host);
    const order = clue.order!;
    const speaker = seats.find((seat) => seat.id === order[0])!;
    // A leaving impostor would end the round, so a citizen leaves.
    const leaver = seats.find(
      (seat) => seat !== speaker && seat !== host && cards.get(seat.id)!.role === 'citizen',
    )!;
    const observer = seats.find((seat) => seat !== speaker && seat !== leaver)!;
    await disconnect(observer, speaker);
    const mark = observer.client.mark();
    await leave(observer, leaver);
    const still = await observer.client.waitForType('phase', () => true, { from: mark });
    expect(still.speakerId).toBe(speaker.id);
    const back = await rejoin(code, speaker);
    expect((await back.waitForType('phase')).speakerId).toBe(speaker.id);
    expect(await runRoomAlarm(code)).toBe(false);
  });

  it('F10 ends the round on a wrong guess when parity was reached meanwhile', () => {
    const settings = new GameSettings({
      players: NAMES,
      categoryIds: ['comida'],
      impostorCount: 2,
    });
    const game = new Game(settings, { rng: seededRandom(7) });
    const round = game.startRound();
    const [caught, other] = [...round.impostors];
    const citizens = [0, 1, 2, 3, 4].filter((index) => !round.impostors.has(index));
    expect(game.eliminate(caught!)).toBe('impostorCaught');
    game.markLeft(citizens[0]!);
    game.markLeft(citizens[1]!);
    const result = game.finishEscape({ guessed: false });
    expect(result?.citizensWin).toBe(false);
    expect(result?.gains).toEqual({ [caught!]: 1, [other!]: 1 });
  });

  it('F11 sends serverNow next to every deadline', async () => {
    const { code, seats, host } = await seatRoom(3);
    await startGame(code, seats, { contrarreloj: true });
    await allReady(seats, host);
    const before = Date.now();
    const vote = await skipToVote(host.client);
    expect(vote.serverNow).toBeGreaterThanOrEqual(before);
    expect(vote.serverNow).toBeLessThanOrEqual(Date.now());
    const mark = host.client.mark();
    seats[1]!.client.send({ type: 'vote', target: seats[2]!.id });
    const broadcast = await host.client.waitForType('vote', () => true, { from: mark });
    expect(broadcast.serverNow).toBeGreaterThanOrEqual(before);
    await disconnect(host, seats[2]!);
    const back = await rejoin(code, seats[2]!);
    expect((await back.waitForType('phase')).serverNow).toBeGreaterThanOrEqual(before);
    expect(
      host.client.messages.find((message) => message.type === 'phase' && message.phase === 'ready'),
    ).not.toHaveProperty('serverNow');
  });

  it('F13 answers pings without joining', async () => {
    const code = await createRoomCode();
    const client = await openSocket(code);
    client.sendRaw(PING_FRAME);
    client.sendRaw('{ "type": "ping" }');
    await client.waitUntil(() => client.messages.length >= 2);
    expect(client.messages.map((message) => JSON.stringify(message))).toEqual([
      PONG_FRAME,
      PONG_FRAME,
    ]);
    const stub = env.ROOM.get(env.ROOM.idFromName(code));
    const pair = await runInDurableObject(stub, (_instance, state) => {
      const auto = state.getWebSocketAutoResponse();
      return auto === null ? null : [auto.request, auto.response];
    });
    expect(pair).toEqual([PING_FRAME, PONG_FRAME]);
    client.send({ type: 'chat', text: 'hola' });
    expect((await client.waitForType('error')).code).toBe('join_required');
  });

  it('F14 lets only the host skip ready', async () => {
    const { code, seats, host } = await seatRoom(3);
    await startGame(code, seats);
    seats[1]!.client.send({ type: 'skip' });
    expect((await seats[1]!.client.waitForType('error')).code).toBe('not_host');
    host.client.send({ type: 'skip' });
    const clue = await host.client.waitForType('phase', (phase) => phase.phase === 'clue');
    expect(clue.speakerId).toBe(clue.order![0]);
  });

  it('F14 skips a draw turn without a stroke', async () => {
    const { code, seats, host } = await seatRoom(4);
    await startGame(code, seats, { mode: 'dibujo' });
    const draw = await readyToDraw(seats);
    const mark = host.client.mark();
    host.client.send({ type: 'skip' });
    const next = await host.client.waitForType('phase', () => true, { from: mark });
    expect(next.speakerId).toBe(draw.order![1]);
    expect(next.strokes).toEqual([]);
  });

  it('F14 ignores a skip aimed at a step that already ended', async () => {
    const { code, seats, host } = await seatRoom(4);
    await startGame(code, seats, { mode: 'dibujo' });
    const draw = await readyToDraw(seats);
    const mark = host.client.mark();
    host.client.send({ type: 'skip', phase: 'ready' });
    host.client.send({ type: 'skip', phase: 'draw', speakerId: draw.order![1]! });
    host.client.send({ type: 'skip', phase: 'draw', speakerId: draw.order![0]! });
    const next = await host.client.waitForType('phase', () => true, { from: mark });
    expect(next.speakerId).toBe(draw.order![1]);
    await sleep(100);
    const sent = host.client.messages.slice(mark);
    expect(sent.filter((message) => message.type === 'phase')).toHaveLength(1);
    expect(sent.some((message) => message.type === 'error')).toBe(false);
  });

  it('F14 counts a skipped lastChance as a wrong guess', async () => {
    const { code, seats, host } = await seatRoom(3);
    const { cards } = await startGame(code, seats);
    const impostor = byRole(seats, cards, 'impostor');
    await allReady(seats, host);
    await skipToVote(host.client);
    await voteOut(host.client, seats, impostor.id);
    const guest = seats.find((seat) => seat !== host)!;
    guest.client.send({ type: 'skip' });
    expect((await guest.client.waitForType('error')).code).toBe('not_host');
    host.client.send({ type: 'skip' });
    const guess = await host.client.waitForType('guessResult');
    expect(guess).toMatchObject({ playerId: impostor.id, correct: false });
    expect((await host.client.waitForType('result')).citizensWin).toBe(true);
  });

  it('F16 gives the impostor a citizen card in Incógnito and Preguntas', async () => {
    for (const mode of ['incognito', 'preguntas'] as const) {
      const { code, seats } = await seatRoom(3);
      const { cards } = await startGame(code, seats, { mode });
      const all = [...cards.values()];
      const keys = all.map((card) => Object.keys(card).join());
      expect(new Set(keys).size, mode).toBe(1);
      expect(all.map((card) => card.role)).toEqual(['citizen', 'citizen', 'citizen']);
      const secrets = all.map((card) => (mode === 'incognito' ? card.word : card.question));
      expect(new Set(secrets).size, mode).toBe(2);
    }
  });

  it('F17 counts only players still in the round in the ready total', async () => {
    const { code, seats, host } = await seatRoom(4);
    const { cards } = await startGame(code, seats, { mode: 'preguntas' });
    for (const seat of seats) seat.client.send({ type: 'ready' });
    await host.client.waitForType('phase', (phase) => phase.phase === 'answer');
    for (let turn = 0; turn < 5; turn++) host.client.send({ type: 'nextAnswer' });
    await host.client.waitForType('phase', (phase) => phase.phase === 'vote');
    const questions = seats.map((seat) => cards.get(seat.id)!.question);
    const common = questions.find((q) => questions.indexOf(q) !== questions.lastIndexOf(q));
    const citizen = seats.find((seat) => seat !== host && cards.get(seat.id)!.question === common)!;
    await voteOut(host.client, seats, citizen.id);
    await host.client.waitForType('phase', (phase) => phase.phase === 'ready' && phase.order?.length === 3);
    const mark = host.client.mark();
    host.client.send({ type: 'ready' });
    expect((await host.client.waitForType('ready', () => true, { from: mark })).total).toBe(3);
  });

  it('F18 sends stroke deltas only to sockets that asked for them', async () => {
    const code = await createRoomCode();
    const modern = await joinWithCaps(code, 'Ana', ['strokeDelta']);
    const seats = [modern, ...(await seatPlayers(code, ['Beto', 'Carla', 'Dani']))];
    const old = seats[1]!;
    await startGame(code, seats, { mode: 'dibujo' });
    let phase = await readyToDraw(seats);
    for (let turn = 0; turn < 8; turn++) {
      const speaker = seats.find((seat) => seat.id === phase.speakerId)!;
      const marks = [modern.client.mark(), old.client.mark()];
      speaker.client.send({ type: 'drawStroke', points: [[turn / 10, 0.5]] });
      const delta = await modern.client.waitForType('phase', () => true, { from: marks[0] });
      phase = await old.client.waitForType('phase', () => true, { from: marks[1] });
      expect(delta.strokes).toBeUndefined();
      expect(delta.strokeCount).toBe(turn + 1);
      expect(delta.newStroke).toEqual(phase.strokes![turn]);
      expect(phase.newStroke).toBeUndefined();
      expect(phase.strokeCount).toBeUndefined();
    }
    expect(phase.phase).toBe('vote');
    const marks = [modern.client.mark(), old.client.mark()];
    old.client.send({ type: 'vote', target: modern.id });
    const slim = await modern.client.waitForType('vote', () => true, { from: marks[0] });
    const full = await old.client.waitForType('vote', () => true, { from: marks[1] });
    expect(slim.strokes).toBeUndefined();
    expect(slim.grid).toBeUndefined();
    expect(full.strokes).toHaveLength(8);
    await disconnect(old, modern);
    const back = await openSocket(code);
    back.send({ type: 'join', name: modern.name, token: modern.token, caps: ['strokeDelta'] });
    expect((await back.waitForType('phase')).strokes).toHaveLength(8);
  });

  it('F19 leaves no table behind for unknown or deleted rooms', async () => {
    const unknown = 'QQQQQQ';
    expect((await roomInfo(unknown)).status).toBe(404);
    expect((await openSocketRaw(unknown)).status).toBe(404);
    expect(await hasRoomTable(unknown)).toBe(false);
    const code = await createRoomCode();
    const host = await joinSeat(code, 'Ana');
    expect(await hasRoomTable(code)).toBe(true);
    host.client.send({ type: 'leave' });
    await host.client.waitClose();
    expect((await roomInfo(code)).status).toBe(404);
    expect(await hasRoomTable(code)).toBe(false);
  });

  it('F24 returns the room to the lobby with the players still present', async () => {
    const { code, seats, host } = await seatRoom(4);
    const { cards } = await startGame(code, seats);
    await toResult(seats, cards);
    host.client.send({ type: 'playAgain' });
    expect((await host.client.waitForType('error')).code).toBe('wrong_phase');
    host.client.send({ type: 'nextRound' });
    await host.client.waitForType('final');
    seats[1]!.client.send({ type: 'playAgain' });
    expect((await seats[1]!.client.waitForType('error')).code).toBe('not_host');
    await leave(host, seats[1]!);
    await disconnect(host, seats[2]!);
    const mark = host.client.mark();
    host.client.send({ type: 'playAgain' });
    const lobby = await host.client.waitForType('lobby', () => true, { from: mark });
    expect(lobby.started).toBe(false);
    expect(lobby.settings.categories).toEqual(['comida']);
    expect(lobby.players.map((player) => [player.name, player.connected])).toEqual([
      ['Ana', true],
      ['Carla', false],
      ['Dani', true],
    ]);
    const extra = await joinSeat(code, 'Eva');
    const back = await rejoin(code, seats[2]!);
    const again = [host, { ...seats[2]!, client: back }, seats[3]!, extra];
    const restartMark = host.client.mark();
    host.client.send({ type: 'start' });
    const card = await extra.client.waitForType('card');
    expect(card.round).toBe(1);
    await host.client.waitForType('card', () => true, { from: restartMark });
    for (const seat of again) seat.client.send({ type: 'ready' });
    await host.client.waitForType('phase', (phase) => phase.phase === 'clue', { from: restartMark });
    await skipToVote(host.client);
  });
});
