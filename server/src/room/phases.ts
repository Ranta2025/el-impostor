/** Phase transitions of a round, from the deal to the vote. */

import {
  DEFAULT_DRAW_LAPS,
  INFILTRADO_QUESTION_MS,
  VOTE_DURATION_MS,
  type DrawStroke,
  type PhaseMessage,
  type ServerMessage,
  type SystemMessage,
} from '../../../shared/protocol';
import { Game } from '../engine/game';
import {
  type StoredRoomState,
  isActivePlayer,
  playerIndex,
  currentGame,
  currentOrder,
  hasTurnGrace,
  dropStaleTurnGrace,
} from './state';
import { phaseExtras, lobbyMessage, cardMessage } from './messages';
import { attachmentOf, sendTo } from './sockets';

export abstract class RoomPhases {
  protected readonly ctx: DurableObjectState;

  constructor(ctx: DurableObjectState) {
    this.ctx = ctx;
  }

  /** `delta`, when given, replaces `message` for `strokeDelta` sockets (F18). */
  protected broadcast(
    state: StoredRoomState,
    message: ServerMessage,
    delta?: ServerMessage,
  ): void {
    for (const ws of this.ctx.getWebSockets()) {
      const { playerId, caps } = attachmentOf(ws);
      if (playerId === null) continue;
      if (!isActivePlayer(state, playerId)) continue;
      sendTo(
        ws,
        delta !== undefined && caps.includes('strokeDelta') ? delta : message,
      );
    }
  }

  /** Broadcasts a phase; after a new stroke, delta clients only get that stroke. */
  protected broadcastPhase(
    state: StoredRoomState,
    message: PhaseMessage,
    newStroke?: DrawStroke,
  ): void {
    if (newStroke === undefined) {
      this.broadcast(state, message);
      return;
    }
    const { strokes, ...rest } = message;
    this.broadcast(state, message, {
      ...rest,
      newStroke,
      strokeCount: strokes?.length ?? state.strokes.length,
    });
  }

  protected broadcastExcept(
    state: StoredRoomState,
    excluded: WebSocket,
    message: ServerMessage,
  ): void {
    for (const ws of this.ctx.getWebSockets()) {
      if (ws === excluded) continue;
      const playerId = attachmentOf(ws).playerId;
      if (playerId === null) continue;
      if (!isActivePlayer(state, playerId)) continue;
      sendTo(ws, message);
    }
  }

  protected broadcastLobby(state: StoredRoomState): void {
    this.broadcast(state, lobbyMessage(state));
  }

  protected broadcastSystem(state: StoredRoomState, text: string, at: number): void {
    const message: SystemMessage = { type: 'system', text, at };
    this.broadcast(state, message);
  }

  protected sendCardsToConnected(state: StoredRoomState, game: Game): void {
    const round = game.current;
    if (round === null) return;
    for (const ws of this.ctx.getWebSockets()) {
      const playerId = attachmentOf(ws).playerId;
      if (playerId === null) continue;
      const index = playerIndex(state, playerId);
      if (index < 0) continue;
      sendTo(ws, cardMessage(round, index));
    }
  }

  protected enterCluePhase(
    state: StoredRoomState,
    game: Game,
    now: number,
  ): void {
    state.phase = 'clue';
    state.clues = [];
    state.turnGrace = null;
    state.speakerIndex = 0;
    state.votes = {};
    state.readyIds = [];
    state.voteDeadline = null;
    state.questionDeadline = null;
    this.advanceSpeakerOrVote(state, game, now);
  }

  protected advanceSpeakerOrVote(
    state: StoredRoomState,
    game: Game,
    now: number,
  ): void {
    const round = game.current;
    if (round === null) return;
    const order = currentOrder(state, game);
    while (state.speakerIndex < order.length) {
      const id = order[state.speakerIndex]!;
      const player = state.players.find((candidate) => candidate.id === id);
      if (player?.connected || hasTurnGrace(state, game, id)) break;
      state.speakerIndex += 1;
    }
    dropStaleTurnGrace(state, order);
    if (state.speakerIndex >= order.length) {
      this.enterVotePhase(state, game, now);
      return;
    }
    const speakerId = order[state.speakerIndex]!;
    this.broadcast(state, {
      type: 'phase',
      phase: 'clue',
      round: round.number,
      totalRounds: state.settings.rounds,
      speakerId,
      order,
      ...phaseExtras(state, round),
    });
  }

  protected enterAnswerPhase(
    state: StoredRoomState,
    game: Game,
    now: number,
  ): void {
    state.phase = 'answer';
    state.turnGrace = null;
    state.speakerIndex = 0;
    state.votes = {};
    state.readyIds = [];
    state.voteDeadline = null;
    state.questionDeadline = null;
    this.advanceAnswerOrReveal(state, game, now);
  }

  protected advanceAnswerOrReveal(
    state: StoredRoomState,
    game: Game,
    now: number,
  ): void {
    const round = game.current;
    if (round === null) return;
    const order = currentOrder(state, game);
    while (state.speakerIndex < order.length) {
      const id = order[state.speakerIndex]!;
      const player = state.players.find((candidate) => candidate.id === id);
      if (player?.connected || hasTurnGrace(state, game, id)) break;
      state.speakerIndex += 1;
    }
    dropStaleTurnGrace(state, order);
    if (state.speakerIndex >= order.length) {
      this.enterQuestionReveal(state, game, now);
      return;
    }
    const speakerId = order[state.speakerIndex]!;
    this.broadcast(state, {
      type: 'phase',
      phase: 'answer',
      round: round.number,
      totalRounds: state.settings.rounds,
      speakerId,
      order,
    });
  }

  protected enterQuestionReveal(
    state: StoredRoomState,
    game: Game,
    now: number,
  ): void {
    const round = game.current;
    if (round === null) return;
    state.phase = 'questionReveal';
    state.votes = {};
    state.voteDeadline = null;
    state.questionDeadline = null;
    const order = currentOrder(state, game);
    this.broadcast(state, {
      type: 'phase',
      phase: 'questionReveal',
      round: round.number,
      totalRounds: state.settings.rounds,
      order,
      citizenQuestion: round.questionPair?.citizens ?? round.word.word,
    });
    void now;
  }

  protected enterDrawPhase(
    state: StoredRoomState,
    game: Game,
    now: number,
    continueRound: boolean,
  ): void {
    state.phase = 'draw';
    state.turnGrace = null;
    state.speakerIndex = 0;
    state.votes = {};
    state.readyIds = [];
    state.voteDeadline = null;
    state.questionDeadline = null;
    if (continueRound) {
      state.drawLapTotal += 1;
      state.drawLap = state.drawLapTotal;
    } else {
      state.strokes = [];
      state.drawLap = 1;
      state.drawLapTotal = DEFAULT_DRAW_LAPS;
    }
    this.advanceDrawOrVote(state, game, now);
  }

  protected advanceDrawOrVote(
    state: StoredRoomState,
    game: Game,
    now: number,
    newStroke?: DrawStroke,
  ): void {
    const round = game.current;
    if (round === null) return;
    const order = currentOrder(state, game);
    for (;;) {
      while (state.speakerIndex < order.length) {
        const id = order[state.speakerIndex]!;
        const player = state.players.find((candidate) => candidate.id === id);
        if (player?.connected || hasTurnGrace(state, game, id)) {
          dropStaleTurnGrace(state, order);
          this.broadcastPhase(
            state,
            {
              type: 'phase',
              phase: 'draw',
              round: round.number,
              totalRounds: state.settings.rounds,
              speakerId: id,
              order,
              ...phaseExtras(state, round),
            },
            newStroke,
          );
          return;
        }
        state.speakerIndex += 1;
      }
      if (state.drawLap < state.drawLapTotal) {
        state.drawLap += 1;
        state.speakerIndex = 0;
        continue;
      }
      this.enterVotePhase(state, game, now, newStroke);
      return;
    }
  }

  protected advanceTurn(state: StoredRoomState, game: Game, now: number): void {
    if (state.phase === 'clue') {
      this.advanceSpeakerOrVote(state, game, now);
    } else if (state.phase === 'draw') {
      this.advanceDrawOrVote(state, game, now);
    } else {
      this.advanceAnswerOrReveal(state, game, now);
    }
  }

  protected enterQuestioningPhase(
    state: StoredRoomState,
    game: Game,
    now: number,
  ): void {
    const round = game.current;
    if (round === null) return;
    state.phase = 'questioning';
    state.readyIds = [];
    state.speakerIndex = 0;
    state.votes = {};
    state.voteDeadline = null;
    state.questionDeadline = now + INFILTRADO_QUESTION_MS;
    this.broadcast(state, {
      type: 'phase',
      phase: 'questioning',
      round: round.number,
      totalRounds: state.settings.rounds,
      order: currentOrder(state, game),
      category: round.category.name,
      questionDeadline: state.questionDeadline,
    });
  }

  protected enterVotePhase(
    state: StoredRoomState,
    game: Game,
    now: number,
    newStroke?: DrawStroke,
  ): void {
    const round = game.current;
    if (round === null) return;
    state.phase = 'vote';
    state.turnGrace = null;
    state.votes = {};
    state.questionDeadline = null;
    state.voteDeadline =
      round.mode !== 'infiltrado' && state.settings.contrarreloj
        ? now + VOTE_DURATION_MS
        : null;
    this.broadcastPhase(
      state,
      {
        type: 'phase',
        phase: 'vote',
        round: round.number,
        totalRounds: state.settings.rounds,
        order: currentOrder(state, game),
        votedIds: [],
        ...phaseExtras(state, round),
        ...(state.voteDeadline === null ? {} : { voteDeadline: state.voteDeadline }),
      },
      newStroke,
    );
  }

  protected leaveReadyPhase(state: StoredRoomState, game: Game, now: number): void {
    const mode = game.current?.mode;
    if (mode === 'dibujo') {
      this.enterDrawPhase(state, game, now, false);
    } else if (mode === 'preguntas') {
      this.enterAnswerPhase(state, game, now);
    } else if (mode === 'infiltrado') {
      this.enterQuestioningPhase(state, game, now);
    } else {
      this.enterCluePhase(state, game, now);
    }
  }

  /** Skips the turn only if it is still the same one and its owner is away (F9). */
  protected resolveTurnGrace(state: StoredRoomState, now: number): void {
    const grace = state.turnGrace;
    const game = currentGame(state);
    const stillHeld =
      !!grace &&
      game !== null &&
      hasTurnGrace(state, game, grace.playerId) &&
      currentOrder(state, game)[state.speakerIndex] === grace.playerId &&
      !state.players.some((player) => player.id === grace.playerId && player.connected);
    state.turnGrace = null;
    if (!stillHeld || game === null) return;
    state.speakerIndex += 1;
    this.advanceTurn(state, game, now);
  }
}
