import { describe, expect, it } from 'vitest';
import type {
  CardMessage,
  ClientMessage,
  PhaseMessage,
  SettingsMessage,
} from '../../shared/protocol';
import { normalizeWord } from '../src/catalog';
import {
  createRoomCode,
  openSocket,
  runRoomAlarm,
  seatPlayers,
  sleep,
  type Seat,
} from './helpers';

function settingsMessage(
  overrides: Partial<Omit<SettingsMessage, 'type'>> = {},
): ClientMessage {
  return {
    type: 'settings',
    mode: overrides.mode ?? 'infiltrado',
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

async function startInfiltrado(
  code: string,
  seats: Seat[],
  overrides: Partial<Omit<SettingsMessage, 'type'>> = {},
): Promise<{ host: Seat; maestroPhase: PhaseMessage }> {
  const host = seats[0]!;
  host.client.send(settingsMessage(overrides));
  host.client.send({ type: 'start' });
  const maestroPhase = await host.client.waitForType(
    'phase',
    (phase) => phase.phase === 'maestro' && phase.round === 1,
  );
  return { host, maestroPhase };
}

async function dealCards(
  seats: Seat[],
  host: Seat,
  round = 1,
): Promise<Map<string, CardMessage>> {
  const mark = host.client.mark();
  host.client.send({ type: 'dealCards' });
  const cards = new Map<string, CardMessage>();
  for (const seat of seats) {
    cards.set(
      seat.id,
      await seat.client.waitForType('card', (card) => card.round === round),
    );
  }
  await host.client.waitForType(
    'phase',
    (phase) => phase.phase === 'ready' && phase.round === round,
    { from: mark },
  );
  return cards;
}

async function allReadyToQuestioning(
  seats: Seat[],
  host: Seat,
  round = 1,
): Promise<PhaseMessage> {
  for (const seat of seats) seat.client.send({ type: 'ready' });
  return host.client.waitForType(
    'phase',
    (phase) => phase.phase === 'questioning' && phase.round === round,
  );
}

async function guessedToVote(host: Seat, round = 1): Promise<PhaseMessage> {
  const mark = host.client.mark();
  host.client.send({ type: 'infiltradoGuessed' });
  return host.client.waitForType(
    'phase',
    (phase) => phase.phase === 'vote' && phase.round === round,
    { from: mark },
  );
}

async function voteOutInfiltrado(
  host: Seat,
  activeSeats: Seat[],
  targetId: string,
  maestroId: string,
  round = 1,
): Promise<void> {
  const fallback = activeSeats.find(
    (seat) => seat.id !== targetId && seat.id !== maestroId,
  );
  if (!fallback) throw new Error('No non-maestro fallback voter');
  for (const seat of activeSeats) {
    seat.client.send({
      type: 'vote',
      target: seat.id === targetId ? fallback.id : targetId,
    });
  }
  await host.client.waitForType(
    'eliminated',
    (candidate) => candidate.round === round && candidate.playerId === targetId,
  );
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

describe('Infiltrado settings and flow (S51)', () => {
  it('requires 4 players and categories, and ignores/accepts disabled settings', async () => {
    const smallCode = await createRoomCode();
    const smallSeats = await seatPlayers(smallCode, ['Ana', 'Beto', 'Carla']);
    const smallHost = smallSeats[0]!;
    let mark = smallHost.client.mark();
    smallHost.client.send(settingsMessage({ mode: 'infiltrado', categories: ['comida'] }));
    await smallHost.client.waitForType(
      'lobby',
      (message) => message.settings.mode === 'infiltrado',
      { from: mark },
    );
    mark = smallHost.client.mark();
    smallHost.client.send({ type: 'start' });
    const error = await smallHost.client.waitForType(
      'error',
      (candidate) => candidate.code === 'not_enough_players',
      { from: mark },
    );
    expect(error.message).toBe('Infiltrado necesita al menos 4 jugadores');

    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const host = seats[0]!;
    mark = host.client.mark();
    host.client.send(settingsMessage({ mode: 'infiltrado', categories: [] }));
    const emptyCategories = await host.client.waitForType(
      'error',
      (candidate) => candidate.code === 'invalid_settings',
      { from: mark },
    );
    expect(emptyCategories.message.length).toBeGreaterThan(0);

    mark = host.client.mark();
    host.client.send(
      settingsMessage({
        mode: 'infiltrado',
        categories: ['comida'],
        impostors: 3,
        hint: true,
        mrWhite: true,
        bufon: true,
        contrarreloj: true,
      }),
    );
    const accepted = await host.client.waitForType(
      'lobby',
      (message) =>
        message.settings.mode === 'infiltrado' &&
        message.settings.mrWhite === true &&
        message.settings.contrarreloj === true,
      { from: mark },
    );
    expect(accepted.settings.categories).toEqual(['comida']);
    mark = host.client.mark();
    host.client.send({ type: 'start' });
    const maestro = await host.client.waitForType(
      'phase',
      (phase) => phase.phase === 'maestro',
      { from: mark },
    );
    expect(maestro.maestroId).toBeTruthy();
    expect(
      seats.some((seat) =>
        seat.client.messages.slice(mark).some((message) => message.type === 'card'),
      ),
    ).toBe(false);
  });

  it('announces the Maestro without cards, deals cards only after host dealCards, then enters questioning with 4:00 deadline', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const { host, maestroPhase } = await startInfiltrado(code, seats, {
      rounds: 1,
      contrarreloj: true,
    });
    const maestroId = maestroPhase.maestroId!;
    expect(maestroPhase.maestroId).toBeTruthy();
    expect(maestroPhase.questionDeadline).toBeUndefined();
    for (const seat of seats) {
      expect(seat.client.messages.some((message) => message.type === 'card')).toBe(false);
    }

    const nonHost = seats.find((seat) => seat.id !== host.id)!;
    let mark = nonHost.client.mark();
    nonHost.client.send({ type: 'dealCards' });
    await nonHost.client.waitForType(
      'error',
      (candidate) => candidate.code === 'not_host',
      { from: mark },
    );
    for (const seat of seats) {
      expect(seat.client.messages.some((message) => message.type === 'card')).toBe(false);
    }

    const cards = await dealCards(seats, host, 1);
    const maestro = seatWithRole(seats, cards, 'maestro');
    const infiltrado = seatWithRole(seats, cards, 'infiltrado');
    expect(maestro.id).toBe(maestroId);
    expect(infiltrado.id).not.toBe(maestro.id);
    expect(seats.filter((seat) => cards.get(seat.id)?.role === 'bystander').length).toBe(2);
    const word = cards.get(maestro.id)!.word!;
    expect(word).toBeTruthy();
    expect(cards.get(infiltrado.id)!.word).toBe(word);
    expect(cards.get(maestro.id)!.category).toBe('Comida');
    expect(cards.get(infiltrado.id)!.category).toBe('Comida');
    expect(cards.get(maestro.id)!.showsImpostorLabel).toBe(false);
    expect(cards.get(infiltrado.id)!.showsImpostorLabel).toBe(false);
    expect(cards.get(maestro.id)!.hint).toBeUndefined();
    for (const seat of seats) {
      const card = cards.get(seat.id)!;
      expect(card.showsImpostorLabel).toBe(false);
      expect(card.hint).toBeUndefined();
      expect(card.fakeWord).toBeUndefined();
      if (card.role === 'bystander') {
        expect(card.word).toBeUndefined();
        expect(card.category).toBe('Comida');
      }
    }
    for (const seat of seats) {
      expect(
        seat.client.messages.filter((message) => message.type === 'card').length,
      ).toBe(1);
    }
    const bystander = seatWithRole(seats, cards, 'bystander');
    const bystanderMark = bystander.client.mark();

    const before = Date.now();
    const questioning = await allReadyToQuestioning(seats, host, 1);
    const after = Date.now();
    expect(questioning.category).toBe('Comida');
    expect(questioning.questionDeadline).toBeGreaterThanOrEqual(before + 240_000);
    expect(questioning.questionDeadline).toBeLessThanOrEqual(after + 240_000 + 2_000);
    expect(questioning.voteDeadline).toBeUndefined();
    expect(Object.prototype.hasOwnProperty.call(questioning, 'word')).toBe(false);
    for (const message of bystander.client.messages.slice(bystanderMark)) {
      if (message.type === 'phase' && message.phase === 'questioning') {
        expect(JSON.stringify(message)).not.toContain(word);
      }
      if (message.type === 'system' || message.type === 'lobby') continue;
      expect(JSON.stringify(message)).not.toContain(word);
    }

    mark = host.client.mark();
    host.client.send({ type: 'infiltradoGuessed' });
    const vote = await host.client.waitForType(
      'phase',
      (phase) => phase.phase === 'vote' && phase.round === 1,
      { from: mark },
    );
    expect(vote.questionDeadline).toBeUndefined();
    expect(vote.voteDeadline).toBeUndefined();
    expect(vote.order).toContain(maestro.id);
    expect(vote.order).toContain(infiltrado.id);
    expect(await runRoomAlarm(code)).toBe(false);
  });

  it('reconnect before dealCards stays on the maestro phase without a card; reconnect during questioning restores deadline', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const { host, maestroPhase } = await startInfiltrado(code, seats, { rounds: 1 });
    const reconnecting = seats[1]!;
    reconnecting.client.close();
    await host.client.waitForType(
      'lobby',
      (message) =>
        message.players.find((player) => player.id === reconnecting.id)?.connected === false,
    );
    const back = await openSocket(code);
    let mark = back.mark();
    back.send({ type: 'join', name: reconnecting.name, token: reconnecting.token });
    await back.waitForType('joined', () => true, { from: mark });
    const phase = await back.waitForType(
      'phase',
      (candidate) => candidate.phase === 'maestro' && candidate.round === 1,
      { from: mark },
    );
    expect(phase.maestroId).toBe(maestroPhase.maestroId);
    expect(back.messages.slice(mark).some((message) => message.type === 'card')).toBe(false);

    const seatsWithBack = [seats[0]!, { ...reconnecting, client: back }, seats[2]!, seats[3]!];
    const cards = await dealCards(seatsWithBack, host, 1);
    const questionMark = host.client.mark();
    const questioning = await allReadyToQuestioning(seatsWithBack, host, 1);
    const deadline = questioning.questionDeadline!;
    const target = seatsWithBack[2]!;
    target.client.close();
    await host.client.waitForType(
      'lobby',
      (message) =>
        message.players.find((player) => player.id === target.id)?.connected === false,
      { from: questionMark },
    );
    const back2 = await openSocket(code);
    mark = back2.mark();
    back2.send({ type: 'join', name: target.name, token: target.token });
    await back2.waitForType('joined', () => true, { from: mark });
    const card = await back2.waitForType('card', () => true, { from: mark });
    expect(card.role).toBe(cards.get(target.id)!.role);
    const restored = await back2.waitForType(
      'phase',
      (candidate) => candidate.phase === 'questioning' && candidate.round === 1,
      { from: mark },
    );
    expect(restored.questionDeadline).toBe(deadline);
    expect(restored.category).toBe('Comida');
  });

  it('host-only infiltradoGuessed rejects wrong phase and non-host', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const { host } = await startInfiltrado(code, seats, { rounds: 1 });
    let mark = host.client.mark();
    host.client.send({ type: 'infiltradoGuessed' });
    await host.client.waitForType(
      'error',
      (candidate) => candidate.code === 'wrong_phase',
      { from: mark },
    );
    await dealCards(seats, host, 1);
    await allReadyToQuestioning(seats, host, 1);
    const nonHost = seats[1]!;
    mark = nonHost.client.mark();
    nonHost.client.send({ type: 'infiltradoGuessed' });
    await nonHost.client.waitForType(
      'error',
      (candidate) => candidate.code === 'not_host',
      { from: mark },
    );
    const vote = await guessedToVote(host, 1);
    expect(vote.phase).toBe('vote');
  });
});

describe('Infiltrado vote and scoring (S51)', () => {
  it('rejects votes targeting the Maestro, allows the Maestro to vote, and ties never pick the Maestro', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const { host } = await startInfiltrado(code, seats, { rounds: 1 });
    const cards = await dealCards(seats, host, 1);
    const maestro = seatWithRole(seats, cards, 'maestro');
    const infiltrado = seatWithRole(seats, cards, 'infiltrado');
    const bystanders = seats.filter((seat) => cards.get(seat.id)?.role === 'bystander');
    const bystanderA = bystanders[0]!;
    const bystanderB = bystanders[1]!;
    await allReadyToQuestioning(seats, host, 1);
    const vote = await guessedToVote(host, 1);
    expect(vote.order).toContain(maestro.id);

    const voter = bystanderA;
    const hostBeforeReject = host.client.mark();
    const voterMark = voter.client.mark();
    voter.client.send({ type: 'vote', target: maestro.id });
    const rejected = await voter.client.waitForType(
      'error',
      (candidate) => candidate.code === 'invalid_target',
      { from: voterMark },
    );
    expect(rejected.message.length).toBeGreaterThan(0);
    expect(
      host.client.messages
        .slice(hostBeforeReject)
        .some((message) => message.type === 'vote' && message.voterId === voter.id),
    ).toBe(false);

    let mark = host.client.mark();
    maestro.client.send({ type: 'vote', target: bystanderB.id });
    const maestroVote = await host.client.waitForType(
      'vote',
      (message) => message.voterId === maestro.id,
      { from: mark },
    );
    expect(maestroVote.votedIds).toEqual([maestro.id]);

    // Tie between the Infiltrado and a bystander: Maestro votes too.
    mark = host.client.mark();
    infiltrado.client.send({ type: 'vote', target: bystanderB.id });
    await host.client.waitForType(
      'vote',
      (message) => message.voterId === infiltrado.id,
      { from: mark },
    );
    mark = host.client.mark();
    bystanderA.client.send({ type: 'vote', target: infiltrado.id });
    await host.client.waitForType(
      'vote',
      (message) => message.voterId === bystanderA.id,
      { from: mark },
    );
    mark = host.client.mark();
    bystanderB.client.send({ type: 'vote', target: infiltrado.id });
    const eliminated = await host.client.waitForType(
      'eliminated',
      () => true,
      { from: mark },
    );
    expect([infiltrado.id, bystanderB.id]).toContain(eliminated.playerId);
    expect(eliminated.playerId).not.toBe(maestro.id);
    expect(eliminated.tieBreak).toBe(true);
    expect([...eliminated.tieBreakCandidates].sort()).toEqual(
      [infiltrado.id, bystanderB.id].sort(),
    );
    const result = await host.client.waitForType('result', () => true, { from: mark });
    expect(result.mode).toBe('infiltrado');
    expect(result.maestroId).toBe(maestro.id);
    expect(result.infiltradoId).toBe(infiltrado.id);
    expect(result.outcome).toBe(
      eliminated.playerId === infiltrado.id ? 'caught' : 'escaped',
    );
  });

  it('caught Infiltrado scores +1 for every active player except the Infiltrado, including the Maestro', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const { host } = await startInfiltrado(code, seats, { rounds: 1 });
    const cards = await dealCards(seats, host, 1);
    const maestro = seatWithRole(seats, cards, 'maestro');
    const infiltrado = seatWithRole(seats, cards, 'infiltrado');
    const word = cards.get(maestro.id)!.word!;
    await allReadyToQuestioning(seats, host, 1);
    await guessedToVote(host, 1);
    const mark = host.client.mark();
    await voteOutInfiltrado(host, seats, infiltrado.id, maestro.id, 1);
    const eliminated = await host.client.waitForType(
      'eliminated',
      (candidate) => candidate.playerId === infiltrado.id,
      { from: mark },
    );
    expect(eliminated.role).toBe('infiltrado');
    const result = await host.client.waitForType('result', () => true, { from: mark });
    expect(result.mode).toBe('infiltrado');
    expect(result.outcome).toBe('caught');
    expect(result.citizensWin).toBe(true);
    expect(result.word).toBe(word);
    expect(result.category).toBe('Comida');
    expect(result.maestroId).toBe(maestro.id);
    expect(result.infiltradoId).toBe(infiltrado.id);
    expect(result.accusedId).toBe(infiltrado.id);
    expect(result.accusedRole).toBe('infiltrado');
    expect(result.eliminated).toEqual([
      { id: infiltrado.id, name: infiltrado.name, role: 'infiltrado' },
    ]);
    expect(result.impostorIds).toEqual([]);
    for (const seat of seats) {
      expect(result.roles?.[seat.id], seat.name).toBe(cards.get(seat.id)!.role);
      expect(result.scores[seat.id], seat.name).toBe(seat.id === infiltrado.id ? 0 : 1);
    }
    expect(result.gains[infiltrado.id]).toBeUndefined();
    expect(
      host.client.messages
        .slice(mark)
        .some((message) => message.type === 'phase' && message.phase === 'lastChance'),
    ).toBe(false);
  });

  it('voting someone else lets the Infiltrado escape with +2 alone', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const { host } = await startInfiltrado(code, seats, { rounds: 1 });
    const cards = await dealCards(seats, host, 1);
    const maestro = seatWithRole(seats, cards, 'maestro');
    const infiltrado = seatWithRole(seats, cards, 'infiltrado');
    const bystander = seatWithRole(seats, cards, 'bystander');
    await allReadyToQuestioning(seats, host, 1);
    await guessedToVote(host, 1);
    const mark = host.client.mark();
    await voteOutInfiltrado(host, seats, bystander.id, maestro.id, 1);
    const eliminated = await host.client.waitForType(
      'eliminated',
      (candidate) => candidate.playerId === bystander.id,
      { from: mark },
    );
    expect(eliminated.role).toBe('bystander');
    const result = await host.client.waitForType('result', () => true, { from: mark });
    expect(result.mode).toBe('infiltrado');
    expect(result.outcome).toBe('escaped');
    expect(result.citizensWin).toBe(false);
    expect(result.accusedId).toBe(bystander.id);
    expect(result.accusedRole).toBe('bystander');
    expect(result.word).toBe(cards.get(maestro.id)!.word);
    for (const seat of seats) {
      expect(result.scores[seat.id], seat.name).toBe(seat.id === infiltrado.id ? 2 : 0);
    }
    expect(result.gains).toEqual({ [infiltrado.id]: 2 });
  });

  it('question alarm resolves timeout with no points, word and roles revealed, and next round avoids the previous Maestro', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const { host } = await startInfiltrado(code, seats, { rounds: 2 });
    const cards1 = await dealCards(seats, host, 1);
    const maestro1 = seatWithRole(seats, cards1, 'maestro');
    const infiltrado1 = seatWithRole(seats, cards1, 'infiltrado');
    const word1 = cards1.get(maestro1.id)!.word!;
    const bystander = seatWithRole(seats, cards1, 'bystander');
    const bystanderMark = bystander.client.mark();
    await allReadyToQuestioning(seats, host, 1);
    expect(await runRoomAlarm(code)).toBe(true);
    const result1 = await host.client.waitForType('result', () => true, {
      from: bystanderMark,
    });
    expect(result1.mode).toBe('infiltrado');
    expect(result1.outcome).toBe('timeout');
    expect(result1.timedOut).toBe(true);
    expect(result1.word).toBe(word1);
    expect(result1.category).toBe('Comida');
    expect(result1.maestroId).toBe(maestro1.id);
    expect(result1.infiltradoId).toBe(infiltrado1.id);
    expect(result1.accusedId).toBe('');
    expect(result1.accusedRole).toBe('none');
    expect(result1.eliminated).toEqual([]);
    expect(result1.gains).toEqual({});
    for (const seat of seats) {
      expect(result1.scores[seat.id], seat.name).toBe(0);
      expect(result1.roles?.[seat.id], seat.name).toBe(cards1.get(seat.id)!.role);
    }
    expect(await runRoomAlarm(code)).toBe(false);

    await sleep(10);
    const nextMark = host.client.mark();
    host.client.send({ type: 'nextRound' });
    const maestroPhase2 = await host.client.waitForType(
      'phase',
      (phase) => phase.phase === 'maestro' && phase.round === 2,
      { from: nextMark },
    );
    expect(maestroPhase2.maestroId).not.toBe(maestro1.id);
    expect(
      seats.some((seat) =>
        seat.client.messages
          .slice(nextMark)
          .some((message) => message.type === 'card' && message.round === 2),
      ),
    ).toBe(false);
    const cards2 = await dealCards(seats, host, 2);
    const maestro2 = seatWithRole(seats, cards2, 'maestro');
    const infiltrado2 = seatWithRole(seats, cards2, 'infiltrado');
    expect(maestro2.id).toBe(maestroPhase2.maestroId);
    expect(maestro2.id).not.toBe(maestro1.id);
    expect(infiltrado2.id).not.toBe(maestro2.id);
    expect(cards2.get(maestro2.id)!.word).not.toBe(word1);
  });
});

describe('Infiltrado leave semantics (S51/S42)', () => {
  it('if the Maestro leaves, questioning continues and voting excludes nobody extra', async () => {
    let setup: {
      code: string;
      seats: Seat[];
      host: Seat;
      cards: Map<string, CardMessage>;
      maestro: Seat;
      infiltrado: Seat;
    } | null = null;
    for (let attempt = 0; attempt < 20 && setup === null; attempt++) {
      const code = await createRoomCode();
      const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
      const { host } = await startInfiltrado(code, seats, { rounds: 1 });
      const cards = await dealCards(seats, host, 1);
      const maestro = seatWithRole(seats, cards, 'maestro');
      const infiltrado = seatWithRole(seats, cards, 'infiltrado');
      if (maestro.id !== host.id) {
        setup = { code, seats, host, cards, maestro, infiltrado };
      } else {
        host.client.send({ type: 'leave' });
        await host.client.waitClose();
      }
    }
    expect(setup).not.toBeNull();
    const { code, seats, host, cards, maestro, infiltrado } = setup!;
    const question = await allReadyToQuestioning(seats, host, 1);
    const deadline = question.questionDeadline!;
    const mark = host.client.mark();
    maestro.client.send({ type: 'leave' });
    await maestro.client.waitClose();
    const updated = await host.client.waitForType(
      'phase',
      (phase) =>
        phase.phase === 'questioning' &&
        phase.round === 1 &&
        !phase.order?.includes(maestro.id),
      { from: mark },
    );
    expect(updated.questionDeadline).toBe(deadline);
    const vote = await guessedToVote(host, 1);
    expect(vote.order).not.toContain(maestro.id);
    const active = seats.filter((seat) => seat.id !== maestro.id);
    const voteMark = host.client.mark();
    await voteOutInfiltrado(host, active, infiltrado.id, maestro.id, 1);
    const result = await host.client.waitForType('result', () => true, {
      from: voteMark,
    });
    expect(result.outcome).toBe('caught');
    expect(result.scores[maestro.id]).toBeUndefined();
    expect(result.scores[infiltrado.id]).toBe(0);
    for (const seat of active) {
      if (seat.id === infiltrado.id) continue;
      expect(result.scores[seat.id], seat.name).toBe(1);
    }
    expect(result.roles?.[maestro.id]).toBeUndefined();
  });

  it('if the Infiltrado leaves during questioning the round ends timeout-like with no points', async () => {
    let setup: {
      code: string;
      seats: Seat[];
      host: Seat;
      cards: Map<string, CardMessage>;
      maestro: Seat;
      infiltrado: Seat;
    } | null = null;
    for (let attempt = 0; attempt < 20 && setup === null; attempt++) {
      const code = await createRoomCode();
      const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
      const { host } = await startInfiltrado(code, seats, { rounds: 1 });
      const cards = await dealCards(seats, host, 1);
      const maestro = seatWithRole(seats, cards, 'maestro');
      const infiltrado = seatWithRole(seats, cards, 'infiltrado');
      if (infiltrado.id !== host.id) {
        setup = { code, seats, host, cards, maestro, infiltrado };
      } else {
        host.client.send({ type: 'leave' });
        await host.client.waitClose();
      }
    }
    expect(setup).not.toBeNull();
    const { seats, host, cards, maestro, infiltrado } = setup!;
    await allReadyToQuestioning(seats, host, 1);
    const mark = host.client.mark();
    infiltrado.client.send({ type: 'leave' });
    await infiltrado.client.waitClose();
    const result = await host.client.waitForType('result', () => true, { from: mark });
    expect(result.outcome).toBe('timeout');
    expect(result.timedOut).toBe(true);
    expect(result.word).toBe(cards.get(maestro.id)!.word);
    expect(result.gains).toEqual({});
    expect(result.scores[infiltrado.id]).toBeUndefined();
    for (const seat of seats) {
      if (seat.id === infiltrado.id) continue;
      expect(result.scores[seat.id], seat.name).toBe(0);
    }
  });

  it('a disconnected Infiltrado removed after the 30 s grace ends timeout-like with no points', async () => {
    let setup: {
      code: string;
      seats: Seat[];
      host: Seat;
      cards: Map<string, CardMessage>;
      infiltrado: Seat;
    } | null = null;
    for (let attempt = 0; attempt < 20 && setup === null; attempt++) {
      const code = await createRoomCode();
      const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
      const { host } = await startInfiltrado(code, seats, { rounds: 1 });
      const cards = await dealCards(seats, host, 1);
      const infiltrado = seatWithRole(seats, cards, 'infiltrado');
      if (infiltrado.id !== host.id) {
        setup = { code, seats, host, cards, infiltrado };
      } else {
        host.client.send({ type: 'leave' });
        await host.client.waitClose();
      }
    }
    expect(setup).not.toBeNull();
    const { code, seats, host, cards, infiltrado } = setup!;
    await allReadyToQuestioning(seats, host, 1);
    const mark = host.client.mark();
    infiltrado.client.close();
    await host.client.waitForType(
      'lobby',
      (message) =>
        message.players.find((player) => player.id === infiltrado.id)?.connected === false,
      { from: mark },
    );
    expect(await runRoomAlarm(code)).toBe(true);
    await host.client.waitForType(
      'system',
      (message) => message.text === `${infiltrado.name} salió de la sala`,
      { from: mark },
    );
    const result = await host.client.waitForType('result', () => true, { from: mark });
    expect(result.outcome).toBe('timeout');
    expect(result.gains).toEqual({});
    expect(result.scores[infiltrado.id]).toBeUndefined();
    expect(normalizeWord(result.word)).toBeTruthy();
  });

  it('host leaving closes the room as usual in Infiltrado', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const { host } = await startInfiltrado(code, seats, { rounds: 1 });
    const mark = seats[1]!.client.mark();
    host.client.send({ type: 'leave' });
    await host.client.waitClose();
    const closed = await seats[1]!.client.waitForType('roomClosed', () => true, {
      from: mark,
    });
    expect(closed.reason).toBe('host_left');
  });

  it('resends maestroId when a player reconnects during the vote phase', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const { host, maestroPhase } = await startInfiltrado(code, seats, { rounds: 1 });
    await dealCards(seats, host, 1);
    await allReadyToQuestioning(seats, host, 1);
    const vote = await guessedToVote(host, 1);
    expect(vote.maestroId).toBe(maestroPhase.maestroId);
    const reconnecting = seats[2]!;
    reconnecting.client.close();
    await host.client.waitForType(
      'lobby',
      (message) =>
        message.players.find((player) => player.id === reconnecting.id)?.connected === false,
    );
    const back = await openSocket(code);
    const mark = back.mark();
    back.send({ type: 'join', name: reconnecting.name, token: reconnecting.token });
    const restored = await back.waitForType(
      'phase',
      (candidate) => candidate.phase === 'vote' && candidate.round === 1,
      { from: mark },
    );
    expect(restored.maestroId).toBe(maestroPhase.maestroId);
  });
});
