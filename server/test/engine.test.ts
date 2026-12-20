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
  type RoundResult,
} from '../src/engine/game';

interface SettingsOptions {
  players?: number;
  mode?: GameMode;
  impostors?: number;
  hints?: boolean;
  categories?: string[];
  rounds?: number;
}

function makeSettings(options: SettingsOptions = {}): GameSettings {
  return new GameSettings({
    players: Array.from({ length: options.players ?? 6 }, (_, i) => `P${i}`),
    categoryIds: options.categories ?? ['comida'],
    mode: options.mode ?? 'classic',
    impostorCount: options.impostors ?? 1,
    hintsOn: options.hints ?? true,
    rounds: options.rounds ?? DEFAULT_ROUNDS,
  });
}

function catchAll(game: Game): RoundResult {
  let result: RoundResult | null = null;
  for (const impostor of [...game.current!.impostors]) {
    game.eliminate(impostor);
    result = game.finishEscape({ guessed: false });
  }
  return result!;
}

describe('settings (S7/S9)', () => {
  it('impostors always start outnumbered by citizens, capped at 3 (S10)', () => {
    expect(maxImpostorsFor(3)).toBe(1);
    expect(maxImpostorsFor(4)).toBe(1);
    expect(maxImpostorsFor(5)).toBe(2);
    expect(maxImpostorsFor(6)).toBe(2);
    expect(maxImpostorsFor(7)).toBe(3);
    expect(maxImpostorsFor(20)).toBe(3);
    for (let players = MIN_PLAYERS; players <= MAX_PLAYERS; players++) {
      const max = maxImpostorsFor(players);
      expect(max, `${players} players`).toBeLessThan(players - max);
    }
  });

  it('impostor count is clamped to 1..max', () => {
    expect(makeSettings({ players: 3, impostors: 3 }).impostorCount).toBe(1);
    expect(makeSettings({ players: 8, impostors: 0 }).impostorCount).toBe(1);
  });

  it('accepts 3 to 20 players and at least one category', () => {
    expect(() => makeSettings({ players: 2 })).toThrow();
    expect(() => makeSettings({ players: 21 })).toThrow();
    expect(() => makeSettings({ categories: [] })).toThrow();
    expect(() => makeSettings({ categories: ['no_existe'] })).toThrow();
    expect(makeSettings({ players: 20 }).players.length).toBe(20);
    expect(makeSettings().rounds).toBe(5);
  });

  it('only supports the three online modes and clamps initial defaults', () => {
    for (const mode of ['classic', 'incognito', 'chaos'] as const) {
      expect(makeSettings({ mode }).mode).toBe(mode);
    }
    expect(makeSettings().hintsOn).toBe(true);
    expect(makeSettings().impostorCount).toBe(1);
  });
});

describe('dealing', () => {
  it('classic with hints: impostors get the hint, citizens the word', () => {
    const game = new Game(makeSettings({ players: 6, impostors: 2 }), {
      rng: seededRandom(1),
    });
    const round = game.startRound();
    expect(round.impostors.size).toBe(2);
    expect(round.category.name).toBe('Comida');
    for (let i = 0; i < 6; i++) {
      const card = round.cardFor(i);
      if (round.impostors.has(i)) {
        expect(card.isImpostor).toBe(true);
        expect(card.showsImpostorLabel).toBe(true);
        expect(card.text).toBe(round.word.hint);
        expect(normalizeWord(card.text!)).not.toContain(normalizeWord(round.word.word));
      } else {
        expect(card.isImpostor).toBe(false);
        expect(card.text).toBe(round.word.word);
      }
      expect(card.categoryName).toBe('Comida');
    }
  });

  it('classic without hints: the impostor gets no word', () => {
    const round = new Game(makeSettings({ hints: false }), {
      rng: seededRandom(2),
    }).startRound();
    const impostor = [...round.impostors][0]!;
    expect(round.cardFor(impostor).text).toBeNull();
    expect(round.cardFor(impostor).showsImpostorLabel).toBe(true);
  });

  it('incognito: the impostor gets a different word of the same category and no label', () => {
    const round = new Game(makeSettings({ mode: 'incognito' }), {
      rng: seededRandom(3),
    }).startRound();
    const impostor = [...round.impostors][0]!;
    const card = round.cardFor(impostor);
    expect(card.isImpostor).toBe(true);
    expect(card.showsImpostorLabel).toBe(false);
    expect(card.text).not.toBe(round.word.word);
    expect(card.categoryName).toBe('Comida');
    expect(catalogByIds(['comida'])[0]!.words.map((word) => word.word)).toContain(card.text);
    const citizen = [...Array(6).keys()].find((i) => !round.impostors.has(i))!;
    expect(round.cardFor(citizen).text).toBe(round.word.word);
  });

  it('chaos: impostor count varies per round within 1..max', () => {
    const counts = new Set<number>();
    for (let seed = 0; seed < 40; seed++) {
      const round = new Game(
        makeSettings({ players: 10, mode: 'chaos' }),
        { rng: seededRandom(seed) },
      ).startRound();
      expect(round.impostors.size).toBeGreaterThanOrEqual(1);
      expect(round.impostors.size).toBeLessThanOrEqual(maxImpostorsFor(10));
      counts.add(round.impostors.size);
    }
    expect(counts.size).toBeGreaterThan(1);
  });

  it('chaos count never exceeds the clamp for small tables', () => {
    for (let players = 3; players <= 8; players++) {
      for (let seed = 0; seed < 20; seed++) {
        const round = new Game(
          makeSettings({ players, mode: 'chaos' }),
          { rng: seededRandom(seed) },
        ).startRound();
        expect(round.impostors.size).toBeGreaterThanOrEqual(1);
        expect(round.impostors.size).toBeLessThanOrEqual(maxImpostorsFor(players));
      }
    }
  });

  it('speaking order is a shuffled permutation of all players', () => {
    const round = new Game(makeSettings({ players: 8 }), {
      rng: seededRandom(4),
    }).startRound();
    expect(new Set(round.speakingOrder).size).toBe(8);
    expect([...round.speakingOrder].sort((a, b) => a - b)).toEqual([
      0, 1, 2, 3, 4, 5, 6, 7,
    ]);
  });

  it('same seed deals the same word, impostors and order', () => {
    const first = new Game(makeSettings({ players: 6, impostors: 2 }), {
      rng: seededRandom(99),
    }).startRound();
    const second = new Game(makeSettings({ players: 6, impostors: 2 }), {
      rng: seededRandom(99),
    }).startRound();
    expect(second.word.word).toBe(first.word.word);
    expect([...second.impostors].sort((a, b) => a - b)).toEqual(
      [...first.impostors].sort((a, b) => a - b),
    );
    expect(second.speakingOrder).toEqual(first.speakingOrder);
  });
});

describe('words', () => {
  it('no word repeats within a game and recent words are avoided', () => {
    const comida = catalogByIds(['comida'])[0]!.words;
    const recent = comida
      .slice(0, comida.length - 5)
      .map((word) => normalizeWord(word.word));
    const game = new Game(makeSettings(), {
      rng: seededRandom(5),
      recentWords: recent,
    });
    const seen = new Set<string>();
    for (let round = 0; round < 5; round++) {
      const dealt = game.startRound();
      expect(seen.has(dealt.word.word)).toBe(false);
      seen.add(dealt.word.word);
      expect(recent).not.toContain(normalizeWord(dealt.word.word));
      catchAll(game);
    }
    expect(game.usedWords.length).toBe(5);
  });

  it('when every word is recent it still deals a word', () => {
    const all = catalogByIds(['comida'])[0]!.words.map((word) =>
      normalizeWord(word.word),
    );
    const round = new Game(makeSettings(), {
      rng: seededRandom(6),
      recentWords: all,
    }).startRound();
    expect(round.word.word.length).toBeGreaterThan(0);
  });
});

describe('elimination (S10/S16)', () => {
  it('voting out a citizen keeps the same word while impostors are outnumbered', () => {
    const game = new Game(makeSettings({ players: 6 }), { rng: seededRandom(7) });
    const round = game.startRound();
    const citizen = [...Array(6).keys()].find((i) => !round.impostors.has(i))!;
    expect(game.eliminate(citizen)).toBe('continues');
    expect(round.result).toBeNull();
    expect(round.eliminated).toEqual([citizen]);
    expect(round.activeOrder).not.toContain(citizen);
    expect(round.activeOrder.length).toBe(5);
    expect(game.scores.every((score) => score === 0)).toBe(true);
  });

  it('impostors win as soon as they reach parity with the citizens', () => {
    const game = new Game(makeSettings({ players: 4 }), { rng: seededRandom(8) });
    const round = game.startRound();
    const impostor = [...round.impostors][0]!;
    const citizens = [...Array(4).keys()].filter((i) => i !== impostor);
    expect(game.eliminate(citizens[0]!)).toBe('continues');
    expect(game.eliminate(citizens[1]!)).toBe('impostorsWin');
    const result = round.result!;
    expect(result.citizensWin).toBe(false);
    expect(result.escapeGuessed).toBe(false);
    expect(result.eliminated).toEqual([citizens[0], citizens[1]]);
    for (let i = 0; i < 4; i++) {
      expect(game.scores[i], `P${i}`).toBe(i === impostor ? 1 : 0);
    }
  });

  it('every caught impostor gets a last chance; a miss keeps the round going (S16)', () => {
    const game = new Game(makeSettings({ players: 6, impostors: 2 }), {
      rng: seededRandom(9),
    });
    const round = game.startRound();
    const impostors = [...round.impostors];
    expect(game.eliminate(impostors[0]!)).toBe('impostorCaught');
    expect(() => game.eliminate(impostors[1]!)).toThrow();
    expect(game.finishEscape({ guessed: false })).toBeNull();
    expect(round.result).toBeNull();
    expect(game.eliminate(impostors[1]!)).toBe('impostorCaught');
    expect(game.finishEscape({ guessed: false })!.citizensWin).toBe(true);
  });

  it('the first caught impostor guessing the word wins for every impostor (S16)', () => {
    const game = new Game(makeSettings({ players: 6, impostors: 2 }), {
      rng: seededRandom(15),
    });
    const round = game.startRound();
    const impostors = [...round.impostors];
    game.eliminate(impostors[0]!);
    const result = game.finishEscape({ guessed: true })!;
    expect(result.citizensWin).toBe(false);
    expect(result.escapeGuessed).toBe(true);
    expect(result.eliminated).toEqual([impostors[0]]);
    for (let i = 0; i < 6; i++) {
      expect(game.scores[i], `P${i}`).toBe(round.impostors.has(i) ? 1 : 0);
    }
  });

  it('citizens win when every impostor is out and the last guess fails; the whole team scores', () => {
    const game = new Game(makeSettings({ players: 6, impostors: 2 }), {
      rng: seededRandom(10),
    });
    const round = game.startRound();
    const citizen = [...Array(6).keys()].find((i) => !round.impostors.has(i))!;
    game.eliminate(citizen);
    const result = catchAll(game);
    expect(result.citizensWin).toBe(true);
    for (let i = 0; i < 6; i++) {
      expect(game.scores[i], `P${i}`).toBe(round.impostors.has(i) ? 0 : 1);
    }
  });

  it('a correct last guess gives the round to every impostor, eliminated ones included', () => {
    const game = new Game(makeSettings({ players: 6, impostors: 2 }), {
      rng: seededRandom(11),
    });
    const round = game.startRound();
    const impostors = [...round.impostors];
    game.eliminate(impostors[0]!);
    expect(game.finishEscape({ guessed: false })).toBeNull();
    game.eliminate(impostors[1]!);
    const result = game.finishEscape({ guessed: true })!;
    expect(result.citizensWin).toBe(false);
    expect(result.escapeGuessed).toBe(true);
    for (let i = 0; i < 6; i++) {
      expect(game.scores[i], `P${i}`).toBe(round.impostors.has(i) ? 1 : 0);
    }
  });

  it('invalid votes are rejected without changing the round', () => {
    const game = new Game(makeSettings({ players: 6 }), { rng: seededRandom(12) });
    const round = game.startRound();
    const citizen = [...Array(6).keys()].find((i) => !round.impostors.has(i))!;
    game.eliminate(citizen);
    expect(() => game.eliminate(citizen)).toThrow();
    expect(() => game.finishEscape({ guessed: false })).toThrow();
    expect(round.eliminated).toEqual([citizen]);
    game.eliminate([...round.impostors][0]!);
    expect(() => game.eliminate(citizen)).toThrow();
    expect(() => game.startRound()).toThrow();
    game.finishEscape({ guessed: false });
    expect(() => game.finishEscape({ guessed: false })).toThrow();
  });

  it('the round of a caught impostor does not continue after a wrong last guess if nobody evil is left', () => {
    const game = new Game(makeSettings({ players: 4 }), { rng: seededRandom(16) });
    const round = game.startRound();
    const impostor = [...round.impostors][0]!;
    expect(game.eliminate(impostor)).toBe('impostorCaught');
    expect(game.finishEscape({ guessed: false })!.citizensWin).toBe(true);
    expect(round.result!.eliminated).toEqual([impostor]);
  });

  it('the game ends after the configured rounds', () => {
    const game = new Game(makeSettings(), { rng: seededRandom(13) });
    for (let round = 1; round <= 5; round++) {
      expect(game.isOver).toBe(false);
      expect(game.startRound().number).toBe(round);
      catchAll(game);
    }
    expect(game.isOver).toBe(true);
    expect(() => game.startRound()).toThrow();
  });
});

describe('draw (S12)', () => {
  it('nobody is impostor three rounds in a row, but twice in a row is still possible', () => {
    let twiceInARow = 0;
    const everImpostor = new Set<number>();
    for (let seed = 0; seed < 200; seed++) {
      const game = new Game(makeSettings({ players: 3, rounds: 8 }), {
        rng: seededRandom(seed),
      });
      const history: Array<Set<number>> = [];
      for (let round = 0; round < 8; round++) {
        history.push(new Set(game.startRound().impostors));
        catchAll(game);
      }
      for (let round = 2; round < history.length; round++) {
        const streak = [...history[round]!].filter(
          (seat) =>
            history[round - 1]!.has(seat) && history[round - 2]!.has(seat),
        );
        expect(streak, `seed ${seed} round ${round + 1}`).toEqual([]);
      }
      for (let round = 1; round < history.length; round++) {
        if ([...history[round]!].some((seat) => history[round - 1]!.has(seat))) {
          twiceInARow += 1;
        }
      }
      for (const seat of history.flatMap((set) => [...set])) everImpostor.add(seat);
    }
    expect(twiceInARow).toBeGreaterThan(0);
    expect([...everImpostor].sort((a, b) => a - b)).toEqual([0, 1, 2]);
  });

  it('the rule also holds in Caos with several impostors', () => {
    for (let seed = 0; seed < 80; seed++) {
      const game = new Game(
        makeSettings({ players: 7, mode: 'chaos', rounds: 8 }),
        { rng: seededRandom(seed) },
      );
      const history: Array<Set<number>> = [];
      for (let round = 0; round < 8; round++) {
        history.push(new Set(game.startRound().impostors));
        catchAll(game);
      }
      for (let round = 2; round < history.length; round++) {
        const streak = [...history[round]!].filter(
          (seat) =>
            history[round - 1]!.has(seat) && history[round - 2]!.has(seat),
        );
        expect(streak, `seed ${seed} round ${round + 1}`).toEqual([]);
      }
    }
  });

  it('every player can be the first to speak, impostors included', () => {
    const firstWasImpostor = new Set<boolean>();
    for (let seed = 0; seed < 60; seed++) {
      const round = new Game(makeSettings({ players: 4 }), {
        rng: seededRandom(seed),
      }).startRound();
      firstWasImpostor.add(round.impostors.has(round.speakingOrder[0]!));
    }
    expect(firstWasImpostor.has(true)).toBe(true);
    expect(firstWasImpostor.has(false)).toBe(true);
  });

  it('a round must be resolved before the next one starts', () => {
    const game = new Game(makeSettings(), { rng: seededRandom(14) });
    game.startRound();
    expect(() => game.startRound()).toThrow();
  });
});
