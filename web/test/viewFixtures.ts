import type {
  CardMessage,
  ClueBroadcastMessage,
  EliminatedMessage,
  FinalMessage,
  JoinedMessage,
  LobbyMessage,
  PhaseMessage,
  ResultMessage,
  RoomSettings,
  ServerMessage,
} from '../../shared/protocol';
import {
  createInitialState,
  roomReducer,
  selectRoomView,
  type RoomView,
} from '../src/state/roomState';

export const ALL_PLAYERS = [
  { id: 'p1', name: 'Ana', connected: true },
  { id: 'p2', name: 'Beto', connected: true },
  { id: 'p3', name: 'Carla', connected: false },
  { id: 'p4', name: 'Dani', connected: true },
  { id: 'p5', name: 'Eva', connected: true },
  { id: 'p6', name: 'Fede', connected: true },
];

export const BASE_SETTINGS: RoomSettings = {
  mode: 'classic',
  categories: ['comida', 'cine'],
  impostors: 1,
  hint: true,
  rounds: 5,
};

function apply(actions: ServerMessage[]): RoomView {
  let state = createInitialState();
  for (const action of actions) state = roomReducer(state, action);
  return selectRoomView(state);
}

function joined(meId = 'p1', meName = 'Ana'): JoinedMessage {
  return {
    type: 'joined',
    code: 'ABC234',
    playerId: meId,
    token: `tok-${meId}`,
    you: { id: meId, name: meName },
    hostId: 'p1',
    started: false,
  };
}

function lobby(overrides: Partial<LobbyMessage> = {}): LobbyMessage {
  return {
    type: 'lobby',
    code: 'ABC234',
    hostId: 'p1',
    started: false,
    players: ALL_PLAYERS.slice(0, 4),
    settings: { ...BASE_SETTINGS },
    ...overrides,
  };
}

export interface LobbyFixtureOptions {
  isHost?: boolean;
  playerCount?: number;
  settings?: Partial<RoomSettings>;
}

export function makeLobbyView(options: LobbyFixtureOptions = {}): RoomView {
  const isHost = options.isHost ?? true;
  const me = isHost ? { id: 'p1', name: 'Ana' } : { id: 'p2', name: 'Beto' };
  const settings: RoomSettings = { ...BASE_SETTINGS, ...options.settings };
  return apply([
    joined(me.id, me.name),
    lobby({
      players: ALL_PLAYERS.slice(0, options.playerCount ?? 4),
      settings,
    }),
  ]);
}

export interface CardFixtureOptions {
  role?: CardMessage['role'];
  showsImpostorLabel?: boolean;
  mode?: CardMessage['mode'];
  word?: string | null;
  secondWord?: string | null;
  hint?: string | null;
  fakeWord?: string | null;
  category?: string;
  grid?: string[] | null;
  meId?: string;
  meName?: string;
}

export function makeCardView(options: CardFixtureOptions = {}): RoomView {
  const me = options.meId ?? 'p1';
  const meName = options.meName ?? 'Ana';
  const card: CardMessage = {
    type: 'card',
    round: 1,
    mode: options.mode ?? 'classic',
    role: options.role ?? 'citizen',
    showsImpostorLabel: options.showsImpostorLabel ?? false,
    category: options.category ?? 'Comida',
    categoryId: 'comida',
  };
  if (options.word !== null && options.word !== undefined) card.word = options.word;
  if (options.secondWord !== null && options.secondWord !== undefined) {
    card.secondWord = options.secondWord;
  }
  if (options.hint !== null && options.hint !== undefined) card.hint = options.hint;
  if (options.fakeWord !== null && options.fakeWord !== undefined) card.fakeWord = options.fakeWord;
  if (options.grid !== null && options.grid !== undefined) card.grid = [...options.grid];
  const phase: PhaseMessage = {
    type: 'phase',
    phase: 'ready',
    round: 1,
    totalRounds: 5,
    order: ['p1', 'p2', 'p3', 'p4'],
    readyIds: [],
  };
  if (card.mode === 'camaleon' && card.grid !== undefined) {
    phase.grid = [...card.grid];
    phase.category = options.category ?? 'Comida';
  }
  return apply([joined(me, meName), lobby(), card, phase]);
}

export interface CluesFixtureOptions {
  meId?: string;
  meName?: string;
  speakerId?: string;
  clues?: Array<{ playerId: string; name: string; text: string }>;
  mode?: CardMessage['mode'];
}

export function makeCluesView(options: CluesFixtureOptions = {}): RoomView {
  const meId = options.meId ?? 'p1';
  const meName = options.meName ?? 'Ana';
  const speakerId = options.speakerId ?? 'p1';
  const actions: ServerMessage[] = [
    joined(meId, meName),
    lobby(),
    {
      type: 'card',
      round: 1,
      mode: options.mode ?? 'classic',
      role: 'citizen',
      showsImpostorLabel: false,
      category: 'Comida',
      categoryId: 'comida',
      word: 'Pizza',
    },
    {
      type: 'phase',
      phase: 'clue',
      round: 1,
      totalRounds: 5,
      order: ['p1', 'p2', 'p3', 'p4'],
      speakerId,
    },
  ];
  for (const clue of options.clues ?? []) {
    const message: ClueBroadcastMessage = { type: 'clue', round: 1, ...clue };
    actions.push(message);
  }
  return apply(actions);
}

export interface VoteFixtureOptions {
  isHost?: boolean;
  votedIds?: string[];
  mode?: CardMessage['mode'];
  grid?: string[] | null;
  category?: string;
  voteDeadline?: number | null;
}

export function makeVoteView(options: VoteFixtureOptions = {}): RoomView {
  const isHost = options.isHost ?? true;
  const me = isHost ? { id: 'p1', name: 'Ana' } : { id: 'p2', name: 'Beto' };
  const actions: ServerMessage[] = [
    joined(me.id, me.name),
    lobby(),
    {
      type: 'card',
      round: 1,
      mode: options.mode ?? 'classic',
      role: 'citizen',
      showsImpostorLabel: false,
      category: options.category ?? 'Comida',
      categoryId: 'comida',
      ...(options.grid !== null && options.grid !== undefined
        ? { grid: [...options.grid] }
        : {}),
    },
  ];
  const phase: PhaseMessage = {
    type: 'phase',
    phase: 'vote',
    round: 1,
    totalRounds: 5,
    order: ['p1', 'p2', 'p3', 'p4'],
    votedIds: options.votedIds ?? ['p2'],
  };
  if (options.voteDeadline !== null && options.voteDeadline !== undefined) {
    phase.voteDeadline = options.voteDeadline;
  }
  if (options.grid !== null && options.grid !== undefined) {
    phase.grid = [...options.grid];
    phase.category = options.category ?? 'Comida';
  }
  actions.push(phase);
  return apply(actions);
}

export interface EliminationFixtureOptions {
  role?: EliminatedMessage['role'];
  tieBreak?: boolean;
}

export function makeEliminationView(options: EliminationFixtureOptions = {}): RoomView {
  const eliminated: EliminatedMessage = {
    type: 'eliminated',
    round: 1,
    playerId: 'p1',
    name: 'Ana',
    role: options.role ?? 'impostor',
    tieBreak: options.tieBreak ?? false,
    tieBreakCandidates: options.tieBreak ? ['p1', 'p2'] : [],
  };
  return apply([
    joined(),
    lobby(),
    eliminated,
    {
      type: 'phase',
      phase: 'lastChance',
      round: 1,
      totalRounds: 5,
      order: ['p2', 'p3', 'p4'],
      targetId: 'p1',
    },
  ]);
}

export interface LastChanceFixtureOptions {
  isMyGuess?: boolean;
  mode?: CardMessage['mode'];
  role?: EliminatedMessage['role'];
  grid?: string[] | null;
  category?: string;
}

export function makeLastChanceView(options: LastChanceFixtureOptions = {}): RoomView {
  const isMyGuess = options.isMyGuess ?? true;
  const me = isMyGuess ? { id: 'p1', name: 'Ana' } : { id: 'p2', name: 'Beto' };
  const eliminated: EliminatedMessage = {
    type: 'eliminated',
    round: 1,
    playerId: 'p1',
    name: 'Ana',
    role: options.role ?? 'impostor',
    tieBreak: false,
    tieBreakCandidates: [],
  };
  const mode = options.mode ?? 'classic';
  const card: CardMessage = {
    type: 'card',
    round: 1,
    mode,
    role: options.role ?? 'impostor',
    showsImpostorLabel: true,
    category: options.category ?? 'Comida',
    categoryId: 'comida',
    ...(options.grid !== null && options.grid !== undefined
      ? { grid: [...options.grid] }
      : {}),
  };
  const phase: PhaseMessage = {
    type: 'phase',
    phase: 'lastChance',
    round: 1,
    totalRounds: 5,
    order: ['p2', 'p3', 'p4'],
    targetId: 'p1',
  };
  if (options.grid !== null && options.grid !== undefined) {
    phase.grid = [...options.grid];
    phase.category = options.category ?? 'Comida';
  }
  return apply([
    joined(me.id, me.name),
    lobby(),
    card,
    eliminated,
    phase,
  ]);
}

export interface ResultFixtureOptions {
  isHost?: boolean;
  tieBreak?: boolean;
  escapeGuessed?: boolean;
  multipleImpostors?: boolean;
  timedOut?: boolean;
  bufonWon?: boolean;
  mrWhiteWon?: boolean;
  mode?: ResultMessage['mode'];
  word?: string;
  secondWord?: string;
  grid?: string[];
  roles?: Record<string, ResultMessage['accusedRole']>;
}

export function makeResultView(options: ResultFixtureOptions = {}): RoomView {
  const isHost = options.isHost ?? true;
  const me = isHost ? { id: 'p1', name: 'Ana' } : { id: 'p2', name: 'Beto' };
  const impostorIds = options.multipleImpostors ? ['p1', 'p2'] : ['p1'];
  const gains: Record<string, number> = options.multipleImpostors
    ? { p1: 1, p2: 1 }
    : options.bufonWon
      ? { p1: 3 }
      : options.mrWhiteWon
        ? { p1: 2 }
        : { p2: 1, p3: 1, p4: 1 };
  const scores: Record<string, number> = options.multipleImpostors
    ? { p1: 1, p2: 1, p3: 0, p4: 0 }
    : options.bufonWon || options.mrWhiteWon
      ? { p1: 3, p2: 0, p3: 0, p4: 0 }
      : { p1: 0, p2: 1, p3: 1, p4: 1 };
  const result: ResultMessage = {
    type: 'result',
    round: 1,
    totalRounds: 5,
    mode: options.mode ?? 'classic',
    word: options.word ?? 'Pizza',
    category: 'Comida',
    accusedId: options.timedOut ? '' : 'p1',
    accusedRole: options.bufonWon ? 'bufon' : options.mrWhiteWon ? 'mrWhite' : 'impostor',
    eliminated: options.timedOut
      ? []
      : [
          {
            id: 'p1',
            name: 'Ana',
            role: options.bufonWon ? 'bufon' : options.mrWhiteWon ? 'mrWhite' : 'impostor',
          },
        ],
    impostorIds,
    citizensWin: !options.escapeGuessed && !options.multipleImpostors,
    escapeGuessed: options.escapeGuessed ?? false,
    tieBreak: options.tieBreak ?? false,
    tieBreakCandidates: options.tieBreak ? ['p1', 'p2'] : [],
    gains,
    scores,
    finalRound: false,
  };
  if (options.timedOut) {
    result.timedOut = true;
    result.citizensWin = false;
  }
  if (options.bufonWon) {
    result.bufonWon = true;
    result.citizensWin = false;
  }
  if (options.mrWhiteWon) {
    result.mrWhiteWon = true;
    result.escapeGuessed = true;
    result.citizensWin = false;
  }
  if (options.secondWord !== undefined) result.secondWord = options.secondWord;
  if (options.grid !== undefined) result.grid = [...options.grid];
  if (options.roles !== undefined) result.roles = options.roles;
  return apply([joined(me.id, me.name), lobby(), result]);
}

export interface FinalFixtureOptions {
  meId?: string;
}

export function makeFinalView(options: FinalFixtureOptions = {}): RoomView {
  const meId = options.meId ?? 'p2';
  const meName = ALL_PLAYERS.find((player) => player.id === meId)?.name ?? 'Beto';
  const final: FinalMessage = {
    type: 'final',
    podium: [
      { id: 'p2', name: 'Beto', score: 4, place: 1 },
      { id: 'p3', name: 'Carla', score: 4, place: 2 },
      { id: 'p1', name: 'Ana', score: 2, place: 3 },
    ],
    standings: [
      { id: 'p2', name: 'Beto', score: 4, place: 1 },
      { id: 'p3', name: 'Carla', score: 4, place: 2 },
      { id: 'p1', name: 'Ana', score: 2, place: 3 },
      { id: 'p4', name: 'Dani', score: 0, place: 4 },
    ],
  };
  return apply([joined(meId, meName), lobby(), final]);
}
