import { describe, expect, it } from 'vitest';
import { catalogByIds, normalizeWord } from '../src/catalog';
import {
  DEFAULT_ROUNDS,
  Game,
  GameSettings,
  maxImpostorsFor,
  seededRandom,
  type GameMode,
} from '../src/engine/game';
import { QUESTION_BANK, validateQuestions } from '../src/questions';

interface SettingsOptions {
  players?: number;
  mode?: GameMode;
  impostors?: number;
  hints?: boolean;
  categories?: string[];
  rounds?: number;
  mrWhite?: boolean;
  bufon?: boolean;
  contrarreloj?: boolean;
}

function makeSettings(options: SettingsOptions = {}): GameSettings {
  return new GameSettings({
    players: Array.from({ length: options.players ?? 6 }, (_, i) => `P${i}`),
    categoryIds: options.categories ?? ['comida'],
    mode: options.mode ?? 'classic',
    impostorCount: options.impostors ?? 1,
    hintsOn: options.hints ?? true,
    rounds: options.rounds ?? DEFAULT_ROUNDS,
    mrWhite: options.mrWhite ?? false,
    bufon: options.bufon ?? false,
    contrarreloj: options.contrarreloj ?? false,
  });
}

describe('Preguntas question bank and engine (S50)', () => {
  it('ships 80 valid question pairs', () => {
    expect(QUESTION_BANK.length).toBe(80);
    expect(validateQuestions(QUESTION_BANK)).toEqual([]);
    for (const pair of QUESTION_BANK) {
      expect(pair.citizens.endsWith('?'), pair.citizens).toBe(true);
      expect(pair.impostor.endsWith('?'), pair.impostor).toBe(true);
      expect(normalizeWord(pair.citizens)).not.toBe(normalizeWord(pair.impostor));
    }
    expect(new Set(QUESTION_BANK.map((pair) => pair.citizens)).size).toBe(80);
    expect(new Set(QUESTION_BANK.map((pair) => pair.impostor)).size).toBe(80);
    expect(
      new Set(QUESTION_BANK.map((pair) => `${normalizeWord(pair.citizens)}|${normalizeWord(pair.impostor)}`)).size,
    ).toBe(80);
  });

  it('validates broken banks with every rule', () => {
    const valid = QUESTION_BANK[0]!;
    const problems = validateQuestions([
      { citizens: 'sin signo', impostor: 'otra' },
      { citizens: valid.citizens, impostor: valid.citizens },
      valid,
      { ...valid, citizens: `${valid.citizens} ` },
    ]);
    expect(problems.some((problem) => problem.includes('end in'))).toBe(true);
    expect(problems.some((problem) => problem.includes('identical'))).toBe(true);
    expect(problems.some((problem) => problem.includes('Duplicate'))).toBe(true);
  });

  it('picks unused pairs, avoids recent ones and cycles when the pool is exhausted', () => {
    const all = QUESTION_BANK;
    const recent = all.slice(0, all.length - 1).map((pair) => pair.key);
    const game = new Game(makeSettings({ mode: 'preguntas', players: 4, categories: [] }), {
      rng: seededRandom(1),
      recentQuestions: recent,
    });
    const first = game.startRound();
    expect(first.questionPair).not.toBeNull();
    expect(first.questionPair!.key).toBe(all[all.length - 1]!.key);
    expect(game.usedQuestions).toEqual([first.questionPair!.key]);
    game.eliminate([...first.impostors][0]!);
    expect(first.result).not.toBeNull();

    const seen = new Set<string>([first.questionPair!.key]);
    for (let round = 1; round < 5; round++) {
      const next = game.startRound();
      const pair = next.questionPair!;
      expect(seen.has(pair.key), `round ${round + 1}`).toBe(false);
      seen.add(pair.key);
      game.eliminate([...next.impostors][0]!);
      expect(next.result).not.toBeNull();
      expect(next.result!.citizensWin).toBe(true);
    }
  });

  it('allows empty categories only in Preguntas and ignores provided categories', () => {
    expect(() => makeSettings({ mode: 'preguntas', players: 3, categories: [] })).not.toThrow();
    expect(() =>
      makeSettings({ mode: 'preguntas', players: 3, categories: ['no_existe'] }),
    ).not.toThrow();
    expect(makeSettings({ mode: 'preguntas', players: 3, categories: ['cine'] }).categoryIds).toEqual(
      [],
    );
    expect(() => makeSettings({ mode: 'preguntas', players: 2 })).toThrow();
    expect(() => makeSettings({ players: 3, categories: [] })).toThrow();
  });

  it('deals citizens/Bufón the citizens question, impostor the impostor question and no labels', () => {
    const game = new Game(
      makeSettings({ mode: 'preguntas', players: 6, categories: [], mrWhite: true, bufon: true }),
      { rng: seededRandom(2) },
    );
    const round = game.startRound();
    const pair = round.questionPair!;
    const mrWhite = round.mrWhite!;
    const bufon = round.bufon!;
    const impostor = [...round.impostors][0]!;
    expect(round.mode).toBe('preguntas');
    expect(round.word.word).toBe(pair.citizens);
    expect(round.category.name).toBe('');

    const mrCard = round.cardFor(mrWhite);
    expect(mrCard.role).toBe('mrWhite');
    expect(mrCard.question).toBeNull();
    expect(mrCard.text).toBeNull();
    expect(mrCard.categoryName).toBeNull();
    expect(mrCard.showsImpostorLabel).toBe(false);

    const bfCard = round.cardFor(bufon);
    expect(bfCard.role).toBe('bufon');
    expect(bfCard.question).toBe(pair.citizens);
    expect(bfCard.showsImpostorLabel).toBe(false);
    expect(bfCard.categoryName).toBeNull();
    expect(bfCard.text).toBeNull();

    const impCard = round.cardFor(impostor);
    expect(impCard.role).toBe('impostor');
    expect(impCard.question).toBe(pair.impostor);
    expect(impCard.showsImpostorLabel).toBe(false);
    expect(impCard.categoryName).toBeNull();
    expect(impCard.text).toBeNull();

    for (let i = 0; i < 6; i++) {
      if (i === mrWhite || i === bufon || i === impostor) continue;
      const card = round.cardFor(i);
      expect(card.role).toBe('citizen');
      expect(card.question).toBe(pair.citizens);
      expect(card.showsImpostorLabel).toBe(false);
      expect(card.text).toBeNull();
    }
  });

  it('eliminates a caught impostor without last chance; no evil left wins citizens', () => {
    const game = new Game(makeSettings({ mode: 'preguntas', players: 4, categories: [] }), {
      rng: seededRandom(3),
    });
    const round = game.startRound();
    const impostor = [...round.impostors][0]!;
    expect(game.eliminate(impostor)).toBe('citizensWin');
    expect(round.awaitingEscapeGuess).toBe(false);
    const result = round.result!;
    expect(result.citizensWin).toBe(true);
    expect(result.escapeGuessed).toBe(false);
    for (let i = 0; i < 4; i++) {
      expect(game.scores[i], `P${i}`).toBe(i === impostor ? 0 : 1);
    }
  });

  it('caught Mr. White has no last chance and continues with a NEW question pair', () => {
    const game = new Game(
      makeSettings({ mode: 'preguntas', players: 5, categories: [], mrWhite: true }),
      { rng: seededRandom(4) },
    );
    const round = game.startRound();
    const firstPair = round.questionPair!;
    const mrWhite = round.mrWhite!;
    expect(game.eliminate(mrWhite)).toBe('continues');
    expect(round.awaitingEscapeGuess).toBe(false);
    expect(round.result).toBeNull();
    const secondPair = round.questionPair!;
    expect(secondPair.key).not.toBe(firstPair.key);
    expect(round.word.word).toBe(secondPair.citizens);
    expect(game.usedQuestions.length).toBe(2);
    expect(round.cardFor([...round.impostors][0]!).question).toBe(secondPair.impostor);
  });

  it('parity after an innocent is voted out gives impostors the round; otherwise continues with new pair', () => {
    const game = new Game(makeSettings({ mode: 'preguntas', players: 4, categories: [] }), {
      rng: seededRandom(5),
    });
    const round = game.startRound();
    const impostor = [...round.impostors][0]!;
    const citizens = [...Array(4).keys()].filter((i) => i !== impostor);
    const firstPair = round.questionPair!;
    expect(game.eliminate(citizens[0]!)).toBe('continues');
    expect(round.result).toBeNull();
    expect(round.questionPair!.key).not.toBe(firstPair.key);
    expect(game.eliminate(citizens[1]!)).toBe('impostorsWin');
    const result = round.result!;
    expect(result.citizensWin).toBe(false);
    expect(game.scores[impostor]).toBe(1);
    expect(game.scores[citizens[0]!]).toBe(0);
    expect(game.scores[citizens[1]!]).toBe(0);
  });

  it('Bufón caught in Preguntas still wins alone +3', () => {
    const game = new Game(
      makeSettings({ mode: 'preguntas', players: 5, categories: [], bufon: true }),
      { rng: seededRandom(6) },
    );
    const round = game.startRound();
    const bufon = round.bufon!;
    expect(game.eliminate(bufon)).toBe('bufonWins');
    expect(round.result!.bufonWon).toBe(true);
    expect(game.scores[bufon]).toBe(3);
  });

  it('restores a Preguntas snapshot with the current pair and used questions', () => {
    const game = new Game(makeSettings({ mode: 'preguntas', players: 4, categories: [], rounds: 3 }), {
      rng: seededRandom(7),
    });
    const round = game.startRound();
    const pair = round.questionPair!;
    const snapshot = game.snapshot();
    const restored = Game.restore(snapshot, { rng: seededRandom(8) });
    const restoredRound = restored.current!;
    expect(restoredRound.questionPair!.key).toBe(pair.key);
    expect(restoredRound.cardFor([...restoredRound.impostors][0]!).question).toBe(pair.impostor);
    expect(restored.usedQuestions).toEqual([pair.key]);
  });
});

describe('Infiltrado engine (S51)', () => {
  it('validates 4..20 players, categories, and ignores impostor/hint/roles/Contrarreloj settings', () => {
    expect(() => makeSettings({ mode: 'infiltrado', players: 3 })).toThrow();
    expect(() => makeSettings({ mode: 'infiltrado', players: 4, categories: [] })).toThrow();
    expect(() => makeSettings({ mode: 'infiltrado', players: 4, categories: ['no_existe'] })).toThrow();
    const settings = makeSettings({
      mode: 'infiltrado',
      players: 4,
      impostors: 3,
      hints: true,
      mrWhite: true,
      bufon: true,
      contrarreloj: true,
    });
    expect(settings.mode).toBe('infiltrado');
    expect(settings.impostorCount).toBe(0);
    expect(settings.hintsOn).toBe(false);
    expect(settings.mrWhite).toBe(false);
    expect(settings.bufon).toBe(false);
    expect(settings.contrarreloj).toBe(false);
    expect(makeSettings({ mode: 'infiltrado', players: 20 }).mode).toBe('infiltrado');
  });

  it('draws a public Maestro and a different secret Infiltrado, with no impostors', () => {
    const game = new Game(makeSettings({ mode: 'infiltrado', players: 4 }), {
      rng: seededRandom(10),
    });
    const round = game.startRound();
    expect(round.mode).toBe('infiltrado');
    expect(round.impostors.size).toBe(0);
    expect(round.maestro).not.toBeNull();
    expect(round.infiltrado).not.toBeNull();
    expect(round.maestro).not.toBe(round.infiltrado);
    expect(round.mrWhite).toBeNull();
    expect(round.bufon).toBeNull();
    expect(round.roleFor(round.maestro!)).toBe('maestro');
    expect(round.roleFor(round.infiltrado!)).toBe('infiltrado');
    const bystander = [...Array(4).keys()].find(
      (i) => i !== round.maestro && i !== round.infiltrado,
    )!;
    expect(round.roleFor(bystander)).toBe('bystander');

    const maestroCard = round.cardFor(round.maestro!);
    expect(maestroCard.role).toBe('maestro');
    expect(maestroCard.text).toBe(round.word.word);
    expect(maestroCard.categoryName).toBe('Comida');
    expect(maestroCard.isImpostor).toBe(false);
    expect(maestroCard.showsImpostorLabel).toBe(false);
    expect(maestroCard.isMaestro).toBe(true);

    const infiltradoCard = round.cardFor(round.infiltrado!);
    expect(infiltradoCard.role).toBe('infiltrado');
    expect(infiltradoCard.text).toBe(round.word.word);
    expect(infiltradoCard.categoryName).toBe('Comida');
    expect(infiltradoCard.isImpostor).toBe(false);
    expect(infiltradoCard.showsImpostorLabel).toBe(false);
    expect(infiltradoCard.isInfiltrado).toBe(true);

    const bystanderCard = round.cardFor(bystander);
    expect(bystanderCard.role).toBe('bystander');
    expect(bystanderCard.text).toBeNull();
    expect(bystanderCard.categoryName).toBe('Comida');
    expect(bystanderCard.showsImpostorLabel).toBe(false);
  });

  it('scores caught Infiltrado +1 to everyone else, escaped Infiltrado +2 only to them', () => {
    const caughtGame = new Game(makeSettings({ mode: 'infiltrado', players: 4 }), {
      rng: seededRandom(11),
    });
    const caughtRound = caughtGame.startRound();
    const infiltrado = caughtRound.infiltrado!;
    expect(caughtGame.eliminate(infiltrado)).toBe('infiltradoCaught');
    const caughtResult = caughtRound.result!;
    expect(caughtResult.infiltradoCaught).toBe(true);
    expect(caughtResult.citizensWin).toBe(true);
    for (let i = 0; i < 4; i++) {
      expect(caughtGame.scores[i], `P${i}`).toBe(i === infiltrado ? 0 : 1);
    }

    const escapedGame = new Game(makeSettings({ mode: 'infiltrado', players: 4 }), {
      rng: seededRandom(12),
    });
    const escapedRound = escapedGame.startRound();
    const escapedInfiltrado = escapedRound.infiltrado!;
    const bystander = [...Array(4).keys()].find(
      (i) => i !== escapedRound.maestro && i !== escapedRound.infiltrado,
    )!;
    expect(escapedGame.eliminate(bystander)).toBe('infiltradoWon');
    const escapedResult = escapedRound.result!;
    expect(escapedResult.infiltradoWon).toBe(true);
    expect(escapedResult.citizensWin).toBe(false);
    for (let i = 0; i < 4; i++) {
      expect(escapedGame.scores[i], `P${i}`).toBe(i === escapedInfiltrado ? 2 : 0);
    }
  });

  it('rejects voting out the Maestro', () => {
    const game = new Game(makeSettings({ mode: 'infiltrado', players: 4 }), {
      rng: seededRandom(13),
    });
    const round = game.startRound();
    expect(() => game.eliminate(round.maestro!)).toThrow(/Maestro/);
    expect(round.result).toBeNull();
    expect(round.eliminated).toEqual([]);
  });

  it('4:00 timeout ends with no points; leaving Infiltrado ends timeout-like with no points', () => {
    const game = new Game(makeSettings({ mode: 'infiltrado', players: 4 }), {
      rng: seededRandom(14),
    });
    const round = game.startRound();
    const result = game.infiltradoTimeOut();
    expect(result.infiltradoTimedOut).toBe(true);
    expect(result.citizensWin).toBe(false);
    expect(result.gains).toEqual({});
    expect(game.scores.every((score) => score === 0)).toBe(true);

    const leftGame = new Game(makeSettings({ mode: 'infiltrado', players: 4 }), {
      rng: seededRandom(15),
    });
    const leftRound = leftGame.startRound();
    leftGame.markLeft(leftRound.infiltrado!);
    expect(leftRound.result).not.toBeNull();
    expect(leftRound.result!.infiltradoTimedOut).toBe(true);
    expect(leftGame.scores.every((score) => score === 0)).toBe(true);
  });

  it('keeps the round going when the Maestro or a bystander leaves', () => {
    const game = new Game(makeSettings({ mode: 'infiltrado', players: 4 }), {
      rng: seededRandom(16),
    });
    const round = game.startRound();
    const bystander = [...Array(4).keys()].find(
      (i) => i !== round.maestro && i !== round.infiltrado,
    )!;
    game.markLeft(bystander);
    expect(round.result).toBeNull();
    game.markLeft(round.maestro!);
    expect(round.result).toBeNull();
    expect(round.activeOrder).not.toContain(bystander);
    expect(round.activeOrder).not.toContain(round.maestro);
    expect(game.eliminate(round.infiltrado!)).toBe('infiltradoCaught');
    expect(game.scores[bystander]).toBe(0);
    expect(game.scores[round.maestro!]).toBe(0);
    expect(game.scores[round.infiltrado!]).toBe(0);
  });

  it('avoids the previous Maestro when possible and restores Infiltrado state', () => {
    const game = new Game(
      makeSettings({ mode: 'infiltrado', players: 4, rounds: 3 }),
      { rng: seededRandom(17) },
    );
    const first = game.startRound();
    const firstMaestro = first.maestro!;
    game.infiltradoTimeOut();
    const snapshot = game.snapshot();
    const restored = Game.restore(snapshot, { rng: seededRandom(18) });
    const second = restored.startRound();
    expect(second.maestro).not.toBe(firstMaestro);
    expect(second.infiltrado).not.toBe(second.maestro);
    expect(second.roleFor(second.maestro!)).toBe('maestro');
    expect(second.roleFor(second.infiltrado!)).toBe('infiltrado');
    expect(restored.current!.result).toBeNull();
  });
});

describe('Dibujo engine (S52)', () => {
  it('needs 4..20 players and keeps classic cards, roles and Contrarreloj', () => {
    expect(() => makeSettings({ mode: 'dibujo', players: 3 })).toThrow();
    const settings = makeSettings({
      mode: 'dibujo',
      players: 5,
      mrWhite: true,
      bufon: true,
      contrarreloj: true,
    });
    expect(settings.mode).toBe('dibujo');
    expect(settings.mrWhite).toBe(true);
    expect(settings.bufon).toBe(true);
    expect(settings.contrarreloj).toBe(true);
    expect(maxImpostorsFor(5, true)).toBe(1);

    const game = new Game(settings, { rng: seededRandom(20) });
    const round = game.startRound();
    const citizen = [...Array(5).keys()].find(
      (i) => !round.impostors.has(i) && i !== round.mrWhite && i !== round.bufon,
    )!;
    const impostor = [...round.impostors][0]!;
    expect(round.mode).toBe('dibujo');
    expect(round.cardFor(citizen).text).toBe(round.word.word);
    expect(round.cardFor(citizen).categoryName).toBe('Comida');
    expect(round.cardFor(impostor).role).toBe('impostor');
    expect(round.cardFor(impostor).showsImpostorLabel).toBe(true);
    expect(round.cardFor(impostor).text).toBe(round.word.hint);
    expect(round.cardFor(round.mrWhite!).role).toBe('mrWhite');
    expect(round.cardFor(round.bufon!).role).toBe('bufon');
  });

  it('keeps classic outcomes, Bufón +3 and Contrarreloj timeout with dibujo', () => {
    const bufonGame = new Game(makeSettings({ mode: 'dibujo', players: 5, bufon: true }), {
      rng: seededRandom(21),
    });
    const bufonRound = bufonGame.startRound();
    expect(bufonGame.eliminate(bufonRound.bufon!)).toBe('bufonWins');
    expect(bufonGame.scores[bufonRound.bufon!]).toBe(3);

    const timedGame = new Game(makeSettings({ mode: 'dibujo', players: 4, contrarreloj: true }), {
      rng: seededRandom(22),
    });
    const timedRound = timedGame.startRound();
    const result = timedGame.timeOut();
    expect(result.timedOut).toBe(true);
    const impostor = [...timedRound.impostors][0]!;
    expect(timedGame.scores[impostor]).toBe(1);
  });
});
