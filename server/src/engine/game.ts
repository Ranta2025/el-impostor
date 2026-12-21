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
export const MIN_PLAYERS_WITH_OPTIONAL_ROLE = 5;
export const CAMALEON_GRID_SIZE = 16;

export type GameMode =
  | 'classic'
  | 'incognito'
  | 'chaos'
  | 'dosPalabras'
  | 'camaleon';
export type Role = 'impostor' | 'citizen' | 'mrWhite' | 'bufon';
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

/**
 * Impostors always start outnumbered by citizens, capped at three. Mr. White
 * counts with the impostors, so his seat is also left out of the clamp (S46).
 */
export function maxImpostorsFor(players: number, mrWhite = false): number {
  if (mrWhite) return Math.min(3, Math.max(0, Math.floor((players - 3) / 2)));
  return Math.max(1, Math.min(3, Math.floor((players - 1) / 2)));
}

export interface GameSettingsInput {
  players: readonly string[];
  categoryIds: readonly string[];
  mode?: GameMode;
  impostorCount?: number;
  hintsOn?: boolean;
  rounds?: number;
  mrWhite?: boolean;
  bufon?: boolean;
  contrarreloj?: boolean;
}

const MODES: readonly GameMode[] = [
  'classic',
  'incognito',
  'chaos',
  'dosPalabras',
  'camaleon',
];
const KNOWN_CATEGORIES = new Set(CATALOG.map((category) => category.id));

export class GameSettings {
  readonly players: readonly string[];
  readonly categoryIds: readonly string[];
  readonly mode: GameMode;
  readonly impostorCount: number;
  readonly hintsOn: boolean;
  readonly rounds: number;
  readonly mrWhite: boolean;
  readonly bufon: boolean;
  readonly contrarreloj: boolean;

  constructor(input: GameSettingsInput) {
    const mode = input.mode ?? 'classic';
    if (!MODES.includes(mode)) throw new Error(`Unsupported mode ${String(mode)}`);
    if (input.players.length < MIN_PLAYERS || input.players.length > MAX_PLAYERS) {
      throw new Error(`${mode} needs between ${MIN_PLAYERS} and ${MAX_PLAYERS} players`);
    }
    const mrWhite = input.mrWhite ?? false;
    const bufon = input.bufon ?? false;
    const contrarreloj = input.contrarreloj ?? false;
    if (mrWhite && input.players.length < MIN_PLAYERS_WITH_OPTIONAL_ROLE) {
      throw new Error(
        `Mr. White necesita al menos ${MIN_PLAYERS_WITH_OPTIONAL_ROLE} jugadores`,
      );
    }
    if (bufon && input.players.length < MIN_PLAYERS_WITH_OPTIONAL_ROLE) {
      throw new Error(
        `Bufón necesita al menos ${MIN_PLAYERS_WITH_OPTIONAL_ROLE} jugadores`,
      );
    }
    if (input.categoryIds.length === 0) {
      throw new Error('Pick at least one category');
    }
    for (const id of input.categoryIds) {
      if (!KNOWN_CATEGORIES.has(id)) throw new Error(`Unknown category ${id}`);
    }
    if (mode === 'camaleon') {
      const hasValidCategory = catalogByIds(input.categoryIds).some(
        (category) => category.words.length >= CAMALEON_GRID_SIZE,
      );
      if (!hasValidCategory) {
        throw new Error(
          `Camaleón necesita una categoría con al menos ${CAMALEON_GRID_SIZE} palabras`,
        );
      }
    }
    const rounds = input.rounds ?? DEFAULT_ROUNDS;
    if (!Number.isInteger(rounds) || rounds < 1) {
      throw new Error('Rounds must be a positive integer');
    }
    const maxImpostors = maxImpostorsFor(input.players.length, mrWhite);
    const requestedImpostors = input.impostorCount ?? 1;
    const minImpostors = maxImpostors === 0 ? 0 : 1;
    const impostorCount = Math.max(
      minImpostors,
      Math.min(maxImpostors, Math.floor(requestedImpostors)),
    );
    this.players = Object.freeze([...input.players]);
    this.categoryIds = Object.freeze([...input.categoryIds]);
    this.mode = mode;
    this.impostorCount = impostorCount;
    this.hintsOn = input.hintsOn ?? true;
    this.rounds = rounds;
    this.mrWhite = mrWhite;
    this.bufon = bufon;
    this.contrarreloj = contrarreloj;
  }
}

export interface RoleCard {
  role: Role;
  isImpostor: boolean;
  showsImpostorLabel: boolean;
  text: string | null;
  secondWord: string | null;
  categoryName: string | null;
  isMrWhite: boolean;
  isBufon: boolean;
  grid: string[] | null;
}

export class RoundResult {
  readonly eliminated: readonly number[];
  readonly escapeGuessed: boolean;
  readonly citizensWin: boolean;
  readonly impostors: readonly number[];
  readonly mrWhiteWon: boolean;
  readonly bufonWon: boolean;
  readonly timedOut: boolean;
  readonly gains: Record<number, number>;

  constructor(input: {
    eliminated: readonly number[];
    escapeGuessed: boolean;
    citizensWin: boolean;
    impostors: readonly number[];
    mrWhiteWon?: boolean;
    bufonWon?: boolean;
    timedOut?: boolean;
    gains: Record<number, number>;
  }) {
    this.eliminated = Object.freeze([...input.eliminated]);
    this.escapeGuessed = input.escapeGuessed;
    this.citizensWin = input.citizensWin;
    this.impostors = Object.freeze([...input.impostors]);
    this.mrWhiteWon = input.mrWhiteWon ?? false;
    this.bufonWon = input.bufonWon ?? false;
    this.timedOut = input.timedOut ?? false;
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
  secondWord?: WordEntry | null;
  impostorWord?: string | null;
  category: Category;
  impostors: ReadonlySet<number>;
  speakingOrder: readonly number[];
  mode: GameMode;
  hintsOn: boolean;
  fakeWord: string | null;
  mrWhite?: number | null;
  bufon?: number | null;
  camaleonGrid?: readonly string[] | null;
  left?: ReadonlySet<number>;
}

export class Round {
  readonly number: number;
  readonly word: WordEntry;
  readonly secondWord: WordEntry | null;
  readonly impostorWord: string | null;
  readonly category: Category;
  readonly impostors: ReadonlySet<number>;
  readonly speakingOrder: readonly number[];
  readonly mode: GameMode;
  readonly hintsOn: boolean;
  readonly fakeWord: string | null;
  readonly mrWhite: number | null;
  readonly bufon: number | null;
  readonly camaleonGrid: readonly string[] | null;
  readonly left: ReadonlySet<number>;
  readonly eliminated: number[] = [];
  awaitingEscapeGuess = false;
  result: RoundResult | null = null;

  constructor(input: RoundInput) {
    this.number = input.number;
    this.word = input.word;
    this.secondWord = input.secondWord ?? null;
    this.impostorWord = input.impostorWord ?? null;
    this.category = input.category;
    this.impostors = new Set(input.impostors);
    this.speakingOrder = Object.freeze([...input.speakingOrder]);
    this.mode = input.mode;
    this.hintsOn = input.hintsOn;
    this.fakeWord = input.fakeWord;
    this.mrWhite = input.mrWhite ?? null;
    this.bufon = input.bufon ?? null;
    this.camaleonGrid =
      input.camaleonGrid === null || input.camaleonGrid === undefined
        ? null
        : Object.freeze([...input.camaleonGrid]);
    this.left = input.left ?? new Set<number>();
  }

  roleFor(player: number): Role {
    if (this.mrWhite === player) return 'mrWhite';
    if (this.bufon === player) return 'bufon';
    if (this.impostors.has(player)) return 'impostor';
    return 'citizen';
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

  get mrWhiteAlive(): boolean {
    return (
      this.mrWhite !== null &&
      !this.eliminated.includes(this.mrWhite) &&
      !this.left.has(this.mrWhite)
    );
  }

  get evilLeft(): number {
    return this.impostorsLeft + (this.mrWhiteAlive ? 1 : 0);
  }

  get citizensLeft(): number {
    return this.speakingOrder.filter(
      (index) =>
        !this.impostors.has(index) &&
        index !== this.mrWhite &&
        !this.eliminated.includes(index) &&
        !this.left.has(index),
    ).length;
  }

  cardFor(player: number): RoleCard {
    const role = this.roleFor(player);
    const grid =
      this.mode === 'camaleon' && this.camaleonGrid !== null
        ? [...this.camaleonGrid]
        : null;
    if (role === 'mrWhite') {
      return {
        role,
        isImpostor: false,
        showsImpostorLabel: true,
        text: null,
        secondWord: null,
        categoryName: null,
        isMrWhite: true,
        isBufon: false,
        grid,
      };
    }
    if (role === 'bufon') {
      return {
        role,
        isImpostor: false,
        showsImpostorLabel: false,
        text: this.word.word,
        secondWord:
          this.mode === 'dosPalabras' && this.secondWord !== null
            ? this.secondWord.word
            : null,
        categoryName: this.category.name,
        isMrWhite: false,
        isBufon: true,
        grid,
      };
    }
    if (role === 'citizen') {
      return {
        role,
        isImpostor: false,
        showsImpostorLabel: false,
        text: this.word.word,
        secondWord:
          this.mode === 'dosPalabras' && this.secondWord !== null
            ? this.secondWord.word
            : null,
        categoryName: this.category.name,
        isMrWhite: false,
        isBufon: false,
        grid,
      };
    }
    if (this.mode === 'camaleon') {
      return {
        role,
        isImpostor: true,
        showsImpostorLabel: true,
        text: null,
        secondWord: null,
        categoryName: this.category.name,
        isMrWhite: false,
        isBufon: false,
        grid,
      };
    }
    if (this.mode === 'incognito') {
      return {
        role,
        isImpostor: true,
        showsImpostorLabel: false,
        text: this.fakeWord,
        secondWord: null,
        categoryName: this.category.name,
        isMrWhite: false,
        isBufon: false,
        grid: null,
      };
    }
    if (this.mode === 'dosPalabras') {
      return {
        role,
        isImpostor: true,
        showsImpostorLabel: true,
        text: this.impostorWord,
        secondWord: null,
        categoryName: this.category.name,
        isMrWhite: false,
        isBufon: false,
        grid: null,
      };
    }
    return {
      role,
      isImpostor: true,
      showsImpostorLabel: true,
      text: this.hintsOn ? this.word.hint : null,
      secondWord: null,
      categoryName: this.category.name,
      isMrWhite: false,
      isBufon: false,
      grid: null,
    };
  }
}

export type VoteOutcome =
  | 'continues'
  | 'impostorsWin'
  | 'impostorCaught'
  | 'mrWhiteCaught'
  | 'bufonWins';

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
  mrWhite: boolean;
  bufon: boolean;
  contrarreloj: boolean;
}

export interface SerializedResult {
  eliminated: number[];
  escapeGuessed: boolean;
  citizensWin: boolean;
  impostors: number[];
  mrWhiteWon?: boolean;
  bufonWon?: boolean;
  timedOut?: boolean;
  gains: Record<string, number>;
}

export interface SerializedRound {
  number: number;
  categoryId: string;
  wordWord: string;
  secondWordWord: string | null;
  impostorWord: string | null;
  fakeWord: string | null;
  impostors: number[];
  speakingOrder: number[];
  mrWhite: number | null;
  bufon: number | null;
  camaleonGrid: string[] | null;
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
    const maxImpostors = maxImpostorsFor(activeCount, this.settings.mrWhite);
    const count =
      this.settings.mode === 'chaos'
        ? maxImpostors <= 0
          ? 0
          : 1 + randomIndex(this.rng, maxImpostors)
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

    let word: WordEntry;
    let secondWord: WordEntry | null = null;
    let impostorWord: string | null = null;
    let category: Category;
    let camaleonGrid: string[] | null = null;
    if (this.settings.mode === 'camaleon') {
      const picked = this.pickCamaleon();
      category = picked.category;
      word = picked.secret;
      camaleonGrid = picked.grid;
      this.usedWords.push(word.word);
    } else if (this.settings.mode === 'dosPalabras') {
      const picked = this.pickDosPalabras();
      category = picked.category;
      word = picked.first;
      secondWord = picked.second;
      impostorWord = this.rng() < 0.5 ? word.word : secondWord.word;
      this.usedWords.push(word.word);
      this.usedWords.push(secondWord.word);
    } else {
      const picked = this.pickWord();
      category = picked.category;
      word = picked.word;
      this.usedWords.push(word.word);
    }

    let fakeWord: string | null = null;
    if (this.settings.mode === 'incognito') {
      const others = category.words.filter(
        (entry) => entry.word !== word.word,
      );
      if (others.length > 0) {
        fakeWord = others[randomIndex(this.rng, others.length)]!.word;
      }
    }

    let mrWhiteSeat: number | null = null;
    let bufonSeat: number | null = null;
    if (this.settings.mrWhite || this.settings.bufon) {
      const rest = shuffled(
        this.rng,
        activeIndices.filter((index) => !impostors.has(index)),
      );
      let cursor = 0;
      if (this.settings.mrWhite && cursor < rest.length) {
        mrWhiteSeat = rest[cursor]!;
        cursor += 1;
      }
      if (this.settings.bufon && cursor < rest.length) {
        bufonSeat = rest[cursor]!;
      }
    }

    const round = new Round({
      number: this.rounds.length + 1,
      word,
      secondWord,
      impostorWord,
      category,
      impostors,
      speakingOrder,
      mode: this.settings.mode,
      hintsOn: this.settings.hintsOn,
      fakeWord,
      mrWhite: mrWhiteSeat,
      bufon: bufonSeat,
      camaleonGrid,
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
        if (round.impostorsLeft === 0 && !round.mrWhiteAlive) {
          this.finish(round, 'citizens', false);
        }
      }
      return;
    }
    if (round.impostorsLeft === 0 && !round.mrWhiteAlive) {
      this.finish(round, 'citizens', false);
      return;
    }
    if (round.evilLeft >= round.citizensLeft) {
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
    if (round.bufon === player) {
      this.finish(round, 'bufon', false);
      return 'bufonWins';
    }
    if (round.mrWhite === player) {
      round.awaitingEscapeGuess = true;
      return 'mrWhiteCaught';
    }
    if (round.impostors.has(player)) {
      round.awaitingEscapeGuess = true;
      return 'impostorCaught';
    }
    if (round.evilLeft >= round.citizensLeft) {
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
    const caught = round.eliminated[round.eliminated.length - 1];
    if (caught === round.mrWhite) {
      if (input.guessed) {
        return this.finish(round, 'mrWhite', true);
      }
      if (round.impostorsLeft === 0) {
        return this.finish(round, 'citizens', false);
      }
      return null;
    }
    if (input.guessed) {
      return this.finish(round, 'impostors', true);
    }
    if (round.impostorsLeft === 0 && !round.mrWhiteAlive) {
      return this.finish(round, 'citizens', false);
    }
    return null;
  }

  /** Contrarreloj expiry ends the vote with the impostors' side winning (S47). */
  timeOut(): RoundResult {
    const round = this.current;
    if (round === null || round.result !== null || round.awaitingEscapeGuess) {
      throw new Error('No vote is open');
    }
    return this.finish(round, 'impostors', false, true);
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
        mrWhite: this.settings.mrWhite,
        bufon: this.settings.bufon,
        contrarreloj: this.settings.contrarreloj,
      },
      rounds: this.rounds.map((round) => ({
        number: round.number,
        categoryId: round.category.id,
        wordWord: round.word.word,
        secondWordWord: round.secondWord === null ? null : round.secondWord.word,
        impostorWord: round.impostorWord,
        fakeWord: round.fakeWord,
        impostors: [...round.impostors],
        speakingOrder: [...round.speakingOrder],
        mrWhite: round.mrWhite,
        bufon: round.bufon,
        camaleonGrid:
          round.camaleonGrid === null ? null : [...round.camaleonGrid],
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
                mrWhiteWon: round.result.mrWhiteWon,
                bufonWon: round.result.bufonWon,
                timedOut: round.result.timedOut,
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
      let secondWord: WordEntry | null = null;
      const secondWordText = serialized.secondWordWord ?? null;
      if (secondWordText !== null) {
        secondWord =
          category.words.find((entry) => entry.word === secondWordText) ?? null;
        if (secondWord === null) {
          throw new Error(
            `Cannot restore round ${serialized.number}: second word ${secondWordText} not in catalog`,
          );
        }
      }
      const round = new Round({
        number: serialized.number,
        word,
        secondWord,
        impostorWord: serialized.impostorWord ?? null,
        category,
        impostors: new Set(serialized.impostors),
        speakingOrder: serialized.speakingOrder,
        mode: settings.mode,
        hintsOn: settings.hintsOn,
        fakeWord: serialized.fakeWord,
        mrWhite: serialized.mrWhite ?? null,
        bufon: serialized.bufon ?? null,
        camaleonGrid: serialized.camaleonGrid ?? null,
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
          mrWhiteWon: serialized.result.mrWhiteWon ?? false,
          bufonWon: serialized.result.bufonWon ?? false,
          timedOut: serialized.result.timedOut ?? false,
          gains,
        });
      }
      game.rounds.push(round);
    }
    return game;
  }

  private finish(
    round: Round,
    winner: 'citizens' | 'impostors' | 'mrWhite' | 'bufon',
    escapeGuessed: boolean,
    timedOut = false,
  ): RoundResult {
    const gains: Record<number, number> = {};
    const award = (player: number, points: number): void => {
      this.scores[player] = (this.scores[player] ?? 0) + points;
      gains[player] = (gains[player] ?? 0) + points;
    };
    if (winner === 'citizens') {
      for (let i = 0; i < this.settings.players.length; i++) {
        if (
          !round.impostors.has(i) &&
          i !== round.mrWhite &&
          !this.leftSet.has(i)
        ) {
          award(i, 1);
        }
      }
    } else if (winner === 'impostors') {
      for (const impostor of round.impostors) {
        if (!this.leftSet.has(impostor)) award(impostor, 1);
      }
      if (round.mrWhite !== null && round.mrWhiteAlive) {
        award(round.mrWhite, 1);
      }
    } else if (winner === 'mrWhite') {
      if (round.mrWhite !== null && !this.leftSet.has(round.mrWhite)) {
        award(round.mrWhite, 2);
      }
    } else if (winner === 'bufon') {
      if (round.bufon !== null && !this.leftSet.has(round.bufon)) {
        award(round.bufon, 3);
      }
    }
    const result = new RoundResult({
      eliminated: [...round.eliminated],
      escapeGuessed,
      citizensWin: winner === 'citizens',
      impostors: [...round.impostors],
      mrWhiteWon: winner === 'mrWhite',
      bufonWon: winner === 'bufon',
      timedOut,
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

  private pickDosPalabras(): {
    category: Category;
    first: WordEntry;
    second: WordEntry;
  } {
    const categories = catalogByIds(this.settings.categoryIds).filter(
      (category) => category.words.length >= 2,
    );
    const used = new Set(this.usedWords.map((word) => normalizeWord(word)));
    const fresh: Array<{
      category: Category;
      first: WordEntry;
      second: WordEntry;
    }> = [];
    const unused: typeof fresh = [];
    const all: typeof fresh = [];
    for (const category of categories) {
      for (let i = 0; i < category.words.length; i++) {
        const a = category.words[i]!;
        const aNorm = normalizeWord(a.word);
        for (let j = i + 1; j < category.words.length; j++) {
          const b = category.words[j]!;
          const bNorm = normalizeWord(b.word);
          if (aNorm === bNorm) continue;
          const entry = { category, first: a, second: b };
          all.push(entry);
          const aUsed = used.has(aNorm);
          const bUsed = used.has(bNorm);
          if (!aUsed && !bUsed) {
            unused.push(entry);
            if (!this.recent.has(aNorm) && !this.recent.has(bNorm)) {
              fresh.push(entry);
            }
          }
        }
      }
    }
    const pool = fresh.length > 0 ? fresh : unused.length > 0 ? unused : all;
    if (pool.length === 0) {
      throw new Error('Dos palabras necesita una categoría con al menos dos palabras');
    }
    const picked = pool[randomIndex(this.rng, pool.length)]!;
    return this.rng() < 0.5
      ? picked
      : { category: picked.category, first: picked.second, second: picked.first };
  }

  private pickCamaleon(): {
    category: Category;
    secret: WordEntry;
    grid: string[];
  } {
    const eligible = catalogByIds(this.settings.categoryIds).filter(
      (category) => category.words.length >= CAMALEON_GRID_SIZE,
    );
    if (eligible.length === 0) {
      throw new Error(
        `Camaleón necesita una categoría con al menos ${CAMALEON_GRID_SIZE} palabras`,
      );
    }
    const category = eligible[randomIndex(this.rng, eligible.length)]!;
    const used = new Set(this.usedWords.map((word) => normalizeWord(word)));
    let secretOptions = category.words.filter((entry) => {
      const norm = normalizeWord(entry.word);
      return !used.has(norm) && !this.recent.has(norm);
    });
    if (secretOptions.length === 0) {
      secretOptions = category.words.filter(
        (entry) => !used.has(normalizeWord(entry.word)),
      );
    }
    if (secretOptions.length === 0) secretOptions = [...category.words];
    const secret = secretOptions[randomIndex(this.rng, secretOptions.length)]!;
    const secretNorm = normalizeWord(secret.word);
    const others = shuffled(
      this.rng,
      category.words.filter(
        (entry) => normalizeWord(entry.word) !== secretNorm,
      ),
    );
    const grid = shuffled(this.rng, [
      secret.word,
      ...others.slice(0, CAMALEON_GRID_SIZE - 1).map((entry) => entry.word),
    ]);
    return { category, secret, grid };
  }
}
