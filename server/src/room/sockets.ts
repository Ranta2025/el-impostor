/** Per-socket identity and the private view of one player. */

import { type ClientCapability, type ServerMessage } from '../../../shared/protocol';
import {
  type StoredPlayer,
  type StoredRoomState,
  playerIndex,
  currentGame,
  currentOrder,
} from './state';
import { isRecord, parseCaps } from './validation';
import {
  withServerNow,
  phaseExtras,
  clueView,
  eliminatedMessage,
  cardMessage,
  resultMessage,
  finalMessage,
} from './messages';

export interface SocketAttachment {
  playerId: string | null;
  caps: ClientCapability[];
}

export function attachmentOf(ws: WebSocket): SocketAttachment {
  const raw: unknown = ws.deserializeAttachment();
  if (isRecord(raw) && (typeof raw.playerId === 'string' || raw.playerId === null)) {
    return { playerId: raw.playerId, caps: parseCaps(raw.caps) };
  }
  return { playerId: null, caps: [] };
}

export function setAttachment(
  ws: WebSocket,
  playerId: string | null,
  caps: ClientCapability[],
): void {
  ws.serializeAttachment({ playerId, caps } satisfies SocketAttachment);
}

export function wsSetEmptyAttachment(ws: WebSocket): void {
  ws.serializeAttachment({ playerId: null, caps: [] } satisfies SocketAttachment);
}

export function sendTo(ws: WebSocket, message: ServerMessage): void {
  try {
    ws.send(JSON.stringify(withServerNow(message)));
  } catch {
    // The socket is already closing.
  }
}

export function replayChat(ws: WebSocket, state: StoredRoomState): void {
  for (const entry of state.chat) {
    sendTo(ws, {
      type: 'chat',
      playerId: entry.playerId,
      name: entry.name,
      text: entry.text,
      at: entry.at,
    });
  }
}

export function sendCurrentView(ws: WebSocket, state: StoredRoomState, player: StoredPlayer): void {
  const game = currentGame(state);
  if (game === null) return;
  const round = game.current;
  if (round === null) return;
  const index = playerIndex(state, player.id);
  if (index < 0) return;
  if (state.phase !== 'maestro') {
    sendTo(ws, cardMessage(round, index));
  }
  const order = currentOrder(state, game);
  const base = {
    type: 'phase' as const,
    round: round.number,
    totalRounds: state.settings.rounds,
  };
  if (state.phase === 'maestro') {
    const maestro = round.maestro === null ? undefined : state.players[round.maestro];
    sendTo(ws, {
      ...base,
      phase: 'maestro',
      maestroId: maestro?.id,
      order,
    });
  } else if (state.phase === 'ready') {
    sendTo(ws, {
      ...base,
      phase: 'ready',
      readyIds: [...state.readyIds],
      order,
      ...phaseExtras(state, round),
    });
  } else if (state.phase === 'clue') {
    sendTo(ws, {
      ...base,
      phase: 'clue',
      speakerId: order[state.speakerIndex],
      order,
      ...phaseExtras(state, round),
      ...clueView(state),
    });
  } else if (state.phase === 'draw') {
    sendTo(ws, {
      ...base,
      phase: 'draw',
      speakerId: order[state.speakerIndex],
      order,
      ...phaseExtras(state, round),
    });
  } else if (state.phase === 'answer') {
    sendTo(ws, {
      ...base,
      phase: 'answer',
      speakerId: order[state.speakerIndex],
      order,
    });
  } else if (state.phase === 'questionReveal') {
    sendTo(ws, {
      ...base,
      phase: 'questionReveal',
      order,
      citizenQuestion: round.questionPair?.citizens ?? round.word.word,
    });
  } else if (state.phase === 'questioning') {
    sendTo(ws, {
      ...base,
      phase: 'questioning',
      order,
      ...phaseExtras(state, round),
      ...(state.questionDeadline === null
        ? {}
        : { questionDeadline: state.questionDeadline }),
    });
  } else if (state.phase === 'vote') {
    sendTo(ws, {
      ...base,
      phase: 'vote',
      order,
      votedIds: Object.keys(state.votes),
      ...phaseExtras(state, round),
      ...clueView(state),
      ...(state.voteDeadline === null ? {} : { voteDeadline: state.voteDeadline }),
    });
  } else if (state.phase === 'lastChance') {
    const eliminated = eliminatedMessage(state, round.number);
    if (eliminated !== null) sendTo(ws, eliminated);
    sendTo(ws, {
      ...base,
      phase: 'lastChance',
      order,
      targetId: state.lastElimination?.playerId,
      ...phaseExtras(state, round),
    });
  } else if (state.phase === 'result') {
    if (round.result !== null) sendTo(ws, resultMessage(state, game));
  } else if (state.phase === 'final') {
    sendTo(ws, finalMessage(state, game));
  }
}
