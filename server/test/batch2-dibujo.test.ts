import { describe, expect, it } from 'vitest';
import { env, evictDurableObject, runInDurableObject } from 'cloudflare:test';
import type {
  CardMessage,
  ClientMessage,
  PhaseMessage,
  SettingsMessage,
} from '../../shared/protocol';
import { normalizeWord } from '../src/catalog';
import {
  allReady,
  createRoomCode,
  runRoomAlarm,
  seatPlayers,
  startGame,
  voteOut,
  type Seat,
} from './helpers';

function settingsMessage(
  overrides: Partial<Omit<SettingsMessage, 'type'>> = {},
): ClientMessage {
  return {
    type: 'settings',
    mode: overrides.mode ?? 'dibujo',
    categories: overrides.categories ?? ['comida'],
    impostors: overrides.impostors ?? 1,
    hint: overrides.hint ?? true,
    rounds: overrides.rounds ?? 1,
    ...(overrides.mrWhite === undefined ? {} : { mrWhite: overrides.mrWhite }),
    ...(overrides.bufon === undefined ? {} : { bufon: overrides.bufon }),
    ...(overrides.contrarreloj === undefined
      ? {}
      : { contrarreloj: overrides.contrarreloj }),
  };
}

function seatWithRole(
  seats: Seat[],
  cards: Map<string, CardMessage>,
  role: CardMessage['role'],
): Seat {
  const found = seats.find((seat) => cards.get(seat.id)?.role === role);
  if (!found) throw new Error(`No seat with role ${role}`);
  return found;
}

async function allReadyToDraw(
  seats: Seat[],
  host: Seat,
  round = 1,
): Promise<PhaseMessage> {
  for (const seat of seats) seat.client.send({ type: 'ready' });
  return host.client.waitForType(
    'phase',
    (phase) => phase.phase === 'draw' && phase.round === round,
  );
}

async function submitStroke(
  host: Seat,
  seats: Seat[],
  phase: PhaseMessage,
  points: [number, number][] = [
    [0.1, 0.2],
    [0.2, 0.3],
  ],
): Promise<PhaseMessage> {
  const speaker = seats.find((seat) => seat.id === phase.speakerId);
  if (!speaker) throw new Error(`No seat for speaker ${phase.speakerId}`);
  const mark = host.client.mark();
  speaker.client.send({ type: 'drawStroke', points });
  return host.client.waitForType(
    'phase',
    (candidate) =>
      candidate.round === phase.round &&
      (candidate.phase === 'draw' || candidate.phase === 'vote'),
    { from: mark },
  );
}

async function playLaps(
  host: Seat,
  seats: Seat[],
  startPhase: PhaseMessage,
): Promise<PhaseMessage> {
  let phase = startPhase;
  let guard = 0;
  while (phase.phase === 'draw') {
    phase = await submitStroke(host, seats, phase);
    guard += 1;
    if (guard > 250) throw new Error('draw phase did not reach vote');
  }
  return phase;
}

async function catchImpostorAndMiss(
  host: Seat,
  seats: Seat[],
  impostorId: string,
  round: number,
) {
  await voteOut(host.client, seats, impostorId, round);
  await host.client.waitForType(
    'phase',
    (phase) => phase.phase === 'lastChance' && phase.round === round,
  );
  const impostor = seats.find((seat) => seat.id === impostorId)!;
  const mark = host.client.mark();
  impostor.client.send({ type: 'guess', word: 'zzzz no es' });
  await host.client.waitForType(
    'guessResult',
    (candidate) => candidate.playerId === impostorId,
    { from: mark },
  );
  return host.client.waitForType('result', (message) => message.round === round, {
    from: mark,
  });
}

describe('Dibujo settings and cards (S52)', () => {
  it('requires 4 players and keeps optional role minimums and classic cards', async () => {
    const code3 = await createRoomCode();
    const seats3 = await seatPlayers(code3, ['Ana', 'Beto', 'Carla']);
    const host3 = seats3[0]!;
    let mark = host3.client.mark();
    host3.client.send(settingsMessage({ mode: 'dibujo', categories: ['comida'] }));
    await host3.client.waitForType(
      'lobby',
      (message) => message.settings.mode === 'dibujo',
      { from: mark },
    );
    mark = host3.client.mark();
    host3.client.send({ type: 'start' });
    const error = await host3.client.waitForType(
      'error',
      (candidate) => candidate.code === 'not_enough_players',
      { from: mark },
    );
    expect(error.message).toBe('Dibujo necesita al menos 4 jugadores');

    const code4 = await createRoomCode();
    const seats4 = await seatPlayers(code4, ['Ana', 'Beto', 'Carla', 'Dani']);
    const host4 = seats4[0]!;
    mark = host4.client.mark();
    host4.client.send(settingsMessage({ mode: 'dibujo', categories: ['comida'], mrWhite: true }));
    const roleError = await host4.client.waitForType(
      'error',
      (candidate) => candidate.code === 'invalid_settings',
      { from: mark },
    );
    expect(roleError.message).toBe('Mr. White necesita al menos 5 jugadores');

    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const started = await startGame(code, seats, {
      mode: 'dibujo',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    const cards = started.cards;
    const citizen = seatWithRole(seats, cards, 'citizen');
    const impostor = seatWithRole(seats, cards, 'impostor');
    expect(cards.get(citizen.id)!.word).toBeTruthy();
    expect(cards.get(citizen.id)!.category).toBe('Comida');
    expect(cards.get(citizen.id)!.showsImpostorLabel).toBe(false);
    expect(cards.get(impostor.id)!.showsImpostorLabel).toBe(true);
    expect(cards.get(impostor.id)!.hint).toBeTruthy();
    expect(cards.get(impostor.id)!.category).toBe('Comida');
  });

  it('ignores unknown fields on old client settings messages', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const host = seats[0]!;
    const mark = host.client.mark();
    host.client.sendRaw(
      JSON.stringify({
        ...settingsMessage({ mode: 'classic', categories: ['comida'] }),
        futureField: 'ignored',
      }),
    );
    const lobby = await host.client.waitForType(
      'lobby',
      (message) =>
        message.settings.mode === 'classic' &&
        message.settings.rounds === 1 &&
        message.settings.categories.length === 1 &&
        message.settings.categories[0] === 'comida',
      { from: mark },
    );
    expect(lobby.settings.categories).toEqual(['comida']);
    host.client.send({ type: 'start' });
    for (const seat of seats) {
      await seat.client.waitForType('card', (card) => card.round === 1);
    }
  });
});

describe('Dibujo drawing flow (S52)', () => {
  it('accepts strokes only from the current drawer, rejects invalid strokes without mutating, and goes around twice to vote', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const host = seats[0]!;
    const started = await startGame(code, seats, {
      mode: 'dibujo',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    const cards = started.cards;
    const impostor = seatWithRole(seats, cards, 'impostor');
    const citizen = seatWithRole(seats, cards, 'citizen');
    const word = cards.get(citizen.id)!.word!;

    const draw = await allReadyToDraw(seats, host, 1);
    expect(draw.order?.length).toBe(4);
    expect(draw.lap).toBe(1);
    expect(draw.lapTotal).toBe(2);
    expect(draw.strokes).toEqual([]);
    expect(draw.speakerId).toBe(draw.order![0]);

    const speaker = seats.find((seat) => seat.id === draw.speakerId)!;
    const nonSpeaker = seats.find((seat) => seat.id !== draw.speakerId)!;
    let mark = host.client.mark();
    const nonSpeakerMark = nonSpeaker.client.mark();
    nonSpeaker.client.send({ type: 'drawStroke', points: [[0.1, 0.2]] });
    await nonSpeaker.client.waitForType(
      'error',
      (error) => error.code === 'not_your_turn',
      { from: nonSpeakerMark },
    );
    expect(
      host.client.messages
        .slice(mark)
        .some((message) => message.type === 'phase' && message.phase === 'draw'),
    ).toBe(false);

    const invalidStrokes: unknown[] = [
      [],
      undefined,
      [[1.2, 0.5]],
      [[0.5, -0.1]],
      [[0.5]],
      [['0.5', 0.5]],
      Array.from({ length: 501 }, () => [0, 0]),
    ];
    for (const points of invalidStrokes) {
      mark = host.client.mark();
      const speakerMark = speaker.client.mark();
      speaker.client.send({ type: 'drawStroke', points } as unknown as ClientMessage);
      const error = await speaker.client.waitForType(
        'error',
        (candidate) => candidate.code === 'invalid_stroke',
        { from: speakerMark },
      );
      expect(error.message.length).toBeGreaterThan(0);
      expect(
        host.client.messages
          .slice(mark)
          .some((message) => message.type === 'phase'),
      ).toBe(false);
    }

    const firstStroke: [number, number][] = [
      [0.25, 0.5],
      [0.75, 0.25],
    ];
    const afterFirst = await submitStroke(host, seats, draw, firstStroke);
    expect(afterFirst.phase).toBe('draw');
    expect(afterFirst.lap).toBe(1);
    expect(afterFirst.lapTotal).toBe(2);
    expect(afterFirst.strokes).toEqual([{ playerId: draw.speakerId, points: firstStroke }]);
    expect(afterFirst.speakerId).toBe(draw.order![1]);

    let phase = afterFirst;
    for (let i = 1; i < 4; i++) {
      phase = await submitStroke(host, seats, phase);
    }
    expect(phase.phase).toBe('draw');
    expect(phase.lap).toBe(2);
    expect(phase.lapTotal).toBe(2);
    expect(phase.strokes?.length).toBe(4);
    expect(phase.speakerId).toBe(draw.order![0]);
    const lap2Order = [...(phase.strokes ?? [])].map((stroke) => stroke.playerId);
    expect(lap2Order).toEqual(draw.order);

    phase = await submitStroke(host, seats, phase);
    expect(phase.strokes?.length).toBe(5);
    expect(phase.speakerId).toBe(draw.order![1]);
    for (let i = 1; i < 4; i++) {
      phase = await submitStroke(host, seats, phase);
    }
    expect(phase.phase).toBe('vote');
    expect(phase.speakerId).toBeUndefined();
    expect(phase.strokes?.length).toBe(8);
    expect(phase.strokes?.map((stroke) => stroke.playerId)).toEqual([
      ...draw.order!,
      ...draw.order!,
    ]);

    const voteMark = host.client.mark();
    const voter = seats.find((seat) => seat.id !== impostor.id)!;
    voter.client.send({ type: 'vote', target: impostor.id });
    const voteBroadcast = await host.client.waitForType(
      'vote',
      (message) => message.voterId === voter.id,
      { from: voteMark },
    );
    expect(voteBroadcast.strokes?.length).toBe(8);

    const result = await catchImpostorAndMiss(host, seats, impostor.id, 1);
    expect(result.mode).toBe('dibujo');
    expect(result.word).toBe(word);
    expect(result.strokes?.length).toBe(8);
    expect(result.citizensWin).toBe(true);
    expect(result.finalRound).toBe(true);
    for (const seat of seats) {
      expect(result.scores[seat.id], seat.name).toBe(seat.id === impostor.id ? 0 : 1);
    }
  });

  it('skips a drawer who leaves and finishes with the remaining players', async () => {
    let setup: {
      code: string;
      seats: Seat[];
      host: Seat;
      draw: PhaseMessage;
    } | null = null;
    for (let attempt = 0; attempt < 30 && setup === null; attempt++) {
      const code = await createRoomCode();
      const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
      const host = seats[0]!;
      const started = await startGame(code, seats, {
        mode: 'dibujo',
        categories: ['comida'],
        impostors: 1,
        hint: true,
        rounds: 1,
      });
      const draw = await allReadyToDraw(seats, host, 1);
      const speakerRole = started.cards.get(draw.speakerId!)?.role;
      if (draw.speakerId !== host.id && speakerRole === 'citizen') {
        setup = { code, seats, host, draw };
      } else {
        host.client.send({ type: 'leave' });
        await host.client.waitClose();
      }
    }
    expect(setup).not.toBeNull();
    const { seats, host, draw } = setup!;
    const leaver = seats.find((seat) => seat.id === draw.speakerId)!;
    const mark = host.client.mark();
    leaver.client.send({ type: 'leave' });
    await leaver.client.waitClose();
    const updated = await host.client.waitForType(
      'phase',
      (phase) =>
        phase.phase === 'draw' &&
        phase.round === 1 &&
        !phase.order?.includes(leaver.id),
      { from: mark },
    );
    expect(updated.speakerId).not.toBe(leaver.id);
    expect(updated.order?.length).toBe(3);
    const active = seats.filter((seat) => seat.id !== leaver.id);
    const vote = await playLaps(host, active, updated);
    expect(vote.phase).toBe('vote');
    expect(vote.strokes?.length).toBe(6);
    expect(vote.strokes?.some((stroke) => stroke.playerId === leaver.id)).toBe(false);
  });

  it('after an elimination the same round continues with one more lap on the same canvas and word', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const host = seats[0]!;
    const started = await startGame(code, seats, {
      mode: 'dibujo',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    const cards = started.cards;
    const impostor = seatWithRole(seats, cards, 'impostor');
    const citizen = seatWithRole(seats, cards, 'citizen');
    const word = cards.get(citizen.id)!.word!;
    const draw = await allReadyToDraw(seats, host, 1);
    const vote1 = await playLaps(host, seats, draw);
    expect(vote1.strokes?.length).toBe(8);

    const eliminateMark = host.client.mark();
    await voteOut(host.client, seats, citizen.id, 1);
    const continued = await host.client.waitForType(
      'phase',
      (phase) => phase.phase === 'draw' && phase.round === 1,
      { from: eliminateMark },
    );
    expect(continued.lapTotal).toBe(3);
    expect(continued.lap).toBe(3);
    expect(continued.strokes?.length).toBe(8);
    expect(continued.order).not.toContain(citizen.id);
    expect(continued.order?.length).toBe(3);
    expect(
      seats.some((seat) =>
        seat.client.messages
          .slice(eliminateMark)
          .some((message) => message.type === 'card'),
      ),
    ).toBe(false);
    expect(
      host.client.messages
        .slice(eliminateMark)
        .some((message) => message.type === 'result'),
    ).toBe(false);

    const active = seats.filter((seat) => seat.id !== citizen.id);
    const vote2 = await playLaps(host, active, continued);
    expect(vote2.phase).toBe('vote');
    expect(vote2.strokes?.length).toBe(11);
    const result = await catchImpostorAndMiss(host, active, impostor.id, 1);
    expect(result.word).toBe(word);
    expect(result.citizensWin).toBe(true);
    expect(result.strokes?.length).toBe(11);
    for (const seat of seats) {
      expect(result.scores[seat.id], seat.name).toBe(seat.id === impostor.id ? 0 : 1);
    }
  });

  it('next round deals a new word with an empty canvas and resets laps', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const host = seats[0]!;
    const started = await startGame(code, seats, {
      mode: 'dibujo',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 2,
    });
    const cards = started.cards;
    const impostor = seatWithRole(seats, cards, 'impostor');
    const citizen = seatWithRole(seats, cards, 'citizen');
    const word1 = cards.get(citizen.id)!.word!;
    const draw1 = await allReadyToDraw(seats, host, 1);
    await playLaps(host, seats, draw1);
    const result1 = await catchImpostorAndMiss(host, seats, impostor.id, 1);
    expect(result1.finalRound).toBe(false);
    expect(result1.strokes?.length).toBe(8);

    host.client.send({ type: 'nextRound' });
    const cards2 = new Map<string, CardMessage>();
    for (const seat of seats) {
      cards2.set(
        seat.id,
        await seat.client.waitForType('card', (card) => card.round === 2),
      );
    }
    const citizen2 = seatWithRole(seats, cards2, 'citizen');
    const impostor2 = seatWithRole(seats, cards2, 'impostor');
    expect(normalizeWord(cards2.get(citizen2.id)!.word!)).not.toBe(normalizeWord(word1));
    expect(cards2.get(impostor2.id)!.role).toBe('impostor');
    const draw2 = await allReadyToDraw(seats, host, 2);
    expect(draw2.strokes).toEqual([]);
    expect(draw2.lap).toBe(1);
    expect(draw2.lapTotal).toBe(2);

    await playLaps(host, seats, draw2);
    const result2 = await catchImpostorAndMiss(host, seats, impostor2.id, 2);
    expect(result2.finalRound).toBe(true);
    const finalMark = host.client.mark();
    host.client.send({ type: 'nextRound' });
    const final = await host.client.waitForType('final', () => true, { from: finalMark });
    expect(final.podium.length).toBeGreaterThan(0);
  });

  it('rejects a stroke once the bounded canvas is full without mutating it', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const host = seats[0]!;
    await startGame(code, seats, {
      mode: 'dibujo',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    const draw = await allReadyToDraw(seats, host, 1);
    const speaker = seats.find((seat) => seat.id === draw.speakerId)!;
    const stub = env.ROOM.get(env.ROOM.idFromName(code));
    await runInDurableObject(stub, (instance: unknown) => {
      const room = instance as {
        state: { strokes: Array<{ playerId: string; points: Array<[number, number]> }> };
      };
      room.state.strokes = Array.from({ length: 200 }, () => ({
        playerId: speaker.id,
        points: [
          [0, 0],
          [1, 1],
        ],
      }));
    });
    const mark = host.client.mark();
    const speakerMark = speaker.client.mark();
    speaker.client.send({ type: 'drawStroke', points: [[0.5, 0.5]] });
    const error = await speaker.client.waitForType(
      'error',
      (candidate) => candidate.code === 'invalid_stroke',
      { from: speakerMark },
    );
    expect(error.message).toContain('lleno');
    expect(
      host.client.messages
        .slice(mark)
        .some((message) => message.type === 'phase'),
    ).toBe(false);
    const strokesAfter = await runInDurableObject(stub, (instance: unknown) => {
      const room = instance as {
        state: { strokes: Array<{ playerId: string; points: Array<[number, number]> }> };
      };
      return room.state.strokes.length;
    });
    expect(strokesAfter).toBe(200);
  });
});

describe('Dibujo roles and Contrarreloj (S52)', () => {
  it('works with Mr. White and Bufón cards and reveals the drawing in a Bufón result', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani', 'Eva']);
    const host = seats[0]!;
    const started = await startGame(code, seats, {
      mode: 'dibujo',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
      mrWhite: true,
      bufon: true,
      contrarreloj: true,
    });
    const cards = started.cards;
    const bufon = seatWithRole(seats, cards, 'bufon');
    const mrWhite = seatWithRole(seats, cards, 'mrWhite');
    const citizen = seatWithRole(seats, cards, 'citizen');
    const impostor = seatWithRole(seats, cards, 'impostor');
    expect(cards.get(mrWhite.id)!.word).toBeUndefined();
    expect(cards.get(mrWhite.id)!.category).toBeUndefined();
    expect(cards.get(bufon.id)!.word).toBe(cards.get(citizen.id)!.word);
    expect(cards.get(impostor.id)!.hint).toBeTruthy();

    const draw = await allReadyToDraw(seats, host, 1);
    const before = Date.now();
    const vote = await playLaps(host, seats, draw);
    const after = Date.now();
    expect(vote.phase).toBe('vote');
    expect(vote.strokes?.length).toBe(10);
    expect(typeof vote.voteDeadline).toBe('number');
    expect(vote.voteDeadline!).toBeGreaterThanOrEqual(before + 90_000);
    expect(vote.voteDeadline!).toBeLessThanOrEqual(after + 90_000 + 2_000);

    const mark = host.client.mark();
    await voteOut(host.client, seats, bufon.id, 1);
    const result = await host.client.waitForType('result', () => true, { from: mark });
    expect(result.mode).toBe('dibujo');
    expect(result.bufonWon).toBe(true);
    expect(result.accusedRole).toBe('bufon');
    expect(result.strokes?.length).toBe(10);
    expect(result.gains).toEqual({ [bufon.id]: 3 });
  });

  it('Contrarreloj timeout in Dibujo keeps the drawing and scores impostors +1', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const host = seats[0]!;
    const started = await startGame(code, seats, {
      mode: 'dibujo',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
      contrarreloj: true,
    });
    const cards = started.cards;
    const impostor = seatWithRole(seats, cards, 'impostor');
    const draw = await allReadyToDraw(seats, host, 1);
    const vote = await playLaps(host, seats, draw);
    expect(typeof vote.voteDeadline).toBe('number');
    expect(vote.strokes?.length).toBe(8);
    expect(await runRoomAlarm(code)).toBe(true);
    const result = await host.client.waitForType('result');
    expect(result.mode).toBe('dibujo');
    expect(result.timedOut).toBe(true);
    expect(result.citizensWin).toBe(false);
    expect(result.strokes?.length).toBe(8);
    for (const seat of seats) {
      expect(result.scores[seat.id], seat.name).toBe(seat.id === impostor.id ? 1 : 0);
    }
  });
});

describe('state migration (S52)', () => {
  it('loads a room saved before batch 2 fields with defaults', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const host = seats[0]!;
    await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    const clue = await allReady(seats, host, 1);
    expect(clue.phase).toBe('clue');
    const stub = env.ROOM.get(env.ROOM.idFromName(code));
    await runInDurableObject(stub, (instance: unknown) => {
      const room = instance as {
        ctx: { storage: { sql: { exec: (sql: string, ...args: unknown[]) => { toArray: () => Array<{ json: string }> } } } };
      };
      const rows = room.ctx.storage.sql
        .exec('SELECT json FROM room_state WHERE id = 1')
        .toArray();
      const stored = JSON.parse(rows[0]!.json) as Record<string, unknown>;
      delete stored.questionDeadline;
      delete stored.strokes;
      delete stored.drawLap;
      delete stored.drawLapTotal;
      room.ctx.storage.sql.exec(
        'UPDATE room_state SET json = ? WHERE id = 1',
        JSON.stringify(stored),
      );
    });
    await evictDurableObject(stub);
    const mark = host.client.mark();
    host.client.send({ type: 'skip' });
    const phase = await host.client.waitForType(
      'phase',
      (candidate) =>
        candidate.round === 1 && (candidate.phase === 'clue' || candidate.phase === 'vote'),
      { from: mark },
    );
    expect(phase.round).toBe(1);
  });
});
