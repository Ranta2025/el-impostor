import { describe, expect, it } from 'vitest';
import { SELF } from 'cloudflare:test';
import type {
  CardMessage,
  ClientMessage,
  SettingsMessage,
} from '../../shared/protocol';
import {
  allReady,
  createRoomCode,
  evictRoom,
  joinSeat,
  nextIp,
  openSocket,
  openSocketRaw,
  roomInfo,
  runRoomAlarm,
  seatPlayers,
  sendVotesToEliminate,
  skipToVote,
  sleep,
  startGame,
  voteOut,
  type Seat,
} from './helpers';

function impostorsOf(seats: Seat[], cards: Map<string, CardMessage>): Seat[] {
  return seats.filter((seat) => cards.get(seat.id)?.role === 'impostor');
}

function citizensOf(seats: Seat[], cards: Map<string, CardMessage>): Seat[] {
  return seats.filter((seat) => cards.get(seat.id)?.role !== 'impostor');
}

function settingsMessage(overrides: Partial<Omit<SettingsMessage, 'type'>> = {}): SettingsMessage {
  return {
    type: 'settings',
    mode: overrides.mode ?? 'classic',
    categories: overrides.categories ?? ['comida'],
    impostors: overrides.impostors ?? 1,
    hint: overrides.hint ?? true,
    rounds: overrides.rounds ?? 1,
  };
}

function normalizeGuess(word: string): string {
  const compact = word
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toUpperCase()
    .replace(/\s+/g, '');
  return `  ${compact}  `;
}

describe('room lifecycle (S1/S9)', () => {
  it('joins, trims names, sets the first player as host and rejects duplicate or invalid names', async () => {
    const code = await createRoomCode();
    const ana = await joinSeat(code, '  Ana  ');
    expect(ana.joined.playerId).toBeTruthy();
    expect(ana.joined.token.length).toBeGreaterThanOrEqual(32);
    expect(ana.joined.you.name).toBe('Ana');
    expect(ana.joined.hostId).toBe(ana.id);
    expect(ana.joined.started).toBe(false);

    const lobby = await ana.client.waitForType('lobby');
    expect(lobby.code).toBe(code);
    expect(lobby.hostId).toBe(ana.id);
    expect(lobby.started).toBe(false);
    expect(lobby.settings).toEqual({
      mode: 'classic',
      categories: ['comida', 'cine', 'futbol'],
      impostors: 1,
      hint: true,
      rounds: 5,
      mrWhite: false,
      bufon: false,
      contrarreloj: false,
    });
    expect(lobby.players).toEqual([
      { id: ana.id, name: 'Ana', connected: true },
    ]);

    const retry = await openSocket(code);
    let mark = retry.mark();
    retry.send({ type: 'join', name: '   ' });
    let error = await retry.waitForType('error', () => true, { from: mark });
    expect(error.code).toBe('invalid_name');
    expect(error.message.length).toBeGreaterThan(0);

    mark = retry.mark();
    retry.send({ type: 'join', name: 'x'.repeat(17) });
    error = await retry.waitForType('error', (candidate) => candidate.code === 'invalid_name', {
      from: mark,
    });
    expect(error.code).toBe('invalid_name');

    mark = retry.mark();
    retry.send({ type: 'join', name: 'ana' });
    error = await retry.waitForType('error', (candidate) => candidate.code === 'name_taken', {
      from: mark,
    });
    expect(error.code).toBe('name_taken');

    mark = retry.mark();
    retry.send({ type: 'join', name: '  ANA  ' });
    error = await retry.waitForType('error', (candidate) => candidate.code === 'name_taken', {
      from: mark,
    });
    expect(error.code).toBe('name_taken');

    retry.send({ type: 'join', name: 'Beto' });
    const beto = await retry.waitForType('joined');
    expect(beto.you.name).toBe('Beto');
    expect(beto.hostId).toBe(ana.id);

    const system = await ana.client.waitForType('system', (message) => message.text.includes('Beto'));
    expect(system.text).toContain('Beto');
    const updated = await ana.client.waitForType(
      'lobby',
      (message) => message.players.length === 2 && message.players.some((player) => player.id === beto.playerId),
    );
    expect(updated.players.map((player) => player.name)).toEqual(['Ana', 'Beto']);
  });

  it('enforces 3..20 players and rejects a 21st player as full', async () => {
    const code = await createRoomCode();
    const seats: Seat[] = [];
    for (let i = 0; i < 20; i++) {
      seats.push(await joinSeat(code, `Jugador ${i}`));
    }
    const extra = await openSocket(code);
    extra.send({ type: 'join', name: 'Sobrante' });
    const error = await extra.waitForType('error');
    expect(error.code).toBe('full');
    expect(error.message.length).toBeGreaterThan(0);
    expect(seats.length).toBe(20);
  });

  it('requires join first, rejects malformed JSON and unknown messages with error codes', async () => {
    const code = await createRoomCode();
    const client = await openSocket(code);
    client.send({ type: 'chat', text: 'hola' });
    let error = await client.waitForType('error');
    expect(error.code).toBe('join_required');

    client.sendRaw('{not json');
    error = await client.waitForType('error', (candidate) => candidate.code === 'invalid_json', {
      from: client.mark() - 1,
    });
    expect(error.code).toBe('invalid_json');

    client.send({ type: 'join', name: 'Ana' });
    const joined = await client.waitForType('joined');
    expect(joined.you.name).toBe('Ana');

    client.sendRaw(JSON.stringify({ type: 'bailar' }));
    error = await client.waitForType('error', (candidate) => candidate.code === 'unknown_message', {
      from: client.mark() - 1,
    });
    expect(error.code).toBe('unknown_message');
  });

  it('rejoins with the stored token without duplicating the player and replays chat', async () => {
    const code = await createRoomCode();
    const ana = await joinSeat(code, 'Ana');
    const beto = await joinSeat(code, 'Beto');
    ana.client.send({ type: 'chat', text: 'hola a todos' });
    await beto.client.waitForType('chat', (message) => message.text === 'hola a todos');

    ana.client.close();
    const afterClose = await beto.client.waitForType(
      'lobby',
      (message) => message.players.find((player) => player.id === ana.id)?.connected === false,
    );
    expect(afterClose.players.length).toBe(2);

    const back = await openSocket(code);
    back.send({ type: 'join', name: 'Ana', token: ana.token });
    const joined = await back.waitForType('joined');
    expect(joined.playerId).toBe(ana.id);
    expect(joined.token).toBe(ana.token);
    expect(joined.hostId).toBe(ana.id);

    await back.waitForType('chat', (message) => message.text === 'hola a todos');
    const seated = await beto.client.waitForType(
      'lobby',
      (message) =>
        message.players.length === 2 &&
        message.players.find((player) => player.id === ana.id)?.connected === true,
    );
    expect(seated.hostId).toBe(ana.id);
  });
});

describe('lobby settings and start (S9)', () => {
  it('restricts settings and start to the host and validates settings without mutating', async () => {
    const code = await createRoomCode();
    const [ana, beto, carla] = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const host = ana!;
    const guest = beto!;
    expect(carla).toBeDefined();

    let guestMark = guest.client.mark();
    guest.client.send(settingsMessage());
    let error = await guest.client.waitForType('error', () => true, { from: guestMark });
    expect(error.code).toBe('not_host');
    guestMark = guest.client.mark();
    guest.client.send({ type: 'start' });
    error = await guest.client.waitForType('error', (candidate) => candidate.code === 'not_host', {
      from: guestMark,
    });
    expect(error.code).toBe('not_host');

    const invalidSettings: unknown[] = [
      { type: 'settings', mode: 'drawing', categories: ['comida'], impostors: 1, hint: true, rounds: 5 },
      { type: 'settings', mode: 'classic', categories: [], impostors: 1, hint: true, rounds: 5 },
      { type: 'settings', mode: 'classic', categories: ['no_existe'], impostors: 1, hint: true, rounds: 5 },
      { type: 'settings', mode: 'classic', categories: ['comida'], impostors: 2, hint: true, rounds: 5 },
      { type: 'settings', mode: 'classic', categories: ['comida'], impostors: 0, hint: true, rounds: 5 },
      { type: 'settings', mode: 'classic', categories: ['comida'], impostors: 1, hint: 'yes', rounds: 5 },
      { type: 'settings', mode: 'classic', categories: ['comida'], impostors: 1, hint: true, rounds: 0 },
    ];
    for (const payload of invalidSettings) {
      const mark = host.client.mark();
      host.client.sendRaw(JSON.stringify(payload));
      const invalid = await host.client.waitForType(
        'error',
        (candidate) => candidate.code === 'invalid_settings',
        { from: mark },
      );
      expect(invalid.message.length).toBeGreaterThan(0);
      expect(host.client.messages.slice(mark).some((message) => message.type === 'lobby')).toBe(false);
    }

    const mark = host.client.mark();
    host.client.send(
      settingsMessage({
        mode: 'incognito',
        categories: ['cine'],
        impostors: 1,
        hint: false,
        rounds: 1,
      }),
    );
    const lobby = await host.client.waitForType('lobby', () => true, { from: mark });
    expect(lobby.settings).toEqual({
      mode: 'incognito',
      categories: ['cine'],
      impostors: 1,
      hint: false,
      rounds: 1,
      mrWhite: false,
      bufon: false,
      contrarreloj: false,
    });
  });

  it('host start needs at least 3 players', async () => {
    const code = await createRoomCode();
    const [ana, beto] = await seatPlayers(code, ['Ana', 'Beto']);
    const host = ana!;
    expect(beto).toBeDefined();
    host.client.send({ type: 'start' });
    const error = await host.client.waitForType('error');
    expect(error.code).toBe('not_enough_players');
    expect(error.message.length).toBeGreaterThan(0);
    const info = await SELF.fetch(`https://impostor.test/api/rooms/${code}`);
    const body = (await info.json()) as { exists: boolean; players: number; started: boolean };
    expect(body).toEqual({ exists: true, players: 2, started: false });
  });

  it('rejects new joiners once started, but restores a player with their token and private view', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const host = seats[0]!;
    const carla = seats[2]!;
    const { cards } = await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    const originalCard = cards.get(carla.id)!;
    expect(originalCard).toBeDefined();

    carla.client.close();
    await host.client.waitForType(
      'lobby',
      (message) => message.players.find((player) => player.id === carla.id)?.connected === false,
    );

    const outsider = await openSocket(code);
    outsider.send({ type: 'join', name: 'Nuevo' });
    const rejected = await outsider.waitForType('error');
    expect(rejected.code).toBe('started');
    expect(rejected.message.length).toBeGreaterThan(0);

    const back = await openSocket(code);
    back.send({ type: 'join', name: 'Carla', token: carla.token });
    const joined = await back.waitForType('joined');
    expect(joined.playerId).toBe(carla.id);
    expect(joined.token).toBe(carla.token);
    expect(joined.started).toBe(true);
    const card = await back.waitForType('card', (candidate) => candidate.round === 1);
    expect(card.role).toBe(originalCard.role);
    expect(card.word).toBe(originalCard.word);
    expect(card.category).toBe(originalCard.category);
    await back.waitForType('phase', (phase) => phase.phase === 'ready' && phase.round === 1);
  });
});

describe('clue phase (S9)', () => {
  it('respects speaking order, validates clues, lets the host skip and skips disconnected speakers', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const host = seats[0]!;
    const { cards } = await startGame(code, seats, { rounds: 1 });
    for (const seat of seats) expect(cards.get(seat.id)).toBeDefined();
    const cluePhase = await allReady(seats, host, 1);
    expect(cluePhase.order?.length).toBe(3);
    const order = cluePhase.order!;
    expect(cluePhase.speakerId).toBe(order[0]);

    const byId = new Map(seats.map((seat) => [seat.id, seat]));
    const firstSpeaker = byId.get(order[0]!)!;
    const nonCurrentNonHost = seats.find(
      (seat) => seat.id !== order[0] && seat.id !== host.id,
    )!;
    expect(nonCurrentNonHost).toBeDefined();

    nonCurrentNonHost.client.send({ type: 'clue', text: 'no me toca' });
    let error = await nonCurrentNonHost.client.waitForType('error');
    expect(error.code).toBe('not_your_turn');

    let speakerMark = firstSpeaker.client.mark();
    firstSpeaker.client.send({ type: 'clue', text: 'a'.repeat(25) });
    error = await firstSpeaker.client.waitForType('error', (candidate) => candidate.code === 'invalid_clue', {
      from: speakerMark,
    });
    expect(error.code).toBe('invalid_clue');

    speakerMark = firstSpeaker.client.mark();
    firstSpeaker.client.send({ type: 'clue', text: '   ' });
    error = await firstSpeaker.client.waitForType('error', (candidate) => candidate.code === 'invalid_clue', {
      from: speakerMark,
    });
    expect(error.code).toBe('invalid_clue');

    const clueMark = host.client.mark();
    firstSpeaker.client.send({ type: 'clue', text: '  rica  ' });
    for (const seat of seats) {
      const clue = await seat.client.waitForType('clue', (message) => message.text === 'rica');
      expect(clue.playerId).toBe(firstSpeaker.id);
      expect(clue.name).toBe(firstSpeaker.name);
      expect(clue.round).toBe(1);
    }
    const nextPhase = await host.client.waitForType(
      'phase',
      (phase) => phase.phase === 'clue' && phase.speakerId === order[1],
      { from: clueMark },
    );
    expect(nextPhase.speakerId).toBe(order[1]);

    const secondSpeaker = byId.get(order[1]!)!;
    const thirdSpeaker = byId.get(order[2]!)!;
    const nonCurrent = seats.find(
      (seat) => seat.id !== secondSpeaker.id && seat.id !== host.id,
    )!;
    nonCurrent.client.send({ type: 'skip' });
    error = await nonCurrent.client.waitForType('error', (candidate) => candidate.code === 'not_your_turn');
    expect(error.code).toBe('not_your_turn');

    const skipMark = host.client.mark();
    host.client.send({ type: 'skip' });
    const afterSkip = await host.client.waitForType(
      'phase',
      (phase) => phase.phase === 'clue' && phase.speakerId === thirdSpeaker.id,
      { from: skipMark },
    );
    expect(afterSkip.speakerId).toBe(thirdSpeaker.id);

    // The speaking order is random, so the host can be the third speaker:
    // observe from a seat that stays connected.
    const observer = seats.find((seat) => seat.id !== thirdSpeaker.id)!;
    const closeMark = observer.client.mark();
    thirdSpeaker.client.close();
    await observer.client.waitForType(
      'lobby',
      (message) =>
        message.players.find((player) => player.id === thirdSpeaker.id)?.connected === false,
      { from: closeMark },
    );
    // The turn is held for the grace period; the alarm then skips it.
    expect(await runRoomAlarm(code)).toBe(true);
    const votePhase = await observer.client.waitForType(
      'phase',
      (phase) => phase.phase === 'vote' && phase.round === 1,
      { from: closeMark },
    );
    expect(votePhase.phase).toBe('vote');
    expect(
      observer.client.messages
        .slice(closeMark)
        .some((message) => message.type === 'clue' && message.playerId === thirdSpeaker.id),
    ).toBe(false);
  });
});

describe('chat (S2/S9)', () => {
  it('validates length, rate-limits 5 per 10 s per player and replays history on join', async () => {
    const code = await createRoomCode();
    const ana = await joinSeat(code, 'Ana');
    const beto = await joinSeat(code, 'Beto');

    let betoMark = beto.client.mark();
    beto.client.send({ type: 'chat', text: '   ' });
    let error = await beto.client.waitForType('error', () => true, { from: betoMark });
    expect(error.code).toBe('invalid_chat');

    betoMark = beto.client.mark();
    beto.client.send({ type: 'chat', text: 'x'.repeat(201) });
    error = await beto.client.waitForType('error', (candidate) => candidate.code === 'invalid_chat', {
      from: betoMark,
    });
    expect(error.code).toBe('invalid_chat');

    const texts = ['hola', 'dos', 'tres', 'cuatro', 'cinco'];
    for (const text of texts) ana.client.send({ type: 'chat', text });
    await beto.client.waitUntil(
      () => beto.client.messages.filter((message) => message.type === 'chat').length === 5,
    );
    const received = beto.client.messages.filter((message) => message.type === 'chat');
    expect(received.map((message) => message.text)).toEqual(texts);
    expect(received[0]!.playerId).toBe(ana.id);
    expect(received[0]!.name).toBe('Ana');

    const beforeSixth = beto.client.mark();
    const anaMark = ana.client.mark();
    ana.client.send({ type: 'chat', text: 'seis' });
    error = await ana.client.waitForType('error', (candidate) => candidate.code === 'rate_limited', {
      from: anaMark,
    });
    expect(error.message.length).toBeGreaterThan(0);
    await sleep(40);
    expect(beto.client.messages.slice(beforeSixth).some((message) => message.type === 'chat')).toBe(false);

    const carla = await joinSeat(code, 'Carla');
    await carla.client.waitUntil(
      () => carla.client.messages.filter((message) => message.type === 'chat').length === 5,
    );
    expect(
      carla.client.messages.filter((message) => message.type === 'chat').map((message) => message.text),
    ).toEqual(texts);
  });

  it('keeps and replays only the last 50 chat messages', async () => {
    const code = await createRoomCode();
    const names = ['Host', ...Array.from({ length: 10 }, (_, i) => `P${i + 1}`)];
    const seats: Seat[] = [];
    for (const name of names) seats.push(await joinSeat(code, name));
    const host = seats[0]!;
    const allTexts: string[] = [];
    for (let index = 0; index < seats.length; index++) {
      const seat = seats[index]!;
      for (let turn = 0; turn < 5; turn++) {
        const text = `${seat.name}-${turn}`;
        allTexts.push(text);
        seat.client.send({ type: 'chat', text });
      }
    }
    await host.client.waitUntil(
      () => host.client.messages.filter((message) => message.type === 'chat').length === 55,
      8000,
    );
    const late = await joinSeat(code, 'Tarde');
    await late.client.waitUntil(
      () => late.client.messages.filter((message) => message.type === 'chat').length === 50,
      4000,
    );
    const replayed = late.client.messages.filter((message) => message.type === 'chat');
    expect(replayed.length).toBe(50);
    const deliveredTexts = host.client.messages
      .filter((message) => message.type === 'chat')
      .map((message) => message.text);
    expect(deliveredTexts.length).toBe(55);
    expect(replayed.map((message) => message.text)).toEqual(deliveredTexts.slice(5));
  });
});

describe('privacy (S7/S9)', () => {
  it('never broadcasts a card to another player nor a token to anyone else', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani', 'Eva', 'Fede']);
    const { cards } = await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    for (const seat of seats) {
      expect(seat.client.messages.filter((message) => message.type === 'card').length).toBe(1);
      expect(cards.get(seat.id)!.category).toBe('Comida');
    }
    const spy = seats[1]!;
    expect(spy.client.messages.filter((message) => message.type === 'card').length).toBe(1);
    for (const message of spy.client.messages) {
      if (message.type !== 'joined') {
        expect(Object.prototype.hasOwnProperty.call(message, 'token')).toBe(false);
      }
    }

    const host = seats[0]!;
    const impostors = impostorsOf(seats, cards);
    await allReady(seats, host, 1);
    await skipToVote(host.client, 1);
    const caught = impostors[0]!;
    await voteOut(host.client, seats, caught.id, 1);
    await host.client.waitForType('phase', (phase) => phase.phase === 'lastChance');
    caught.client.send({ type: 'guess', word: 'incorrecta' });
    await host.client.waitForType('result');

    for (const owner of seats) {
      for (const observer of seats) {
        if (observer.id === owner.id) continue;
        expect(
          JSON.stringify(observer.client.messages).includes(owner.token),
          `${observer.name} saw ${owner.name}'s token`,
        ).toBe(false);
      }
      expect(owner.client.messages.filter((message) => message.type === 'card').length).toBe(1);
    }
  });
});

describe('game flows (S9/S10/S16)', () => {
  it('caught impostor with a wrong last guess gives citizens the win, scores and final podium', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const host = seats[0]!;
    const { cards } = await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    const impostors = impostorsOf(seats, cards);
    const citizens = citizensOf(seats, cards);
    expect(impostors.length).toBe(1);
    const impostor = impostors[0]!;
    const citizen = citizens[0]!;
    const card = cards.get(impostor.id)!;
    expect(card.role).toBe('impostor');
    expect(card.hint).toBeTruthy();
    expect(card.word).toBeUndefined();
    expect(cards.get(citizen.id)!.role).toBe('citizen');
    expect(cards.get(citizen.id)!.word).toBeTruthy();

    await allReady(seats, host, 1);
    await skipToVote(host.client, 1);
    const eliminated = await voteOut(host.client, seats, impostor.id, 1);
    expect(eliminated.playerId).toBe(impostor.id);
    expect(eliminated.role).toBe('impostor');
    await host.client.waitForType('phase', (phase) => phase.phase === 'lastChance');

    citizen.client.send({ type: 'guess', word: 'cualquier cosa' });
    const notCaught = await citizen.client.waitForType('error', (candidate) => candidate.code === 'not_your_turn');
    expect(notCaught.code).toBe('not_your_turn');

    impostor.client.send({ type: 'guess', word: 'no es la palabra' });
    const guessResult = await host.client.waitForType('guessResult');
    expect(guessResult.playerId).toBe(impostor.id);
    expect(guessResult.correct).toBe(false);

    const result = await host.client.waitForType('result');
    expect(result.round).toBe(1);
    expect(result.citizensWin).toBe(true);
    expect(result.escapeGuessed).toBe(false);
    expect(result.impostorIds).toEqual([impostor.id]);
    expect(result.word).toBe(cards.get(citizen.id)!.word);
    for (const seat of seats) {
      expect(result.scores[seat.id], seat.name).toBe(seat.id === impostor.id ? 0 : 1);
    }
    expect(result.gains[impostor.id]).toBeUndefined();
    expect(result.gains[citizen.id]).toBe(1);

    host.client.send({ type: 'nextRound' });
    const final = await host.client.waitForType('final');
    expect(final.podium.length).toBe(3);
    expect(final.standings.length).toBe(3);
    expect(final.standings.map((entry) => entry.score)).toEqual([1, 1, 0]);
    expect(final.standings[2]!.id).toBe(impostor.id);
    expect(final.podium.every((entry) => entry.place >= 1)).toBe(true);
  });


  it('incognito gives the impostor a fake word and no label', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const { cards } = await startGame(code, seats, {
      mode: 'incognito',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    // The card does not say who the impostor is: only its word differs.
    const words = seats.map((seat) => cards.get(seat.id)!.word);
    const impostor = seats.find(
      (seat, index) => words.indexOf(words[index]) === words.lastIndexOf(words[index]),
    )!;
    const citizen = seats.find((seat) => seat !== impostor)!;
    const impostorCard = cards.get(impostor.id)!;
    const citizenCard = cards.get(citizen.id)!;
    expect(impostorCard.role).toBe('citizen');
    expect(impostorCard.showsImpostorLabel).toBe(false);
    expect(impostorCard.word).toBeTruthy();
    expect(impostorCard.word).not.toBe(citizenCard.word);
    expect(impostorCard.fakeWord).toBeUndefined();
    expect(impostorCard.hint).toBeUndefined();
    expect(impostorCard.category).toBe('Comida');
    expect(citizenCard.role).toBe('citizen');
    expect(citizenCard.word).toBeTruthy();
    expect(citizenCard.fakeWord).toBeUndefined();
    const host = seats[0]!;
    await allReady(seats, host, 1);
    await skipToVote(host.client, 1);
    await voteOut(host.client, seats, impostor.id, 1);
    await host.client.waitForType('phase', (phase) => phase.phase === 'lastChance');
    impostor.client.send({ type: 'guess', word: 'no era' });
    const result = await host.client.waitForType('result');
    expect(result.citizensWin).toBe(true);
    for (const seat of seats) {
      expect(result.scores[seat.id], seat.name).toBe(seat.id === impostor.id ? 0 : 1);
    }
  });

  it('chaos starts with a random count of 1..3 impostors within the clamp', async () => {
    for (let attempt = 0; attempt < 4; attempt++) {
      const code = await createRoomCode();
      const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani', 'Eva', 'Fede', 'Gabi']);
      const { cards } = await startGame(code, seats, {
        mode: 'chaos',
        categories: ['comida'],
        impostors: 1,
        hint: true,
        rounds: 1,
      });
      const impostors = impostorsOf(seats, cards);
      expect(impostors.length).toBeGreaterThanOrEqual(1);
      expect(impostors.length).toBeLessThanOrEqual(3);
      for (const seat of seats) {
        const card = cards.get(seat.id)!;
        if (card.role === 'impostor') {
          expect(card.showsImpostorLabel).toBe(true);
          expect(card.hint).toBeTruthy();
        } else {
          expect(card.word).toBeTruthy();
        }
      }
    }
  });

  it('host nextRound starts the next round and then the final podium', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const host = seats[0]!;
    const first = await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 2,
    });
    let cards = first.cards;
    let impostor = impostorsOf(seats, cards)[0]!;
    await allReady(seats, host, 1);
    await skipToVote(host.client, 1);
    await voteOut(host.client, seats, impostor.id, 1);
    await host.client.waitForType('phase', (phase) => phase.phase === 'lastChance');
    impostor.client.send({ type: 'guess', word: 'fallo' });
    const firstResult = await host.client.waitForType('result');
    expect(firstResult.round).toBe(1);
    expect(firstResult.finalRound).toBe(false);
    expect(firstResult.citizensWin).toBe(true);

    host.client.send({ type: 'nextRound' });
    const nextCards = new Map<string, CardMessage>();
    for (const seat of seats) {
      nextCards.set(
        seat.id,
        await seat.client.waitForType('card', (card) => card.round === 2),
      );
    }
    cards = nextCards;
    impostor = impostorsOf(seats, cards)[0]!;
    await allReady(seats, host, 2);
    await skipToVote(host.client, 2);
    await voteOut(host.client, seats, impostor.id, 2);
    await host.client.waitForType('phase', (phase) => phase.phase === 'lastChance');
    impostor.client.send({ type: 'guess', word: 'fallo otra vez' });
    const secondResult = await host.client.waitForType('result', (message) => message.round === 2);
    expect(secondResult.round).toBe(2);
    expect(secondResult.finalRound).toBe(true);
    expect(secondResult.citizensWin).toBe(true);

    host.client.send({ type: 'nextRound' });
    const final = await host.client.waitForType('final');
    expect(final.standings.length).toBe(3);
    const total = final.standings.reduce((sum, entry) => sum + entry.score, 0);
    expect(total).toBe(4);
    expect(final.standings[0]!.score).toBeGreaterThanOrEqual(final.standings[1]!.score);
    expect(final.standings[1]!.score).toBeGreaterThanOrEqual(final.standings[2]!.score);
    expect(final.podium.length).toBe(3);
  });

  it('right last-chance guess is case/accent/space-insensitive and wins for the impostors', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const host = seats[0]!;
    const { cards } = await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    const impostor = impostorsOf(seats, cards)[0]!;
    const citizen = citizensOf(seats, cards)[0]!;
    const word = cards.get(citizen.id)!.word!;
    await allReady(seats, host, 1);
    await skipToVote(host.client, 1);
    await voteOut(host.client, seats, impostor.id, 1);
    await host.client.waitForType('phase', (phase) => phase.phase === 'lastChance');

    impostor.client.send({ type: 'guess', word: normalizeGuess(word) });
    const guessResult = await host.client.waitForType('guessResult');
    expect(guessResult.correct).toBe(true);
    const result = await host.client.waitForType('result');
    expect(result.citizensWin).toBe(false);
    expect(result.escapeGuessed).toBe(true);
    for (const seat of seats) {
      expect(result.scores[seat.id], seat.name).toBe(seat.id === impostor.id ? 1 : 0);
    }
  });

  it('with two impostors a miss continues the round with a new clue round and a last miss gives citizens the win', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani', 'Eva', 'Fede']);
    const host = seats[0]!;
    const { cards } = await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 2,
      hint: true,
      rounds: 1,
    });
    const impostors = impostorsOf(seats, cards);
    expect(impostors.length).toBe(2);
    const [first, second] = impostors;
    const originalWord = cards.get(citizensOf(seats, cards)[0]!.id)!.word;
    await allReady(seats, host, 1);
    await skipToVote(host.client, 1);
    let eliminated = await voteOut(host.client, seats, first!.id, 1);
    expect(eliminated.role).toBe('impostor');
    await host.client.waitForType('phase', (phase) => phase.phase === 'lastChance');

    const markAfterFirstGuess = host.client.mark();
    first!.client.send({ type: 'guess', word: 'incorrecta' });
    const firstGuess = await host.client.waitForType('guessResult', () => true, {
      from: markAfterFirstGuess,
    });
    expect(firstGuess.correct).toBe(false);
    const clueAgain = await host.client.waitForType(
      'phase',
      (phase) => phase.phase === 'clue' && phase.round === 1,
      { from: markAfterFirstGuess },
    );
    expect(clueAgain.order).not.toContain(first!.id);
    expect(
      host.client.messages
        .slice(markAfterFirstGuess)
        .some((message) => message.type === 'result'),
    ).toBe(false);

    const active = seats.filter((seat) => seat.id !== first!.id);
    await skipToVote(host.client, 1);
    eliminated = await voteOut(host.client, active, second!.id, 1);
    expect(eliminated.role).toBe('impostor');
    await host.client.waitForType('phase', (phase) => phase.phase === 'lastChance');
    second!.client.send({ type: 'guess', word: 'tampoco' });
    const result = await host.client.waitForType('result');
    expect(result.citizensWin).toBe(true);
    expect(result.escapeGuessed).toBe(false);
    expect(result.word).toBe(originalWord);
    expect(result.eliminated.map((entry) => entry.id)).toEqual([first!.id, second!.id]);
    for (const seat of seats) {
      expect(result.scores[seat.id], seat.name).toBe(
        cards.get(seat.id)!.role === 'impostor' ? 0 : 1,
      );
    }
  });

  it('a right guess from the second caught impostor still awards the first eliminated impostor', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani', 'Eva', 'Fede']);
    const host = seats[0]!;
    const { cards } = await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 2,
      hint: true,
      rounds: 1,
    });
    const impostors = impostorsOf(seats, cards);
    const [first, second] = impostors;
    const word = cards.get(citizensOf(seats, cards)[0]!.id)!.word!;
    await allReady(seats, host, 1);
    await skipToVote(host.client, 1);
    await voteOut(host.client, seats, first!.id, 1);
    await host.client.waitForType('phase', (phase) => phase.phase === 'lastChance');
    first!.client.send({ type: 'guess', word: 'fallo' });
    await host.client.waitForType('phase', (phase) => phase.phase === 'clue' && phase.round === 1);
    const active = seats.filter((seat) => seat.id !== first!.id);
    await skipToVote(host.client, 1);
    await voteOut(host.client, active, second!.id, 1);
    await host.client.waitForType('phase', (phase) => phase.phase === 'lastChance');
    second!.client.send({ type: 'guess', word: normalizeGuess(word) });
    const result = await host.client.waitForType('result');
    expect(result.citizensWin).toBe(false);
    expect(result.escapeGuessed).toBe(true);
    for (const seat of seats) {
      expect(result.scores[seat.id], seat.name).toBe(
        cards.get(seat.id)!.role === 'impostor' ? 1 : 0,
      );
    }
  });

  it('impostors win by parity when citizens are voted out', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const host = seats[0]!;
    const { cards } = await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    const impostor = impostorsOf(seats, cards)[0]!;
    const citizens = citizensOf(seats, cards);
    expect(citizens.length).toBe(3);
    await allReady(seats, host, 1);
    await skipToVote(host.client, 1);
    let eliminated = await voteOut(host.client, seats, citizens[0]!.id, 1);
    expect(eliminated.role).toBe('citizen');
    await host.client.waitForType('phase', (phase) => phase.phase === 'clue' && phase.round === 1);
    const active = seats.filter((seat) => seat.id !== citizens[0]!.id);
    await skipToVote(host.client, 1);
    const mark = host.client.mark();
    sendVotesToEliminate(active, citizens[1]!.id);
    eliminated = await host.client.waitForType('eliminated', () => true, { from: mark });
    expect(eliminated.playerId).toBe(citizens[1]!.id);
    expect(eliminated.role).toBe('citizen');
    const result = await host.client.waitForType('result', () => true, { from: mark });
    expect(result.citizensWin).toBe(false);
    expect(result.escapeGuessed).toBe(false);
    expect(result.eliminated.map((entry) => entry.id)).toEqual([
      citizens[0]!.id,
      citizens[1]!.id,
    ]);
    for (const seat of seats) {
      expect(result.scores[seat.id], seat.name).toBe(seat.id === impostor.id ? 1 : 0);
    }
  });

  it('ties are broken at random and announced with tieBreak true', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const host = seats[0]!;
    const { cards } = await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    expect(impostorsOf(seats, cards).length).toBe(1);
    await allReady(seats, host, 1);
    await skipToVote(host.client, 1);
    const [a, b, c] = seats;
    const mark = host.client.mark();
    a!.client.send({ type: 'vote', target: b!.id });
    b!.client.send({ type: 'vote', target: c!.id });
    c!.client.send({ type: 'vote', target: a!.id });
    const eliminated = await host.client.waitForType('eliminated', () => true, { from: mark });
    expect(eliminated.tieBreak).toBe(true);
    expect(new Set(eliminated.tieBreakCandidates).size).toBe(3);
    expect(eliminated.tieBreakCandidates).toEqual(
      expect.arrayContaining([a!.id, b!.id, c!.id]),
    );
    expect([a!.id, b!.id, c!.id]).toContain(eliminated.playerId);
    expect(eliminated.role).toBe(cards.get(eliminated.playerId)!.role);
    const next = await host.client.waitFor(
      (message) => message.type === 'phase' || message.type === 'result',
      { from: mark },
    );
    if (next.type === 'phase') expect(['clue', 'lastChance']).toContain(next.phase);
  });

  it('votes stay secret, can be changed, reject self-votes and host can close early', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const host = seats[0]!;
    const { cards } = await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    for (const seat of seats) expect(cards.get(seat.id)).toBeDefined();
    await allReady(seats, host, 1);
    await skipToVote(host.client, 1);
    const [ana, beto, carla] = seats;

    ana!.client.send({ type: 'vote', target: ana!.id });
    let error = await ana!.client.waitForType('error');
    expect(error.code).toBe('self_vote');

    const mark = host.client.mark();
    ana!.client.send({ type: 'vote', target: beto!.id });
    const firstVote = await host.client.waitForType('vote', (message) => message.voterId === ana!.id, {
      from: mark,
    });
    expect(Object.keys(firstVote)).not.toContain('target');
    expect(firstVote.votedIds).toContain(ana!.id);

    const changeMark = host.client.mark();
    ana!.client.send({ type: 'vote', target: carla!.id });
    const changed = await host.client.waitForType(
      'vote',
      (message) => message.voterId === ana!.id,
      { from: changeMark },
    );
    expect(Object.keys(changed)).not.toContain('target');

    beto!.client.send({ type: 'vote', target: carla!.id });
    await host.client.waitForType('vote', (message) => message.voterId === beto!.id, {
      from: changeMark,
    });
    await sleep(30);
    expect(host.client.messages.slice(changeMark).some((message) => message.type === 'eliminated')).toBe(false);

    const closeMark = host.client.mark();
    host.client.send({ type: 'closeVote' });
    const eliminated = await host.client.waitForType('eliminated', () => true, { from: closeMark });
    expect(eliminated.playerId).toBe(carla!.id);
    expect(eliminated.tieBreak).toBe(false);
    expect(eliminated.role).toBe(cards.get(carla!.id)!.role);
  });
});

describe('leaving rooms and reconnect grace (S42)', () => {
  it('removes a non-host who leaves the lobby immediately, blocks their token and never reuses ids', async () => {
    const code = await createRoomCode();
    const [ana, beto, carla] = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const host = ana!;
    const mark = host.client.mark();
    beto!.client.send({ type: 'leave' });
    const closed = await beto!.client.waitClose();
    expect(closed.code).toBe(1000);
    const system = await host.client.waitForType(
      'system',
      (message) => message.text === 'Beto salió de la sala',
      { from: mark },
    );
    expect(system.text).toBe('Beto salió de la sala');
    const lobby = await host.client.waitForType(
      'lobby',
      (message) => message.players.length === 2 && !message.players.some((p) => p.id === beto!.id),
      { from: mark },
    );
    expect(lobby.players.map((player) => player.name)).toEqual(['Ana', 'Carla']);

    const retry = await openSocket(code);
    retry.send({ type: 'join', name: 'Beto', token: beto!.token });
    const error = await retry.waitForType('error');
    expect(error.code).toBe('invalid_token');

    const dani = await joinSeat(code, 'Dani');
    expect(dani.id).not.toBe(beto!.id);
    expect(dani.id).toBe('p4');
    const updated = await host.client.waitForType(
      'lobby',
      (message) => message.players.some((player) => player.id === dani.id),
    );
    expect(updated.players.map((player) => player.name)).toEqual(['Ana', 'Carla', 'Dani']);
    expect(carla).toBeDefined();
  });

  it('keeps a non-host leave in the ready phase out of the clue round', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const host = seats[0]!;
    const { cards } = await startGame(code, seats, { rounds: 1 });
    const leaver = seats.find(
      (seat) => seat.id !== host.id && cards.get(seat.id)?.role === 'citizen',
    )!;
    const mark = host.client.mark();
    leaver.client.send({ type: 'leave' });
    await leaver.client.waitClose();
    const phase = await host.client.waitForType(
      'phase',
      (message) =>
        message.phase === 'ready' && message.round === 1 && !message.order?.includes(leaver.id),
      { from: mark },
    );
    expect(phase.order?.length).toBe(3);
    expect(phase.order).not.toContain(leaver.id);

    const remaining = seats.filter((seat) => seat.id !== leaver.id);
    for (const seat of remaining) seat.client.send({ type: 'ready' });
    const clue = await host.client.waitForType(
      'phase',
      (message) => message.phase === 'clue' && message.round === 1,
    );
    expect(clue.order?.length).toBe(3);
    expect(clue.order).not.toContain(leaver.id);
  });

  it('leaves safely mid-clue and is excluded from future rounds', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const host = seats[0]!;
    const { cards } = await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 2,
    });
    const leaver = seats.find(
      (seat) => seat.id !== host.id && cards.get(seat.id)?.role === 'citizen',
    )!;
    const cluePhase = await allReady(seats, host, 1);
    expect(cluePhase.order).toContain(leaver.id);
    const mark = host.client.mark();
    leaver.client.send({ type: 'leave' });
    await leaver.client.waitClose();
    const updatedClue = await host.client.waitForType(
      'phase',
      (message) =>
        message.phase === 'clue' && message.round === 1 && !message.order?.includes(leaver.id),
      { from: mark },
    );
    expect(updatedClue.order?.length).toBe(3);
    expect(updatedClue.speakerId).not.toBe(leaver.id);
    const system = await host.client.waitForType(
      'system',
      (message) => message.text === `${leaver.name} salió de la sala`,
      { from: mark },
    );
    expect(system.text).toContain('salió de la sala');
    const lobby = await host.client.waitForType(
      'lobby',
      (message) => message.players.length === 3 && !message.players.some((p) => p.id === leaver.id),
      { from: mark },
    );
    expect(lobby.players).toHaveLength(3);

    const active = seats.filter((seat) => seat.id !== leaver.id);
    await skipToVote(host.client, 1);
    const target = active.find((seat) => cards.get(seat.id)?.role === 'citizen')!;
    expect(target).toBeDefined();
    await voteOut(host.client, active, target.id, 1);
    const result = await host.client.waitForType(
      'result',
      (message) => message.round === 1,
    );
    expect(result.scores[leaver.id]).toBeUndefined();
    expect(result.gains[leaver.id]).toBeUndefined();

    host.client.send({ type: 'nextRound' });
    for (const seat of active) {
      await seat.client.waitForType('card', (card) => card.round === 2);
    }
    expect(
      leaver.client.messages.filter((message) => message.type === 'card' && message.round === 2),
    ).toHaveLength(0);
    const round2 = await host.client.waitForType(
      'phase',
      (message) => message.phase === 'ready' && message.round === 2,
    );
    expect(round2.order?.length).toBe(3);
    expect(round2.order).not.toContain(leaver.id);
  });

  it('clears votes for a player who leaves mid-vote and resolves without waiting for them', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
    const host = seats[0]!;
    const { cards } = await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    const leaver = seats.find(
      (seat) => seat.id !== host.id && cards.get(seat.id)?.role === 'citizen',
    )!;
    await allReady(seats, host, 1);
    await skipToVote(host.client, 1);
    const active = seats.filter((seat) => seat.id !== leaver.id);
    const firstActive = active.find((seat) => seat.id !== host.id) ?? host;

    const beforeLeave = host.client.mark();
    firstActive.client.send({ type: 'vote', target: leaver.id });
    await host.client.waitForType(
      'vote',
      (message) => message.voterId === firstActive.id,
      { from: beforeLeave },
    );
    leaver.client.send({ type: 'leave' });
    await leaver.client.waitClose();
    const updatedVote = await host.client.waitForType(
      'phase',
      (message) =>
        message.phase === 'vote' && message.round === 1 && !message.order?.includes(leaver.id),
      { from: beforeLeave },
    );
    expect(updatedVote.order?.length).toBe(3);
    expect(updatedVote.votedIds ?? []).not.toContain(firstActive.id);

    const target = active.find((seat) => cards.get(seat.id)?.role === 'citizen')!;
    expect(target).toBeDefined();
    await voteOut(host.client, active, target.id, 1);
    const result = await host.client.waitForType(
      'result',
      (message) => message.round === 1,
    );
    expect(result.round).toBe(1);
  });

  it('a caught impostor who leaves during the last chance gets no guess and citizens win', async () => {
    let found: {
      seats: Seat[];
      host: Seat;
      impostor: Seat;
    } | null = null;
    for (let attempt = 0; attempt < 12 && found === null; attempt++) {
      const code = await createRoomCode();
      const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla', 'Dani']);
      const host = seats[0]!;
      const startedRoom = await startGame(code, seats, {
        mode: 'classic',
        categories: ['comida'],
        impostors: 1,
        hint: true,
        rounds: 1,
      });
      const impostor = seats.find(
        (seat) => seat.id !== host.id && startedRoom.cards.get(seat.id)?.role === 'impostor',
      );
      if (impostor !== undefined) {
        found = { seats, host, impostor };
      }
    }
    expect(found).not.toBeNull();
    const { host, impostor, seats } = found!;
    await allReady(seats, host, 1);
    await skipToVote(host.client, 1);
    await voteOut(host.client, seats, impostor.id, 1);
    await host.client.waitForType('phase', (phase) => phase.phase === 'lastChance');
    const mark = host.client.mark();
    impostor.client.send({ type: 'leave' });
    await impostor.client.waitClose();
    const result = await host.client.waitForType('result', () => true, { from: mark });
    expect(result.citizensWin).toBe(true);
    expect(result.escapeGuessed).toBe(false);
    expect(result.gains[impostor.id]).toBeUndefined();
    expect(result.scores[impostor.id]).toBeUndefined();
    for (const seat of seats) {
      if (seat.id === impostor.id) continue;
      expect(result.scores[seat.id]).toBe(1);
    }
  });

  it('ends the round safely when a citizen walkout causes parity before any vote', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const host = seats[0]!;
    const { cards } = await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    const leaver = seats.find(
      (seat) => seat.id !== host.id && cards.get(seat.id)?.role === 'citizen',
    )!;
    expect(leaver).toBeDefined();
    const mark = host.client.mark();
    leaver.client.send({ type: 'leave' });
    await leaver.client.waitClose();
    const result = await host.client.waitForType('result', () => true, { from: mark });
    expect(result.citizensWin).toBe(false);
    expect(result.escapeGuessed).toBe(false);
    expect(result.gains[leaver.id]).toBeUndefined();
    expect(result.scores[leaver.id]).toBeUndefined();
    const impostor = seats.find((seat) => cards.get(seat.id)?.role === 'impostor')!;
    expect(result.scores[impostor.id]).toBe(1);
  });

  it('ends the round safely when the only impostor walks out before a vote', async () => {
    let found: { seats: Seat[]; host: Seat; leaver: Seat } | null = null;
    for (let attempt = 0; attempt < 20 && found === null; attempt++) {
      const code = await createRoomCode();
      const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
      const host = seats[0]!;
      const { cards } = await startGame(code, seats, {
        mode: 'classic',
        categories: ['comida'],
        impostors: 1,
        hint: true,
        rounds: 1,
      });
      const leaver = seats.find(
        (seat) => seat.id !== host.id && cards.get(seat.id)?.role === 'impostor',
      );
      if (leaver !== undefined) found = { seats, host, leaver };
    }
    expect(found).not.toBeNull();
    const { host, leaver, seats } = found!;
    const mark = host.client.mark();
    leaver.client.send({ type: 'leave' });
    await leaver.client.waitClose();
    const result = await host.client.waitForType('result', () => true, { from: mark });
    expect(result.citizensWin).toBe(true);
    expect(result.gains[leaver.id]).toBeUndefined();
    expect(result.scores[leaver.id]).toBeUndefined();
    for (const seat of seats) {
      if (seat.id === leaver.id) continue;
      expect(result.scores[seat.id]).toBe(1);
    }
  });

  it('closing the host room broadcasts roomClosed, closes every socket and deletes the room', async () => {
    const code = await createRoomCode();
    const [ana, beto, carla] = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const host = ana!;
    const betoMark = beto!.client.mark();
    const carlaMark = carla!.client.mark();
    host.client.send({ type: 'leave' });
    const hostClosed = await host.client.waitClose();
    expect(hostClosed.code).toBe(1000);
    for (const [seat, mark] of [
      [beto!, betoMark],
      [carla!, carlaMark],
    ] as const) {
      const closed = await seat.client.waitForType('roomClosed', () => true, { from: mark });
      expect(closed).toEqual({
        type: 'roomClosed',
        reason: 'host_left',
        message: 'El anfitrión cerró la sala.',
      });
      const socketClosed = await seat.client.waitClose();
      expect(socketClosed.code).toBe(1000);
    }
    const info = await SELF.fetch(`https://impostor.test/api/rooms/${code}`);
    expect(info.status).toBe(404);
    const upgrade = await openSocketRaw(code);
    expect(upgrade.status).toBe(404);
  });

  it('an unexpected socket close marks disconnected, keeps a grace and restores on reconnect', async () => {
    const code = await createRoomCode();
    const [ana, beto, carla] = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    expect(carla).toBeDefined();
    const host = ana!;
    const mark = host.client.mark();
    beto!.client.close();
    const disconnected = await host.client.waitForType(
      'system',
      (message) => message.text === 'Beto se desconectó',
      { from: mark },
    );
    expect(disconnected.text).toBe('Beto se desconectó');
    const offlineLobby = await host.client.waitForType(
      'lobby',
      (message) => message.players.find((player) => player.id === beto!.id)?.connected === false,
      { from: mark },
    );
    expect(offlineLobby.players).toHaveLength(3);
    expect(offlineLobby.hostId).toBe(host.id);

    const back = await openSocket(code);
    const backMark = host.client.mark();
    back.send({ type: 'join', name: 'Beto', token: beto!.token });
    const joined = await back.waitForType('joined');
    expect(joined.playerId).toBe(beto!.id);
    expect(joined.token).toBe(beto!.token);
    expect(joined.hostId).toBe(host.id);
    const backLobby = await host.client.waitForType(
      'lobby',
      (message) => message.players.find((player) => player.id === beto!.id)?.connected === true,
      { from: backMark },
    );
    expect(backLobby.players).toHaveLength(3);
    const returned = await host.client.waitForType(
      'system',
      (message) => message.text === 'Beto volvió a la sala',
      { from: backMark },
    );
    expect(returned.text).toBe('Beto volvió a la sala');
    expect(
      host.client.messages
        .slice(mark)
        .some((message) => message.type === 'system' && message.text.includes('salió de la sala')),
    ).toBe(false);
  });

  it('a non-host who does not return within the grace is removed by the alarm', async () => {
    const code = await createRoomCode();
    const [ana, beto, carla] = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const host = ana!;
    expect(carla).toBeDefined();
    const mark = host.client.mark();
    beto!.client.close();
    await host.client.waitForType(
      'lobby',
      (message) => message.players.find((player) => player.id === beto!.id)?.connected === false,
      { from: mark },
    );
    expect(await runRoomAlarm(code)).toBe(true);
    const system = await host.client.waitForType(
      'system',
      (message) => message.text === 'Beto salió de la sala',
      { from: mark },
    );
    expect(system.text).toBe('Beto salió de la sala');
    const lobby = await host.client.waitForType(
      'lobby',
      (message) => message.players.length === 2 && !message.players.some((p) => p.id === beto!.id),
      { from: mark },
    );
    expect(lobby.players.map((player) => player.name)).toEqual(['Ana', 'Carla']);
    const retry = await openSocket(code);
    retry.send({ type: 'join', name: 'Beto', token: beto!.token });
    const error = await retry.waitForType('error');
    expect(error.code).toBe('invalid_token');
  });

  it('a host who does not return within the grace closes the room for everyone (no host transfer)', async () => {
    const code = await createRoomCode();
    const [ana, beto, carla] = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const host = ana!;
    expect(carla).toBeDefined();
    const mark = beto!.client.mark();
    host.client.close();
    const lobby = await beto!.client.waitForType(
      'lobby',
      (message) => message.players.find((player) => player.id === host.id)?.connected === false,
      { from: mark },
    );
    expect(lobby.hostId).toBe(host.id);
    expect(await runRoomAlarm(code)).toBe(true);
    const closed = await beto!.client.waitForType('roomClosed', () => true, { from: mark });
    expect(closed).toEqual({
      type: 'roomClosed',
      reason: 'host_left',
      message: 'El anfitrión cerró la sala.',
    });
    expect((await beto!.client.waitClose()).code).toBe(1000);
    expect((await roomInfo(code)).status).toBe(404);
  });
});

describe('limits and security (S7/S9)', () => {
  it('closes a socket when a message is larger than 4 KB', async () => {
    const code = await createRoomCode();
    const ana = await joinSeat(code, 'Ana');
    ana.client.sendRaw('x'.repeat(4097));
    const closed = await ana.client.waitClose();
    expect(closed.code).toBe(1009);
  });

  it('rate-limits a socket to 20 messages per second', async () => {
    const code = await createRoomCode();
    const ana = await joinSeat(code, 'Ana');
    for (let i = 0; i < 35; i++) {
      ana.client.sendRaw(JSON.stringify({ type: 'paso', i }));
    }
    await ana.client.waitForType(
      'error',
      (message) => message.code === 'rate_limited' && message.message.includes('seguidos'),
    );
    const blocked = ana.client.messages.filter(
      (message) =>
        message.type === 'error' &&
        message.code === 'rate_limited' &&
        message.message.includes('seguidos'),
    );
    expect(blocked.length).toBeGreaterThan(0);
    const unknown = ana.client.messages.filter(
      (message) => message.type === 'error' && message.code === 'unknown_message',
    );
    expect(unknown.length).toBeLessThan(35);
  });

  it('deletes a room after 6 h with no connected player', async () => {
    const code = await createRoomCode();
    const ana = await joinSeat(code, 'Ana');
    expect(await runRoomAlarm(code)).toBe(false);
    ana.client.close();
    let ran = false;
    for (let i = 0; i < 100; i++) {
      ran = await runRoomAlarm(code);
      if (ran) break;
      await sleep(10);
    }
    expect(ran).toBe(true);
    const info = await SELF.fetch(`https://impostor.test/api/rooms/${code}`);
    expect(info.status).toBe(404);
  });

  it('keeps rooms and game state across a Durable Object eviction', async () => {
    const code = await createRoomCode();
    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const host = seats[0]!;
    const { cards } = await startGame(code, seats, {
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    expect(impostorsOf(seats, cards).length).toBe(1);
    await allReady(seats, host, 1);
    await evictRoom(code);
    const mark = host.client.mark();
    host.client.send({ type: 'skip' });
    const skipped = await host.client.waitForType(
      'phase',
      (phase) => phase.round === 1 && (phase.phase === 'clue' || phase.phase === 'vote'),
      { from: mark },
    );
    expect(skipped.round).toBe(1);
    if (skipped.phase === 'clue') {
      await skipToVote(host.client, 1);
    }
    const impostor = impostorsOf(seats, cards)[0]!;
    const active = seats;
    const voteMark = host.client.mark();
    sendVotesToEliminate(active, impostor.id);
    const eliminated = await host.client.waitForType('eliminated', () => true, { from: voteMark });
    expect(eliminated.playerId).toBe(impostor.id);
  });
});

