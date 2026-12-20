import {
  CATALOG,
  catalogByIds,
  normalizeWord,
  type Category,
  type WordEntry,
} from '../catalog';

export const MIN_PLAYERS = 3;
export const MAX_PLAYERS = 20;
export const DEFAULT_ROUNDS = 5;

export type GameMode = 'classic' | 'incognito' | 'chaos';
export type RandomSource = () => number;

export function seededRandom(seed: number): RandomSource {
  let state = seed >>> 0;
  return () => {
    state = (state + 0x6d2b79f5) >>> 0;
    let value = state;
    value = Math.imul(value ^ (value >>> 15), value | 1);
    value ^= value + Math.imul(value ^ (value >>> 7), value | 61);
    return ((value ^ (value >>> 14)) >>> 0) / 4294967296;
  };
}

function randomIndex(rng: RandomSource, maxExclusive: number): number {
  const raw = Math.floor(rng() * maxExclusive);
  return Math.max(0, Math.min(maxExclusive - 1, raw));
}

function shuffled<T>(rng: RandomSource, values: readonly T[]): T[] {
  const result = [...values];
  for (let i = result.length - 1; i > 0; i--) {
    const j = randomIndex(rng, i + 1);
    const current = result[i]!;
    result[i] = result[j]!;
    result[j] = current;
  }
  return result;
}

/** Impostors always start outnumbered by citizens, capped at three. */
export function maxImpostorsFor(players: number): number {
  return Math.max(1, Math.min(3, Math.floor((players - 1) / 2)));
}

export interface GameSettingsInput {
  players: readonly string[];
  categoryIds: readonly string[];
  mode?: GameMode;
  impostorCount?: number;
  hintsOn?: boolean;
  rounds?: number;
}

const MODES: readonly GameMode[] = ['classic', 'incognito', 'chaos'];
const KNOWN_CATEGORIES = new Set(CATALOG.map((category) => category.id));

export class GameSettings {
  readonly players: readonly string[];
  readonly categoryIds: readonly string[];
  readonly mode: GameMode;
  readonly impostorCount: number;
  readonly hintsOn: boolean;
  readonly rounds: number;

  constructor(input: GameSettingsInput) {
    const mode = input.mode ?? 'classic';
    if (!MODES.includes(mode)) throw new Error(`Unsupported mode ${String(mode)}`);
    if (input.players.length < MIN_PLAYERS || input.players.length > MAX_PLAYERS) {
      throw new Error(`${mode} needs between ${MIN_PLAYERS} and ${MAX_PLAYERS} players`);
    }
    if (input.categoryIds.length === 0) {
      throw new Error('Pick at least one category');
    }
    for (const id of input.categoryIds) {
      if (!KNOWN_CATEGORIES.has(id)) throw new Error(`Unknown category ${id}`);
    }
    const rounds = input.rounds ?? DEFAULT_ROUNDS;
    if (!Number.isInteger(rounds) || rounds < 1) {
      throw new Error('Rounds must be a positive integer');
    }
    const maxImpostors = maxImpostorsFor(input.players.length);
    const requestedImpostors = input.impostorCount ?? 1;
    const impostorCount = Math.max(
      1,
      Math.min(maxImpostors, Math.floor(requestedImpostors)),
    );
    this.players = Object.freeze([...input.players]);
    this.categoryIds = Object.freeze([...input.categoryIds]);
    this.mode = mode;
    this.impostorCount = impostorCount;
    this.hintsOn = input.hintsOn ?? true;
    this.rounds = rounds;
  }
}

export interface RoleCard {
  isImpostor: boolean;
  showsImpostorLabel: boolean;
  text: string | null;
  categoryName: string;
}

export class RoundResult {
  readonly eliminated: readonly number[];
  readonly escapeGuessed: boolean;
  readonly citizensWin: boolean;
  readonly impostors: readonly number[];
  readonly gains: Record<number, number>;

  constructor(input: {
    eliminated: readonly number[];
    escapeGuessed: boolean;
    citizensWin: boolean;
    impostors: readonly number[];
    gains: Record<number, number>;
  }) {
    this.eliminated = Object.freeze([...input.eliminated]);
    this.escapeGuessed = input.escapeGuessed;
    this.citizensWin = input.citizensWin;
    this.impostors = Object.freeze([...input.impostors]);
    this.gains = Object.freeze({ ...input.gains });
  }

  get accused(): number {
    const last = this.eliminated[this.eliminated.length - 1];
    if (last === undefined) throw new Error('No one was eliminated');
    return last;
  }

  get accusedWasImpostor(): boolean {
    return this.impostors.includes(this.accused);
  }
}

export interface RoundInput {
  number: number;
  word: WordEntry;
  category: Category;
  impostors: ReadonlySet<number>;
  speakingOrder: readonly number[];
  mode: GameMode;
  hintsOn: boolean;
  fakeWord: string | null;
  left?: ReadonlySet<number>;
}

export class Round {
  readonly number: number;
  readonly word: WordEntry;
  readonly category: Category;
  readonly impostors: ReadonlySet<number>;
  readonly speakingOrder: readonly number[];
  readonly mode: GameMode;
  readonly hintsOn: boolean;
  readonly fakeWord: string | null;
  readonly left: ReadonlySet<number>;
  readonly eliminated: number[] = [];
  awaitingEscapeGuess = false;
  result: RoundResult | null = null;

  constructor(input: RoundInput) {
    this.number = input.number;
    this.word = input.word;
    this.category = input.category;
    this.impostors = new Set(input.impostors);
    this.speakingOrder = Object.freeze([...input.speakingOrder]);
    this.mode = input.mode;
    this.hintsOn = input.hintsOn;
    this.fakeWord = input.fakeWord;
    this.left = input.left ?? new Set<number>();
  }

  get activeOrder(): number[] {
    return this.speakingOrder.filter(
      (index) => !this.eliminated.includes(index) && !this.left.has(index),
    );
  }

  get impostorsLeft(): number {
    return [...this.impostors].filter(
      (index) => !this.eliminated.includes(index) && !this.left.has(index),
    ).length;
  }

  get evilLeft(): number {
    return this.impostorsLeft;
  }

  get citizensLeft(): number {
    return this.speakingOrder.filter(
      (index) =>
        !this.impostors.has(index) &&
        !this.eliminated.includes(index) &&
        !this.left.has(index),
    ).length;
  }

  cardFor(player: number): RoleCard {
    if (!this.impostors.has(player)) {
      return {
        isImpostor: false,
        showsImpostorLabel: false,
        text: this.word.word,
        categoryName: this.category.name,
      };
    }
    if (this.mode === 'incognito') {
      return {
        isImpostor: true,
        showsImpostorLabel: false,
        text: this.fakeWord,
        categoryName: this.category.name,
      };
    }
    return {
      isImpostor: true,
      showsImpostorLabel: true,
      text: this.hintsOn ? this.word.hint : null,
      categoryName: this.category.name,
    };
  }
}

export type VoteOutcome = 'continues' | 'impostorCaught' | 'impostorsWin';

export interface GameOptions {
  rng?: RandomSource;
  recentWords?: Iterable<string>;
  left?: Iterable<number>;
}

export interface SerializedSettings {
  players: string[];
  categoryIds: string[];
  mode: GameMode;
  impostorCount: number;
  hintsOn: boolean;
  rounds: number;
}

export interface SerializedResult {
  eliminated: number[];
  escapeGuessed: boolean;
  citizensWin: boolean;
  impostors: number[];
  gains: Record<string, number>;
}

export interface SerializedRound {
  number: number;
  categoryId: string;
  wordWord: string;
  fakeWord: string | null;
  impostors: number[];
  speakingOrder: number[];
  eliminated: number[];
  awaitingEscapeGuess: boolean;
  result: SerializedResult | null;
}

export interface GameSnapshot {
  settings: SerializedSettings;
  rounds: SerializedRound[];
  scores: number[];
  usedWords: string[];
  left?: number[];
}

export class Game {
  readonly settings: GameSettings;
  readonly rounds: Round[] = [];
  readonly scores: number[];
  readonly usedWords: string[] = [];
  private readonly rng: RandomSource;
  private readonly recent: Set<string>;
  private readonly leftSet: Set<number>;

  constructor(settings: GameSettings, options: GameOptions = {}) {
    this.settings = settings;
    this.rng = options.rng ?? Math.random;
    this.recent = new Set(
      [...(options.recentWords ?? [])].map((word) => normalizeWord(word)),
    );
    this.leftSet = new Set(options.left ?? []);
    this.scores = Array.from({ length: settings.players.length }, () => 0);
  }

  get current(): Round | null {
    return this.rounds.length === 0 ? null : this.rounds[this.rounds.length - 1]!;
  }

  get isOver(): boolean {
    return (
      this.rounds.length >= this.settings.rounds &&
      this.current !== null &&
      this.current.result !== null
    );
  }

  startRound(): Round {
    if (this.isOver) throw new Error('The game is over');
    if (this.current !== null && this.current.result === null) {
      throw new Error('Resolve the current round first');
    }
    const playerCount = this.settings.players.length;
    const activeIndices = Array.from({ length: playerCount }, (_, index) => index).filter(
      (index) => !this.leftSet.has(index),
    );
    const activeCount = activeIndices.length;
    if (activeCount === 0) throw new Error('No players left in the game');
    const maxImpostors = maxImpostorsFor(activeCount);
    const count =
      this.settings.mode === 'chaos'
        ? 1 + randomIndex(this.rng, Math.max(1, maxImpostors))
        : Math.min(this.settings.impostorCount, maxImpostors, activeCount);

    let blocked = new Set<number>();
    if (this.rounds.length >= 2) {
      const last = this.rounds[this.rounds.length - 1]!;
      const previous = this.rounds[this.rounds.length - 2]!;
      blocked = new Set(
        [...last.impostors].filter((index) => previous.impostors.has(index)),
      );
    }
    const eligible = activeIndices.filter((index) => !blocked.has(index));
    const seats = shuffled(
      this.rng,
      eligible.length >= count ? eligible : activeIndices,
    );
    const impostors = new Set(seats.slice(0, count));
    const speakingOrder = shuffled(this.rng, activeIndices);
    const picked = this.pickWord();
    let fakeWord: string | null = null;
    if (this.settings.mode === 'incognito') {
      const others = picked.category.words.filter(
        (entry) => entry.word !== picked.word.word,
      );
      if (others.length > 0) {
        fakeWord = others[randomIndex(this.rng, others.length)]!.word;
      }
    }
    this.usedWords.push(picked.word.word);
    const round = new Round({
      number: this.rounds.length + 1,
      word: picked.word,
      category: picked.category,
      impostors,
      speakingOrder,
      mode: this.settings.mode,
      hintsOn: this.settings.hintsOn,
      fakeWord,
      left: this.leftSet,
    });
    this.rounds.push(round);
    return round;
  }

  /** Permanently removes a player from this and future rounds (S42). */
  markLeft(player: number): void {
    if (
      !Number.isInteger(player) ||
      player < 0 ||
      player >= this.settings.players.length
    ) {
      throw new Error(`Unknown player ${player}`);
    }
    if (this.leftSet.has(player)) return;
    this.leftSet.add(player);
    const round = this.current;
    if (round === null || round.result !== null) return;
    if (round.awaitingEscapeGuess) {
      const accused = round.eliminated[round.eliminated.length - 1];
      if (accused === player) {
        round.awaitingEscapeGuess = false;
        if (round.impostorsLeft === 0) {
          this.finish(round, 'citizens', false);
        }
      }
      return;
    }
    if (round.impostorsLeft === 0) {
      this.finish(round, 'citizens', false);
      return;
    }
    if (round.impostorsLeft >= round.citizensLeft) {
      this.finish(round, 'impostors', false);
    }
  }

  eliminate(player: number): VoteOutcome {
    const round = this.current;
    if (round === null || round.result !== null || round.awaitingEscapeGuess) {
      throw new Error('No vote is open');
    }
    if (
      !Number.isInteger(player) ||
      player < 0 ||
      player >= this.settings.players.length ||
      round.eliminated.includes(player) ||
      this.leftSet.has(player)
    ) {
      throw new Error(`Player ${player} cannot be voted out`);
    }
    round.eliminated.push(player);
    if (round.impostors.has(player)) {
      round.awaitingEscapeGuess = true;
      return 'impostorCaught';
    }
    if (round.impostorsLeft >= round.citizensLeft) {
      this.finish(round, 'impostors', false);
      return 'impostorsWin';
    }
    return 'continues';
  }

  finishEscape(input: { guessed: boolean }): RoundResult | null {
    const round = this.current;
    if (round === null || !round.awaitingEscapeGuess) {
      throw new Error('No last-chance guess is pending');
    }
    round.awaitingEscapeGuess = false;
    if (input.guessed) {
      return this.finish(round, 'impostors', true);
    }
    if (round.impostorsLeft === 0) {
      return this.finish(round, 'citizens', false);
    }
    return null;
  }

  snapshot(): GameSnapshot {
    return {
      settings: {
        players: [...this.settings.players],
        categoryIds: [...this.settings.categoryIds],
        mode: this.settings.mode,
        impostorCount: this.settings.impostorCount,
        hintsOn: this.settings.hintsOn,
        rounds: this.settings.rounds,
      },
      rounds: this.rounds.map((round) => ({
        number: round.number,
        categoryId: round.category.id,
        wordWord: round.word.word,
        fakeWord: round.fakeWord,
        impostors: [...round.impostors],
        speakingOrder: [...round.speakingOrder],
        eliminated: [...round.eliminated],
        awaitingEscapeGuess: round.awaitingEscapeGuess,
        result:
          round.result === null
            ? null
            : {
                eliminated: [...round.result.eliminated],
                escapeGuessed: round.result.escapeGuessed,
                citizensWin: round.result.citizensWin,
                impostors: [...round.result.impostors],
                gains: Object.fromEntries(
                  Object.entries(round.result.gains).map(([key, value]) => [
                    String(key),
                    value,
                  ]),
                ),
              },
      })),
      scores: [...this.scores],
      usedWords: [...this.usedWords],
      left: [...this.leftSet],
    };
  }

  static restore(snapshot: GameSnapshot, options: GameOptions = {}): Game {
    const settings = new GameSettings({ ...snapshot.settings });
    const left = new Set(snapshot.left ?? []);
    const game = new Game(settings, { ...options, left });
    for (let i = 0; i < game.scores.length; i++) {
      game.scores[i] = snapshot.scores[i] ?? 0;
    }
    game.usedWords.push(...snapshot.usedWords);
    for (const serialized of snapshot.rounds) {
      const category = CATALOG.find((candidate) => candidate.id === serialized.categoryId);
      const word = category?.words.find((entry) => entry.word === serialized.wordWord);
      if (!category || !word) {
        throw new Error(
          `Cannot restore round ${serialized.number}: word ${serialized.wordWord} not in catalog`,
        );
      }
      const round = new Round({
        number: serialized.number,
        word,
        category,
        impostors: new Set(serialized.impostors),
        speakingOrder: serialized.speakingOrder,
        mode: settings.mode,
        hintsOn: settings.hintsOn,
        fakeWord: serialized.fakeWord,
        left: game.leftSet,
      });
      round.eliminated.push(...serialized.eliminated);
      round.awaitingEscapeGuess = serialized.awaitingEscapeGuess;
      if (serialized.result) {
        const gains: Record<number, number> = {};
        for (const [key, value] of Object.entries(serialized.result.gains)) {
          gains[Number(key)] = value;
        }
        round.result = new RoundResult({
          eliminated: serialized.result.eliminated,
          escapeGuessed: serialized.result.escapeGuessed,
          citizensWin: serialized.result.citizensWin,
          impostors: serialized.result.impostors,
          gains,
        });
      }
      game.rounds.push(round);
    }
    return game;
  }

  private finish(
    round: Round,
    winner: 'citizens' | 'impostors',
    escapeGuessed: boolean,
  ): RoundResult {
    const gains: Record<number, number> = {};
    const award = (player: number, points: number): void => {
      this.scores[player] = (this.scores[player] ?? 0) + points;
      gains[player] = (gains[player] ?? 0) + points;
    };
    if (winner === 'citizens') {
      for (let i = 0; i < this.settings.players.length; i++) {
        if (!round.impostors.has(i) && !this.leftSet.has(i)) award(i, 1);
      }
    } else {
      for (const impostor of round.impostors) {
        if (!this.leftSet.has(impostor)) award(impostor, 1);
      }
    }
    const result = new RoundResult({
      eliminated: [...round.eliminated],
      escapeGuessed,
      citizensWin: winner === 'citizens',
      impostors: [...round.impostors],
      gains,
    });
    round.result = result;
    return result;
  }

  private pickWord(): { category: Category; word: WordEntry } {
    const pool: Array<{ category: Category; word: WordEntry }> = [];
    for (const category of catalogByIds(this.settings.categoryIds)) {
      for (const word of category.words) pool.push({ category, word });
    }
    if (pool.length === 0) throw new Error('No words in the selected categories');
    const used = new Set(this.usedWords.map((word) => normalizeWord(word)));
    let options = pool.filter((entry) => {
      const norm = normalizeWord(entry.word.word);
      return !used.has(norm) && !this.recent.has(norm);
    });
    if (options.length === 0) {
      options = pool.filter((entry) => !used.has(normalizeWord(entry.word.word)));
    }
    if (options.length === 0) options = pool;
    return options[randomIndex(this.rng, options.length)]!;
  }
}
