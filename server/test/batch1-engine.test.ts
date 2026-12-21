import { describe, expect, it } from 'vitest';
import { catalogByIds, normalizeWord } from '../src/catalog';
import {
  DEFAULT_ROUNDS,
  Game,
  GameSettings,
  MAX_PLAYERS,
  MIN_PLAYERS,
  maxImpostorsFor,
  seededRandom,
  type GameMode,
} from '../src/engine/game';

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

describe('optional roles settings (S46)', () => {
  it('clamps impostors with Mr. White and keeps citizens strictly ahead of the evil side', () => {
    expect(maxImpostorsFor(4, true)).toBe(0);
    expect(maxImpostorsFor(5, true)).toBe(1);
    expect(maxImpostorsFor(6, true)).toBe(1);
    expect(maxImpostorsFor(7, true)).toBe(2);
    expect(maxImpostorsFor(8, true)).toBe(2);
    expect(maxImpostorsFor(9, true)).toBe(3);
    expect(maxImpostorsFor(20, true)).toBe(3);
    expect(maxImpostorsFor(5)).toBe(2);

    expect(makeSettings({ players: 7, mrWhite: true, impostors: 3 }).impostorCount).toBe(2);
    for (let players = MIN_PLAYERS; players <= MAX_PLAYERS; players++) {
      if (players < 5) {
        expect(() => makeSettings({ players, mrWhite: true })).toThrow(
          /Mr\. White necesita al menos 5 jugadores/,
        );
        expect(() => makeSettings({ players, bufon: true })).toThrow(
          /Bufón necesita al menos 5 jugadores/,
        );
        continue;
      }
      const settings = makeSettings({ players, mrWhite: true, bufon: true, impostors: 3 });
      const evil = settings.impostorCount + 1;
      const citizens = players - evil;
      expect(citizens, `${players} players`).toBeGreaterThan(evil);
    }
  });

  it('keeps chaos impostor count inside the Mr. White clamp', () => {
    for (let seed = 0; seed < 30; seed++) {
      const round = new Game(
        makeSettings({ players: 7, mode: 'chaos', mrWhite: true, bufon: true }),
        { rng: seededRandom(seed) },
      ).startRound();
      expect(round.impostors.size).toBeGreaterThanOrEqual(1);
      expect(round.impostors.size).toBeLessThanOrEqual(maxImpostorsFor(7, true));
    }
  });

  it('accepts the new modes and validates Camaleón only by word count', () => {
    expect(makeSettings({ mode: 'dosPalabras', players: 3 }).mode).toBe('dosPalabras');
    expect(makeSettings({ mode: 'camaleon', players: 3, categories: ['comida'] }).mode).toBe(
      'camaleon',
    );
    expect(() =>
      makeSettings({ mode: 'camaleon', players: 3, categories: [] }),
    ).toThrow();
    for (const category of catalogByIds(['comida', 'cine', 'futbol'])) {
      expect(category.words.length).toBeGreaterThanOrEqual(16);
    }
  });
});

describe('optional roles cards and draw (S46)', () => {
  it('draws Mr. White and Bufón only from non-impostors with private cards', () => {
    const game = new Game(
      makeSettings({ players: 6, mrWhite: true, bufon: true, impostors: 1 }),
      { rng: seededRandom(21) },
    );
    const round = game.startRound();
    expect(round.impostors.size).toBe(1);
    const mrWhite = round.mrWhite!;
    const bufon = round.bufon!;
    expect(mrWhite).not.toBeNull();
    expect(bufon).not.toBeNull();
    expect(mrWhite).not.toBe(bufon);
    expect(round.impostors.has(mrWhite)).toBe(false);
    expect(round.impostors.has(bufon)).toBe(false);

    const mwCard = round.cardFor(mrWhite);
    expect(mwCard.role).toBe('mrWhite');
    expect(mwCard.isImpostor).toBe(false);
    expect(mwCard.showsImpostorLabel).toBe(true);
    expect(mwCard.text).toBeNull();
    expect(mwCard.categoryName).toBeNull();
    expect(mwCard.secondWord).toBeNull();
    expect(mwCard.grid).toBeNull();

    const bfCard = round.cardFor(bufon);
    expect(bfCard.role).toBe('bufon');
    expect(bfCard.isImpostor).toBe(false);
    expect(bfCard.showsImpostorLabel).toBe(false);
    expect(bfCard.text).toBe(round.word.word);
    expect(bfCard.categoryName).toBe('Comida');

    const citizen = [...Array(6).keys()].find(
      (index) => !round.impostors.has(index) && index !== mrWhite && index !== bufon,
    )!;
    const citizenCard = round.cardFor(citizen);
    expect(citizenCard.role).toBe('citizen');
    expect(citizenCard.text).toBe(round.word.word);

    const impostorCard = round.cardFor([...round.impostors][0]!);
    expect(impostorCard.role).toBe('impostor');
    expect(impostorCard.showsImpostorLabel).toBe(true);
    expect(impostorCard.text).toBe(round.word.hint);
  });
});

describe('optional roles outcomes and scoring (S46/S47)', () => {
  it('Bufón voted out wins alone +3 immediately', () => {
    const game = new Game(makeSettings({ players: 5, bufon: true, impostors: 1 }), {
      rng: seededRandom(22),
    });
    const round = game.startRound();
    const bufon = round.bufon!;
    expect(game.eliminate(bufon)).toBe('bufonWins');
    const result = round.result!;
    expect(result.bufonWon).toBe(true);
    expect(result.citizensWin).toBe(false);
    expect(result.eliminated).toEqual([bufon]);
    for (let i = 0; i < 5; i++) {
      expect(game.scores[i], `P${i}`).toBe(i === bufon ? 3 : 0);
    }
    expect(result.gains).toEqual({ [bufon]: 3 });
  });

  it('Mr. White last-chance guess right wins alone +2', () => {
    const game = new Game(makeSettings({ players: 5, mrWhite: true, impostors: 1 }), {
      rng: seededRandom(23),
    });
    const round = game.startRound();
    const mrWhite = round.mrWhite!;
    expect(game.eliminate(mrWhite)).toBe('mrWhiteCaught');
    const result = game.finishEscape({ guessed: true })!;
    expect(result.mrWhiteWon).toBe(true);
    expect(result.citizensWin).toBe(false);
    expect(result.escapeGuessed).toBe(true);
    for (let i = 0; i < 5; i++) {
      expect(game.scores[i], `P${i}`).toBe(i === mrWhite ? 2 : 0);
    }
    expect(result.gains).toEqual({ [mrWhite]: 2 });
  });

  it('Mr. White miss continues while impostors remain; citizens win after every evil is out', () => {
    const game = new Game(makeSettings({ players: 6, mrWhite: true, impostors: 1 }), {
      rng: seededRandom(24),
    });
    const round = game.startRound();
    const mrWhite = round.mrWhite!;
    const impostor = [...round.impostors][0]!;
    expect(game.eliminate(mrWhite)).toBe('mrWhiteCaught');
    expect(game.finishEscape({ guessed: false })).toBeNull();
    expect(round.result).toBeNull();
    expect(game.eliminate(impostor)).toBe('impostorCaught');
    const result = game.finishEscape({ guessed: false })!;
    expect(result.citizensWin).toBe(true);
    for (let i = 0; i < 6; i++) {
      expect(game.scores[i], `P${i}`).toBe(i === mrWhite || i === impostor ? 0 : 1);
    }
  });

  it('Mr. White miss with no impostors left gives citizens the round', () => {
    const game = new Game(makeSettings({ players: 6, mrWhite: true, impostors: 1 }), {
      rng: seededRandom(25),
    });
    const round = game.startRound();
    const mrWhite = round.mrWhite!;
    const impostor = [...round.impostors][0]!;
    expect(game.eliminate(impostor)).toBe('impostorCaught');
    expect(game.finishEscape({ guessed: false })).toBeNull();
    expect(round.result).toBeNull();
    expect(game.eliminate(mrWhite)).toBe('mrWhiteCaught');
    const result = game.finishEscape({ guessed: false })!;
    expect(result.citizensWin).toBe(true);
    for (let i = 0; i < 6; i++) {
      expect(game.scores[i], `P${i}`).toBe(i === mrWhite || i === impostor ? 0 : 1);
    }
  });

  it('impostors win at parity while Mr. White is alive and both score +1', () => {
    const game = new Game(
      makeSettings({ players: 6, mrWhite: true, bufon: true, impostors: 1 }),
      { rng: seededRandom(26) },
    );
    const round = game.startRound();
    const impostor = [...round.impostors][0]!;
    const mrWhite = round.mrWhite!;
    const bufon = round.bufon!;
    const citizens = [...Array(6).keys()].filter(
      (index) =>
        !round.impostors.has(index) && index !== mrWhite && index !== bufon,
    );
    expect(game.eliminate(citizens[0]!)).toBe('continues');
    expect(game.eliminate(citizens[1]!)).toBe('impostorsWin');
    const result = round.result!;
    expect(result.citizensWin).toBe(false);
    expect(result.mrWhiteWon).toBe(false);
    expect(result.bufonWon).toBe(false);
    for (let i = 0; i < 6; i++) {
      expect(game.scores[i], `P${i}`).toBe(
        i === impostor || i === mrWhite ? 1 : 0,
      );
    }
  });

  it('Bufón counts as a citizen for parity while alive', () => {
    const game = new Game(makeSettings({ players: 5, bufon: true, impostors: 1 }), {
      rng: seededRandom(27),
    });
    const round = game.startRound();
    const impostor = [...round.impostors][0]!;
    const bufon = round.bufon!;
    const citizens = [...Array(5).keys()].filter(
      (index) => !round.impostors.has(index) && index !== bufon,
    );
    expect(citizens.length).toBe(3);
    expect(game.eliminate(citizens[0]!)).toBe('continues');
    expect(game.eliminate(citizens[1]!)).toBe('continues');
    expect(game.eliminate(citizens[2]!)).toBe('impostorsWin');
    const result = round.result!;
    expect(result.bufonWon).toBe(false);
    for (let i = 0; i < 5; i++) {
      expect(game.scores[i], `P${i}`).toBe(i === impostor ? 1 : 0);
    }
  });

  it('timeOut gives +1 to each impostor and a surviving Mr. White, Bufón never wins', () => {
    const game = new Game(
      makeSettings({ players: 6, mrWhite: true, bufon: true, impostors: 1 }),
      { rng: seededRandom(28) },
    );
    const round = game.startRound();
    const impostor = [...round.impostors][0]!;
    const mrWhite = round.mrWhite!;
    const result = game.timeOut();
    expect(result.timedOut).toBe(true);
    expect(result.citizensWin).toBe(false);
    expect(result.mrWhiteWon).toBe(false);
    expect(result.bufonWon).toBe(false);
    for (let i = 0; i < 6; i++) {
      expect(game.scores[i], `P${i}`).toBe(
        i === impostor || i === mrWhite ? 1 : 0,
      );
    }
    expect(round.result).toBe(result);
  });

  it('timeOut does not award an already eliminated Mr. White and includes eliminated impostors', () => {
    const game = new Game(makeSettings({ players: 7, mrWhite: true, impostors: 2 }), {
      rng: seededRandom(29),
    });
    const round = game.startRound();
    const [firstImpostor, secondImpostor] = [...round.impostors];
    const mrWhite = round.mrWhite!;
    game.eliminate(mrWhite);
    expect(game.finishEscape({ guessed: false })).toBeNull();
    game.eliminate(firstImpostor!);
    expect(game.finishEscape({ guessed: false })).toBeNull();
    const result = game.timeOut();
    expect(result.timedOut).toBe(true);
    for (let i = 0; i < 7; i++) {
      const expected =
        i === firstImpostor || i === secondImpostor ? 1 : 0;
      expect(game.scores[i], `P${i}`).toBe(expected);
    }
  });
});

describe('Dos palabras (S48)', () => {
  it('deals two distinct words from the same category and keeps the hint out', () => {
    for (let seed = 0; seed < 20; seed++) {
      const game = new Game(
        makeSettings({
          players: 5,
          mode: 'dosPalabras',
          mrWhite: true,
          bufon: true,
          hints: true,
          impostors: 1,
        }),
        { rng: seededRandom(seed) },
      );
      const round = game.startRound();
      expect(round.secondWord).not.toBeNull();
      expect(normalizeWord(round.word.word)).not.toBe(normalizeWord(round.secondWord!.word));
      const categoryWords = new Set(
        round.category.words.map((entry) => normalizeWord(entry.word)),
      );
      expect(categoryWords.has(normalizeWord(round.word.word))).toBe(true);
      expect(categoryWords.has(normalizeWord(round.secondWord!.word))).toBe(true);

      const mrWhite = round.mrWhite!;
      const bufon = round.bufon!;
      const impostor = [...round.impostors][0]!;
      const citizen = [...Array(5).keys()].find(
        (index) => !round.impostors.has(index) && index !== mrWhite && index !== bufon,
      )!;

      const citizenCard = round.cardFor(citizen);
      expect(citizenCard.role).toBe('citizen');
      expect(citizenCard.text).toBe(round.word.word);
      expect(citizenCard.secondWord).toBe(round.secondWord!.word);
      expect(citizenCard.categoryName).toBe('Comida');

      const bufonCard = round.cardFor(bufon);
      expect(bufonCard.role).toBe('bufon');
      expect(bufonCard.text).toBe(round.word.word);
      expect(bufonCard.secondWord).toBe(round.secondWord!.word);

      const impostorCard = round.cardFor(impostor);
      expect(impostorCard.role).toBe('impostor');
      expect(impostorCard.text).toBe(round.impostorWord);
      expect(impostorCard.secondWord).toBeNull();
      expect([round.word.word, round.secondWord!.word]).toContain(impostorCard.text);
      expect(impostorCard.text).not.toBe(round.word.hint);

      const mrCard = round.cardFor(mrWhite);
      expect(mrCard.role).toBe('mrWhite');
      expect(mrCard.text).toBeNull();
      expect(mrCard.secondWord).toBeNull();
      expect(mrCard.categoryName).toBeNull();
    }
  });
});

describe('Camaleón (S49)', () => {
  it('deals a unique 16-word grid from one category and hides the secret from impostor and Mr. White', () => {
    for (let seed = 0; seed < 12; seed++) {
      const game = new Game(
        makeSettings({
          players: 5,
          mode: 'camaleon',
          mrWhite: true,
          bufon: true,
          hints: true,
          impostors: 1,
        }),
        { rng: seededRandom(seed) },
      );
      const round = game.startRound();
      const grid = round.camaleonGrid!;
      expect(grid).not.toBeNull();
      expect(grid.length).toBe(16);
      expect(new Set(grid.map(normalizeWord)).size).toBe(16);
      const categoryWords = new Set(
        round.category.words.map((entry) => normalizeWord(entry.word)),
      );
      for (const word of grid) {
        expect(categoryWords.has(normalizeWord(word))).toBe(true);
      }
      expect(grid.map(normalizeWord)).toContain(normalizeWord(round.word.word));

      const mrWhite = round.mrWhite!;
      const bufon = round.bufon!;
      const impostor = [...round.impostors][0]!;
      const citizen = [...Array(5).keys()].find(
        (index) => !round.impostors.has(index) && index !== mrWhite && index !== bufon,
      )!;

      const citizenCard = round.cardFor(citizen);
      expect(citizenCard.role).toBe('citizen');
      expect(citizenCard.text).toBe(round.word.word);
      expect(citizenCard.grid).toEqual(grid);
      expect(citizenCard.categoryName).toBe(round.category.name);

      const bufonCard = round.cardFor(bufon);
      expect(bufonCard.role).toBe('bufon');
      expect(bufonCard.text).toBe(round.word.word);
      expect(bufonCard.grid).toEqual(grid);

      const impostorCard = round.cardFor(impostor);
      expect(impostorCard.role).toBe('impostor');
      expect(impostorCard.text).toBeNull();
      expect(impostorCard.showsImpostorLabel).toBe(true);
      expect(impostorCard.grid).toEqual(grid);
      expect(impostorCard.categoryName).toBe(round.category.name);

      const mrCard = round.cardFor(mrWhite);
      expect(mrCard.role).toBe('mrWhite');
      expect(mrCard.text).toBeNull();
      expect(mrCard.categoryName).toBeNull();
      expect(mrCard.grid).toEqual(grid);
    }
  });
});
