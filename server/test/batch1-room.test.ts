import { describe, expect, it } from 'vitest';
import type {
  CardMessage,
  ClientMessage,
  GameMode,
  SettingsMessage,
} from '../../shared/protocol';
import { catalogByIds, normalizeWord } from '../src/catalog';
import {
  allReady,
  createRoomCode,
  joinSeat,
  openSocket,
  runRoomAlarm,
  seatPlayers,
  skipToVote,
  sleep,
  startGame,
  voteOut,
  type Seat,
} from './helpers';

function settingsMessage(
  overrides: Partial<Omit<SettingsMessage, 'type'>> = {},
): ClientMessage {
  return {
    type: 'settings',
    mode: overrides.mode ?? 'classic',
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

function normalizedGuess(word: string): string {
  const compact = word
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toUpperCase()
    .replace(/\s+/g, '');
  return `  ${compact}  `;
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

describe('batch 1 settings validation (S46-S49)', () => {
  it('rejects enabling either optional role below 5 players without mutating settings', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const host = seats[0]!;

    let mark = host.client.mark();
    host.client.send(settingsMessage({ categories: ['cine'], rounds: 2 }));
    const initial = await host.client.waitForType(
      'lobby',
      (message) => message.settings.rounds === 2,
      { from: mark },
    );
    expect(initial.settings).toMatchObject({
      categories: ['cine'],
      rounds: 2,
      mrWhite: false,
      bufon: false,
      contrarreloj: false,
    });

    for (const [role, label] of [
      ['mrWhite', 'Mr. White'],
      ['bufon', 'Bufón'],
    ] as const) {
      mark = host.client.mark();
      host.client.send(
        settingsMessage({
          categories: ['comida'],
          rounds: 1,
          ...(role === 'mrWhite' ? { mrWhite: true } : { bufon: true }),
        }),
      );
      const error = await host.client.waitForType(
        'error',
        (candidate) => candidate.code === 'invalid_settings',
        { from: mark },
      );
      expect(error.message).toBe(`${label} necesita al menos 5 jugadores`);
      expect(host.client.messages.slice(mark).some((message) => message.type === 'lobby')).toBe(
        false,
      );
    }

    for (const payload of [
      { ...settingsMessage(), mrWhite: 'yes' },
      { ...settingsMessage(), bufon: 1 },
      { ...settingsMessage(), contrarreloj: 'si' },
    ]) {
      mark = host.client.mark();
      host.client.sendRaw(JSON.stringify(payload));
      const error = await host.client.waitForType(
        'error',
        (candidate) => candidate.code === 'invalid_settings',
        { from: mark },
      );
      expect(error.message.length).toBeGreaterThan(0);
      expect(host.client.messages.slice(mark).some((message) => message.type === 'lobby')).toBe(
        false,
      );
    }

    mark = host.client.mark();
    await joinSeat(code, 'Eva');
    const afterInvalid = await host.client.waitForType(
      'lobby',
      (message) => message.players.length === 5,
      { from: mark },
    );
    expect(afterInvalid.settings).toMatchObject({
      categories: ['cine'],
      rounds: 2,
      mrWhite: false,
      bufon: false,
      contrarreloj: false,
    });

    mark = host.client.mark();
    host.client.send(
      settingsMessage({
        mode: 'classic',
        mrWhite: true,
        bufon: true,
        contrarreloj: true,
        impostors: 1,
      }),
    );
    const enabled = await host.client.waitForType(
      'lobby',
      (message) => message.settings.mrWhite === true,
      { from: mark },
    );
    expect(enabled.settings).toMatchObject({
      mrWhite: true,
      bufon: true,
      contrarreloj: true,
    });
  });

  it('rejects start with a Spanish error if the room drops below 5 players with an optional role', async () => {
    for (const [role, label] of [
      ['mrWhite', 'Mr. White'],
      ['bufon', 'Bufón'],
    ] as const) {
      const code = await createRoomCode();
      const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani', 'Eva']);
      const host = seats[0]!;
      const mark = host.client.mark();
      host.client.send(
        settingsMessage({
          mode: 'classic',
          categories: ['comida'],
          impostors: 1,
          rounds: 1,
          ...(role === 'mrWhite' ? { mrWhite: true } : { bufon: true }),
        }),
      );
      await host.client.waitForType('lobby', (message) => message.settings[role] === true, {
        from: mark,
      });
      const leaver = seats[4]!;
      leaver.client.send({ type: 'leave' });
      await leaver.client.waitClose();
      await host.client.waitForType(
        'lobby',
        (message) => message.players.length === 4,
      );
      const startMark = host.client.mark();
      host.client.send({ type: 'start' });
      const error = await host.client.waitForType(
        'error',
        (candidate) => candidate.code === 'not_enough_players',
        { from: startMark },
      );
      expect(error.message).toBe(`${label} necesita al menos 5 jugadores`);
      expect(
        host.client.messages.slice(startMark).some((message) => message.type === 'card'),
      ).toBe(false);
    }
  });
});

describe('batch 1 optional roles (S46)', () => {
  it('deals Mr. White without word/category and Bufón with the citizens word, privately', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani', 'Eva', 'Fede']);
    const started = await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
      mrWhite: true,
      bufon: true,
    });
    const cards = started.cards;
    expect(seats.filter((seat) => cards.get(seat.id)?.role === 'impostor').length).toBe(1);
    expect(seats.filter((seat) => cards.get(seat.id)?.role === 'mrWhite').length).toBe(1);
    expect(seats.filter((seat) => cards.get(seat.id)?.role === 'bufon').length).toBe(1);
    expect(seats.filter((seat) => cards.get(seat.id)?.role === 'citizen').length).toBe(3);

    const mrWhiteSeat = seatWithRole(seats, cards, 'mrWhite');
    const bufonSeat = seatWithRole(seats, cards, 'bufon');
    const impostorSeat = seatWithRole(seats, cards, 'impostor');
    const citizenSeat = seatWithRole(seats, cards, 'citizen');
    const mrCard = cards.get(mrWhiteSeat.id)!;
    const bfCard = cards.get(bufonSeat.id)!;
    const impCard = cards.get(impostorSeat.id)!;
    const citizenCard = cards.get(citizenSeat.id)!;

    expect(mrCard.showsImpostorLabel).toBe(true);
    expect(mrCard.word).toBeUndefined();
    expect(mrCard.category).toBeUndefined();
    expect(mrCard.categoryId).toBeUndefined();
    expect(mrCard.hint).toBeUndefined();
    expect(mrCard.fakeWord).toBeUndefined();
    expect(mrCard.secondWord).toBeUndefined();

    expect(bfCard.showsImpostorLabel).toBe(false);
    expect(bfCard.category).toBe('Comida');
    expect(bfCard.word).toBeTruthy();
    expect(bfCard.word).toBe(citizenCard.word);
    expect(bfCard.hint).toBeUndefined();

    expect(citizenCard.showsImpostorLabel).toBe(false);
    expect(citizenCard.word).toBeTruthy();
    expect(impCard.showsImpostorLabel).toBe(true);
    expect(impCard.word).toBeUndefined();
    expect(impCard.hint).toBeTruthy();
    expect(impCard.category).toBe('Comida');

    for (const seat of seats) {
      expect(seat.client.messages.filter((message) => message.type === 'card').length).toBe(1);
    }
  });

  it('voting out the Bufón ends the round alone +3 with role reveal', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani', 'Eva']);
    const host = seats[0]!;
    const started = await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
      bufon: true,
    });
    const cards = started.cards;
    const bufon = seatWithRole(seats, cards, 'bufon');
    await allReady(seats, host, 1);
    await skipToVote(host.client, 1);
    const eliminated = await voteOut(host.client, seats, bufon.id, 1);
    expect(eliminated.role).toBe('bufon');
    const result = await host.client.waitForType('result');
    expect(result.bufonWon).toBe(true);
    expect(result.mrWhiteWon).toBe(false);
    expect(result.timedOut).toBe(false);
    expect(result.citizensWin).toBe(false);
    expect(result.accusedId).toBe(bufon.id);
    expect(result.accusedRole).toBe('bufon');
    expect(result.eliminated).toEqual([
      { id: bufon.id, name: bufon.name, role: 'bufon' },
    ]);
    for (const seat of seats) {
      expect(result.scores[seat.id], seat.name).toBe(seat.id === bufon.id ? 3 : 0);
      expect(result.roles?.[seat.id], seat.name).toBe(cards.get(seat.id)!.role);
    }
    expect(result.gains).toEqual({ [bufon.id]: 3 });
  });

  it('Mr. White last-chance right guess wins alone +2 with role reveal', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani', 'Eva']);
    const host = seats[0]!;
    const started = await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
      mrWhite: true,
      bufon: true,
    });
    const cards = started.cards;
    const mrWhite = seatWithRole(seats, cards, 'mrWhite');
    const citizen = seatWithRole(seats, cards, 'citizen');
    const word = cards.get(citizen.id)!.word!;
    await allReady(seats, host, 1);
    await skipToVote(host.client, 1);
    const eliminated = await voteOut(host.client, seats, mrWhite.id, 1);
    expect(eliminated.role).toBe('mrWhite');
    const lastChance = await host.client.waitForType(
      'phase',
      (phase) => phase.phase === 'lastChance',
    );
    expect(lastChance.targetId).toBe(mrWhite.id);
    mrWhite.client.send({ type: 'guess', word: normalizedGuess(word) });
    const guessResult = await host.client.waitForType(
      'guessResult',
      (candidate) => candidate.playerId === mrWhite.id,
    );
    expect(guessResult.correct).toBe(true);
    const result = await host.client.waitForType('result');
    expect(result.mrWhiteWon).toBe(true);
    expect(result.escapeGuessed).toBe(true);
    expect(result.citizensWin).toBe(false);
    expect(result.accusedId).toBe(mrWhite.id);
    expect(result.accusedRole).toBe('mrWhite');
    for (const seat of seats) {
      expect(result.scores[seat.id], seat.name).toBe(seat.id === mrWhite.id ? 2 : 0);
      expect(result.roles?.[seat.id], seat.name).toBe(cards.get(seat.id)!.role);
    }
    expect(result.gains).toEqual({ [mrWhite.id]: 2 });
  });

  it('Mr. White miss continues while impostors remain; citizens win only after all evil are out', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani', 'Eva', 'Fede']);
    const host = seats[0]!;
    const started = await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
      mrWhite: true,
    });
    const cards = started.cards;
    const mrWhite = seatWithRole(seats, cards, 'mrWhite');
    const impostor = seatWithRole(seats, cards, 'impostor');
    await allReady(seats, host, 1);
    await skipToVote(host.client, 1);
    await voteOut(host.client, seats, mrWhite.id, 1);
    await host.client.waitForType('phase', (phase) => phase.phase === 'lastChance');
    const firstGuessMark = host.client.mark();
    mrWhite.client.send({ type: 'guess', word: 'no es la palabra' });
    const firstGuess = await host.client.waitForType(
      'guessResult',
      (candidate) => candidate.playerId === mrWhite.id,
      { from: firstGuessMark },
    );
    expect(firstGuess.correct).toBe(false);
    const clueAgain = await host.client.waitForType(
      'phase',
      (phase) => phase.phase === 'clue' && phase.round === 1,
      { from: firstGuessMark },
    );
    expect(clueAgain.order).not.toContain(mrWhite.id);
    expect(
      host.client.messages
        .slice(firstGuessMark)
        .some((message) => message.type === 'result'),
    ).toBe(false);

    const active = seats.filter((seat) => seat.id !== mrWhite.id);
    await skipToVote(host.client, 1);
    await voteOut(host.client, active, impostor.id, 1);
    await host.client.waitForType('phase', (phase) => phase.phase === 'lastChance');
    impostor.client.send({ type: 'guess', word: 'tampoco' });
    const result = await host.client.waitForType('result');
    expect(result.citizensWin).toBe(true);
    expect(result.escapeGuessed).toBe(false);
    expect(result.accusedRole).toBe('impostor');
    for (const seat of seats) {
      const role = cards.get(seat.id)!.role;
      expect(result.scores[seat.id], seat.name).toBe(
        role === 'impostor' || role === 'mrWhite' ? 0 : 1,
      );
    }
  });
});

describe('batch 1 Contrarreloj (S47)', () => {
  it('sets a fresh 90 s deadline only in the vote phase and keeps it on reconnect', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const host = seats[0]!;
    await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
      contrarreloj: true,
    });
    const ready = await host.client.waitForType(
      'phase',
      (phase) => phase.phase === 'ready' && phase.round === 1,
    );
    expect(ready.voteDeadline).toBeUndefined();
    const clue = await allReady(seats, host, 1);
    expect(clue.voteDeadline).toBeUndefined();
    expect(await runRoomAlarm(code)).toBe(false);

    const before = Date.now();
    const vote = await skipToVote(host.client, 1);
    const after = Date.now();
    expect(typeof vote.voteDeadline).toBe('number');
    expect(vote.voteDeadline!).toBeGreaterThanOrEqual(before + 90_000);
    expect(vote.voteDeadline!).toBeLessThanOrEqual(after + 90_000 + 2_000);

    const voter = seats[1]!;
    const voteMark = host.client.mark();
    voter.client.send({ type: 'vote', target: seats[2]!.id });
    const voteBroadcast = await host.client.waitForType(
      'vote',
      (message) => message.voterId === voter.id,
      { from: voteMark },
    );
    expect(voteBroadcast.voteDeadline).toBe(vote.voteDeadline);

    const reconnecting = seats[2]!;
    const closeMark = host.client.mark();
    reconnecting.client.close();
    await host.client.waitForType(
      'lobby',
      (message) =>
        message.players.find((player) => player.id === reconnecting.id)?.connected === false,
      { from: closeMark },
    );
    const back = await openSocket(code);
    const backMark = back.mark();
    back.send({ type: 'join', name: reconnecting.name, token: reconnecting.token });
    const joined = await back.waitForType('joined', () => true, { from: backMark });
    expect(joined.playerId).toBe(reconnecting.id);
    const rePhase = await back.waitForType(
      'phase',
      (phase) => phase.phase === 'vote' && phase.round === 1,
      { from: backMark },
    );
    expect(rePhase.voteDeadline).toBe(vote.voteDeadline);
  });

  it('does not set a deadline or schedule a timer alarm when Contrarreloj is off', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const host = seats[0]!;
    await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    await allReady(seats, host, 1);
    const vote = await skipToVote(host.client, 1);
    expect(vote.voteDeadline).toBeUndefined();
    expect(Object.prototype.hasOwnProperty.call(vote, 'voteDeadline')).toBe(false);
    expect(await runRoomAlarm(code)).toBe(false);
  });

  it('the alarm resolves the vote at the deadline with the timeout result and next round gets a fresh deadline', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const host = seats[0]!;
    const started = await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 2,
      contrarreloj: true,
    });
    const cards = started.cards;
    const impostor = seatWithRole(seats, cards, 'impostor');
    const citizen = seatWithRole(seats, cards, 'citizen');
    await allReady(seats, host, 1);
    const vote = await skipToVote(host.client, 1);
    expect(await runRoomAlarm(code)).toBe(true);
    const result = await host.client.waitForType('result', (message) => message.round === 1);
    expect(result.timedOut).toBe(true);
    expect(result.citizensWin).toBe(false);
    expect(result.escapeGuessed).toBe(false);
    expect(result.word).toBe(cards.get(citizen.id)!.word);
    expect(result.accusedId).toBe('');
    expect(result.eliminated).toEqual([]);
    for (const seat of seats) {
      expect(result.roles?.[seat.id], seat.name).toBe(cards.get(seat.id)!.role);
      expect(result.scores[seat.id], seat.name).toBe(seat.id === impostor.id ? 1 : 0);
    }

    await sleep(15);
    host.client.send({ type: 'nextRound' });
    for (const seat of seats) {
      await seat.client.waitForType('card', (card) => card.round === 2);
    }
    await allReady(seats, host, 2);
    const vote2 = await skipToVote(host.client, 2);
    expect(vote2.voteDeadline!).toBeGreaterThan(vote.voteDeadline!);
  });

  it('timeout scores +1 for impostors and a surviving Mr. White, Bufón loses, roles revealed', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani', 'Eva']);
    const host = seats[0]!;
    const started = await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
      mrWhite: true,
      bufon: true,
      contrarreloj: true,
    });
    const cards = started.cards;
    const impostor = seatWithRole(seats, cards, 'impostor');
    const mrWhite = seatWithRole(seats, cards, 'mrWhite');
    const bufon = seatWithRole(seats, cards, 'bufon');
    await allReady(seats, host, 1);
    await skipToVote(host.client, 1);
    expect(await runRoomAlarm(code)).toBe(true);
    const result = await host.client.waitForType('result');
    expect(result.timedOut).toBe(true);
    expect(result.scores[impostor.id]).toBe(1);
    expect(result.scores[mrWhite.id]).toBe(1);
    expect(result.scores[bufon.id]).toBe(0);
    for (const seat of seats) {
      expect(result.roles?.[seat.id], seat.name).toBe(cards.get(seat.id)!.role);
      if (seat.id !== impostor.id && seat.id !== mrWhite.id) {
        expect(result.scores[seat.id], seat.name).toBe(0);
      }
    }
  });

  it('keeps the deadline across explicit leave and reschedules alarms at the minimum with disconnect grace', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, [
      'Ana',
      'Beto',
      'Carla',
      'Dani',
      'Eva',
      'Fede',
    ]);
    const host = seats[0]!;
    const started = await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
      contrarreloj: true,
    });
    const cards = started.cards;
    await allReady(seats, host, 1);
    const vote = await skipToVote(host.client, 1);
    const deadline = vote.voteDeadline!;

    const citizens = seats.filter(
      (seat) => seat.id !== host.id && cards.get(seat.id)?.role === 'citizen',
    );
    expect(citizens.length).toBeGreaterThanOrEqual(2);
    const leaver = citizens[0]!;
    const leaveMark = host.client.mark();
    leaver.client.send({ type: 'leave' });
    await leaver.client.waitClose();
    const updatedAfterLeave = await host.client.waitForType(
      'phase',
      (phase) =>
        phase.phase === 'vote' && phase.round === 1 && !phase.order?.includes(leaver.id),
      { from: leaveMark },
    );
    expect(updatedAfterLeave.voteDeadline).toBe(deadline);
    expect(
      host.client.messages.slice(leaveMark).some((message) => message.type === 'result'),
    ).toBe(false);

    const disconnected = citizens[1]!;
    const disconnectMark = host.client.mark();
    disconnected.client.close();
    await host.client.waitForType(
      'lobby',
      (message) =>
        message.players.find((player) => player.id === disconnected.id)?.connected === false,
      { from: disconnectMark },
    );
    expect(await runRoomAlarm(code)).toBe(true);
    await host.client.waitForType(
      'system',
      (message) => message.text === `${disconnected.name} salió de la sala`,
      { from: disconnectMark },
    );
    expect(
      host.client.messages.slice(disconnectMark).some((message) => message.type === 'result'),
    ).toBe(false);
    const updatedAfterDisconnect = await host.client.waitForType(
      'phase',
      (phase) =>
        phase.phase === 'vote' &&
        phase.round === 1 &&
        !phase.order?.includes(disconnected.id),
      { from: disconnectMark },
    );
    expect(updatedAfterDisconnect.voteDeadline).toBe(deadline);

    expect(await runRoomAlarm(code)).toBe(true);
    const result = await host.client.waitForType('result', (message) => message.round === 1, {
      from: disconnectMark,
    });
    expect(result.timedOut).toBe(true);
    expect(result.scores[disconnected.id]).toBeUndefined();
    expect(result.scores[leaver.id]).toBeUndefined();
  });
});

describe('batch 1 Dos palabras (S48)', () => {
  it('gives citizens and Bufón both words, the impostor one, and never sends a hint', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani', 'Eva']);
    const started = await startGame(code, seats, {
      mode: 'dosPalabras',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
      mrWhite: true,
      bufon: true,
    });
    const cards = started.cards;
    const citizen = seatWithRole(seats, cards, 'citizen');
    const bufon = seatWithRole(seats, cards, 'bufon');
    const impostor = seatWithRole(seats, cards, 'impostor');
    const mrWhite = seatWithRole(seats, cards, 'mrWhite');
    const citizenCard = cards.get(citizen.id)!;
    const bufonCard = cards.get(bufon.id)!;
    const impostorCard = cards.get(impostor.id)!;
    const mrCard = cards.get(mrWhite.id)!;

    expect(citizenCard.mode).toBe('dosPalabras');
    expect(citizenCard.word).toBeTruthy();
    expect(citizenCard.secondWord).toBeTruthy();
    expect(normalizeWord(citizenCard.word!)).not.toBe(
      normalizeWord(citizenCard.secondWord!),
    );
    expect(citizenCard.hint).toBeUndefined();
    expect(citizenCard.category).toBe('Comida');
    const categoryWords = catalogByIds(['comida'])[0]!.words.map((entry) =>
      normalizeWord(entry.word),
    );
    expect(categoryWords).toContain(normalizeWord(citizenCard.word!));
    expect(categoryWords).toContain(normalizeWord(citizenCard.secondWord!));

    expect(bufonCard.role).toBe('bufon');
    expect(bufonCard.word).toBe(citizenCard.word);
    expect(bufonCard.secondWord).toBe(citizenCard.secondWord);
    expect(bufonCard.hint).toBeUndefined();

    expect(impostorCard.role).toBe('impostor');
    expect(impostorCard.showsImpostorLabel).toBe(true);
    expect(impostorCard.word).toBeTruthy();
    expect([citizenCard.word, citizenCard.secondWord]).toContain(impostorCard.word);
    expect(impostorCard.secondWord).toBeUndefined();
    expect(impostorCard.hint).toBeUndefined();

    expect(mrCard.role).toBe('mrWhite');
    expect(mrCard.word).toBeUndefined();
    expect(mrCard.secondWord).toBeUndefined();
    expect(mrCard.category).toBeUndefined();
    expect(mrCard.hint).toBeUndefined();
  });

  it('checks the missing word for impostor last chance and exposes both words in the result', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani', 'Eva', 'Fede']);
    const host = seats[0]!;
    const started = await startGame(code, seats, {
      mode: 'dosPalabras',
      categories: ['comida'],
      impostors: 2,
      hint: true,
      rounds: 1,
    });
    const cards = started.cards;
    const citizen = seatWithRole(seats, cards, 'citizen');
    const citizenCard = cards.get(citizen.id)!;
    const firstWord = citizenCard.word!;
    const secondWord = citizenCard.secondWord!;
    const impostorSeats = seats.filter((seat) => cards.get(seat.id)?.role === 'impostor');
    expect(impostorSeats.length).toBe(2);
    const visibleWord = cards.get(impostorSeats[0]!.id)!.word!;
    const missingWord = visibleWord === firstWord ? secondWord : firstWord;

    await allReady(seats, host, 1);
    await skipToVote(host.client, 1);
    await voteOut(host.client, seats, impostorSeats[0]!.id, 1);
    await host.client.waitForType('phase', (phase) => phase.phase === 'lastChance');
    impostorSeats[0]!.client.send({ type: 'guess', word: visibleWord });
    const wrongGuess = await host.client.waitForType(
      'guessResult',
      (candidate) => candidate.playerId === impostorSeats[0]!.id,
    );
    expect(wrongGuess.correct).toBe(false);
    await host.client.waitForType(
      'phase',
      (phase) => phase.phase === 'clue' && phase.round === 1,
    );

    const active = seats.filter((seat) => seat.id !== impostorSeats[0]!.id);
    await skipToVote(host.client, 1);
    await voteOut(host.client, active, impostorSeats[1]!.id, 1);
    await host.client.waitForType('phase', (phase) => phase.phase === 'lastChance');
    impostorSeats[1]!.client.send({ type: 'guess', word: normalizedGuess(missingWord) });
    const rightGuess = await host.client.waitForType(
      'guessResult',
      (candidate) => candidate.playerId === impostorSeats[1]!.id,
    );
    expect(rightGuess.correct).toBe(true);
    const result = await host.client.waitForType('result');
    expect(result.mode).toBe('dosPalabras');
    expect(result.citizensWin).toBe(false);
    expect(result.escapeGuessed).toBe(true);
    expect(result.word).toBe(firstWord);
    expect(result.secondWord).toBe(secondWord);
    for (const seat of seats) {
      expect(result.scores[seat.id], seat.name).toBe(
        cards.get(seat.id)!.role === 'impostor' ? 1 : 0,
      );
    }
  });

  it('rejects the word the impostor saw when the last impostor misses', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const host = seats[0]!;
    const started = await startGame(code, seats, {
      mode: 'dosPalabras',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    const cards = started.cards;
    const citizen = seatWithRole(seats, cards, 'citizen');
    const impostor = seatWithRole(seats, cards, 'impostor');
    const citizenCard = cards.get(citizen.id)!;
    const impostorCard = cards.get(impostor.id)!;
    await allReady(seats, host, 1);
    await skipToVote(host.client, 1);
    await voteOut(host.client, seats, impostor.id, 1);
    await host.client.waitForType('phase', (phase) => phase.phase === 'lastChance');
    impostor.client.send({ type: 'guess', word: impostorCard.word! });
    const guessResult = await host.client.waitForType('guessResult');
    expect(guessResult.correct).toBe(false);
    const result = await host.client.waitForType('result');
    expect(result.citizensWin).toBe(true);
    expect(result.word).toBe(citizenCard.word);
    expect(result.secondWord).toBe(citizenCard.secondWord);
    for (const seat of seats) {
      expect(result.scores[seat.id], seat.name).toBe(
        seat.id === impostor.id ? 0 : 1,
      );
    }
  });

  it('accepts either of the two words for Mr. White last chance', async () => {
    for (const choice of ['word', 'secondWord'] as const) {
      const code = await createRoomCode();
      const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani', 'Eva']);
      const host = seats[0]!;
      const started = await startGame(code, seats, {
        mode: 'dosPalabras',
        categories: ['comida'],
        impostors: 1,
        hint: true,
        rounds: 1,
        mrWhite: true,
      });
      const cards = started.cards;
      const mrWhite = seatWithRole(seats, cards, 'mrWhite');
      const citizen = seatWithRole(seats, cards, 'citizen');
      const citizenCard = cards.get(citizen.id)!;
      const guessed =
        choice === 'word' ? citizenCard.word! : citizenCard.secondWord!;
      await allReady(seats, host, 1);
      await skipToVote(host.client, 1);
      await voteOut(host.client, seats, mrWhite.id, 1);
      await host.client.waitForType('phase', (phase) => phase.phase === 'lastChance');
      mrWhite.client.send({ type: 'guess', word: normalizedGuess(guessed) });
      const guessResult = await host.client.waitForType('guessResult');
      expect(guessResult.correct).toBe(true);
      const result = await host.client.waitForType('result');
      expect(result.mrWhiteWon).toBe(true);
      expect(result.escapeGuessed).toBe(true);
      expect(result.word).toBe(citizenCard.word);
      expect(result.secondWord).toBe(citizenCard.secondWord);
      for (const seat of seats) {
        expect(result.scores[seat.id], seat.name).toBe(
          seat.id === mrWhite.id ? 2 : 0,
        );
      }
    }
  });
});

describe('batch 1 Camaleón (S49)', () => {
  it('deals a 16-word grid, keeps the secret out of the impostor card, and broadcasts the public grid', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani', 'Eva']);
    const host = seats[0]!;
    const started = await startGame(code, seats, {
      mode: 'camaleon',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
      mrWhite: true,
      bufon: true,
    });
    const cards = started.cards;
    const citizen = seatWithRole(seats, cards, 'citizen');
    const bufon = seatWithRole(seats, cards, 'bufon');
    const impostor = seatWithRole(seats, cards, 'impostor');
    const mrWhite = seatWithRole(seats, cards, 'mrWhite');
    const citizenCard = cards.get(citizen.id)!;
    const bufonCard = cards.get(bufon.id)!;
    const impostorCard = cards.get(impostor.id)!;
    const mrCard = cards.get(mrWhite.id)!;
    const grid = citizenCard.grid!;

    expect(citizenCard.mode).toBe('camaleon');
    expect(citizenCard.role).toBe('citizen');
    expect(citizenCard.word).toBeTruthy();
    expect(citizenCard.hint).toBeUndefined();
    expect(citizenCard.category).toBe('Comida');
    expect(grid.length).toBe(16);
    expect(new Set(grid.map(normalizeWord)).size).toBe(16);
    expect(grid.map(normalizeWord)).toContain(normalizeWord(citizenCard.word!));
    const categoryWords = catalogByIds(['comida'])[0]!.words.map((entry) =>
      normalizeWord(entry.word),
    );
    for (const word of grid) expect(categoryWords).toContain(normalizeWord(word));

    expect(bufonCard.role).toBe('bufon');
    expect(bufonCard.word).toBe(citizenCard.word);
    expect(bufonCard.grid).toEqual(grid);

    expect(impostorCard.role).toBe('impostor');
    expect(impostorCard.word).toBeUndefined();
    expect(impostorCard.hint).toBeUndefined();
    expect(impostorCard.category).toBe('Comida');
    expect(impostorCard.grid).toEqual(grid);
    expect(
      Object.prototype.hasOwnProperty.call(impostorCard, 'secretWord'),
    ).toBe(false);

    expect(mrCard.role).toBe('mrWhite');
    expect(mrCard.word).toBeUndefined();
    expect(mrCard.category).toBeUndefined();
    expect(mrCard.hint).toBeUndefined();
    expect(mrCard.grid).toEqual(grid);

    const ready = await host.client.waitForType(
      'phase',
      (phase) => phase.phase === 'ready' && phase.round === 1,
    );
    expect(ready.grid).toEqual(grid);
    expect(ready.category).toBe('Comida');
    const clue = await allReady(seats, host, 1);
    expect(clue.grid).toEqual(grid);
    const vote = await skipToVote(host.client, 1);
    expect(vote.grid).toEqual(grid);

    for (const seat of seats) {
      expect(seat.client.messages.filter((message) => message.type === 'card').length).toBe(1);
    }
    const impostorCards = impostor.client.messages.filter(
      (message) => message.type === 'card',
    );
    expect(impostorCards.length).toBe(1);
    expect(impostorCards[0]!.word).toBeUndefined();
  });

  it('Camaleón last chance only accepts the secret word and result exposes grid and secret', async () => {
    const wrongCode = await createRoomCode();
    const wrongSeats = await seatPlayers(wrongCode, ['Ana', 'Beto', 'Carla']);
    const wrongHost = wrongSeats[0]!;
    const wrongStarted = await startGame(wrongCode, wrongSeats, {
      mode: 'camaleon',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    const wrongCards = wrongStarted.cards;
    const wrongCitizen = seatWithRole(wrongSeats, wrongCards, 'citizen');
    const wrongImpostor = seatWithRole(wrongSeats, wrongCards, 'impostor');
    const wrongSecret = wrongCards.get(wrongCitizen.id)!.word!;
    const wrongGrid = wrongCards.get(wrongCitizen.id)!.grid!;
    await allReady(wrongSeats, wrongHost, 1);
    await skipToVote(wrongHost.client, 1);
    const wrongEliminated = await voteOut(
      wrongHost.client,
      wrongSeats,
      wrongImpostor.id,
      1,
    );
    expect(wrongEliminated.role).toBe('impostor');
    const wrongLastChance = await wrongHost.client.waitForType(
      'phase',
      (phase) => phase.phase === 'lastChance',
    );
    expect(wrongLastChance.grid).toEqual(wrongGrid);
    const notSecret = wrongGrid.find(
      (word) => normalizeWord(word) !== normalizeWord(wrongSecret),
    )!;
    const wrongMark = wrongHost.client.mark();
    wrongImpostor.client.send({ type: 'guess', word: notSecret });
    const wrongGuess = await wrongHost.client.waitForType(
      'guessResult',
      (candidate) => candidate.playerId === wrongImpostor.id,
      { from: wrongMark },
    );
    expect(wrongGuess.correct).toBe(false);
    const wrongResult = await wrongHost.client.waitForType('result', () => true, {
      from: wrongMark,
    });
    expect(wrongResult.citizensWin).toBe(true);
    expect(wrongResult.word).toBe(wrongSecret);
    expect(wrongResult.grid).toEqual(wrongGrid);
    expect(wrongResult.secondWord).toBeUndefined();

    const rightCode = await createRoomCode();
    const rightSeats = await seatPlayers(rightCode, ['Ana', 'Beto', 'Carla']);
    const rightHost = rightSeats[0]!;
    const rightStarted = await startGame(rightCode, rightSeats, {
      mode: 'camaleon',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    const rightCards = rightStarted.cards;
    const rightCitizen = seatWithRole(rightSeats, rightCards, 'citizen');
    const rightImpostor = seatWithRole(rightSeats, rightCards, 'impostor');
    const rightSecret = rightCards.get(rightCitizen.id)!.word!;
    const rightGrid = rightCards.get(rightCitizen.id)!.grid!;
    await allReady(rightSeats, rightHost, 1);
    await skipToVote(rightHost.client, 1);
    await voteOut(rightHost.client, rightSeats, rightImpostor.id, 1);
    const rightLastChance = await rightHost.client.waitForType(
      'phase',
      (phase) => phase.phase === 'lastChance',
    );
    expect(rightLastChance.grid).toEqual(rightGrid);
    rightImpostor.client.send({
      type: 'guess',
      word: normalizedGuess(rightSecret),
    });
    const rightGuess = await rightHost.client.waitForType('guessResult');
    expect(rightGuess.correct).toBe(true);
    const rightResult = await rightHost.client.waitForType('result');
    expect(rightResult.citizensWin).toBe(false);
    expect(rightResult.escapeGuessed).toBe(true);
    expect(rightResult.word).toBe(rightSecret);
    expect(rightResult.grid).toEqual(rightGrid);
    expect(rightResult.scores[rightImpostor.id]).toBe(1);
    for (const seat of rightSeats) {
      if (seat.id === rightImpostor.id) continue;
      expect(rightResult.scores[seat.id]).toBe(0);
    }
  });

  it('Camaleón Mr. White last chance taps the secret and wins alone +2', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani', 'Eva']);
    const host = seats[0]!;
    const started = await startGame(code, seats, {
      mode: 'camaleon',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
      mrWhite: true,
    });
    const cards = started.cards;
    const mrWhite = seatWithRole(seats, cards, 'mrWhite');
    const citizen = seatWithRole(seats, cards, 'citizen');
    const citizenCard = cards.get(citizen.id)!;
    await allReady(seats, host, 1);
    await skipToVote(host.client, 1);
    await voteOut(host.client, seats, mrWhite.id, 1);
    const lastChance = await host.client.waitForType(
      'phase',
      (phase) => phase.phase === 'lastChance',
    );
    expect(lastChance.grid).toEqual(citizenCard.grid);
    mrWhite.client.send({
      type: 'guess',
      word: normalizedGuess(citizenCard.word!),
    });
    const guessResult = await host.client.waitForType('guessResult');
    expect(guessResult.correct).toBe(true);
    const result = await host.client.waitForType('result');
    expect(result.mrWhiteWon).toBe(true);
    expect(result.word).toBe(citizenCard.word);
    expect(result.grid).toEqual(citizenCard.grid);
    for (const seat of seats) {
      expect(result.scores[seat.id], seat.name).toBe(
        seat.id === mrWhite.id ? 2 : 0,
      );
    }
  });

  it('keeps chat, clues, leave, reconnect, voice and host close working in new modes', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const host = seats[0]!;
    await startGame(code, seats, {
      mode: 'camaleon',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    host.client.send({ type: 'chat', text: 'hola' });
    await seats[1]!.client.waitForType('chat', (message) => message.text === 'hola');

    const voiceMark = host.client.mark();
    host.client.send({ type: 'voiceJoin' });
    const voiceLobby = await host.client.waitForType(
      'lobby',
      (message) => message.voice?.some((member) => member.playerId === host.id) === true,
      { from: voiceMark },
    );
    expect(voiceLobby.voice?.length).toBe(1);

    const cluePhase = await allReady(seats, host, 1);
    const speaker = seats.find((seat) => seat.id === cluePhase.speakerId)!;
    const clueMark = host.client.mark();
    speaker.client.send({ type: 'clue', text: 'palabra' });
    const clue = await host.client.waitForType(
      'clue',
      (message) => message.text === 'palabra',
      { from: clueMark },
    );
    expect(clue.playerId).toBe(speaker.id);

    const leaver = seats[1]!;
    const leaveMark = host.client.mark();
    leaver.client.send({ type: 'leave' });
    await leaver.client.waitClose();
    await host.client.waitForType(
      'system',
      (message) => message.text === `${leaver.name} salió de la sala`,
      { from: leaveMark },
    );

    const reconnecting = seats[2]!;
    const closeMark = host.client.mark();
    reconnecting.client.close();
    await host.client.waitForType(
      'lobby',
      (message) =>
        message.players.find((player) => player.id === reconnecting.id)?.connected === false,
      { from: closeMark },
    );
    const back = await openSocket(code);
    const backMark = back.mark();
    back.send({ type: 'join', name: reconnecting.name, token: reconnecting.token });
    const joined = await back.waitForType('joined', () => true, { from: backMark });
    expect(joined.playerId).toBe(reconnecting.id);
    const card = await back.waitForType(
      'card',
      (message) => message.round === 1,
      { from: backMark },
    );
    expect(card.grid?.length).toBe(16);

    const closeRoomMark = back.mark();
    host.client.send({ type: 'leave' });
    await host.client.waitClose();
    const closed = await back.waitForType('roomClosed', () => true, {
      from: closeRoomMark,
    });
    expect(closed.reason).toBe('host_left');
  });
});
