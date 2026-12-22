/** Builders for the messages the room sends. */

import {
  type CardMessage,
  type ClueEntry,
  type DrawStroke,
  type EliminatedMessage,
  type ErrorCode,
  type ErrorMessage,
  type FinalMessage,
  type FinalStanding,
  type JoinedMessage,
  type LobbyMessage,
  type PublicPlayer,
  type ResultMessage,
  type Role,
  type ServerMessage,
} from '../../../shared/protocol';
import { Game } from '../engine/game';
import {
  type StoredPlayer,
  type StoredRoomState,
  activePlayers,
  isActivePlayer,
  playerIndex,
} from './state';

/** Phase and vote messages with a deadline also carry the server clock (F11). */
export function withServerNow(message: ServerMessage): ServerMessage {
  if (message.type === 'phase') {
    if (message.voteDeadline === undefined && message.questionDeadline === undefined) {
      return message;
    }
    return { ...message, serverNow: Date.now() };
  }
  if (message.type === 'vote' && message.voteDeadline !== undefined) {
    return { ...message, serverNow: Date.now() };
  }
  return message;
}

export function protocolError(code: ErrorCode, message: string): ErrorMessage {
  return { type: 'error', code, message };
}

export function copyStrokes(state: StoredRoomState): DrawStroke[] {
  return state.strokes.map((stroke) => ({
    playerId: stroke.playerId,
    points: stroke.points.map((point) => [point[0], point[1]] as [number, number]),
  }));
}

export function phaseExtras(
  state: StoredRoomState,
  round: NonNullable<Game['current']>,
): {
  grid?: string[];
  category?: string;
  strokes?: DrawStroke[];
  lap?: number;
  lapTotal?: number;
  maestroId?: string;
} {
  if (round.mode === 'camaleon' && round.camaleonGrid !== null) {
    return { grid: [...round.camaleonGrid], category: round.category.name };
  }
  if (round.mode === 'infiltrado') {
    const maestro =
      round.maestro === null ? undefined : state.players[round.maestro];
    return {
      category: round.category.name,
      ...(maestro === undefined ? {} : { maestroId: maestro.id }),
    };
  }
  if (round.mode === 'dibujo') {
    return {
      strokes: copyStrokes(state),
      lap: state.drawLap,
      lapTotal: state.drawLapTotal,
    };
  }
  return {};
}

export function lobbyMessage(state: StoredRoomState): LobbyMessage {
  const players: PublicPlayer[] = activePlayers(state).map((player) => ({
    id: player.id,
    name: player.name,
    connected: player.connected,
  }));
  return {
    type: 'lobby',
    code: state.code,
    hostId: state.hostId ?? '',
    started: state.started,
    players,
    settings: {
      ...state.settings,
      categories: [...state.settings.categories],
    },
    voice: state.voice.map((member) => ({ ...member })),
  };
}

export function joinedMessage(state: StoredRoomState, player: StoredPlayer): JoinedMessage {
  return {
    type: 'joined',
    code: state.code,
    playerId: player.id,
    token: player.token,
    you: { id: player.id, name: player.name },
    hostId: state.hostId ?? player.id,
    started: state.started,
  };
}

export function clueView(state: StoredRoomState): { clues?: ClueEntry[] } {
  return state.clues === undefined ? {} : { clues: [...state.clues] };
}

export function eliminatedMessage(
  state: StoredRoomState,
  round: number,
): EliminatedMessage | null {
  const last = state.lastElimination;
  if (last === null) return null;
  const player = state.players.find((candidate) => candidate.id === last.playerId);
  if (player === undefined) return null;
  return {
    type: 'eliminated',
    round,
    playerId: last.playerId,
    name: player.name,
    role: last.role,
    tieBreak: last.tieBreak,
    tieBreakCandidates: last.tieBreakCandidates,
  };
}

export function cardMessage(round: NonNullable<Game['current']>, playerIndex: number): CardMessage {
  const card = round.cardFor(playerIndex);
  const message: CardMessage = {
    type: 'card',
    round: round.number,
    mode: round.mode,
    // In Incógnito and Preguntas the impostor must not learn the role (F16).
    role:
      card.role === 'impostor' &&
      (round.mode === 'incognito' || round.mode === 'preguntas')
        ? 'citizen'
        : card.role,
    showsImpostorLabel: card.showsImpostorLabel,
  };
  if (card.categoryName !== null) {
    message.category = card.categoryName;
    message.categoryId = round.category.id;
  }
  if (card.role === 'impostor') {
    if (
      round.mode === 'incognito' ||
      round.mode === 'dosPalabras' ||
      round.mode === 'camaleon'
    ) {
      if (card.text !== null) message.word = card.text;
    } else if (round.mode === 'preguntas') {
      // Preguntas cards carry only their question, never a hint or word.
    } else if (card.text !== null) {
      message.hint = card.text;
    }
  } else {
    if (card.text !== null) message.word = card.text;
    if (card.secondWord !== null) message.secondWord = card.secondWord;
  }
  if (card.grid !== null) message.grid = [...card.grid];
  if (card.question !== null) message.question = card.question;
  return message;
}

export function resultMessage(state: StoredRoomState, game: Game): ResultMessage {
  const round = game.current;
  if (round === null || round.result === null) {
    throw new Error('No round result to report');
  }
  const result = round.result;
  const eliminated = result.eliminated.map((index) => {
    const player = state.players[index]!;
    return {
      id: player.id,
      name: player.name,
      role: round.roleFor(index),
    };
  });
  const impostorIds = [...round.impostors]
    .sort((a, b) => a - b)
    .map((index) => state.players[index]!)
    .filter((player) => !player.left)
    .map((player) => player.id);
  const roles: Record<string, Role> = {};
  for (let i = 0; i < state.players.length; i++) {
    const player = state.players[i]!;
    if (player.left) continue;
    roles[player.id] = round.roleFor(i);
  }
  const gains: Record<string, number> = {};
  for (const [key, value] of Object.entries(result.gains)) {
    const player = state.players[Number(key)];
    if (player && !player.left) gains[player.id] = value;
  }
  const scores: Record<string, number> = {};
  for (let i = 0; i < state.players.length; i++) {
    if (state.players[i]!.left) continue;
    scores[state.players[i]!.id] = game.scores[i] ?? 0;
  }
  const accusedIndex = result.timedOut
    ? -1
    : result.eliminated.length > 0
      ? result.accused
      : state.lastElimination === null
        ? -1
        : playerIndex(state, state.lastElimination.playerId);
  const accusedPlayer = accusedIndex >= 0 ? state.players[accusedIndex] : undefined;
  const last = state.lastElimination;
  const tieBreakCandidates = result.timedOut
    ? []
    : (last?.tieBreakCandidates ?? []).filter((id) =>
        isActivePlayer(state, id),
      );
  const questionMode = round.mode === 'preguntas';
  const citizenQuestion = questionMode
    ? (round.questionPair?.citizens ?? round.word.word)
    : undefined;
  const word = questionMode ? (citizenQuestion ?? round.word.word) : round.word.word;
  let accusedRole: ResultMessage['accusedRole'];
  if (accusedIndex >= 0) {
    accusedRole = round.roleFor(accusedIndex);
  } else if (round.mode === 'infiltrado') {
    accusedRole = 'none';
  } else {
    accusedRole = 'citizen';
  }
  const message: ResultMessage = {
    type: 'result',
    round: round.number,
    totalRounds: state.settings.rounds,
    mode: round.mode,
    word,
    category: round.category.name,
    accusedId: accusedPlayer?.id ?? '',
    accusedRole,
    eliminated,
    impostorIds,
    citizensWin: result.citizensWin,
    escapeGuessed: result.escapeGuessed,
    timedOut: result.timedOut,
    mrWhiteWon: result.mrWhiteWon,
    bufonWon: result.bufonWon,
    roles,
    tieBreak: result.timedOut ? false : (last?.tieBreak ?? false),
    tieBreakCandidates,
    gains,
    scores,
    finalRound: round.number >= state.settings.rounds,
  };
  if (citizenQuestion !== undefined) message.citizenQuestion = citizenQuestion;
  if (round.secondWord !== null) message.secondWord = round.secondWord.word;
  if (round.camaleonGrid !== null) message.grid = [...round.camaleonGrid];
  if (round.mode === 'dibujo') message.strokes = copyStrokes(state);
  if (round.mode === 'infiltrado') {
    message.outcome = result.infiltradoCaught
      ? 'caught'
      : result.infiltradoWon
        ? 'escaped'
        : 'timeout';
    const maestro =
      round.maestro === null ? undefined : state.players[round.maestro];
    const infiltrado =
      round.infiltrado === null ? undefined : state.players[round.infiltrado];
    message.maestroId = maestro?.id ?? '';
    message.infiltradoId = infiltrado?.id ?? '';
  }
  return message;
}

export function finalMessage(state: StoredRoomState, game: Game): FinalMessage {
  const rows = state.players
    .map((player, index) => ({
      index,
      id: player.id,
      name: player.name,
      score: game.scores[index] ?? 0,
      left: player.left,
    }))
    .filter((row) => !row.left);
  rows.sort((a, b) => b.score - a.score || a.index - b.index);
  const standings: FinalStanding[] = rows.map((row, position) => ({
    id: row.id,
    name: row.name,
    score: row.score,
    place: position + 1,
  }));
  return {
    type: 'final',
    podium: standings.slice(0, Math.min(3, standings.length)),
    standings,
  };
}
