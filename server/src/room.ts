import {
  CHAT_HISTORY_LIMIT,
  CHAT_LIMIT,
  CHAT_WINDOW_MS,
  MAX_CHAT_LENGTH,
  DEFAULT_DRAW_LAPS,
  MAX_CLUE_LENGTH,
  MAX_MESSAGE_BYTES,
  MAX_PLAYERS,
  MAX_STROKE_MESSAGE_BYTES,
  MAX_STROKES,
  MAX_VOICE_MEMBERS,
  MAX_VOICE_SIGNAL_BYTES,
  MIN_PLAYERS,
  MIN_PLAYERS_WITH_OPTIONAL_ROLE,
  PING_FRAME,
  PONG_FRAME,
  RECONNECT_GRACE_MS,
  ROOM_EXPIRY_MS,
  SOCKET_LIMIT,
  SOCKET_WINDOW_MS,
  TURN_GRACE_MS,
  type ChatBroadcastMessage,
  type ClientCapability,
  type DrawStroke,
  type EliminatedMessage,
  type GuessResultMessage,
  type Role,
  type RoomClosedMessage,
  type ServerMessage,
  type VoteBroadcastMessage,
} from '../../shared/protocol';
import type { Env } from './env';
import { Game, GameSettings, type GameMode as EngineGameMode } from './engine/game';
import {
  MODE_LABELS,
  minPlayersForMode,
  DEFAULT_SETTINGS,
  type StoredPlayer,
  type StoredChat,
  type StoredRoomState,
  nameKey,
  activePlayers,
  activeCount,
  connectedCount,
  isActivePlayer,
  playerIndex,
  voiceMember,
  currentGame,
  currentOrder,
} from './room/state';
import {
  MAX_NAME_LENGTH,
  isRecord,
  isValidCode,
  codePointLength,
  parseCaps,
  parseStrokePoints,
  validateSettingsInput,
  isCorrectGuess,
} from './room/validation';
import {
  protocolError,
  phaseExtras,
  lobbyMessage,
  joinedMessage,
  resultMessage,
  finalMessage,
} from './room/messages';
import {
  attachmentOf,
  setAttachment,
  wsSetEmptyAttachment,
  sendTo,
  replayChat,
  sendCurrentView,
} from './room/sockets';
import { RoomPhases } from './room/phases';

function jsonResponse(data: unknown, status: number): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store',
    },
  });
}

function randomToken(): string {
  const bytes = new Uint8Array(32);
  crypto.getRandomValues(bytes);
  return Array.from(bytes)
    .map((byte) => byte.toString(16).padStart(2, '0'))
    .join('');
}

function randomInt(maxExclusive: number): number {
  return Math.min(maxExclusive - 1, Math.floor(Math.random() * maxExclusive));
}

export class Room extends RoomPhases implements DurableObject {
  private readonly env: Env;
  private state: StoredRoomState | null = null;
  private loaded = false;
  private schemaReady = false;
  private readonly socketRate = new Map<WebSocket, number[]>();

  constructor(ctx: DurableObjectState, env: Env) {
    super(ctx);
    this.env = env;
    ctx.setWebSocketAutoResponse(new WebSocketRequestResponsePair(PING_FRAME, PONG_FRAME));
  }

  async fetch(request: Request): Promise<Response> {
    const url = new URL(request.url);
    const state = await this.load();

    if (url.pathname === '/create' && request.method === 'POST') {
      if (state !== null) {
        return jsonResponse(
          { error: { code: 'exists', message: 'Esa sala ya existe' } },
          409,
        );
      }
      const code = url.searchParams.get('code') ?? '';
      if (!isValidCode(code)) {
        return jsonResponse(
          { error: { code: 'invalid_code', message: 'Código de sala inválido' } },
          400,
        );
      }
      await this.createRoom(code);
      return jsonResponse({ code }, 200);
    }

    if (url.pathname === '/info') {
      if (state === null) {
        return jsonResponse(
          { error: { code: 'not_found', message: 'No existe esa sala' } },
          404,
        );
      }
      return jsonResponse(
        { exists: true, players: state.players.length, started: state.started },
        200,
      );
    }

    if (url.pathname.endsWith('/ws')) {
      if (state === null) {
        return jsonResponse(
          { error: { code: 'not_found', message: 'No existe esa sala' } },
          404,
        );
      }
      return this.handleUpgrade(request);
    }

    return jsonResponse(
      { error: { code: 'not_found', message: 'No existe esa ruta' } },
      404,
    );
  }

  private ensureSchema(): void {
    if (this.schemaReady) return;
    this.ctx.storage.sql.exec(
      'CREATE TABLE IF NOT EXISTS room_state (id INTEGER PRIMARY KEY CHECK (id = 1), json TEXT NOT NULL)',
    );
    this.schemaReady = true;
  }

  private async load(): Promise<StoredRoomState | null> {
    if (this.loaded) return this.state;
    // Reading must not create the table: unknown codes leave no storage (F19).
    const tables = this.ctx.storage.sql
      .exec("SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'room_state'")
      .toArray();
    const rows =
      tables.length === 0
        ? []
        : this.ctx.storage.sql
            .exec<{ json: string }>('SELECT json FROM room_state WHERE id = 1')
            .toArray();
    if (rows.length === 0) {
      this.state = null;
      this.loaded = true;
      return null;
    }
    this.state = JSON.parse(rows[0]!.json) as StoredRoomState;
    const loaded = this.state;
    for (const player of loaded.players) {
      if (typeof player.left !== 'boolean') player.left = false;
      if (player.disconnectDeadline === undefined) {
        player.disconnectDeadline = null;
      }
    }
    if (!Number.isInteger(loaded.nextPlayerId) || loaded.nextPlayerId < 1) {
      let max = 0;
      for (const player of loaded.players) {
        const match = /^p(\d+)$/.exec(player.id);
        if (match) max = Math.max(max, Number(match[1]));
      }
      loaded.nextPlayerId = Math.max(max + 1, loaded.players.length + 1);
    }
    if (!Array.isArray(loaded.voice)) loaded.voice = [];
    loaded.settings = {
      ...loaded.settings,
      categories: Array.isArray(loaded.settings.categories)
        ? loaded.settings.categories
        : [...DEFAULT_SETTINGS.categories],
      mrWhite: loaded.settings.mrWhite ?? false,
      bufon: loaded.settings.bufon ?? false,
      contrarreloj: loaded.settings.contrarreloj ?? false,
    };
    if (loaded.voteDeadline === undefined) loaded.voteDeadline = null;
    if (loaded.questionDeadline === undefined) loaded.questionDeadline = null;
    if (!Array.isArray(loaded.strokes)) loaded.strokes = [];
    if (!Number.isInteger(loaded.drawLap) || loaded.drawLap < 1) {
      loaded.drawLap = 1;
    }
    if (!Number.isInteger(loaded.drawLapTotal) || loaded.drawLapTotal < 1) {
      loaded.drawLapTotal = DEFAULT_DRAW_LAPS;
    }
    const legacy = loaded as unknown as Record<string, unknown>;
    delete legacy.hostLeftAt;
    delete legacy.hostDeadline;
    this.loaded = true;
    return this.state;
  }

  private async save(): Promise<void> {
    if (this.state === null) return;
    this.ensureSchema();
    // Schedule first so the stored alarmAt matches the alarm that was set.
    const alarm = this.scheduleNextAlarm(Date.now());
    this.ctx.storage.sql.exec(
      'INSERT OR REPLACE INTO room_state (id, json) VALUES (1, ?)',
      JSON.stringify(this.state),
    );
    await alarm;
  }

  private async createRoom(code: string): Promise<void> {
    const now = Date.now();
    this.state = {
      version: 1,
      code,
      createdAt: now,
      players: [],
      nextPlayerId: 1,
      hostId: null,
      started: false,
      settings: { ...DEFAULT_SETTINGS, categories: [...DEFAULT_SETTINGS.categories] },
      phase: 'lobby',
      game: null,
      readyIds: [],
      speakerIndex: 0,
      votes: {},
      lastElimination: null,
      chat: [],
      chatRate: {},
      emptySince: now,
      expiryAt: now + ROOM_EXPIRY_MS,
      alarmAt: null,
      voteDeadline: null,
      questionDeadline: null,
      strokes: [],
      drawLap: 1,
      drawLapTotal: DEFAULT_DRAW_LAPS,
      voice: [],
    };
    this.loaded = true;
    await this.scheduleNextAlarm(now);
    await this.save();
  }

  private handleUpgrade(request: Request): Response {
    const upgrade = request.headers.get('Upgrade');
    if (!upgrade || upgrade.toLowerCase() !== 'websocket') {
      return jsonResponse(
        { error: { code: 'upgrade_required', message: 'Se necesita una conexión WebSocket' } },
        426,
      );
    }
    const pair = new WebSocketPair();
    const [client, server] = Object.values(pair);
    wsSetEmptyAttachment(server);
    this.ctx.acceptWebSocket(server);
    return new Response(null, { status: 101, webSocket: client });
  }

  private async handleJoin(
    ws: WebSocket,
    raw: Record<string, unknown>,
    state: StoredRoomState,
    now: number,
  ): Promise<void> {
    const rawName = raw.name;
    if (typeof rawName !== 'string') {
      sendTo(ws, protocolError('invalid_name', 'El nombre debe tener entre 1 y 16 caracteres'));
      return;
    }
    const name = rawName.trim();
    let token: string | null = null;
    if (raw.token !== undefined) {
      if (typeof raw.token !== 'string') {
        sendTo(ws, protocolError('invalid_token', 'El token de reconexión no es válido'));
        return;
      }
      token = raw.token;
    }
    const matched = token === null ? undefined : state.players.find((candidate) => candidate.token === token);
    if (matched?.left) {
      sendTo(ws, protocolError('invalid_token', 'El token de reconexión no es válido'));
      return;
    }
    if (
      matched !== undefined &&
      matched.disconnectDeadline !== null &&
      matched.disconnectDeadline <= now
    ) {
      if (state.hostId === matched.id) {
        sendTo(ws, protocolError('not_found', 'No existe esa sala'));
        await this.closeRoomForHost(state, ws);
        return;
      }
      await this.departPlayer(state, matched, now);
      await this.scheduleNextAlarm(now);
      await this.save();
      sendTo(ws, protocolError('invalid_token', 'El token de reconexión no es válido'));
      return;
    }
    let player = matched;

    if (player === undefined) {
      if (state.started) {
        sendTo(ws, protocolError('started', 'La partida ya empezó'));
        return;
      }
      if (token !== null) {
        sendTo(ws, protocolError('invalid_token', 'El token de reconexión no es válido'));
        return;
      }
      if (name.length < 1 || codePointLength(name) > MAX_NAME_LENGTH) {
        sendTo(ws, protocolError('invalid_name', 'El nombre debe tener entre 1 y 16 caracteres'));
        return;
      }
      const key = nameKey(name);
      if (
        activePlayers(state).some((candidate) => nameKey(candidate.name) === key)
      ) {
        sendTo(ws, protocolError('name_taken', 'Ya hay alguien con ese nombre en la sala'));
        return;
      }
      if (activeCount(state) >= MAX_PLAYERS) {
        sendTo(ws, protocolError('full', 'La sala está llena (máximo 20 jugadores)'));
        return;
      }
      player = {
        id: `p${state.nextPlayerId}`,
        name,
        token: randomToken(),
        connected: true,
        left: false,
        disconnectDeadline: null,
      };
      state.nextPlayerId += 1;
      state.players.push(player);
      if (state.hostId === null) state.hostId = player.id;
      this.markConnected(ws, state, player, parseCaps(raw.caps));
      const joined = joinedMessage(state, player);
      sendTo(ws, joined);
      replayChat(ws, state);
      sendTo(ws, lobbyMessage(state));
      this.broadcastExcept(state, ws, lobbyMessage(state));
      this.broadcastExcept(state, ws, {
        type: 'system',
        text: `${player.name} entró a la sala`,
        at: now,
      });
      await this.scheduleNextAlarm(now);
      await this.save();
      return;
    }

    // Reconnect with the stored token: restore the same player and private view.
    this.markConnected(ws, state, player, parseCaps(raw.caps));
    const joined = joinedMessage(state, player);
    sendTo(ws, joined);
    replayChat(ws, state);
    sendTo(ws, lobbyMessage(state));
    sendCurrentView(ws, state, player);
    this.broadcastExcept(state, ws, lobbyMessage(state));
    this.broadcastExcept(state, ws, {
      type: 'system',
      text: `${player.name} volvió a la sala`,
      at: now,
    });
    await this.scheduleNextAlarm(now);
    await this.save();
  }

  private markConnected(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
    caps: ClientCapability[],
  ): void {
    setAttachment(ws, player.id, caps);
    if (state.turnGrace?.playerId === player.id) state.turnGrace = null;
    for (const other of this.ctx.getWebSockets()) {
      if (other === ws) continue;
      if (attachmentOf(other).playerId !== player.id) continue;
      try {
        other.close(4001, 'Reconectado');
      } catch {
        // already closed
      }
    }
    player.connected = true;
    player.disconnectDeadline = null;
    if (state.emptySince !== null) {
      state.emptySince = null;
      state.expiryAt = null;
    }
  }

  private async scheduleNextAlarm(now: number): Promise<void> {
    const state = this.state;
    if (state === null) return;
    const deadlines: number[] = [];
    for (const player of state.players) {
      if (player.left) continue;
      if (player.disconnectDeadline !== null) deadlines.push(player.disconnectDeadline);
    }
    if (state.expiryAt !== null) deadlines.push(state.expiryAt);
    if (state.voteDeadline !== null) deadlines.push(state.voteDeadline);
    if (state.questionDeadline !== null) deadlines.push(state.questionDeadline);
    if (state.turnGrace) deadlines.push(state.turnGrace.at);
    if (deadlines.length === 0) {
      state.alarmAt = null;
      await this.ctx.storage.deleteAlarm();
      return;
    }
    const next = Math.min(...deadlines);
    state.alarmAt = next;
    await this.ctx.storage.setAlarm(next);
  }

  private async handleSettings(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
    raw: Record<string, unknown>,
  ): Promise<void> {
    if (state.started || state.phase !== 'lobby') {
      sendTo(ws, protocolError('started', 'La partida ya empezó'));
      return;
    }
    if (state.hostId !== player.id) {
      sendTo(ws, protocolError('not_host', 'Solo el anfitrión puede cambiar los ajustes'));
      return;
    }
    const parsed = validateSettingsInput(raw, activeCount(state));
    if (parsed.settings === undefined) {
      sendTo(ws, protocolError('invalid_settings', parsed.error ?? 'Los ajustes no son válidos'));
      return;
    }
    state.settings = parsed.settings;
    await this.save();
    this.broadcastLobby(state);
  }

  private async handleStart(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
    now: number,
  ): Promise<void> {
    if (state.started) {
      sendTo(ws, protocolError('started', 'La partida ya empezó'));
      return;
    }
    if (state.hostId !== player.id) {
      sendTo(ws, protocolError('not_host', 'Solo el anfitrión puede empezar la partida'));
      return;
    }
    const active = activePlayers(state);
    const mode = state.settings.mode;
    const minPlayers = minPlayersForMode(mode);
    if (active.length < minPlayers) {
      const message =
        minPlayers === MIN_PLAYERS
          ? 'Se necesitan al menos 3 jugadores para empezar'
          : `${MODE_LABELS[mode]} necesita al menos ${minPlayers} jugadores`;
      sendTo(ws, protocolError('not_enough_players', message));
      return;
    }
    if (
      mode !== 'infiltrado' &&
      state.settings.mrWhite === true &&
      active.length < MIN_PLAYERS_WITH_OPTIONAL_ROLE
    ) {
      sendTo(
        ws,
        protocolError(
          'not_enough_players',
          `Mr. White necesita al menos ${MIN_PLAYERS_WITH_OPTIONAL_ROLE} jugadores`,
        ),
      );
      return;
    }
    if (
      mode !== 'infiltrado' &&
      state.settings.bufon === true &&
      active.length < MIN_PLAYERS_WITH_OPTIONAL_ROLE
    ) {
      sendTo(
        ws,
        protocolError(
          'not_enough_players',
          `Bufón necesita al menos ${MIN_PLAYERS_WITH_OPTIONAL_ROLE} jugadores`,
        ),
      );
      return;
    }
    let game: Game;
    try {
      const settings = new GameSettings({
        players: active.map((entry) => entry.name),
        categoryIds: state.settings.categories,
        mode: state.settings.mode as EngineGameMode,
        impostorCount: state.settings.impostors,
        hintsOn: state.settings.hint,
        rounds: state.settings.rounds,
        mrWhite: state.settings.mrWhite ?? false,
        bufon: state.settings.bufon ?? false,
        contrarreloj: state.settings.contrarreloj ?? false,
      });
      game = new Game(settings);
      game.startRound();
    } catch {
      sendTo(ws, protocolError('invalid_settings', 'Los ajustes no son válidos'));
      return;
    }
    state.started = true;
    state.phase = 'ready';
    state.readyIds = [];
    state.speakerIndex = 0;
    state.votes = {};
    state.voteDeadline = null;
    state.questionDeadline = null;
    state.strokes = [];
    state.drawLap = 1;
    state.drawLapTotal = DEFAULT_DRAW_LAPS;
    state.lastElimination = null;
    state.clues = undefined;
    state.turnGrace = null;
    state.game = game.snapshot();
    const round = game.current!;
    if (mode === 'infiltrado') {
      state.phase = 'maestro';
      await this.save();
      this.broadcastLobby(state);
      const maestro =
        round.maestro === null ? undefined : state.players[round.maestro];
      this.broadcast(state, {
        type: 'phase',
        phase: 'maestro',
        round: round.number,
        totalRounds: state.settings.rounds,
        maestroId: maestro?.id,
        order: currentOrder(state, game),
      });
      void now;
      return;
    }
    await this.save();
    this.broadcastLobby(state);
    this.sendCardsToConnected(state, game);
    this.broadcast(state, {
      type: 'phase',
      phase: 'ready',
      round: round.number,
      totalRounds: state.settings.rounds,
      readyIds: [],
      order: currentOrder(state, game),
      ...phaseExtras(state, round),
    });
    void now;
  }

  private async handleReady(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
    now: number,
  ): Promise<void> {
    const game = currentGame(state);
    const round = game?.current ?? null;
    if (game === null || round === null || !state.started || state.phase !== 'ready') {
      sendTo(ws, protocolError('wrong_phase', 'No es momento de confirmar la carta'));
      return;
    }
    if (!currentOrder(state, game).includes(player.id)) {
      sendTo(ws, protocolError('wrong_phase', 'No estás en juego en esta ronda'));
      return;
    }
    if (state.readyIds.includes(player.id)) {
      sendTo(ws, protocolError('invalid_message', 'Ya confirmaste tu carta'));
      return;
    }
    state.readyIds.push(player.id);
    const readyIds = [...state.readyIds];
    this.broadcast(state, {
      type: 'ready',
      round: round.number,
      playerId: player.id,
      readyIds,
      total: currentOrder(state, game).length,
    });
    const activeIds = currentOrder(state, game);
    if (activeIds.every((id) => readyIds.includes(id))) {
      this.leaveReadyPhase(state, game, now);
    }
    await this.save();
  }

  private async handleDealCards(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
  ): Promise<void> {
    const game = currentGame(state);
    const round = game?.current ?? null;
    if (
      game === null ||
      round === null ||
      round.mode !== 'infiltrado' ||
      state.phase !== 'maestro'
    ) {
      sendTo(ws, protocolError('wrong_phase', 'No es momento de repartir cartas'));
      return;
    }
    if (state.hostId !== player.id) {
      sendTo(ws, protocolError('not_host', 'Solo el anfitrión puede repartir cartas'));
      return;
    }
    state.phase = 'ready';
    state.readyIds = [];
    state.speakerIndex = 0;
    state.votes = {};
    state.voteDeadline = null;
    state.questionDeadline = null;
    state.game = game.snapshot();
    await this.save();
    this.sendCardsToConnected(state, game);
    this.broadcast(state, {
      type: 'phase',
      phase: 'ready',
      round: round.number,
      totalRounds: state.settings.rounds,
      readyIds: [],
      order: currentOrder(state, game),
    });
  }

  private async handleNextAnswer(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
    now: number,
  ): Promise<void> {
    const game = currentGame(state);
    const round = game?.current ?? null;
    if (
      game === null ||
      round === null ||
      round.mode !== 'preguntas' ||
      (state.phase !== 'answer' && state.phase !== 'questionReveal')
    ) {
      sendTo(ws, protocolError('wrong_phase', 'No es momento de responder'));
      return;
    }
    if (state.hostId !== player.id) {
      sendTo(ws, protocolError('not_host', 'Solo el anfitrión puede avanzar las respuestas'));
      return;
    }
    if (state.phase === 'answer') {
      state.speakerIndex += 1;
      this.advanceAnswerOrReveal(state, game, now);
    } else {
      this.enterVotePhase(state, game, now);
    }
    await this.save();
  }

  private async handleInfiltradoGuessed(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
    now: number,
  ): Promise<void> {
    const game = currentGame(state);
    const round = game?.current ?? null;
    if (
      game === null ||
      round === null ||
      round.mode !== 'infiltrado' ||
      state.phase !== 'questioning'
    ) {
      sendTo(ws, protocolError('wrong_phase', 'No es momento de votar al infiltrado'));
      return;
    }
    if (state.hostId !== player.id) {
      sendTo(
        ws,
        protocolError('not_host', 'Solo el anfitrión puede decir que la adivinaron'),
      );
      return;
    }
    state.questionDeadline = null;
    this.enterVotePhase(state, game, now);
    await this.save();
  }

  private async handleDrawStroke(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
    raw: Record<string, unknown>,
    now: number,
  ): Promise<void> {
    const game = currentGame(state);
    const round = game?.current ?? null;
    if (
      game === null ||
      round === null ||
      round.mode !== 'dibujo' ||
      state.phase !== 'draw'
    ) {
      sendTo(ws, protocolError('wrong_phase', 'No es momento de dibujar'));
      return;
    }
    const order = currentOrder(state, game);
    const speakerId = order[state.speakerIndex];
    if (speakerId !== player.id) {
      sendTo(ws, protocolError('not_your_turn', 'No es tu turno de dibujar'));
      return;
    }
    const points = parseStrokePoints(raw.points);
    if (points === null) {
      sendTo(ws, protocolError('invalid_stroke', 'El trazo no es válido'));
      return;
    }
    if (state.strokes.length >= MAX_STROKES) {
      sendTo(ws, protocolError('invalid_stroke', 'El dibujo está lleno'));
      return;
    }
    const stroke: DrawStroke = { playerId: player.id, points };
    state.strokes.push(stroke);
    state.speakerIndex += 1;
    this.advanceDrawOrVote(state, game, now, stroke);
    await this.save();
  }

  private async handleClue(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
    raw: Record<string, unknown>,
    now: number,
  ): Promise<void> {
    const game = currentGame(state);
    const round = game?.current ?? null;
    if (game === null || round === null || state.phase !== 'clue') {
      sendTo(ws, protocolError('wrong_phase', 'No es momento de dar pistas'));
      return;
    }
    const textRaw = raw.text;
    if (typeof textRaw !== 'string') {
      sendTo(ws, protocolError('invalid_clue', 'La pista debe tener entre 1 y 24 caracteres'));
      return;
    }
    const text = textRaw.trim();
    if (text.length < 1 || text.length > MAX_CLUE_LENGTH) {
      sendTo(ws, protocolError('invalid_clue', 'La pista debe tener entre 1 y 24 caracteres'));
      return;
    }
    const order = currentOrder(state, game);
    const speakerId = order[state.speakerIndex];
    if (speakerId !== player.id) {
      sendTo(ws, protocolError('not_your_turn', 'No es tu turno de dar la pista'));
      return;
    }
    this.broadcast(state, {
      type: 'clue',
      round: round.number,
      playerId: player.id,
      name: player.name,
      text,
    });
    state.clues?.push({ playerId: player.id, name: player.name, text });
    state.speakerIndex += 1;
    this.advanceSpeakerOrVote(state, game, now);
    await this.save();
  }

  private async handleSkip(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
    raw: Record<string, unknown>,
    now: number,
  ): Promise<void> {
    const game = currentGame(state);
    const round = game?.current ?? null;
    const phase = state.phase;
    // The step may have ended while the skip was on its way: never skip the next one.
    if (raw.phase !== undefined && raw.phase !== phase) return;
    if (
      game === null ||
      round === null ||
      (phase !== 'ready' && phase !== 'clue' && phase !== 'draw' && phase !== 'lastChance')
    ) {
      sendTo(ws, protocolError('wrong_phase', 'No es momento de saltar turnos'));
      return;
    }
    if (phase === 'ready' || phase === 'lastChance') {
      if (state.hostId !== player.id) {
        sendTo(ws, protocolError('not_host', 'Solo el anfitrión puede saltar este paso'));
        return;
      }
      if (phase === 'ready') {
        this.leaveReadyPhase(state, game, now);
      } else {
        const caught = state.lastElimination;
        if (!round.awaitingEscapeGuess || caught === null) return;
        this.resolveEscape(state, game, caught.playerId, false, now);
      }
      await this.save();
      return;
    }
    const order = currentOrder(state, game);
    const speakerId = order[state.speakerIndex];
    if (raw.speakerId !== undefined && raw.speakerId !== speakerId) return;
    if (speakerId !== player.id && state.hostId !== player.id) {
      sendTo(
        ws,
        protocolError('not_your_turn', 'Solo quien habla o el anfitrión puede saltar este turno'),
      );
      return;
    }
    state.speakerIndex += 1;
    this.advanceTurn(state, game, now);
    await this.save();
  }

  private async handleVote(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
    raw: Record<string, unknown>,
    now: number,
  ): Promise<void> {
    const game = currentGame(state);
    const round = game?.current ?? null;
    if (game === null || round === null || state.phase !== 'vote') {
      sendTo(ws, protocolError('wrong_phase', 'No es momento de votar'));
      return;
    }
    const activeIds = currentOrder(state, game);
    if (!activeIds.includes(player.id)) {
      sendTo(ws, protocolError('not_your_turn', 'No estás en juego en esta ronda'));
      return;
    }
    const target = raw.target;
    if (typeof target !== 'string') {
      sendTo(ws, protocolError('invalid_target', 'Elegí a quién votar'));
      return;
    }
    if (target === player.id) {
      sendTo(ws, protocolError('self_vote', 'No te podés votar a vos mismo'));
      return;
    }
    if (!activeIds.includes(target)) {
      sendTo(ws, protocolError('invalid_target', 'Ese jugador no está en juego'));
      return;
    }
    if (round.mode === 'infiltrado' && round.maestro !== null) {
      const maestro = state.players[round.maestro];
      if (maestro !== undefined && target === maestro.id) {
        sendTo(ws, protocolError('invalid_target', 'El Maestro no puede ser votado'));
        return;
      }
    }
    state.votes[player.id] = target;
    const votedIds = Object.keys(state.votes);
    const voteMessage: VoteBroadcastMessage = {
      type: 'vote',
      round: round.number,
      voterId: player.id,
      votedIds,
      total: activeIds.length,
      ...phaseExtras(state, round),
      ...(state.voteDeadline === null ? {} : { voteDeadline: state.voteDeadline }),
    };
    const { strokes: _strokes, grid: _grid, ...slimVote } = voteMessage;
    this.broadcast(state, voteMessage, slimVote);
    if (activeIds.every((id) => votedIds.includes(id))) {
      await this.resolveVote(state, game, now);
      return;
    }
    await this.save();
  }

  private async handleCloseVote(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
    now: number,
  ): Promise<void> {
    const game = currentGame(state);
    const round = game?.current ?? null;
    if (game === null || round === null || state.phase !== 'vote') {
      sendTo(ws, protocolError('wrong_phase', 'No es momento de cerrar la votación'));
      return;
    }
    if (state.hostId !== player.id) {
      sendTo(ws, protocolError('not_host', 'Solo el anfitrión puede cerrar la votación'));
      return;
    }
    if (Object.keys(state.votes).length === 0) {
      sendTo(ws, protocolError('no_votes', 'Todavía no hay votos para cerrar'));
      return;
    }
    await this.resolveVote(state, game, now);
  }

  private async resolveVote(
    state: StoredRoomState,
    game: Game,
    now: number,
  ): Promise<void> {
    const round = game.current;
    if (round === null || state.phase !== 'vote') return;
    const activeIds = currentOrder(state, game);
    const maestroId =
      round.mode === 'infiltrado' && round.maestro !== null
        ? state.players[round.maestro]?.id
        : undefined;
    const eligibleTargets =
      maestroId === undefined
        ? activeIds
        : activeIds.filter((id) => id !== maestroId);
    const tally = new Map<string, number>();
    for (const [voterId, targetId] of Object.entries(state.votes)) {
      if (!activeIds.includes(voterId)) continue;
      if (!eligibleTargets.includes(targetId)) continue;
      tally.set(targetId, (tally.get(targetId) ?? 0) + 1);
    }
    if (tally.size === 0) return;
    let maxVotes = 0;
    for (const votes of tally.values()) maxVotes = Math.max(maxVotes, votes);
    const candidates = eligibleTargets.filter((id) => tally.get(id) === maxVotes);
    if (candidates.length === 0) return;
    const tieBreak = candidates.length > 1;
    const chosen = tieBreak
      ? candidates[randomInt(candidates.length)]!
      : candidates[0]!;
    const chosenIndex = playerIndex(state, chosen);
    const chosenPlayer = state.players[chosenIndex]!;
    const outcome = game.eliminate(chosenIndex);
    const role: Role = round.roleFor(chosenIndex);
    const candidatesList = tieBreak ? candidates : [];
    state.lastElimination = {
      playerId: chosen,
      role,
      tieBreak,
      tieBreakCandidates: candidatesList,
    };
    const eliminated: EliminatedMessage = {
      type: 'eliminated',
      round: round.number,
      playerId: chosen,
      name: chosenPlayer.name,
      role,
      tieBreak,
      tieBreakCandidates: candidatesList,
    };
    this.broadcast(state, eliminated);
    state.votes = {};
    state.voteDeadline = null;
    state.questionDeadline = null;
    state.game = game.snapshot();
    if (outcome === 'impostorCaught' || outcome === 'mrWhiteCaught') {
      state.phase = 'lastChance';
      this.broadcast(state, {
        type: 'phase',
        phase: 'lastChance',
        round: round.number,
        totalRounds: state.settings.rounds,
        targetId: chosen,
        order: currentOrder(state, game),
        ...phaseExtras(state, round),
      });
    } else if (
      outcome === 'impostorsWin' ||
      outcome === 'bufonWins' ||
      outcome === 'citizensWin' ||
      outcome === 'infiltradoCaught' ||
      outcome === 'infiltradoWon'
    ) {
      state.phase = 'result';
      this.broadcast(state, resultMessage(state, game));
    } else if (round.mode === 'preguntas') {
      state.phase = 'ready';
      state.readyIds = [];
      state.speakerIndex = 0;
      state.votes = {};
      state.voteDeadline = null;
      state.questionDeadline = null;
      state.game = game.snapshot();
      await this.save();
      this.sendCardsToConnected(state, game);
      this.broadcast(state, {
        type: 'phase',
        phase: 'ready',
        round: round.number,
        totalRounds: state.settings.rounds,
        readyIds: [],
        order: currentOrder(state, game),
      });
      return;
    } else if (round.mode === 'dibujo') {
      this.enterDrawPhase(state, game, now, true);
    } else {
      this.enterCluePhase(state, game, now);
    }
    await this.save();
  }

  private async handleGuess(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
    raw: Record<string, unknown>,
    now: number,
  ): Promise<void> {
    const game = currentGame(state);
    const round = game?.current ?? null;
    if (game === null || round === null || state.phase !== 'lastChance' || !round.awaitingEscapeGuess) {
      sendTo(ws, protocolError('wrong_phase', 'No hay una última chance en este momento'));
      return;
    }
    if (state.lastElimination?.playerId !== player.id) {
      sendTo(ws, protocolError('not_your_turn', 'Solo quien fue atrapado puede intentar adivinar'));
      return;
    }
    const wordRaw = raw.word;
    if (typeof wordRaw !== 'string' || wordRaw.trim().length === 0) {
      sendTo(ws, protocolError('invalid_guess', 'Escribí la palabra que creés que era'));
      return;
    }
    const caughtIndex = playerIndex(state, player.id);
    const correct = isCorrectGuess(round, caughtIndex, wordRaw);
    this.resolveEscape(state, game, player.id, correct, now);
    await this.save();
  }

  /** Ends the last chance, whether guessed or skipped by the host (F14). */
  private resolveEscape(
    state: StoredRoomState,
    game: Game,
    playerId: string,
    correct: boolean,
    now: number,
  ): void {
    const round = game.current;
    if (round === null) return;
    const result = game.finishEscape({ guessed: correct });
    const guessResult: GuessResultMessage = {
      type: 'guessResult',
      round: round.number,
      playerId,
      correct,
    };
    this.broadcast(state, guessResult);
    state.voteDeadline = null;
    state.questionDeadline = null;
    state.game = game.snapshot();
    if (result !== null) {
      state.phase = 'result';
      state.voteDeadline = null;
      state.questionDeadline = null;
      this.broadcast(state, resultMessage(state, game));
    } else if (round.mode === 'dibujo') {
      this.enterDrawPhase(state, game, now, true);
    } else {
      this.enterCluePhase(state, game, now);
    }
  }

  private async handleNextRound(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
    now: number,
  ): Promise<void> {
    const game = currentGame(state);
    if (!state.started || game === null) {
      sendTo(ws, protocolError('wrong_phase', 'La partida no empezó'));
      return;
    }
    if (state.hostId !== player.id) {
      sendTo(ws, protocolError('not_host', 'Solo el anfitrión puede pasar de ronda'));
      return;
    }
    if (state.phase !== 'result') {
      sendTo(ws, protocolError('wrong_phase', 'La ronda todavía no terminó'));
      return;
    }
    const tooFew = activeCount(state) < minPlayersForMode(state.settings.mode);
    if (game.isOver || tooFew) {
      if (!game.isOver) {
        this.broadcastSystem(state, 'No quedan jugadores suficientes para otra ronda', now);
      }
      state.phase = 'final';
      state.voteDeadline = null;
      state.questionDeadline = null;
      this.broadcast(state, finalMessage(state, game));
      await this.save();
      return;
    }
    const nextGame = this.dropUnplayableRoles(state, game, now);
    const round = nextGame.startRound();
    state.phase = 'ready';
    state.readyIds = [];
    state.speakerIndex = 0;
    state.votes = {};
    state.voteDeadline = null;
    state.questionDeadline = null;
    state.strokes = [];
    state.drawLap = 1;
    state.drawLapTotal = DEFAULT_DRAW_LAPS;
    state.lastElimination = null;
    state.clues = undefined;
    state.turnGrace = null;
    state.game = nextGame.snapshot();
    if (state.settings.mode === 'infiltrado') {
      state.phase = 'maestro';
      await this.save();
      const maestro =
        round.maestro === null ? undefined : state.players[round.maestro];
      this.broadcast(state, {
        type: 'phase',
        phase: 'maestro',
        round: round.number,
        totalRounds: state.settings.rounds,
        maestroId: maestro?.id,
        order: currentOrder(state, nextGame),
      });
      void now;
      return;
    }
    await this.save();
    this.sendCardsToConnected(state, nextGame);
    this.broadcast(state, {
      type: 'phase',
      phase: 'ready',
      round: round.number,
      totalRounds: state.settings.rounds,
      readyIds: [],
      order: currentOrder(state, nextGame),
      ...phaseExtras(state, round),
    });
    void now;
  }

  /** Turns off, for the rest of the game, optional roles that lost their minimum (F7). */
  private dropUnplayableRoles(state: StoredRoomState, game: Game, now: number): Game {
    const active = activeCount(state);
    if (active >= MIN_PLAYERS_WITH_OPTIONAL_ROLE) return game;
    const { mrWhite, bufon } = game.settings;
    if (!mrWhite && !bufon) return game;
    for (const [enabled, label] of [
      [mrWhite, 'Mr. White'],
      [bufon, 'el Bufón'],
    ] as const) {
      if (!enabled) continue;
      this.broadcastSystem(
        state,
        `Quedan menos de ${MIN_PLAYERS_WITH_OPTIONAL_ROLE} jugadores: ${label} queda desactivado`,
        now,
      );
    }
    const snapshot = game.snapshot();
    snapshot.settings.mrWhite = false;
    snapshot.settings.bufon = false;
    return Game.restore(snapshot);
  }

  /** Back to the lobby with the same players and settings (F24). */
  private async handlePlayAgain(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
  ): Promise<void> {
    if (state.hostId !== player.id) {
      sendTo(ws, protocolError('not_host', 'Solo el anfitrión puede jugar de nuevo'));
      return;
    }
    if (state.phase !== 'final') {
      sendTo(ws, protocolError('wrong_phase', 'La partida todavía no terminó'));
      return;
    }
    state.players = activePlayers(state);
    state.started = false;
    state.phase = 'lobby';
    state.game = null;
    state.readyIds = [];
    state.speakerIndex = 0;
    state.votes = {};
    state.lastElimination = null;
    state.voteDeadline = null;
    state.questionDeadline = null;
    state.turnGrace = null;
    state.clues = undefined;
    state.strokes = [];
    state.drawLap = 1;
    state.drawLapTotal = DEFAULT_DRAW_LAPS;
    await this.save();
    this.broadcastLobby(state);
  }

  private async handleChat(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
    raw: Record<string, unknown>,
    now: number,
  ): Promise<void> {
    const textRaw = raw.text;
    if (typeof textRaw !== 'string') {
      sendTo(ws, protocolError('invalid_chat', 'El mensaje debe tener entre 1 y 200 caracteres'));
      return;
    }
    const text = textRaw.trim();
    if (text.length < 1 || text.length > MAX_CHAT_LENGTH) {
      sendTo(ws, protocolError('invalid_chat', 'El mensaje debe tener entre 1 y 200 caracteres'));
      return;
    }
    const previous = state.chatRate[player.id] ?? [];
    const recent = previous.filter((timestamp) => now - timestamp < CHAT_WINDOW_MS);
    if (recent.length >= CHAT_LIMIT) {
      sendTo(ws, protocolError('rate_limited', 'Hablás demasiado rápido. Esperá unos segundos.'));
      return;
    }
    recent.push(now);
    state.chatRate[player.id] = recent;
    const entry: StoredChat = {
      playerId: player.id,
      name: player.name,
      text,
      at: now,
    };
    state.chat.push(entry);
    if (state.chat.length > CHAT_HISTORY_LIMIT) {
      state.chat.splice(0, state.chat.length - CHAT_HISTORY_LIMIT);
    }
    const message: ChatBroadcastMessage = {
      type: 'chat',
      playerId: entry.playerId,
      name: entry.name,
      text: entry.text,
      at: entry.at,
    };
    this.broadcast(state, message);
    await this.save();
  }

  private async handleLeave(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
    now: number,
  ): Promise<void> {
    this.socketRate.delete(ws);
    if (player.left) {
      try {
        ws.close(1000, 'Hasta luego');
      } catch {
        // already closed
      }
      return;
    }
    if (state.hostId === player.id) {
      await this.closeRoomForHost(state, ws);
      return;
    }
    await this.departPlayer(state, player, now);
    await this.scheduleNextAlarm(now);
    await this.save();
    try {
      ws.close(1000, 'Hasta luego');
    } catch {
      // already closed
    }
  }

  private async closeRoomForHost(
    state: StoredRoomState,
    initiator: WebSocket | null,
  ): Promise<void> {
    const closed: RoomClosedMessage = {
      type: 'roomClosed',
      reason: 'host_left',
      message: 'El anfitrión cerró la sala.',
    };
    for (const ws of this.ctx.getWebSockets()) {
      if (ws === initiator) continue;
      const playerId = attachmentOf(ws).playerId;
      if (playerId === null) continue;
      if (!isActivePlayer(state, playerId)) continue;
      sendTo(ws, closed);
    }
    await this.deleteRoom('El anfitrión cerró la sala');
  }

  private async departPlayer(
    state: StoredRoomState,
    player: StoredPlayer,
    now: number,
  ): Promise<void> {
    if (player.left) return;
    state.voice = state.voice.filter((member) => member.playerId !== player.id);
    const game = currentGame(state);
    if (game === null && !state.started) {
      const index = state.players.indexOf(player);
      if (index >= 0) state.players.splice(index, 1);
      player.left = true;
      player.connected = false;
      player.disconnectDeadline = null;
      state.readyIds = state.readyIds.filter((id) => id !== player.id);
      delete state.votes[player.id];
      this.broadcastSystem(state, `${player.name} salió de la sala`, now);
      if (connectedCount(state) === 0) {
        state.emptySince = now;
        state.expiryAt = now + ROOM_EXPIRY_MS;
      }
      this.broadcastLobby(state);
      return;
    }
    const index = playerIndex(state, player.id);
    player.left = true;
    player.connected = false;
    player.disconnectDeadline = null;
    state.readyIds = state.readyIds.filter((id) => id !== player.id);
    delete state.votes[player.id];
    for (const [voterId, targetId] of Object.entries(state.votes)) {
      if (voterId === player.id || targetId === player.id) delete state.votes[voterId];
    }
    this.broadcastSystem(state, `${player.name} salió de la sala`, now);
    if (connectedCount(state) === 0) {
      state.emptySince = now;
      state.expiryAt = now + ROOM_EXPIRY_MS;
    }
    if (game === null) {
      this.broadcastLobby(state);
      return;
    }
    if (state.phase === 'final') {
      // The podium stays on screen: no result or phase is sent again (F3).
      game.markLeft(index);
      state.game = game.snapshot();
      this.broadcastLobby(state);
      return;
    }
    const phaseBefore = state.phase;
    const roundBefore = game.current;
    const oldOrder = roundBefore === null ? [] : currentOrder(state, game);
    const wasActiveInRound = oldOrder.includes(player.id);
    const oldSpeakerId =
      phaseBefore === 'clue' ||
      phaseBefore === 'draw' ||
      phaseBefore === 'answer'
        ? oldOrder[state.speakerIndex] ?? null
        : null;
    const targetLeft =
      phaseBefore === 'lastChance' && state.lastElimination?.playerId === player.id;
    game.markLeft(index);
    state.game = game.snapshot();
    const round = game.current;
    if (round?.result !== null && round?.result !== undefined) {
      if (round.result.eliminated.length === 0 && round.mode !== 'infiltrado') {
        state.lastElimination = {
          playerId: player.id,
          role: round.roleFor(index),
          tieBreak: false,
          tieBreakCandidates: [],
        };
      }
      state.phase = 'result';
      state.votes = {};
      state.voteDeadline = null;
      state.questionDeadline = null;
      this.broadcast(state, resultMessage(state, game));
    } else if (round !== null) {
      if (phaseBefore === 'clue' || phaseBefore === 'draw' || phaseBefore === 'answer') {
        if (wasActiveInRound || oldSpeakerId === player.id) {
          const newOrder = currentOrder(state, game);
          if (oldSpeakerId !== null && oldSpeakerId !== player.id) {
            const newPos = newOrder.indexOf(oldSpeakerId);
            state.speakerIndex = newPos >= 0 ? newPos : 0;
          } else {
            state.speakerIndex = Math.min(state.speakerIndex, newOrder.length);
          }
          this.advanceTurn(state, game, now);
        }
      } else if (phaseBefore === 'questionReveal') {
        if (wasActiveInRound) {
          this.broadcast(state, {
            type: 'phase',
            phase: 'questionReveal',
            round: round.number,
            totalRounds: state.settings.rounds,
            order: currentOrder(state, game),
            citizenQuestion: round.questionPair?.citizens ?? round.word.word,
          });
        }
      } else if (phaseBefore === 'questioning') {
        if (wasActiveInRound) {
          this.broadcast(state, {
            type: 'phase',
            phase: 'questioning',
            round: round.number,
            totalRounds: state.settings.rounds,
            order: currentOrder(state, game),
            category: round.category.name,
            ...(round.maestro === null
              ? {}
              : { maestroId: state.players[round.maestro]?.id }),
            ...(state.questionDeadline === null
              ? {}
              : { questionDeadline: state.questionDeadline }),
          });
        }
      } else if (phaseBefore === 'maestro') {
        if (wasActiveInRound) {
          const maestro =
            round.maestro === null ? undefined : state.players[round.maestro];
          this.broadcast(state, {
            type: 'phase',
            phase: 'maestro',
            round: round.number,
            totalRounds: state.settings.rounds,
            maestroId: maestro?.id,
            order: currentOrder(state, game),
          });
        }
      } else if (phaseBefore === 'vote') {
        if (wasActiveInRound) {
          const activeIds = currentOrder(state, game);
          for (const key of Object.keys(state.votes)) {
            if (!activeIds.includes(key)) delete state.votes[key];
          }
          const votedIds = Object.keys(state.votes).filter((id) => activeIds.includes(id));
          this.broadcast(state, {
            type: 'phase',
            phase: 'vote',
            round: round.number,
            totalRounds: state.settings.rounds,
            order: activeIds,
            votedIds,
            ...phaseExtras(state, round),
            ...(state.voteDeadline === null
              ? {}
              : { voteDeadline: state.voteDeadline }),
          });
          if (
            activeIds.length > 0 &&
            activeIds.every((id) => state.votes[id] !== undefined)
          ) {
            await this.resolveVote(state, game, now);
          }
        }
      } else if (phaseBefore === 'ready') {
        const activeIds = currentOrder(state, game);
        if (activeIds.length > 0 && activeIds.every((id) => state.readyIds.includes(id))) {
          this.leaveReadyPhase(state, game, now);
        } else {
          this.broadcast(state, {
            type: 'phase',
            phase: 'ready',
            round: round.number,
            totalRounds: state.settings.rounds,
            readyIds: [...state.readyIds],
            order: activeIds,
            ...phaseExtras(state, round),
          });
        }
      } else if (phaseBefore === 'lastChance') {
        if (targetLeft) {
          if (round.mode === 'dibujo') {
            this.enterDrawPhase(state, game, now, true);
          } else {
            this.enterCluePhase(state, game, now);
          }
        } else if (wasActiveInRound) {
          state.voteDeadline = null;
          this.broadcast(state, {
            type: 'phase',
            phase: 'lastChance',
            round: round.number,
            totalRounds: state.settings.rounds,
            order: currentOrder(state, game),
            targetId: state.lastElimination?.playerId,
            ...phaseExtras(state, round),
          });
        }
      }
    }
    this.broadcastLobby(state);
  }

  private async handleVoiceJoin(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
  ): Promise<void> {
    if (voiceMember(state, player.id) === undefined) {
      if (state.voice.length >= MAX_VOICE_MEMBERS) {
        sendTo(ws, protocolError('voice_full', `La voz está llena (máximo ${MAX_VOICE_MEMBERS}).`));
        return;
      }
      state.voice.push({ playerId: player.id, muted: false });
      await this.save();
    }
    this.broadcastLobby(state);
  }

  private async handleVoiceLeave(state: StoredRoomState, player: StoredPlayer): Promise<void> {
    if (voiceMember(state, player.id) === undefined) return;
    state.voice = state.voice.filter((member) => member.playerId !== player.id);
    await this.save();
    this.broadcastLobby(state);
  }

  private async handleVoiceMute(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
    parsed: Record<string, unknown>,
  ): Promise<void> {
    const member = voiceMember(state, player.id);
    if (member === undefined || typeof parsed.muted !== 'boolean') {
      sendTo(ws, protocolError('invalid_voice', 'No estás en la voz'));
      return;
    }
    member.muted = parsed.muted;
    await this.save();
    this.broadcastLobby(state);
  }

  private handleVoiceSignal(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
    parsed: Record<string, unknown>,
  ): void {
    const to = parsed.to;
    const data = parsed.data;
    const validData =
      isRecord(data) &&
      (data.kind === 'offer' || data.kind === 'answer') &&
      typeof data.sdp === 'string';
    if (
      typeof to !== 'string' ||
      !validData ||
      to === player.id ||
      voiceMember(state, player.id) === undefined ||
      voiceMember(state, to) === undefined
    ) {
      sendTo(ws, protocolError('invalid_voice', 'No se pudo enviar el audio a ese jugador'));
      return;
    }
    const message: ServerMessage = {
      type: 'voiceSignal',
      from: player.id,
      data: { kind: data.kind as 'offer' | 'answer', sdp: data.sdp as string },
    };
    for (const socket of this.ctx.getWebSockets()) {
      if (attachmentOf(socket).playerId === to) sendTo(socket, message);
    }
  }

  private allowSocketMessage(ws: WebSocket, now: number): boolean {
    const previous = this.socketRate.get(ws) ?? [];
    const recent = previous.filter((timestamp) => now - timestamp < SOCKET_WINDOW_MS);
    if (recent.length >= SOCKET_LIMIT) {
      this.socketRate.set(ws, recent);
      return false;
    }
    recent.push(now);
    this.socketRate.set(ws, recent);
    return true;
  }

  private async handleMessage(
    ws: WebSocket,
    message: string | ArrayBuffer,
  ): Promise<void> {
    const state = await this.load();
    if (state === null) {
      try {
        ws.close(1011, 'La sala ya no existe');
      } catch {
        // already closed
      }
      return;
    }
    const now = Date.now();
    let bytes: number;
    let text: string;
    if (typeof message === 'string') {
      bytes = new TextEncoder().encode(message).byteLength;
      text = message;
    } else {
      bytes = message.byteLength;
      text = new TextDecoder().decode(message);
    }
    if (bytes > Math.max(MAX_VOICE_SIGNAL_BYTES, MAX_STROKE_MESSAGE_BYTES)) {
      try {
        ws.close(1009, 'Mensaje demasiado grande');
      } catch {
        // already closed
      }
      return;
    }
    if (!this.allowSocketMessage(ws, now)) {
      sendTo(ws, protocolError('rate_limited', 'Demasiados mensajes seguidos. Esperá un momento.'));
      return;
    }
    let parsed: unknown;
    try {
      parsed = JSON.parse(text);
    } catch {
      if (bytes > MAX_MESSAGE_BYTES) {
        try {
          ws.close(1009, 'Mensaje demasiado grande');
        } catch {
          // already closed
        }
        return;
      }
      sendTo(ws, protocolError('invalid_json', 'El mensaje no es JSON válido'));
      return;
    }
    if (!isRecord(parsed)) {
      sendTo(ws, protocolError('invalid_message', 'El mensaje no es válido'));
      return;
    }
    const type = parsed.type;
    const maxBytes =
      type === 'drawStroke'
        ? MAX_STROKE_MESSAGE_BYTES
        : type === 'voiceSignal'
          ? MAX_VOICE_SIGNAL_BYTES
          : MAX_MESSAGE_BYTES;
    if (bytes > maxBytes) {
      try {
        ws.close(1009, 'Mensaje demasiado grande');
      } catch {
        // already closed
      }
      return;
    }
    if (typeof type !== 'string') {
      sendTo(ws, protocolError('invalid_message', 'El mensaje no es válido'));
      return;
    }
    if (type === 'ping') {
      // Normally the auto-response answers; other spellings reach us (F13).
      sendTo(ws, { type: 'pong' });
      return;
    }
    const attachment = attachmentOf(ws);
    const playerId = attachment.playerId;
    if (playerId === null) {
      if (type !== 'join') {
        sendTo(ws, protocolError('join_required', 'Primero tenés que unirte a la sala'));
        return;
      }
      await this.handleJoin(ws, parsed, state, now);
      return;
    }
    const player = state.players.find((candidate) => candidate.id === playerId);
    if (!player || player.left) {
      sendTo(ws, protocolError('invalid_message', 'Tu jugador ya no está en la sala'));
      try {
        ws.close(1000, 'Ya no estás en la sala');
      } catch {
        // already closed
      }
      return;
    }
    switch (type) {
      case 'join':
        sendTo(ws, protocolError('invalid_message', 'Ya estás en la sala'));
        return;
      case 'settings':
        await this.handleSettings(ws, state, player, parsed);
        return;
      case 'start':
        await this.handleStart(ws, state, player, now);
        return;
      case 'ready':
        await this.handleReady(ws, state, player, now);
        return;
      case 'clue':
        await this.handleClue(ws, state, player, parsed, now);
        return;
      case 'skip':
        await this.handleSkip(ws, state, player, parsed, now);
        return;
      case 'vote':
        await this.handleVote(ws, state, player, parsed, now);
        return;
      case 'closeVote':
        await this.handleCloseVote(ws, state, player, now);
        return;
      case 'guess':
        await this.handleGuess(ws, state, player, parsed, now);
        return;
      case 'nextRound':
        await this.handleNextRound(ws, state, player, now);
        return;
      case 'nextAnswer':
        await this.handleNextAnswer(ws, state, player, now);
        return;
      case 'dealCards':
        await this.handleDealCards(ws, state, player);
        return;
      case 'infiltradoGuessed':
        await this.handleInfiltradoGuessed(ws, state, player, now);
        return;
      case 'drawStroke':
        await this.handleDrawStroke(ws, state, player, parsed, now);
        return;
      case 'playAgain':
        await this.handlePlayAgain(ws, state, player);
        return;
      case 'chat':
        await this.handleChat(ws, state, player, parsed, now);
        return;
      case 'leave':
        await this.handleLeave(ws, state, player, now);
        return;
      case 'voiceJoin':
        await this.handleVoiceJoin(ws, state, player);
        return;
      case 'voiceLeave':
        await this.handleVoiceLeave(state, player);
        return;
      case 'voiceMute':
        await this.handleVoiceMute(ws, state, player, parsed);
        return;
      case 'voiceSignal':
        this.handleVoiceSignal(ws, state, player, parsed);
        return;
      default:
        sendTo(ws, protocolError('unknown_message', 'Ese mensaje no existe'));
    }
  }

  async webSocketMessage(
    ws: WebSocket,
    message: string | ArrayBuffer,
  ): Promise<void> {
    await this.handleMessage(ws, message);
  }

  async webSocketClose(
    ws: WebSocket,
    _code: number,
    _reason: string,
    _wasClean: boolean,
  ): Promise<void> {
    this.socketRate.delete(ws);
    const state = await this.load();
    if (state === null) return;
    const playerId = attachmentOf(ws).playerId;
    if (playerId === null) return;
    const stillConnected = this.ctx
      .getWebSockets()
      .some(
        (other) =>
          other !== ws && attachmentOf(other).playerId === playerId,
      );
    if (stillConnected) return;
    const player = state.players.find((candidate) => candidate.id === playerId);
    if (!player || player.left || !player.connected) return;
    const now = Date.now();
    player.connected = false;
    player.disconnectDeadline = now + RECONNECT_GRACE_MS;
    this.broadcastSystem(state, `${player.name} se desconectó`, now);
    if (connectedCount(state) === 0) {
      state.emptySince = now;
      state.expiryAt = now + ROOM_EXPIRY_MS;
    }
    const game = currentGame(state);
    if (
      game !== null &&
      (state.phase === 'clue' ||
        state.phase === 'draw' ||
        state.phase === 'answer')
    ) {
      const order = currentOrder(state, game);
      const round = game.current;
      if (order[state.speakerIndex] === playerId && round !== null) {
        // The speaker keeps the turn for a while; the alarm skips it (F9).
        state.turnGrace = {
          at: now + TURN_GRACE_MS,
          playerId,
          phase: state.phase,
          round: round.number,
          lap: state.drawLap,
        };
      }
    }
    this.broadcastLobby(state);
    await this.scheduleNextAlarm(now);
    await this.save();
  }

  async webSocketError(ws: WebSocket, _error: unknown): Promise<void> {
    try {
      ws.close(1011, 'Error interno');
    } catch {
      // already closed
    }
  }

  async alarm(): Promise<void> {
    const state = await this.load();
    if (state === null) return;
    const now = Date.now();
    const dueAt = state.alarmAt ?? now;
    const expired = state.players.filter(
      (player) =>
        !player.left &&
        player.disconnectDeadline !== null &&
        player.disconnectDeadline <= dueAt,
    );
    for (const player of expired) {
      if (state.hostId === player.id) {
        await this.closeRoomForHost(state, null);
        return;
      }
    }
    for (const player of expired) {
      if (player.left) continue;
      if (state.hostId === player.id) continue;
      await this.departPlayer(state, player, now);
    }
    if (state.expiryAt !== null && state.expiryAt <= dueAt) {
      if (connectedCount(state) === 0) {
        await this.deleteRoom();
        return;
      }
      state.emptySince = null;
      state.expiryAt = null;
    }
    const grace = state.turnGrace;
    if (grace && grace.at <= dueAt) {
      this.resolveTurnGrace(state, now);
    }
    const timedGame = currentGame(state);
    if (
      timedGame !== null &&
      state.phase === 'vote' &&
      state.voteDeadline !== null &&
      state.voteDeadline <= dueAt
    ) {
      await this.resolveVoteTimeout(state, timedGame);
    }
    const timedQuestion = currentGame(state);
    if (
      timedQuestion !== null &&
      state.phase === 'questioning' &&
      state.questionDeadline !== null &&
      state.questionDeadline <= dueAt
    ) {
      await this.resolveInfiltradoTimeout(state, timedQuestion);
    }
    await this.scheduleNextAlarm(now);
    await this.save();
  }

  private async resolveVoteTimeout(
    state: StoredRoomState,
    game: Game,
  ): Promise<void> {
    const round = game.current;
    if (
      state.phase !== 'vote' ||
      round === null ||
      round.result !== null ||
      round.awaitingEscapeGuess
    ) {
      return;
    }
    game.timeOut();
    state.phase = 'result';
    state.votes = {};
    state.voteDeadline = null;
    state.questionDeadline = null;
    state.game = game.snapshot();
    this.broadcast(state, resultMessage(state, game));
    await this.save();
  }

  private async resolveInfiltradoTimeout(
    state: StoredRoomState,
    game: Game,
  ): Promise<void> {
    const round = game.current;
    if (
      state.phase !== 'questioning' ||
      round === null ||
      round.mode !== 'infiltrado' ||
      round.result !== null
    ) {
      return;
    }
    game.infiltradoTimeOut();
    state.phase = 'result';
    state.votes = {};
    state.voteDeadline = null;
    state.questionDeadline = null;
    state.game = game.snapshot();
    this.broadcast(state, resultMessage(state, game));
    await this.save();
  }

  private async deleteRoom(closeReason = 'La sala expiró'): Promise<void> {
    this.state = null;
    this.loaded = true;
    this.schemaReady = false;
    await this.ctx.storage.deleteAlarm();
    await this.ctx.storage.deleteAll();
    for (const ws of this.ctx.getWebSockets()) {
      try {
        ws.close(1000, closeReason);
      } catch {
        // already closed
      }
    }
  }
}
