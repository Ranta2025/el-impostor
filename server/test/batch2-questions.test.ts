import { describe, expect, it } from 'vitest';
import type { CardMessage, ClientMessage, PhaseMessage, SettingsMessage } from '../../shared/protocol';
import { QUESTION_BANK } from '../src/questions';
import {
  createRoomCode,
  openSocket,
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

function seatWithRole(
  seats: Seat[],
  cards: Map<string, CardMessage>,
  role: CardMessage['role'],
): Seat {
  const found = seats.find((seat) => cards.get(seat.id)?.role === role);
  if (!found) throw new Error(`No seat with role ${role}`);
  return found;
}

/**
 * Preguntas cards do not say who the impostor is, so tests tell by the only
 * citizen card with its own question and relabel it in their local copy.
 */
function unmaskImpostor(cards: Map<string, CardMessage>): void {
  const citizens = [...cards].filter(([, card]) => card.role === 'citizen');
  const odd = citizens.find(
    ([, card]) => citizens.filter(([, other]) => other.question === card.question).length === 1,
  );
  if (!odd) throw new Error('No card with a question of its own');
  cards.set(odd[0], { ...odd[1], role: 'impostor' });
}

async function allReadyToAnswer(seats: Seat[], host: Seat, round = 1): Promise<PhaseMessage> {
  for (const seat of seats) seat.client.send({ type: 'ready' });
  return host.client.waitForType(
    'phase',
    (phase) => phase.phase === 'answer' && phase.round === round,
  );
}

async function advanceToReveal(host: Seat, round = 1): Promise<PhaseMessage> {
  let last: PhaseMessage | null = null;
  for (let step = 0; step < 25; step++) {
    const mark = host.client.mark();
    host.client.send({ type: 'nextAnswer' });
    const phase = await host.client.waitForType(
      'phase',
      (candidate) =>
        candidate.round === round &&
        (candidate.phase === 'answer' || candidate.phase === 'questionReveal'),
      { from: mark },
    );
    if (phase.phase === 'questionReveal') return phase;
    last = phase;
  }
  throw new Error(`answer phase did not reach reveal: ${JSON.stringify(last)}`);
}

async function advanceRevealToVote(host: Seat, round = 1): Promise<PhaseMessage> {
  const mark = host.client.mark();
  host.client.send({ type: 'nextAnswer' });
  return host.client.waitForType(
    'phase',
    (phase) => phase.phase === 'vote' && phase.round === round,
    { from: mark },
  );
}

describe('Preguntas settings and cards (S50)', () => {
  it('allows empty categories, ignores provided ones and starts without categories', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const host = seats[0]!;

    let mark = host.client.mark();
    host.client.send(settingsMessage({ mode: 'preguntas', categories: [] }));
    const emptyLobby = await host.client.waitForType(
      'lobby',
      (message) => message.settings.mode === 'preguntas',
      { from: mark },
    );
    expect(emptyLobby.settings.categories).toEqual([]);

    mark = host.client.mark();
    host.client.send(
      settingsMessage({ mode: 'preguntas', categories: ['cine', 'no_existe'] }),
    );
    const ignoredLobby = await host.client.waitForType(
      'lobby',
      (message) => message.settings.mode === 'preguntas' && message.settings.categories.length === 0,
      { from: mark },
    );
    expect(ignoredLobby.settings.categories).toEqual([]);

    const startMarks = seats.map((seat) => seat.client.mark());
    host.client.send({ type: 'start' });
    const cards: CardMessage[] = [];
    for (const seat of seats) {
      cards.push(
        await seat.client.waitForType('card', (card) => card.round === 1, {
          from: startMarks[seats.indexOf(seat)],
        }),
      );
    }
    // Every card claims to be a citizen; only the question tells them apart.
    expect(cards.map((card) => card.role)).toEqual(['citizen', 'citizen', 'citizen']);
    const questions = cards.map((card) => card.question);
    const impostorCard = cards.find(
      (card) => questions.indexOf(card.question) === questions.lastIndexOf(card.question),
    )!;
    const citizenCard = cards.find((card) => card !== impostorCard)!;
    expect(citizenCard.question).toBeTruthy();
    expect(impostorCard.question).toBeTruthy();
    expect(citizenCard.question).not.toBe(impostorCard.question);
    expect(citizenCard.showsImpostorLabel).toBe(false);
    expect(impostorCard.showsImpostorLabel).toBe(false);
    for (const card of cards) {
      expect(card.category).toBeUndefined();
      expect(card.categoryId).toBeUndefined();
      expect(card.word).toBeUndefined();
      expect(card.hint).toBeUndefined();
      expect(card.fakeWord).toBeUndefined();
      expect(card.secondWord).toBeUndefined();
      expect(card.grid).toBeUndefined();
    }
    const bankQuestions = new Set(QUESTION_BANK.flatMap((pair) => [pair.citizens, pair.impostor]));
    expect(bankQuestions.has(citizenCard.question!)).toBe(true);
    expect(bankQuestions.has(impostorCard.question!)).toBe(true);
    const pair = QUESTION_BANK.find(
      (entry) => entry.citizens === citizenCard.question && entry.impostor === impostorCard.question,
    );
    expect(pair).toBeDefined();
  });

  it('gives Bufón the citizens question and Mr. White no question in Preguntas', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani', 'Eva']);
    const started = await startGame(code, seats, {
      mode: 'preguntas',
      categories: [],
      impostors: 1,
      hint: true,
      rounds: 1,
      mrWhite: true,
      bufon: true,
    });
    const cards = started.cards;
    unmaskImpostor(cards);
    const citizen = seatWithRole(seats, cards, 'citizen');
    const bufon = seatWithRole(seats, cards, 'bufon');
    const impostor = seatWithRole(seats, cards, 'impostor');
    const mrWhite = seatWithRole(seats, cards, 'mrWhite');
    const citizenCard = cards.get(citizen.id)!;
    const bufonCard = cards.get(bufon.id)!;
    const impostorCard = cards.get(impostor.id)!;
    const mrCard = cards.get(mrWhite.id)!;
    expect(bufonCard.question).toBe(citizenCard.question);
    expect(impostorCard.question).not.toBe(citizenCard.question);
    expect(mrCard.role).toBe('mrWhite');
    expect(mrCard.question).toBeUndefined();
    expect(mrCard.word).toBeUndefined();
    expect(mrCard.category).toBeUndefined();
    expect(mrCard.showsImpostorLabel).toBe(false);
    expect(bufonCard.showsImpostorLabel).toBe(false);
    expect(impostorCard.showsImpostorLabel).toBe(false);
  });
});

describe('Preguntas answer flow (S50)', () => {
  it('advances answer turns with host-only nextAnswer, reveals the citizens question and enters vote', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const host = seats[0]!;
    const started = await startGame(code, seats, {
      mode: 'preguntas',
      categories: [],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    const cards = started.cards;
    unmaskImpostor(cards);
    const citizen = seatWithRole(seats, cards, 'citizen');
    const citizensQuestion = cards.get(citizen.id)!.question!;

    const answer = await allReadyToAnswer(seats, host, 1);
    expect(answer.order?.length).toBe(4);
    expect(answer.speakerId).toBe(answer.order![0]);
    expect(answer.citizenQuestion).toBeUndefined();

    const other = seats.find((seat) => seat.id !== host.id)!;
    const nonHostMark = other.client.mark();
    other.client.send({ type: 'nextAnswer' });
    const notHost = await other.client.waitForType(
      'error',
      (error) => error.code === 'not_host',
      { from: nonHostMark },
    );
    expect(notHost.message.length).toBeGreaterThan(0);

    const clueMark = host.client.mark();
    host.client.send({ type: 'clue', text: 'no va' });
    await host.client.waitForType(
      'error',
      (error) => error.code === 'wrong_phase',
      { from: clueMark },
    );

    const seenSpeakers: string[] = [answer.speakerId!];
    let current = answer;
    for (let step = 1; step < 4; step++) {
      const mark = host.client.mark();
      host.client.send({ type: 'nextAnswer' });
      current = await host.client.waitForType(
        'phase',
        (phase) => phase.phase === 'answer' && phase.round === 1,
        { from: mark },
      );
      expect(seenSpeakers).not.toContain(current.speakerId!);
      seenSpeakers.push(current.speakerId!);
    }
    expect(new Set(seenSpeakers)).toEqual(new Set(answer.order!));

    const revealMark = host.client.mark();
    host.client.send({ type: 'nextAnswer' });
    const reveal = await host.client.waitForType(
      'phase',
      (phase) => phase.phase === 'questionReveal' && phase.round === 1,
      { from: revealMark },
    );
    expect(reveal.citizenQuestion).toBe(citizensQuestion);
    expect(reveal.order?.length).toBe(4);

    const voteMark = host.client.mark();
    host.client.send({ type: 'nextAnswer' });
    const vote = await host.client.waitForType(
      'phase',
      (phase) => phase.phase === 'vote' && phase.round === 1,
      { from: voteMark },
    );
    expect(vote.voteDeadline).toBeUndefined();
    expect(vote.citizenQuestion).toBeUndefined();

    const lateMark = host.client.mark();
    host.client.send({ type: 'nextAnswer' });
    await host.client.waitForType(
      'error',
      (error) => error.code === 'wrong_phase',
      { from: lateMark },
    );
  });

  it('skips a player who leaves during the answer phase and continues without waiting', async () => {
    let setup: {
      code: string;
      seats: Seat[];
      host: Seat;
      answer: PhaseMessage;
      cards: Map<string, CardMessage>;
    } | null = null;
    for (let attempt = 0; attempt < 20 && setup === null; attempt++) {
      const code = await createRoomCode();
      const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani', 'Eva']);
      const host = seats[0]!;
      const started = await startGame(code, seats, {
        mode: 'preguntas',
        categories: [],
        impostors: 1,
        hint: true,
        rounds: 1,
      });
      const answer = await allReadyToAnswer(seats, host, 1);
      unmaskImpostor(started.cards);
      const speakerRole = started.cards.get(answer.speakerId!)?.role;
      const hasOtherCitizen = seats.some(
        (seat) =>
          seat.id !== host.id &&
          seat.id !== answer.speakerId &&
          started.cards.get(seat.id)?.role === 'citizen',
      );
      if (answer.speakerId !== host.id && speakerRole === 'citizen' && hasOtherCitizen) {
        setup = { code, seats, host, answer, cards: started.cards };
      } else {
        host.client.send({ type: 'leave' });
        await host.client.waitClose();
      }
    }
    expect(setup).not.toBeNull();
    const { seats, host, answer, cards } = setup!;
    const speaker = seats.find((seat) => seat.id === answer.speakerId)!;
    const otherLeaver = seats.find(
      (seat) =>
        seat.id !== host.id &&
        seat.id !== speaker.id &&
        cards.get(seat.id)?.role === 'citizen',
    )!;
    const mark = host.client.mark();
    otherLeaver.client.send({ type: 'leave' });
    await otherLeaver.client.waitClose();
    const updated = await host.client.waitForType(
      'phase',
      (phase) =>
        phase.phase === 'answer' &&
        phase.round === 1 &&
        !phase.order?.includes(otherLeaver.id),
      { from: mark },
    );
    expect(updated.speakerId).toBe(speaker.id);

    const speakerLeaveMark = host.client.mark();
    speaker.client.send({ type: 'leave' });
    await speaker.client.waitClose();
    const afterSpeaker = await host.client.waitForType(
      'phase',
      (phase) =>
        phase.phase === 'answer' &&
        phase.round === 1 &&
        phase.speakerId !== speaker.id &&
        !phase.order?.includes(speaker.id),
      { from: speakerLeaveMark },
    );
    expect(afterSpeaker.speakerId).not.toBe(otherLeaver.id);

    const active = seats.filter(
      (seat) => seat.id !== otherLeaver.id && seat.id !== speaker.id,
    );
    for (let step = 0; step < active.length; step++) {
      const stepMark = host.client.mark();
      host.client.send({ type: 'nextAnswer' });
      const phase = await host.client.waitForType(
        'phase',
        (candidate) =>
          candidate.round === 1 &&
          (candidate.phase === 'answer' || candidate.phase === 'questionReveal'),
        { from: stepMark },
      );
      if (phase.phase === 'questionReveal') break;
    }
  });
});

describe('Preguntas vote, result and rounds (S50)', () => {
  it('caught impostor gets no last chance; result shows the citizens question and next round picks a new pair', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const host = seats[0]!;
    const started = await startGame(code, seats, {
      mode: 'preguntas',
      categories: [],
      impostors: 1,
      hint: true,
      rounds: 2,
    });
    const cards = started.cards;
    unmaskImpostor(cards);
    const impostor = seatWithRole(seats, cards, 'impostor');
    const citizen = seatWithRole(seats, cards, 'citizen');
    const question1 = cards.get(citizen.id)!.question!;
    await allReadyToAnswer(seats, host, 1);
    await advanceToReveal(host, 1);
    await advanceRevealToVote(host, 1);
    const voteMark = host.client.mark();
    await voteOut(host.client, seats, impostor.id, 1);
    const result = await host.client.waitForType('result', () => true, { from: voteMark });
    expect(result.mode).toBe('preguntas');
    expect(result.citizensWin).toBe(true);
    expect(result.escapeGuessed).toBe(false);
    expect(result.timedOut).toBe(false);
    expect(result.citizenQuestion).toBe(question1);
    expect(result.word).toBe(question1);
    expect(result.category).toBe('');
    expect(result.accusedId).toBe(impostor.id);
    expect(result.accusedRole).toBe('impostor');
    expect(result.eliminated).toEqual([
      { id: impostor.id, name: impostor.name, role: 'impostor' },
    ]);
    for (const seat of seats) {
      expect(result.roles?.[seat.id], seat.name).toBe(cards.get(seat.id)!.role);
      expect(result.scores[seat.id], seat.name).toBe(seat.id === impostor.id ? 0 : 1);
    }
    expect(
      host.client.messages
        .slice(voteMark)
        .some((message) => message.type === 'phase' && message.phase === 'lastChance'),
    ).toBe(false);
    expect(host.client.messages.slice(voteMark).some((message) => message.type === 'guessResult')).toBe(
      false,
    );

    const nextRoundMark = host.client.mark();
    host.client.send({ type: 'nextRound' });
    await host.client.waitForType(
      'phase',
      (phase) => phase.phase === 'ready' && phase.round === 2,
      { from: nextRoundMark },
    );
    const nextCards = new Map<string, CardMessage>();
    for (const seat of seats) {
      nextCards.set(
        seat.id,
        await seat.client.waitForType('card', (card) => card.round === 2),
      );
    }
    unmaskImpostor(nextCards);
    const nextCitizen = seatWithRole(seats, nextCards, 'citizen');
    const nextImpostor = seatWithRole(seats, nextCards, 'impostor');
    const question2 = nextCards.get(nextCitizen.id)!.question!;
    expect(question2).not.toBe(question1);
    expect(nextCards.get(nextImpostor.id)!.question).not.toBe(question2);
  });

  it('continues after an innocent is voted out with a new pair and ready handoff, then parity wins impostors', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const host = seats[0]!;
    const started = await startGame(code, seats, {
      mode: 'preguntas',
      categories: [],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    const cards = started.cards;
    unmaskImpostor(cards);
    const impostor = seatWithRole(seats, cards, 'impostor');
    const citizens = seats.filter((seat) => seat.id !== impostor.id);
    const firstQuestion = cards.get(citizens[0]!.id)!.question!;
    await allReadyToAnswer(seats, host, 1);
    await advanceToReveal(host, 1);
    await advanceRevealToVote(host, 1);

    const firstVoteMark = host.client.mark();
    await voteOut(host.client, seats, citizens[0]!.id, 1);
    expect(
      host.client.messages
        .slice(firstVoteMark)
        .some((message) => message.type === 'result'),
    ).toBe(false);
    const readyAgain = await host.client.waitForType(
      'phase',
      (phase) => phase.phase === 'ready' && phase.round === 1,
      { from: firstVoteMark },
    );
    expect(readyAgain.order).not.toContain(citizens[0]!.id);
    const newCards = new Map<string, CardMessage>();
    const active = seats.filter((seat) => seat.id !== citizens[0]!.id);
    for (const seat of active) {
      newCards.set(
        seat.id,
        await seat.client.waitForType(
          'card',
          (card) => card.round === 1 && card.question !== firstQuestion,
        ),
      );
    }
    expect(newCards.get(impostor.id)!.question).not.toBe(
      newCards.get(citizens[1]!.id)!.question,
    );
    expect(
      newCards.get(citizens[1]!.id)!.question,
    ).not.toBe(firstQuestion);

    await allReadyToAnswer(active, host, 1);
    await advanceToReveal(host, 1);
    await advanceRevealToVote(host, 1);
    const secondVoteMark = host.client.mark();
    await voteOut(host.client, active, citizens[1]!.id, 1);
    const result = await host.client.waitForType('result', () => true, {
      from: secondVoteMark,
    });
    expect(result.citizensWin).toBe(false);
    expect(result.timedOut).toBe(false);
    expect(result.citizenQuestion).toBeTruthy();
    expect(result.citizenQuestion).not.toBe(firstQuestion);
    expect(result.eliminated.map((entry) => entry.id)).toEqual([
      citizens[0]!.id,
      citizens[1]!.id,
    ]);
    expect(result.scores[impostor.id]).toBe(1);
    for (const seat of seats) {
      if (seat.id === impostor.id) continue;
      expect(result.scores[seat.id], seat.name).toBe(0);
    }
  });

  it('Mr. White caught in Preguntas has no last chance and the round continues with a new pair', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani', 'Eva']);
    const host = seats[0]!;
    const started = await startGame(code, seats, {
      mode: 'preguntas',
      categories: [],
      impostors: 1,
      hint: true,
      rounds: 1,
      mrWhite: true,
    });
    const cards = started.cards;
    unmaskImpostor(cards);
    const mrWhite = seatWithRole(seats, cards, 'mrWhite');
    await allReadyToAnswer(seats, host, 1);
    await advanceToReveal(host, 1);
    await advanceRevealToVote(host, 1);
    const mark = host.client.mark();
    await voteOut(host.client, seats, mrWhite.id, 1);
    const eliminated = await host.client.waitForType(
      'eliminated',
      (candidate) => candidate.playerId === mrWhite.id,
      { from: mark },
    );
    expect(eliminated.role).toBe('mrWhite');
    const readyAgain = await host.client.waitForType(
      'phase',
      (phase) => phase.phase === 'ready' && phase.round === 1,
      { from: mark },
    );
    expect(readyAgain.order).not.toContain(mrWhite.id);
    expect(
      host.client.messages
        .slice(mark)
        .some((message) => message.type === 'phase' && message.phase === 'lastChance'),
    ).toBe(false);
    expect(
      host.client.messages.slice(mark).some((message) => message.type === 'result'),
    ).toBe(false);
  });

  it('applies Contrarreloj to the Preguntas vote phase and times out with the question in the result', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const host = seats[0]!;
    const started = await startGame(code, seats, {
      mode: 'preguntas',
      categories: [],
      impostors: 1,
      hint: true,
      rounds: 1,
      contrarreloj: true,
    });
    const cards = started.cards;
    unmaskImpostor(cards);
    const citizen = seatWithRole(seats, cards, 'citizen');
    const impostor = seatWithRole(seats, cards, 'impostor');
    const question = cards.get(citizen.id)!.question!;
    const answer = await allReadyToAnswer(seats, host, 1);
    expect(answer.voteDeadline).toBeUndefined();
    await advanceToReveal(host, 1);
    const before = Date.now();
    const vote = await advanceRevealToVote(host, 1);
    const after = Date.now();
    expect(vote.voteDeadline!).toBeGreaterThanOrEqual(before + 90_000);
    expect(vote.voteDeadline!).toBeLessThanOrEqual(after + 90_000 + 2_000);
    expect(await runRoomAlarm(code)).toBe(true);
    const result = await host.client.waitForType('result');
    expect(result.timedOut).toBe(true);
    expect(result.citizensWin).toBe(false);
    expect(result.citizenQuestion).toBe(question);
    expect(result.scores[impostor.id]).toBe(1);
    for (const seat of seats) {
      if (seat.id === impostor.id) continue;
      expect(result.scores[seat.id]).toBe(0);
    }
  });

  it('reconnect during Preguntas answer gets the private card and current speaker', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const host = seats[0]!;
    const started = await startGame(code, seats, {
      mode: 'preguntas',
      categories: [],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    const answer = await allReadyToAnswer(seats, host, 1);
    const target = seats.find(
      (seat) => seat.id !== host.id && seat.id !== answer.speakerId,
    )!;
    const ownQuestion = started.cards.get(target.id)!.question!;
    target.client.close();
    await host.client.waitForType(
      'lobby',
      (message) =>
        message.players.find((player) => player.id === target.id)?.connected === false,
    );
    const back = await openSocket(code);
    const mark = back.mark();
    back.send({ type: 'join', name: target.name, token: target.token });
    await back.waitForType('joined', () => true, { from: mark });
    const card = await back.waitForType('card', () => true, { from: mark });
    expect(card.question).toBe(ownQuestion);
    const phase = await back.waitForType(
      'phase',
      (candidate) => candidate.phase === 'answer' && candidate.round === 1,
      { from: mark },
    );
    expect(phase.speakerId).toBe(answer.speakerId);
  });
});
