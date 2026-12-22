/** Stored shape of a room and read-only questions about it. */

import {
  DIBUJO_MIN_PLAYERS,
  INFILTRADO_MIN_PLAYERS,
  MIN_PLAYERS,
  type ClueEntry,
  type DrawStroke,
  type GameMode,
  type Role,
  type RoomPhase,
  type RoomSettings,
  type VoiceMember,
} from '../../../shared/protocol';
import { Game, type GameSnapshot } from '../engine/game';

export const MODE_LABELS: Record<GameMode, string> = {
  classic: 'Clásico',
  incognito: 'Incógnito',
  chaos: 'Caos',
  dosPalabras: 'Dos palabras',
  camaleon: 'Camaleón',
  preguntas: 'Preguntas',
  infiltrado: 'Infiltrado',
  dibujo: 'Dibujo',
};

export function minPlayersForMode(mode: GameMode): number {
  if (mode === 'dibujo') return DIBUJO_MIN_PLAYERS;
  if (mode === 'infiltrado') return INFILTRADO_MIN_PLAYERS;
  return MIN_PLAYERS;
}

export const DEFAULT_SETTINGS: RoomSettings = {
  mode: 'classic',
  categories: ['comida', 'cine', 'futbol'],
  impostors: 1,
  hint: true,
  rounds: 5,
  mrWhite: false,
  bufon: false,
  contrarreloj: false,
};

export interface StoredPlayer {
  id: string;
  name: string;
  token: string;
  connected: boolean;
  left: boolean;
  disconnectDeadline: number | null;
}

export interface StoredChat {
  playerId: string;
  name: string;
  text: string;
  at: number;
}

export interface StoredLastElimination {
  playerId: string;
  role: Role;
  tieBreak: boolean;
  tieBreakCandidates: string[];
}

/** A disconnected speaker's pending skip (F9), bound to one turn. */
export interface StoredTurnGrace {
  at: number;
  playerId: string;
  phase: RoomPhase;
  round: number;
  lap: number;
}

export interface StoredRoomState {
  version: 1;
  code: string;
  createdAt: number;
  players: StoredPlayer[];
  nextPlayerId: number;
  hostId: string | null;
  started: boolean;
  settings: RoomSettings;
  phase: RoomPhase;
  game: GameSnapshot | null;
  readyIds: string[];
  speakerIndex: number;
  votes: Record<string, string>;
  lastElimination: StoredLastElimination | null;
  chat: StoredChat[];
  chatRate: Record<string, number[]>;
  emptySince: number | null;
  expiryAt: number | null;
  alarmAt: number | null;
  /** Contrarreloj vote deadline epoch ms (S47); null outside a timed vote. */
  voteDeadline: number | null;
  /** Infiltrado questioning deadline epoch ms (S51); null outside questioning. */
  questionDeadline: number | null;
  /** Dibujo public strokes for the current round (S52); in-memory round state. */
  strokes: DrawStroke[];
  /** Dibujo current lap (1-based) and total laps for the round (S52). */
  drawLap: number;
  drawLapTotal: number;
  /** Voice call members in join order (S45); missing in rooms stored before voice. */
  voice: VoiceMember[];
  /** Clues of the current clue round (F5); absent until a clue round starts. */
  clues?: ClueEntry[];
  /** Pending skip of a disconnected speaker (F9). */
  turnGrace?: StoredTurnGrace | null;
}

export function nameKey(name: string): string {
  return name.trim().replace(/\s+/g, ' ').toLowerCase();
}

export function activePlayers(state: StoredRoomState): StoredPlayer[] {
  return state.players.filter((player) => !player.left);
}

export function activeCount(state: StoredRoomState): number {
  return activePlayers(state).length;
}

export function connectedCount(state: StoredRoomState): number {
  return activePlayers(state).filter((player) => player.connected).length;
}

export function isActivePlayer(state: StoredRoomState, playerId: string): boolean {
  return state.players.some((player) => player.id === playerId && !player.left);
}

export function playerIndex(state: StoredRoomState, playerId: string): number {
  return state.players.findIndex((player) => player.id === playerId);
}

/* --------------------------------- voice (S45) ------------------------------- */

export function voiceMember(state: StoredRoomState, playerId: string): VoiceMember | undefined {
  return state.voice.find((member) => member.playerId === playerId);
}

export function restoreGame(state: StoredRoomState): Game | null {
  if (state.game === null) return null;
  return Game.restore(state.game);
}

export function currentGame(state: StoredRoomState): Game | null {
  return restoreGame(state);
}

export function currentOrder(state: StoredRoomState, game: Game): string[] {
  const round = game.current;
  if (round === null) return [];
  return round.activeOrder
    .map((index) => state.players[index]?.id)
    .filter((id): id is string => id !== undefined);
}

export function hasTurnGrace(state: StoredRoomState, game: Game, playerId: string): boolean {
  const grace = state.turnGrace;
  return (
    !!grace &&
    grace.playerId === playerId &&
    grace.phase === state.phase &&
    grace.round === game.current?.number &&
    grace.lap === state.drawLap
  );
}

/** The grace dies as soon as the turn moves to anybody else (F9). */
export function dropStaleTurnGrace(state: StoredRoomState, order: string[]): void {
  if (state.turnGrace && order[state.speakerIndex] !== state.turnGrace.playerId) {
    state.turnGrace = null;
  }
}
