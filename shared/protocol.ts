/**
 * Shared wire protocol for the online El Impostor server, Flutter client and
 * React PWA. Client-to-server and server-to-client messages are discriminated
 * unions on `type`. No runtime dependencies and no secret-bearing fields are
 * ever broadcast.
 */

export const ROOM_CODE_ALPHABET = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
export const ROOM_CODE_LENGTH = 6;
export const MIN_PLAYERS = 3;
export const MAX_PLAYERS = 20;
export const DEFAULT_ROUNDS = 5;
export const ROOM_EXPIRY_MS = 6 * 60 * 60 * 1000;
export const RECONNECT_GRACE_MS = 30 * 1000;
export const MAX_MESSAGE_BYTES = 4096;
export const MAX_CHAT_LENGTH = 200;
export const CHAT_LIMIT = 5;
export const CHAT_WINDOW_MS = 10 * 1000;
export const CHAT_HISTORY_LIMIT = 50;
export const MAX_CLUE_LENGTH = 24;
export const SOCKET_LIMIT = 20;
export const SOCKET_WINDOW_MS = 1000;
/** Voice (S45): peer-to-peer audio mesh, at most this many players talking. */
export const MAX_VOICE_MEMBERS = 8;
/** Voice signals carry a full SDP with gathered candidates, so they get a larger cap. */
export const MAX_VOICE_SIGNAL_BYTES = 16 * 1024;
/** Optional roles need at least this many players (S46). */
export const MIN_PLAYERS_WITH_OPTIONAL_ROLE = 5;
/** Contrarreloj vote phase duration in ms (S47). */
export const VOTE_DURATION_MS = 90 * 1000;
/** Camaleón shows a 4×4 grid from one category (S49). */
export const CAMALEON_GRID_SIZE = 16;
/** Infiltrado questioning phase duration in ms (S51). */
export const INFILTRADO_QUESTION_MS = 240 * 1000;
/** Dibujo has at least 4 players and two laps by default (S52). */
export const DIBUJO_MIN_PLAYERS = 4;
export const INFILTRADO_MIN_PLAYERS = 4;
export const DEFAULT_DRAW_LAPS = 2;
/** Bounds for public drawing strokes (S52). */
export const MAX_STROKE_POINTS = 500;
export const MAX_STROKES = 200;
/** A full stroke does not fit in MAX_MESSAGE_BYTES, so drawStroke gets its own cap (F1). */
export const MAX_STROKE_MESSAGE_BYTES = 32 * 1024;
/** Decimals kept for normalized stroke coordinates (F1). */
export const STROKE_DECIMALS = 4;
/** How long a disconnected speaker keeps the turn before it is skipped (F9). */
export const TURN_GRACE_MS = 10 * 1000;
/**
 * Heartbeat (F13). The server answers these exact frames without waking the
 * room, so clients must send PING_FRAME byte for byte.
 */
export const PING_FRAME = '{"type":"ping"}';
export const PONG_FRAME = '{"type":"pong"}';
/** The same player opened the room elsewhere: do not reconnect (F4). */
export const CLOSE_REPLACED = 4001;
/** The front door could not find the room: do not reconnect (F4). */
export const CLOSE_ROOM_NOT_FOUND = 4404;

export type GameMode =
  | 'classic'
  | 'incognito'
  | 'chaos'
  | 'dosPalabras'
  | 'camaleon'
  | 'preguntas'
  | 'infiltrado'
  | 'dibujo';
export type GamePhase =
  | 'ready'
  | 'maestro'
  | 'answer'
  | 'questionReveal'
  | 'questioning'
  | 'draw'
  | 'clue'
  | 'vote'
  | 'lastChance'
  | 'result'
  | 'final';
export type RoomPhase = 'lobby' | GamePhase;
export type Role =
  | 'impostor'
  | 'citizen'
  | 'mrWhite'
  | 'bufon'
  | 'maestro'
  | 'infiltrado'
  | 'bystander';

export interface RoomSettings {
  mode: GameMode;
  categories: string[];
  impostors: number;
  hint: boolean;
  rounds: number;
  /** Optional roles (S46); omitted/false means off. */
  mrWhite?: boolean;
  bufon?: boolean;
  /** Contrarreloj 90 s vote timer (S47); omitted/false means off. */
  contrarreloj?: boolean;
}

export interface PublicPlayer {
  id: string;
  name: string;
  connected: boolean;
}

/** A player currently in the room's voice call, in join order. */
export interface VoiceMember {
  playerId: string;
  muted: boolean;
}

/** WebRTC session description relayed between two voice members (non-trickle ICE). */
export interface VoiceSignalData {
  kind: 'offer' | 'answer';
  sdp: string;
}

export interface OwnPlayer {
  id: string;
  name: string;
}

/* ------------------------------ client -> server ------------------------- */

/** Optional features a client understands; clients up to 0.3.0 send none (F18). */
export type ClientCapability = 'strokeDelta';

export interface JoinMessage {
  type: 'join';
  name: string;
  token?: string;
  caps?: ClientCapability[];
}

export interface SettingsMessage {
  type: 'settings';
  mode: GameMode;
  categories: string[];
  impostors: number;
  hint: boolean;
  rounds: number;
  /** Optional roles (S46); omitted/false means off. */
  mrWhite?: boolean;
  bufon?: boolean;
  /** Contrarreloj 90 s vote timer (S47); omitted/false means off. */
  contrarreloj?: boolean;
}

export interface StartMessage {
  type: 'start';
}

export interface ReadyMessage {
  type: 'ready';
}

export interface ClueMessage {
  type: 'clue';
  text: string;
}

/** Host moves on without the player holding up ready, clue, draw or lastChance (F14). */
export interface SkipMessage {
  type: 'skip';
  /** Step the player saw when skipping; the server ignores the skip if it is over. */
  phase?: RoomPhase;
  speakerId?: string;
}

export interface VoteMessage {
  type: 'vote';
  target: string;
}

export interface CloseVoteMessage {
  type: 'closeVote';
}

export interface GuessMessage {
  type: 'guess';
  word: string;
}

export interface NextRoundMessage {
  type: 'nextRound';
}

/** Preguntas: host advances the answer turn / reveal to vote (S50). */
export interface NextAnswerMessage {
  type: 'nextAnswer';
}

/** Infiltrado: host deals cards after the public Maestro announcement (S51). */
export interface DealCardsMessage {
  type: 'dealCards';
}

/** Infiltrado: host announces the word was guessed and opens the vote (S51). */
export interface InfiltradoGuessedMessage {
  type: 'infiltradoGuessed';
}

/** Dibujo: current drawer confirms one continuous stroke, normalized 0..1 (S52). */
export interface DrawStrokeMessage {
  type: 'drawStroke';
  points: Array<[number, number]>;
}

/** Host sends the room back to the lobby after the final podium (F24). */
export interface PlayAgainMessage {
  type: 'playAgain';
}

/** Heartbeat; always sent as PING_FRAME (F13). */
export interface PingMessage {
  type: 'ping';
}

export interface ChatMessage {
  type: 'chat';
  text: string;
}

/** Optional explicit leave; closing the socket behaves the same. */
export interface LeaveMessage {
  type: 'leave';
}

export interface VoiceJoinMessage {
  type: 'voiceJoin';
}

export interface VoiceLeaveMessage {
  type: 'voiceLeave';
}

export interface VoiceMuteMessage {
  type: 'voiceMute';
  muted: boolean;
}

export interface VoiceSignalMessage {
  type: 'voiceSignal';
  to: string;
  data: VoiceSignalData;
}

export type ClientMessage =
  | JoinMessage
  | SettingsMessage
  | StartMessage
  | ReadyMessage
  | ClueMessage
  | SkipMessage
  | VoteMessage
  | CloseVoteMessage
  | GuessMessage
  | NextRoundMessage
  | NextAnswerMessage
  | DealCardsMessage
  | InfiltradoGuessedMessage
  | DrawStrokeMessage
  | PlayAgainMessage
  | PingMessage
  | ChatMessage
  | LeaveMessage
  | VoiceJoinMessage
  | VoiceLeaveMessage
  | VoiceMuteMessage
  | VoiceSignalMessage;

/* ------------------------------ server -> client ------------------------- */

export interface JoinedMessage {
  type: 'joined';
  code: string;
  playerId: string;
  token: string;
  you: OwnPlayer;
  hostId: string;
  started: boolean;
}

export interface LobbyMessage {
  type: 'lobby';
  code: string;
  hostId: string;
  started: boolean;
  players: PublicPlayer[];
  settings: RoomSettings;
  /** Voice call members in join order (S45). Optional so older clients ignore it. */
  voice?: VoiceMember[];
}

export interface CardMessage {
  type: 'card';
  round: number;
  mode: GameMode;
  role: Role;
  showsImpostorLabel: boolean;
  /** Category name; omitted for Mr. White (no category, S46). */
  category?: string;
  categoryId?: string;
  /** Secret word (citizens/Bufón; also Camaleón secret word). Dos palabras: first word for citizens/Bufón, the one visible word for the impostor. */
  word?: string;
  /** Dos palabras second word for citizens and Bufón (S48). */
  secondWord?: string;
  /** Classic/chaos impostor hint when hints are on. Never sent in Dos palabras/Camaleón. */
  hint?: string;
  /** Incógnito impostor fake word of the same category. */
  fakeWord?: string;
  /** Camaleón 4×4 grid including the secret word (S49); plain for impostor and Mr. White. */
  grid?: string[];
  /** Preguntas question for this player (S50); omitted for Mr. White. */
  question?: string;
}

/** One clue already given in the current clue round (F5). */
export interface ClueEntry {
  playerId: string;
  name: string;
  text: string;
}

/** One public drawing stroke, normalized to a 0..1 square (S52). */
export interface DrawStroke {
  playerId: string;
  points: Array<[number, number]>;
}

export interface PhaseMessage {
  type: 'phase';
  phase: GamePhase;
  round: number;
  totalRounds: number;
  speakerId?: string;
  order?: string[];
  readyIds?: string[];
  votedIds?: string[];
  targetId?: string;
  /** Contrarreloj server-authoritative vote deadline epoch ms (only in vote when enabled, S47). */
  voteDeadline?: number;
  /** Camaleón public 4×4 grid (ready/clue/vote/lastChance, S49). */
  grid?: string[];
  /** Camaleón public category name (ready/clue/vote/lastChance, S49). */
  category?: string;
  /** Preguntas citizens question revealed publicly in questionReveal (S50). */
  citizenQuestion?: string;
  /** Infiltrado public Maestro player id in the maestro phase (S51). */
  maestroId?: string;
  /** Infiltrado server-authoritative 4:00 questioning deadline epoch ms (S51). */
  questionDeadline?: number;
  /** Dibujo current lap (1-based) and total laps in draw phase (S52). */
  lap?: number;
  lapTotal?: number;
  /** Dibujo public strokes in draw/vote/lastChance phases (S52). */
  strokes?: DrawStroke[];
  /**
   * Sent instead of `strokes` to `strokeDelta` clients when a stroke was just
   * added (F18). `strokeCount` is the total including `newStroke`.
   */
  newStroke?: DrawStroke;
  strokeCount?: number;
  /** Server epoch ms when sent; clients use it to correct their clock (F11). */
  serverNow?: number;
  /** Clues so far; only in the private view sent on (re)join, replaces the list (F5). */
  clues?: ClueEntry[];
}

export interface ReadyStateMessage {
  type: 'ready';
  round: number;
  playerId: string;
  readyIds: string[];
  total: number;
}

export interface ClueBroadcastMessage {
  type: 'clue';
  round: number;
  playerId: string;
  name: string;
  text: string;
}

export interface VoteBroadcastMessage {
  type: 'vote';
  round: number;
  voterId: string;
  votedIds: string[];
  total: number;
  /** Contrarreloj server-authoritative vote deadline epoch ms when enabled (S47). */
  voteDeadline?: number;
  /** Camaleón public 4×4 grid (S49). */
  grid?: string[];
  /** Dibujo public strokes while voting (S52); omitted for `strokeDelta` clients (F18). */
  strokes?: DrawStroke[];
  /** Server epoch ms when sent, next to `voteDeadline` (F11). */
  serverNow?: number;
}

export interface EliminatedMessage {
  type: 'eliminated';
  round: number;
  playerId: string;
  name: string;
  role: Role;
  tieBreak: boolean;
  tieBreakCandidates: string[];
}

export interface GuessResultMessage {
  type: 'guessResult';
  round: number;
  playerId: string;
  correct: boolean;
}

export interface ResultEliminated {
  id: string;
  name: string;
  role: Role;
}

export interface ResultMessage {
  type: 'result';
  round: number;
  totalRounds: number;
  mode: GameMode;
  word: string;
  /** Dos palabras second secret word (S48). */
  secondWord?: string;
  /** Camaleón 4×4 grid with the secret word highlighted via `word` (S49). */
  grid?: string[];
  /** Preguntas citizens question revealed in the result (S50). */
  citizenQuestion?: string;
  /** Dibujo final drawing of the round (S52). */
  strokes?: DrawStroke[];
  category: string;
  accusedId: string;
  /** Infiltrado timeout has no accused (`none`); classic modes keep a role. */
  accusedRole: Role | 'none';
  eliminated: ResultEliminated[];
  impostorIds: string[];
  citizensWin: boolean;
  escapeGuessed: boolean;
  /** Contrarreloj timeout outcome (S47). */
  timedOut?: boolean;
  /** Mr. White guessed the word and won alone (S46). */
  mrWhiteWon?: boolean;
  /** Bufón was voted out and won alone (S46). */
  bufonWon?: boolean;
  /** Infiltrado outcome (S51). */
  outcome?: 'caught' | 'escaped' | 'timeout';
  /** Infiltrado public Maestro and secret Infiltrado player ids (S51). */
  maestroId?: string;
  infiltradoId?: string;
  /** All active players' roles revealed for this round (S46/S51). */
  roles?: Record<string, Role>;
  tieBreak: boolean;
  tieBreakCandidates: string[];
  gains: Record<string, number>;
  scores: Record<string, number>;
  finalRound: boolean;
}

export interface FinalStanding {
  id: string;
  name: string;
  score: number;
  place: number;
}

export interface FinalMessage {
  type: 'final';
  podium: FinalStanding[];
  standings: FinalStanding[];
}

export interface ChatBroadcastMessage {
  type: 'chat';
  playerId: string;
  name: string;
  text: string;
  at: number;
}

export interface SystemMessage {
  type: 'system';
  text: string;
  at: number;
}

/** Heartbeat answer; always PONG_FRAME (F13). */
export interface PongMessage {
  type: 'pong';
}

/** Delivered only to `to`; `from` is the sending voice member. */
export interface VoiceSignalBroadcastMessage {
  type: 'voiceSignal';
  from: string;
  data: VoiceSignalData;
}

export interface RoomClosedMessage {
  type: 'roomClosed';
  reason: 'host_left';
  message: string;
}

export type ErrorCode =
  | 'not_implemented'
  | 'not_found'
  | 'invalid_body'
  | 'invalid_json'
  | 'invalid_message'
  | 'unknown_message'
  | 'join_required'
  | 'already_joined'
  | 'invalid_name'
  | 'name_taken'
  | 'full'
  | 'started'
  | 'invalid_token'
  | 'not_host'
  | 'invalid_settings'
  | 'not_enough_players'
  | 'wrong_phase'
  | 'not_your_turn'
  | 'invalid_clue'
  | 'invalid_target'
  | 'self_vote'
  | 'no_votes'
  | 'invalid_chat'
  | 'invalid_guess'
  | 'invalid_stroke'
  | 'rate_limited'
  | 'voice_full'
  | 'invalid_voice';

export interface ErrorMessage {
  type: 'error';
  code: ErrorCode;
  message: string;
}

export type ServerMessage =
  | JoinedMessage
  | LobbyMessage
  | CardMessage
  | PhaseMessage
  | ReadyStateMessage
  | ClueBroadcastMessage
  | VoteBroadcastMessage
  | EliminatedMessage
  | GuessResultMessage
  | ResultMessage
  | FinalMessage
  | ChatBroadcastMessage
  | SystemMessage
  | RoomClosedMessage
  | PongMessage
  | VoiceSignalBroadcastMessage
  | ErrorMessage;

/* ---------------------------------- HTTP --------------------------------- */

export interface CreateRoomResponse {
  code: string;
}

export interface RoomInfoResponse {
  exists: boolean;
  players: number;
  started: boolean;
}

export interface CategoryInfo {
  id: string;
  name: string;
  wordCount: number;
}

export type CategoriesResponse = CategoryInfo[];

export interface HttpErrorBody {
  error: {
    code: string;
    message: string;
  };
}
