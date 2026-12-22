import {
  MAX_PLAYERS,
  MIN_PLAYERS_WITH_OPTIONAL_ROLE,
  type CardMessage,
  type ClueBroadcastMessage,
  type DrawStroke,
  type EliminatedMessage,
  type ErrorCode,
  type FinalMessage,
  type FinalStanding,
  type GameMode,
  type GuessResultMessage,
  type OwnPlayer,
  type PublicPlayer,
  type ResultEliminated,
  type ResultMessage,
  type Role,
  type RoomClosedMessage,
  type RoomPhase,
  type RoomSettings,
  type ServerMessage,
  type VoiceMember,
} from '../../../shared/protocol';
import type { ClientEvent, ConnectionStatus } from '../net/RoomClient';
import { minPlayersForMode } from '../rules';

export type { ClientEvent, ConnectionStatus } from '../net/RoomClient';

export const ERROR_MESSAGES_ES: Record<ErrorCode, string> = {
  not_implemented: 'Esa función todavía no está disponible',
  not_found: 'No existe esa sala',
  invalid_body: 'El cuerpo de la solicitud no es válido',
  invalid_json: 'El mensaje no es JSON válido',
  invalid_message: 'El mensaje no es válido',
  unknown_message: 'El servidor no reconoce ese mensaje',
  join_required: 'Primero tenés que unirte a la sala',
  already_joined: 'Ya estás en la sala',
  invalid_name: 'El nombre debe tener entre 1 y 16 caracteres',
  name_taken: 'Ya hay alguien con ese nombre en la sala',
  full: 'La sala está llena (máximo 20 jugadores)',
  started: 'La partida ya empezó',
  invalid_token: 'El token de reconexión no es válido',
  not_host: 'Solo el anfitrión puede hacer eso',
  invalid_settings: 'Los ajustes no son válidos',
  not_enough_players: 'Se necesitan al menos 3 jugadores para empezar',
  wrong_phase: 'No es momento para eso',
  not_your_turn: 'No es tu turno',
  invalid_clue: 'La pista debe tener entre 1 y 24 caracteres',
  invalid_target: 'Elegí a quién votar',
  self_vote: 'No te podés votar a vos mismo',
  no_votes: 'Todavía no hay votos para cerrar',
  invalid_chat: 'El mensaje debe tener entre 1 y 200 caracteres',
  invalid_guess: 'Escribí la palabra que creés que era',
  invalid_stroke: 'El trazo no es válido',
  rate_limited: 'Demasiados mensajes seguidos. Esperá un momento.',
  voice_full: 'La voz está llena (máximo 8).',
  invalid_voice: 'No estás en la voz',
};

export function errorMessageEs(code: ErrorCode | string, serverMessage?: string): string {
  const trimmed = serverMessage?.trim() ?? '';
  if (trimmed.length > 0) return trimmed;
  if (code in ERROR_MESSAGES_ES) {
    return ERROR_MESSAGES_ES[code as ErrorCode];
  }
  return 'Ocurrió un error inesperado';
}

export interface ChatEntry {
  id: string;
  kind: 'chat' | 'system';
  playerId?: string;
  name?: string;
  text: string;
  at: number;
}

export interface RoomError {
  code: ErrorCode | 'protocol';
  message: string;
}

export interface RoomState {
  connection: ConnectionStatus;
  reconnectAttempt: number;
  reconnectDelayMs: number | null;
  code: string | null;
  playerId: string | null;
  ownName: string | null;
  hostId: string | null;
  started: boolean;
  players: PublicPlayer[];
  settings: RoomSettings | null;
  voice: VoiceMember[];
  phase: RoomPhase;
  round: number;
  totalRounds: number;
  speakerId: string | null;
  order: string[];
  readyIds: string[];
  readyTotal: number;
  targetId: string | null;
  card: CardMessage | null;
  clues: ClueBroadcastMessage[];
  votedIds: string[];
  votesTotal: number;
  voteDeadline: number | null;
  publicGrid: string[] | null;
  publicCategory: string | null;
  citizenQuestion: string | null;
  maestroId: string | null;
  questionDeadline: number | null;
  lap: number | null;
  lapTotal: number | null;
  strokes: DrawStroke[];
  elimination: EliminatedMessage | null;
  guessResult: GuessResultMessage | null;
  result: ResultMessage | null;
  final: FinalMessage | null;
  chat: ChatEntry[];
  unreadChat: number;
  chatOpen: boolean;
  replayingHistory: boolean;
  roomClosed: RoomClosedMessage | null;
  error: RoomError | null;
  /** This tab stopped because the room was opened elsewhere (F4). */
  replaced: boolean;
}

export function createInitialState(): RoomState {
  return {
    connection: 'idle',
    reconnectAttempt: 0,
    reconnectDelayMs: null,
    code: null,
    playerId: null,
    ownName: null,
    hostId: null,
    started: false,
    players: [],
    settings: null,
    voice: [],
    phase: 'lobby',
    round: 0,
    totalRounds: 0,
    speakerId: null,
    order: [],
    readyIds: [],
    readyTotal: 0,
    targetId: null,
    card: null,
    clues: [],
    votedIds: [],
    votesTotal: 0,
    voteDeadline: null,
    publicGrid: null,
    publicCategory: null,
    citizenQuestion: null,
    maestroId: null,
    questionDeadline: null,
    lap: null,
    lapTotal: null,
    strokes: [],
    elimination: null,
    guessResult: null,
    result: null,
    final: null,
    chat: [],
    unreadChat: 0,
    chatOpen: false,
    replayingHistory: false,
    roomClosed: null,
    error: null,
    replaced: false,
  };
}

function assertNever(value: never): never {
  throw new Error(`Unhandled action: ${JSON.stringify(value)}`);
}

function copyStrokes(strokes: readonly DrawStroke[] | undefined): DrawStroke[] {
  if (strokes === undefined) return [];
  return strokes.map((stroke) => ({
    playerId: stroke.playerId,
    points: stroke.points.map((point) => [point[0], point[1]] as [number, number]),
  }));
}

/** Back to the lobby after the final podium: only the room itself survives (F24). */
function resetGameFields(state: RoomState): RoomState {
  return {
    ...createInitialState(),
    connection: state.connection,
    code: state.code,
    playerId: state.playerId,
    ownName: state.ownName,
    hostId: state.hostId,
    voice: state.voice,
    chat: state.chat,
    unreadChat: state.unreadChat,
    chatOpen: state.chatOpen,
    error: state.error,
  };
}

/** Appends a `strokeDelta` stroke unless the list already has it (F18). */
function appendStroke(
  strokes: DrawStroke[],
  stroke: DrawStroke | undefined,
  count: number | undefined,
): DrawStroke[] {
  if (stroke === undefined || count !== strokes.length + 1) return strokes;
  return [...strokes, ...copyStrokes([stroke])];
}

function resetRoundFields(state: RoomState): RoomState {
  return {
    ...state,
    card: null,
    readyIds: [],
    readyTotal: 0,
    targetId: null,
    clues: [],
    votedIds: [],
    votesTotal: 0,
    voteDeadline: null,
    publicGrid: null,
    publicCategory: null,
    citizenQuestion: null,
    maestroId: null,
    questionDeadline: null,
    lap: null,
    lapTotal: null,
    strokes: [],
    elimination: null,
    guessResult: null,
    result: null,
  };
}

export function roomReducer(
  state: RoomState,
  action: ServerMessage | ClientEvent,
): RoomState {
  switch (action.type) {
    case 'connection': {
      if (action.status === 'connected') {
        return {
          ...state,
          connection: 'connected',
          reconnectAttempt: 0,
          reconnectDelayMs: null,
        };
      }
      if (action.status === 'reconnecting') {
        return {
          ...state,
          connection: 'reconnecting',
          reconnectAttempt: action.attempt ?? state.reconnectAttempt + 1,
          reconnectDelayMs: action.delayMs ?? null,
        };
      }
      if (action.status === 'closed') {
        return {
          ...state,
          connection: 'closed',
          reconnectAttempt: 0,
          reconnectDelayMs: null,
        };
      }
      return {
        ...state,
        connection: action.status,
        reconnectAttempt: 0,
        reconnectDelayMs: null,
        replaced: action.status === 'connecting' ? false : state.replaced,
      };
    }
    case 'replaced':
      return { ...state, replaced: true };
    case 'roomNotFound':
      return { ...state, error: { code: 'not_found', message: errorMessageEs('not_found') } };
    case 'pong':
      return state;
    case 'protocolError':
      return {
        ...state,
        error: {
          code: 'protocol',
          message: errorMessageEs('protocol', action.message),
        },
      };
    case 'chatVisibility':
      return {
        ...state,
        chatOpen: action.open,
        unreadChat: action.open ? 0 : state.unreadChat,
      };
    case 'clearError':
      return { ...state, error: null };

    case 'joined': {
      const differentRoom =
        state.code !== null &&
        (state.code !== action.code ||
          (state.playerId !== null && state.playerId !== action.playerId));
      let base: RoomState = differentRoom
        ? { ...createInitialState(), connection: state.connection }
        : state;
      // Back to a lobby: whatever game this client remembers is over (F24).
      if (!action.started) {
        base = { ...resetGameFields(base), players: base.players, settings: base.settings };
      }
      return {
        ...base,
        code: action.code,
        playerId: action.playerId,
        ownName: action.you.name,
        hostId: action.hostId,
        started: action.started,
        phase: action.started ? base.phase : 'lobby',
        replayingHistory: true,
        error: null,
      };
    }

    case 'lobby': {
      const restarted = state.phase === 'final' && !action.started;
      return {
        ...(restarted ? resetGameFields(state) : state),
        code: action.code,
        hostId: action.hostId,
        started: action.started,
        players: action.players,
        settings: action.settings,
        voice: action.voice ?? [],
        phase: action.started ? state.phase : 'lobby',
        replayingHistory: false,
      };
    }

    case 'card': {
      const roundChanged = state.round !== action.round;
      const base = roundChanged ? resetRoundFields(state) : state;
      return {
        ...base,
        card: action,
        round: action.round,
        publicGrid: action.grid !== undefined ? [...action.grid] : base.publicGrid,
        publicCategory:
          action.category !== undefined ? action.category : base.publicCategory,
        // A new Preguntas card deals a new pair; the old reveal no longer applies.
        ...(action.mode === 'preguntas' ? { citizenQuestion: null } : {}),
      };
    }

    case 'phase': {
      const roundChanged = action.round !== state.round;
      // A round never continues after its result: this is another game (F24).
      const newGame = !roundChanged && (state.result !== null || state.final !== null);
      const base = roundChanged
        ? resetRoundFields(state)
        : newGame
          ? { ...resetRoundFields(state), card: state.card, final: null }
          : state;
      const enteringVote = action.phase === 'vote' && state.phase !== 'vote';
      const enteringClue = action.phase === 'clue' && state.phase !== 'clue';
      const speaking =
        action.phase === 'clue' ||
        action.phase === 'answer' ||
        action.phase === 'draw';
      const keepStrokes =
        action.phase === 'draw' ||
        action.phase === 'vote' ||
        action.phase === 'lastChance';
      return {
        ...base,
        phase: action.phase,
        round: action.round,
        totalRounds: action.totalRounds,
        order: action.order ?? (roundChanged ? [] : base.order),
        clues:
          action.clues !== undefined
            ? action.clues.map((clue) => ({ type: 'clue' as const, round: action.round, ...clue }))
            : base.clues,
        speakerId: speaking ? action.speakerId ?? null : null,
        readyIds: action.readyIds ?? (roundChanged ? [] : base.readyIds),
        votedIds:
          action.votedIds ??
          (enteringVote || roundChanged ? [] : base.votedIds),
        votesTotal:
          action.phase === 'vote'
            ? action.order?.length ?? base.votesTotal
            : base.votesTotal,
        voteDeadline: action.phase === 'vote' ? action.voteDeadline ?? null : null,
        publicGrid: action.grid !== undefined ? [...action.grid] : base.publicGrid,
        publicCategory:
          action.category !== undefined ? action.category : base.publicCategory,
        citizenQuestion:
          action.citizenQuestion ??
          (roundChanged ? null : base.citizenQuestion),
        maestroId: action.maestroId ?? (roundChanged ? null : base.maestroId),
        questionDeadline:
          action.phase === 'questioning'
            ? action.questionDeadline ?? null
            : null,
        lap: action.lap ?? (roundChanged ? null : base.lap),
        lapTotal: action.lapTotal ?? (roundChanged ? null : base.lapTotal),
        strokes:
          action.strokes !== undefined
            ? copyStrokes(action.strokes)
            : keepStrokes
              ? appendStroke(base.strokes, action.newStroke, action.strokeCount)
              : [],
        targetId:
          action.phase === 'lastChance'
            ? action.targetId ?? base.elimination?.playerId ?? null
            : null,
        ...(enteringClue ? { guessResult: null } : {}),
      };
    }

    case 'ready':
      return {
        ...state,
        round: action.round,
        readyIds: action.readyIds,
        readyTotal: action.total,
      };

    case 'clue':
      return {
        ...state,
        clues: [...state.clues, action],
      };

    case 'vote':
      return {
        ...state,
        round: action.round,
        votedIds: action.votedIds,
        votesTotal: action.total,
        voteDeadline: action.voteDeadline ?? state.voteDeadline,
        publicGrid:
          action.grid !== undefined ? [...action.grid] : state.publicGrid,
        strokes:
          action.strokes !== undefined
            ? copyStrokes(action.strokes)
            : state.strokes,
      };

    case 'eliminated':
      return {
        ...state,
        round: action.round,
        elimination: action,
        guessResult: null,
      };

    case 'guessResult':
      return {
        ...state,
        round: action.round,
        guessResult: action,
      };

    case 'result':
      return {
        ...state,
        round: action.round,
        totalRounds: action.totalRounds,
        result: action,
        voteDeadline: null,
        questionDeadline: null,
        citizenQuestion:
          action.citizenQuestion !== undefined
            ? action.citizenQuestion
            : state.citizenQuestion,
        strokes:
          action.strokes !== undefined
            ? copyStrokes(action.strokes)
            : state.strokes,
        phase: 'result',
      };

    case 'final':
      return {
        ...state,
        final: action,
        phase: 'final',
      };

    case 'chat': {
      const duplicate = state.chat.some(
        (entry) =>
          entry.kind === 'chat' &&
          entry.playerId === action.playerId &&
          entry.at === action.at &&
          entry.text === action.text,
      );
      if (duplicate) return state;
      const entry: ChatEntry = {
        id: `chat-${action.playerId}-${action.at}-${state.chat.length}`,
        kind: 'chat',
        playerId: action.playerId,
        name: action.name,
        text: action.text,
        at: action.at,
      };
      const isUnread =
        !state.replayingHistory &&
        action.playerId !== state.playerId &&
        !state.chatOpen;
      return {
        ...state,
        chat: [...state.chat, entry],
        unreadChat: state.unreadChat + (isUnread ? 1 : 0),
      };
    }

    case 'system':
      return {
        ...state,
        chat: [
          ...state.chat,
          {
            id: `system-${action.at}-${state.chat.length}`,
            kind: 'system',
            text: action.text,
            at: action.at,
          },
        ],
      };

    case 'voiceSignal':
      return state;

    case 'roomClosed':
      return {
        ...createInitialState(),
        connection: 'closed',
        roomClosed: action,
      };

    case 'error':
      return {
        ...state,
        error: {
          code: action.code,
          message: errorMessageEs(action.code, action.message),
        },
      };

    default:
      return assertNever(action);
  }
}

/* -------------------------------- selectors ------------------------------ */

export interface PlayerView extends PublicPlayer {
  isHost: boolean;
  isMe: boolean;
  isSpeaker: boolean;
  ready: boolean;
  voted: boolean;
}

export interface LobbyView {
  code: string;
  hostId: string | null;
  players: PlayerView[];
  settings: RoomSettings | null;
  isHost: boolean;
  canStart: boolean;
  isFull: boolean;
  started: boolean;
}

export interface CardView {
  round: number;
  mode: GameMode;
  role: Role;
  showsImpostorLabel: boolean;
  category: string;
  categoryId: string;
  word: string | null;
  hint: string | null;
  fakeWord: string | null;
  isImpostor: boolean;
  secondWord?: string | null;
  grid?: string[];
  question?: string | null;
}

export interface PhaseView {
  phase: RoomPhase;
  round: number;
  totalRounds: number;
  speakerId: string | null;
  speakerName: string | null;
  isMyTurn: boolean;
  order: string[];
  readyIds: string[];
  readyCount: number;
  readyTotal: number;
  votedIds: string[];
  votedCount: number;
  votesTotal: number;
  voteDeadline: number | null;
  grid: string[] | null;
  category: string | null;
  citizenQuestion: string | null;
  maestroId: string | null;
  maestroName: string | null;
  questionDeadline: number | null;
  lap: number | null;
  lapTotal: number | null;
  strokes: DrawStroke[];
  targetId: string | null;
  targetName: string | null;
  canCloseVote: boolean;
}

export interface ClueView {
  id: string;
  round: number;
  playerId: string;
  name: string;
  text: string;
  isMine: boolean;
}

export interface VoteProgressView {
  round: number;
  votedIds: string[];
  votedCount: number;
  total: number;
  complete: boolean;
}

export interface EliminationView {
  round: number;
  playerId: string;
  name: string;
  role: Role;
  tieBreak: boolean;
  tieBreakCandidates: string[];
  tieBreakCandidateNames: string[];
}

export interface LastChanceView {
  active: boolean;
  playerId: string | null;
  name: string | null;
  role: Role | null;
  isMyGuess: boolean;
  guessResult: { playerId: string; correct: boolean } | null;
}

export interface ScoreRowView {
  id: string;
  name: string;
  score: number;
  gain: number;
  isImpostor: boolean;
  eliminated: boolean;
}

export interface RoundResultView {
  round: number;
  totalRounds: number;
  mode: GameMode;
  word: string;
  secondWord: string | null;
  grid: string[] | null;
  category: string;
  citizenQuestion: string | null;
  strokes: DrawStroke[];
  accusedId: string;
  accusedName: string;
  accusedRole: Role | 'none';
  outcome: 'caught' | 'escaped' | 'timeout' | null;
  maestroId: string | null;
  infiltradoId: string | null;
  eliminated: ResultEliminated[];
  impostorIds: string[];
  citizensWin: boolean;
  escapeGuessed: boolean;
  timedOut: boolean;
  mrWhiteWon: boolean;
  bufonWon: boolean;
  roles: Record<string, Role> | null;
  tieBreak: boolean;
  tieBreakCandidates: string[];
  tieBreakCandidateNames: string[];
  gains: Record<string, number>;
  scores: Record<string, number>;
  finalRound: boolean;
  rows: ScoreRowView[];
  isHost: boolean;
  canNextRound: boolean;
}

export interface FinalView {
  podium: FinalStanding[];
  standings: FinalStanding[];
  myPlace: number | null;
}

export interface ChatMessageView {
  id: string;
  kind: 'chat' | 'system';
  playerId: string | null;
  name: string | null;
  text: string;
  at: number;
  mine: boolean;
}

export interface ChatView {
  messages: ChatMessageView[];
  unread: number;
}

export interface MeView {
  id: string;
  name: string;
}

export interface RoomView {
  connection: ConnectionStatus;
  reconnecting: boolean;
  reconnectAttempt: number;
  reconnectDelayMs: number | null;
  code: string | null;
  playerId: string | null;
  me: MeView | null;
  isHost: boolean;
  players: PlayerView[];
  lobby: LobbyView;
  voice: VoiceMember[];
  card: CardView | null;
  phase: PhaseView;
  clues: ClueView[];
  votes: VoteProgressView;
  elimination: EliminationView | null;
  lastChance: LastChanceView | null;
  result: RoundResultView | null;
  final: FinalView | null;
  chat: ChatView;
  roomClosed: RoomClosedMessage | null;
  error: RoomError | null;
}

function playerName(state: RoomState, playerId: string | null): string | null {
  if (playerId === null) return null;
  return state.players.find((player) => player.id === playerId)?.name ?? null;
}

function candidateNames(state: RoomState, ids: string[]): string[] {
  return ids.map((id) => playerName(state, id) ?? id);
}

export function selectRoomView(state: RoomState): RoomView {
  const isHost = state.playerId !== null && state.hostId === state.playerId;
  const me: OwnPlayer | null =
    state.playerId !== null && state.ownName !== null
      ? { id: state.playerId, name: state.ownName }
      : null;

  const players: PlayerView[] = state.players.map((player) => ({
    ...player,
    isHost: player.id === state.hostId,
    isMe: player.id === state.playerId,
    isSpeaker:
      (state.phase === 'clue' ||
        state.phase === 'answer' ||
        state.phase === 'draw') &&
      player.id === state.speakerId,
    ready: state.phase === 'ready' && state.readyIds.includes(player.id),
    voted: state.votedIds.includes(player.id),
  }));

  const readyTotal =
    state.readyTotal > 0
      ? state.readyTotal
      : state.order.length > 0
        ? state.order.length
        : state.players.length;
  const votesTotal =
    state.votesTotal > 0
      ? state.votesTotal
      : state.order.length > 0
        ? state.order.length
        : state.players.length;
  const votesComplete = votesTotal > 0 && state.votedIds.length >= votesTotal;

  const mode = state.settings?.mode ?? 'classic';
  const optionalRolesApply = mode !== 'infiltrado';
  const lobby: LobbyView = {
    code: state.code ?? '',
    hostId: state.hostId,
    players,
    settings: state.settings,
    isHost,
    canStart:
      !state.started &&
      isHost &&
      state.players.length >= minPlayersForMode(mode) &&
      (!optionalRolesApply ||
        ((state.settings?.mrWhite !== true ||
          state.players.length >= MIN_PLAYERS_WITH_OPTIONAL_ROLE) &&
          (state.settings?.bufon !== true ||
            state.players.length >= MIN_PLAYERS_WITH_OPTIONAL_ROLE))),
    isFull: state.players.length >= MAX_PLAYERS,
    started: state.started,
  };

  const card: CardView | null =
    state.card === null
      ? null
      : {
          round: state.card.round,
          mode: state.card.mode,
          role: state.card.role,
          showsImpostorLabel: state.card.showsImpostorLabel,
          category: state.card.category ?? '',
          categoryId: state.card.categoryId ?? '',
          word: state.card.word ?? null,
          hint: state.card.hint ?? null,
          fakeWord: state.card.fakeWord ?? null,
          isImpostor: state.card.role === 'impostor',
          ...(state.card.secondWord !== undefined
            ? { secondWord: state.card.secondWord }
            : {}),
          ...(state.card.grid !== undefined ? { grid: [...state.card.grid] } : {}),
          ...(state.card.question !== undefined
            ? { question: state.card.question }
            : {}),
        };

  const speakingPhase =
    state.phase === 'clue' || state.phase === 'answer' || state.phase === 'draw';
  const phase: PhaseView = {
    phase: state.phase,
    round: state.round,
    totalRounds: state.totalRounds,
    speakerId: state.speakerId,
    speakerName: playerName(state, state.speakerId),
    isMyTurn:
      speakingPhase &&
      state.speakerId !== null &&
      state.speakerId === state.playerId,
    order: state.order,
    readyIds: state.readyIds,
    readyCount: state.readyIds.length,
    readyTotal,
    votedIds: state.votedIds,
    votedCount: state.votedIds.length,
    votesTotal,
    voteDeadline: state.voteDeadline,
    grid: state.publicGrid,
    category: state.publicCategory,
    citizenQuestion: state.citizenQuestion,
    maestroId: state.maestroId,
    maestroName: playerName(state, state.maestroId),
    questionDeadline: state.questionDeadline,
    lap: state.lap,
    lapTotal: state.lapTotal,
    strokes: state.strokes,
    targetId: state.targetId,
    targetName: playerName(state, state.targetId),
    canCloseVote: isHost && state.phase === 'vote' && state.votedIds.length > 0,
  };

  const clues: ClueView[] = state.clues.map((clue, index) => ({
    id: `clue-${clue.round}-${index}`,
    round: clue.round,
    playerId: clue.playerId,
    name: clue.name,
    text: clue.text,
    isMine: clue.playerId === state.playerId,
  }));

  const votes: VoteProgressView = {
    round: state.round,
    votedIds: state.votedIds,
    votedCount: state.votedIds.length,
    total: votesTotal,
    complete: votesComplete,
  };

  const elimination: EliminationView | null =
    state.elimination === null
      ? null
      : {
          round: state.elimination.round,
          playerId: state.elimination.playerId,
          name: state.elimination.name,
          role: state.elimination.role,
          tieBreak: state.elimination.tieBreak,
          tieBreakCandidates: state.elimination.tieBreakCandidates,
          tieBreakCandidateNames: candidateNames(state, state.elimination.tieBreakCandidates),
        };

  let lastChance: LastChanceView | null = null;
  if (state.elimination !== null) {
    const targetId = state.elimination.playerId;
    lastChance = {
      active: state.phase === 'lastChance',
      playerId: targetId,
      name: state.elimination.name,
      role: state.elimination.role,
      isMyGuess: state.phase === 'lastChance' && state.playerId === targetId,
      guessResult:
        state.guessResult === null
          ? null
          : { playerId: state.guessResult.playerId, correct: state.guessResult.correct },
    };
  }

  let result: RoundResultView | null = null;
  if (state.result !== null) {
    const raw = state.result;
    const rows: ScoreRowView[] =
      state.players.length > 0
        ? state.players.map((player) => ({
            id: player.id,
            name: player.name,
            score: raw.scores[player.id] ?? 0,
            gain: raw.gains[player.id] ?? 0,
            isImpostor: raw.impostorIds.includes(player.id),
            eliminated: raw.eliminated.some((entry) => entry.id === player.id),
          }))
        : Object.keys(raw.scores).map((id) => ({
            id,
            name: id,
            score: raw.scores[id] ?? 0,
            gain: raw.gains[id] ?? 0,
            isImpostor: raw.impostorIds.includes(id),
            eliminated: raw.eliminated.some((entry) => entry.id === id),
          }));
    result = {
      round: raw.round,
      totalRounds: raw.totalRounds,
      mode: raw.mode,
      word: raw.word,
      secondWord: raw.secondWord ?? null,
      grid: raw.grid ?? null,
      category: raw.category,
      citizenQuestion: raw.citizenQuestion ?? null,
      strokes: copyStrokes(raw.strokes ?? state.strokes),
      accusedId: raw.accusedId,
      accusedName: playerName(state, raw.accusedId) ?? raw.accusedId,
      accusedRole: raw.accusedRole,
      outcome: raw.outcome ?? null,
      maestroId: raw.maestroId ?? null,
      infiltradoId: raw.infiltradoId ?? null,
      eliminated: raw.eliminated,
      impostorIds: raw.impostorIds,
      citizensWin: raw.citizensWin,
      escapeGuessed: raw.escapeGuessed,
      timedOut: raw.timedOut ?? false,
      mrWhiteWon: raw.mrWhiteWon ?? false,
      bufonWon: raw.bufonWon ?? false,
      roles: raw.roles ?? null,
      tieBreak: raw.tieBreak,
      tieBreakCandidates: raw.tieBreakCandidates,
      tieBreakCandidateNames: candidateNames(state, raw.tieBreakCandidates),
      gains: raw.gains,
      scores: raw.scores,
      finalRound: raw.finalRound,
      rows,
      isHost,
      canNextRound: isHost && state.phase === 'result',
    };
  }

  const final: FinalView | null =
    state.final === null
      ? null
      : {
          podium: state.final.podium,
          standings: state.final.standings,
          myPlace:
            state.playerId === null
              ? null
              : state.final.standings.find((row) => row.id === state.playerId)?.place ?? null,
        };

  const chat: ChatView = {
    messages: state.chat.map((entry) => ({
      id: entry.id,
      kind: entry.kind,
      playerId: entry.playerId ?? null,
      name: entry.name ?? null,
      text: entry.text,
      at: entry.at,
      mine: entry.kind === 'chat' && entry.playerId === state.playerId,
    })),
    unread: state.unreadChat,
  };

  return {
    connection: state.connection,
    reconnecting: state.connection === 'reconnecting',
    reconnectAttempt: state.reconnectAttempt,
    reconnectDelayMs: state.reconnectDelayMs,
    code: state.code,
    playerId: state.playerId,
    me,
    isHost,
    players,
    lobby,
    voice: state.voice,
    card,
    phase,
    clues,
    votes,
    elimination,
    lastChance,
    result,
    final,
    chat,
    roomClosed: state.roomClosed,
    error: state.error,
  };
}
