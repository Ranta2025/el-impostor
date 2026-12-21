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

export type GameMode =
  | 'classic'
  | 'incognito'
  | 'chaos'
  | 'dosPalabras'
  | 'camaleon';
export type GamePhase = 'ready' | 'clue' | 'vote' | 'lastChance' | 'result' | 'final';
export type RoomPhase = 'lobby' | GamePhase;
export type Role = 'impostor' | 'citizen' | 'mrWhite' | 'bufon';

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

export interface JoinMessage {
  type: 'join';
  name: string;
  token?: string;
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

export interface SkipMessage {
  type: 'skip';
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
  category: string;
  accusedId: string;
  accusedRole: Role;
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
  /** All active players' roles revealed for this round (S46). */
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
