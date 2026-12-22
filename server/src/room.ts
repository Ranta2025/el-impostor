import {
  CHAT_HISTORY_LIMIT,
  CHAT_LIMIT,
  CHAT_WINDOW_MS,
  MAX_CHAT_LENGTH,
  CAMALEON_GRID_SIZE,
  DEFAULT_DRAW_LAPS,
  DIBUJO_MIN_PLAYERS,
  INFILTRADO_MIN_PLAYERS,
  INFILTRADO_QUESTION_MS,
  MAX_CLUE_LENGTH,
  MAX_MESSAGE_BYTES,
  MAX_PLAYERS,
  MAX_STROKE_MESSAGE_BYTES,
  MAX_STROKE_POINTS,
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
  STROKE_DECIMALS,
  TURN_GRACE_MS,
  VOTE_DURATION_MS,
  type CardMessage,
  type ChatBroadcastMessage,
  type ClientCapability,
  type ClueEntry,
  type DrawStroke,
  type EliminatedMessage,
  type ErrorCode,
  type ErrorMessage,
  type FinalMessage,
  type FinalStanding,
  type GameMode,
  type GuessResultMessage,
  type JoinedMessage,
  type LobbyMessage,
  type PhaseMessage,
  type PublicPlayer,
  type ResultMessage,
  type Role,
  type RoomClosedMessage,
  type RoomPhase,
  type RoomSettings,
  type ServerMessage,
  type SystemMessage,
  type VoiceMember,
  type VoteBroadcastMessage,
} from '../../shared/protocol';
import { CATALOG, catalogByIds, normalizeWord } from './catalog';
import type { Env } from './env';
import {
  Game,
  GameSettings,
  maxImpostorsFor,
  type GameMode as EngineGameMode,
  type GameSnapshot,
} from './engine/game';

const KNOWN_CATEGORIES = new Set(CATALOG.map((category) => category.id));
const SUPPORTED_MODES: readonly GameMode[] = [
  'classic',
  'incognito',
  'chaos',
  'dosPalabras',
  'camaleon',
  'preguntas',
  'infiltrado',
  'dibujo',
];
const MODE_LABELS: Record<GameMode, string> = {
  classic: 'Clásico',
  incognito: 'Incógnito',
  chaos: 'Caos',
  dosPalabras: 'Dos palabras',
  camaleon: 'Camaleón',
  preguntas: 'Preguntas',
  infiltrado: 'Infiltrado',
  dibujo: 'Dibujo',
};

function minPlayersForMode(mode: GameMode): number {
  if (mode === 'dibujo') return DIBUJO_MIN_PLAYERS;
  if (mode === 'infiltrado') return INFILTRADO_MIN_PLAYERS;
  return MIN_PLAYERS;
}
const MAX_ROUNDS = 50;
const MAX_NAME_LENGTH = 16;

const DEFAULT_SETTINGS: RoomSettings = {
  mode: 'classic',
  categories: ['comida', 'cine', 'futbol'],
  impostors: 1,
  hint: true,
  rounds: 5,
  mrWhite: false,
  bufon: false,
  contrarreloj: false,
};

interface StoredPlayer {
  id: string;
  name: string;
  token: string;
  connected: boolean;
  left: boolean;
  disconnectDeadline: number | null;
}

interface StoredChat {
  playerId: string;
  name: string;
  text: string;
  at: number;
}

interface StoredLastElimination {
  playerId: string;
  role: Role;
  tieBreak: boolean;
  tieBreakCandidates: string[];
}

/** A disconnected speaker's pending skip (F9), bound to one turn. */
interface StoredTurnGrace {
  at: number;
  playerId: string;
  phase: RoomPhase;
  round: number;
  lap: number;
}

interface StoredRoomState {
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

interface SocketAttachment {
  playerId: string | null;
  caps: ClientCapability[];
}

const KNOWN_CAPS: readonly ClientCapability[] = ['strokeDelta'];

function parseCaps(raw: unknown): ClientCapability[] {
  if (!Array.isArray(raw)) return [];
  return KNOWN_CAPS.filter((cap) => raw.includes(cap));
}

/** Phase and vote messages with a deadline also carry the server clock (F11). */
function withServerNow(message: ServerMessage): ServerMessage {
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

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function jsonResponse(data: unknown, status: number): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store',
    },
  });
}

function protocolError(code: ErrorCode, message: string): ErrorMessage {
  return { type: 'error', code, message };
}

function isValidCode(code: string): boolean {
  return /^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$/.test(code);
}

function codePointLength(value: string): number {
  return Array.from(value).length;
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

function guessKey(value: string): string {
  return normalizeWord(value).replace(/\s+/g, '');
}

function roundCoordinate(value: number): number {
  const scale = 10 ** STROKE_DECIMALS;
  return Math.round(value * scale) / scale;
}

function parseStrokePoints(raw: unknown): Array<[number, number]> | null {
  if (!Array.isArray(raw)) return null;
  if (raw.length < 1 || raw.length > MAX_STROKE_POINTS) return null;
  const points: Array<[number, number]> = [];
  for (const point of raw) {
    if (!Array.isArray(point) || point.length !== 2) return null;
    const x = point[0];
    const y = point[1];
    if (
      typeof x !== 'number' ||
      typeof y !== 'number' ||
      !Number.isFinite(x) ||
      !Number.isFinite(y) ||
      x < 0 ||
      x > 1 ||
      y < 0 ||
      y > 1
    ) {
      return null;
    }
    points.push([roundCoordinate(x), roundCoordinate(y)]);
  }
  return points;
}

export class Room implements DurableObject {
  private readonly ctx: DurableObjectState;
  private readonly env: Env;
  private state: StoredRoomState | null = null;
  private loaded = false;
  private schemaReady = false;
  private readonly socketRate = new Map<WebSocket, number[]>();

  constructor(ctx: DurableObjectState, env: Env) {
    this.ctx = ctx;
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

  private attachmentOf(ws: WebSocket): SocketAttachment {
    const raw: unknown = ws.deserializeAttachment();
    if (isRecord(raw) && (typeof raw.playerId === 'string' || raw.playerId === null)) {
      return { playerId: raw.playerId, caps: parseCaps(raw.caps) };
    }
    return { playerId: null, caps: [] };
  }

  private setAttachment(
    ws: WebSocket,
    playerId: string | null,
    caps: ClientCapability[],
  ): void {
    ws.serializeAttachment({ playerId, caps } satisfies SocketAttachment);
  }

  private sendTo(ws: WebSocket, message: ServerMessage): void {
    try {
      ws.send(JSON.stringify(withServerNow(message)));
    } catch {
      // The socket is already closing.
    }
  }

  /** `delta`, when given, replaces `message` for `strokeDelta` sockets (F18). */
  private broadcast(
    state: StoredRoomState,
    message: ServerMessage,
    delta?: ServerMessage,
  ): void {
    for (const ws of this.ctx.getWebSockets()) {
      const { playerId, caps } = this.attachmentOf(ws);
      if (playerId === null) continue;
      if (!this.isActivePlayer(state, playerId)) continue;
      this.sendTo(
        ws,
        delta !== undefined && caps.includes('strokeDelta') ? delta : message,
      );
    }
  }

  /** Broadcasts a phase; after a new stroke, delta clients only get that stroke. */
  private broadcastPhase(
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

  private broadcastExcept(
    state: StoredRoomState,
    excluded: WebSocket,
    message: ServerMessage,
  ): void {
    for (const ws of this.ctx.getWebSockets()) {
      if (ws === excluded) continue;
      const playerId = this.attachmentOf(ws).playerId;
      if (playerId === null) continue;
      if (!this.isActivePlayer(state, playerId)) continue;
      this.sendTo(ws, message);
    }
  }

  private broadcastLobby(state: StoredRoomState): void {
    this.broadcast(state, this.lobbyMessage(state));
  }

  private broadcastSystem(state: StoredRoomState, text: string, at: number): void {
    const message: SystemMessage = { type: 'system', text, at };
    this.broadcast(state, message);
  }

  private lobbyMessage(state: StoredRoomState): LobbyMessage {
    const players: PublicPlayer[] = this.activePlayers(state).map((player) => ({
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

  private joinedMessage(state: StoredRoomState, player: StoredPlayer): JoinedMessage {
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

  private replayChat(ws: WebSocket, state: StoredRoomState): void {
    for (const entry of state.chat) {
      this.sendTo(ws, {
        type: 'chat',
        playerId: entry.playerId,
        name: entry.name,
        text: entry.text,
        at: entry.at,
      });
    }
  }

  private connectedCount(state: StoredRoomState): number {
    return this.activePlayers(state).filter((player) => player.connected).length;
  }

  private activePlayers(state: StoredRoomState): StoredPlayer[] {
    return state.players.filter((player) => !player.left);
  }

  private activeCount(state: StoredRoomState): number {
    return this.activePlayers(state).length;
  }

  private isActivePlayer(state: StoredRoomState, playerId: string): boolean {
    return state.players.some((player) => player.id === playerId && !player.left);
  }

  private nameKey(name: string): string {
    return name.trim().replace(/\s+/g, ' ').toLowerCase();
  }

  private async handleJoin(
    ws: WebSocket,
    raw: Record<string, unknown>,
    state: StoredRoomState,
    now: number,
  ): Promise<void> {
    const rawName = raw.name;
    if (typeof rawName !== 'string') {
      this.sendTo(ws, protocolError('invalid_name', 'El nombre debe tener entre 1 y 16 caracteres'));
      return;
    }
    const name = rawName.trim();
    let token: string | null = null;
    if (raw.token !== undefined) {
      if (typeof raw.token !== 'string') {
        this.sendTo(ws, protocolError('invalid_token', 'El token de reconexión no es válido'));
        return;
      }
      token = raw.token;
    }
    const matched = token === null ? undefined : state.players.find((candidate) => candidate.token === token);
    if (matched?.left) {
      this.sendTo(ws, protocolError('invalid_token', 'El token de reconexión no es válido'));
      return;
    }
    if (
      matched !== undefined &&
      matched.disconnectDeadline !== null &&
      matched.disconnectDeadline <= now
    ) {
      if (state.hostId === matched.id) {
        this.sendTo(ws, protocolError('not_found', 'No existe esa sala'));
        await this.closeRoomForHost(state, ws);
        return;
      }
      await this.departPlayer(state, matched, now);
      await this.scheduleNextAlarm(now);
      await this.save();
      this.sendTo(ws, protocolError('invalid_token', 'El token de reconexión no es válido'));
      return;
    }
    let player = matched;

    if (player === undefined) {
      if (state.started) {
        this.sendTo(ws, protocolError('started', 'La partida ya empezó'));
        return;
      }
      if (token !== null) {
        this.sendTo(ws, protocolError('invalid_token', 'El token de reconexión no es válido'));
        return;
      }
      if (name.length < 1 || codePointLength(name) > MAX_NAME_LENGTH) {
        this.sendTo(ws, protocolError('invalid_name', 'El nombre debe tener entre 1 y 16 caracteres'));
        return;
      }
      const key = this.nameKey(name);
      if (
        this.activePlayers(state).some((candidate) => this.nameKey(candidate.name) === key)
      ) {
        this.sendTo(ws, protocolError('name_taken', 'Ya hay alguien con ese nombre en la sala'));
        return;
      }
      if (this.activeCount(state) >= MAX_PLAYERS) {
        this.sendTo(ws, protocolError('full', 'La sala está llena (máximo 20 jugadores)'));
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
      const joined = this.joinedMessage(state, player);
      this.sendTo(ws, joined);
      this.replayChat(ws, state);
      this.sendTo(ws, this.lobbyMessage(state));
      this.broadcastExcept(state, ws, this.lobbyMessage(state));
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
    const joined = this.joinedMessage(state, player);
    this.sendTo(ws, joined);
    this.replayChat(ws, state);
    this.sendTo(ws, this.lobbyMessage(state));
    this.sendCurrentView(ws, state, player);
    this.broadcastExcept(state, ws, this.lobbyMessage(state));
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
    this.setAttachment(ws, player.id, caps);
    if (state.turnGrace?.playerId === player.id) state.turnGrace = null;
    for (const other of this.ctx.getWebSockets()) {
      if (other === ws) continue;
      if (this.attachmentOf(other).playerId !== player.id) continue;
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

  private restoreGame(state: StoredRoomState): Game | null {
    if (state.game === null) return null;
    return Game.restore(state.game);
  }

  private currentGame(state: StoredRoomState): Game | null {
    return this.restoreGame(state);
  }

  private currentOrder(state: StoredRoomState, game: Game): string[] {
    const round = game.current;
    if (round === null) return [];
    return round.activeOrder
      .map((index) => state.players[index]?.id)
      .filter((id): id is string => id !== undefined);
  }

  private copyStrokes(state: StoredRoomState): DrawStroke[] {
    return state.strokes.map((stroke) => ({
      playerId: stroke.playerId,
      points: stroke.points.map((point) => [point[0], point[1]] as [number, number]),
    }));
  }

  private phaseExtras(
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
        strokes: this.copyStrokes(state),
        lap: state.drawLap,
        lapTotal: state.drawLapTotal,
      };
    }
    return {};
  }

  private playerIndex(state: StoredRoomState, playerId: string): number {
    return state.players.findIndex((player) => player.id === playerId);
  }

  private sendCurrentView(ws: WebSocket, state: StoredRoomState, player: StoredPlayer): void {
    const game = this.currentGame(state);
    if (game === null) return;
    const round = game.current;
    if (round === null) return;
    const index = this.playerIndex(state, player.id);
    if (index < 0) return;
    if (state.phase !== 'maestro') {
      this.sendTo(ws, this.cardMessage(round, index));
    }
    const order = this.currentOrder(state, game);
    const base = {
      type: 'phase' as const,
      round: round.number,
      totalRounds: state.settings.rounds,
    };
    if (state.phase === 'maestro') {
      const maestro = round.maestro === null ? undefined : state.players[round.maestro];
      this.sendTo(ws, {
        ...base,
        phase: 'maestro',
        maestroId: maestro?.id,
        order,
      });
    } else if (state.phase === 'ready') {
      this.sendTo(ws, {
        ...base,
        phase: 'ready',
        readyIds: [...state.readyIds],
        order,
        ...this.phaseExtras(state, round),
      });
    } else if (state.phase === 'clue') {
      this.sendTo(ws, {
        ...base,
        phase: 'clue',
        speakerId: order[state.speakerIndex],
        order,
        ...this.phaseExtras(state, round),
        ...this.clueView(state),
      });
    } else if (state.phase === 'draw') {
      this.sendTo(ws, {
        ...base,
        phase: 'draw',
        speakerId: order[state.speakerIndex],
        order,
        ...this.phaseExtras(state, round),
      });
    } else if (state.phase === 'answer') {
      this.sendTo(ws, {
        ...base,
        phase: 'answer',
        speakerId: order[state.speakerIndex],
        order,
      });
    } else if (state.phase === 'questionReveal') {
      this.sendTo(ws, {
        ...base,
        phase: 'questionReveal',
        order,
        citizenQuestion: round.questionPair?.citizens ?? round.word.word,
      });
    } else if (state.phase === 'questioning') {
      this.sendTo(ws, {
        ...base,
        phase: 'questioning',
        order,
        ...this.phaseExtras(state, round),
        ...(state.questionDeadline === null
          ? {}
          : { questionDeadline: state.questionDeadline }),
      });
    } else if (state.phase === 'vote') {
      this.sendTo(ws, {
        ...base,
        phase: 'vote',
        order,
        votedIds: Object.keys(state.votes),
        ...this.phaseExtras(state, round),
        ...this.clueView(state),
        ...(state.voteDeadline === null ? {} : { voteDeadline: state.voteDeadline }),
      });
    } else if (state.phase === 'lastChance') {
      const eliminated = this.eliminatedMessage(state, round.number);
      if (eliminated !== null) this.sendTo(ws, eliminated);
      this.sendTo(ws, {
        ...base,
        phase: 'lastChance',
        order,
        targetId: state.lastElimination?.playerId,
        ...this.phaseExtras(state, round),
      });
    } else if (state.phase === 'result') {
      if (round.result !== null) this.sendTo(ws, this.resultMessage(state, game));
    } else if (state.phase === 'final') {
      this.sendTo(ws, this.finalMessage(state, game));
    }
  }

  private clueView(state: StoredRoomState): { clues?: ClueEntry[] } {
    return state.clues === undefined ? {} : { clues: [...state.clues] };
  }

  private eliminatedMessage(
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

  private cardMessage(round: NonNullable<Game['current']>, playerIndex: number): CardMessage {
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

  private sendCardsToConnected(state: StoredRoomState, game: Game): void {
    const round = game.current;
    if (round === null) return;
    for (const ws of this.ctx.getWebSockets()) {
      const playerId = this.attachmentOf(ws).playerId;
      if (playerId === null) continue;
      const index = this.playerIndex(state, playerId);
      if (index < 0) continue;
      this.sendTo(ws, this.cardMessage(round, index));
    }
  }

  private resultMessage(state: StoredRoomState, game: Game): ResultMessage {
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
          : this.playerIndex(state, state.lastElimination.playerId);
    const accusedPlayer = accusedIndex >= 0 ? state.players[accusedIndex] : undefined;
    const last = state.lastElimination;
    const tieBreakCandidates = result.timedOut
      ? []
      : (last?.tieBreakCandidates ?? []).filter((id) =>
          this.isActivePlayer(state, id),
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
    if (round.mode === 'dibujo') message.strokes = this.copyStrokes(state);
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

  private finalMessage(state: StoredRoomState, game: Game): FinalMessage {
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

  private enterCluePhase(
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

  private advanceSpeakerOrVote(
    state: StoredRoomState,
    game: Game,
    now: number,
  ): void {
    const round = game.current;
    if (round === null) return;
    const order = this.currentOrder(state, game);
    while (state.speakerIndex < order.length) {
      const id = order[state.speakerIndex]!;
      const player = state.players.find((candidate) => candidate.id === id);
      if (player?.connected || this.hasTurnGrace(state, game, id)) break;
      state.speakerIndex += 1;
    }
    this.dropStaleTurnGrace(state, order);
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
      ...this.phaseExtras(state, round),
    });
  }

  private enterAnswerPhase(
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

  private advanceAnswerOrReveal(
    state: StoredRoomState,
    game: Game,
    now: number,
  ): void {
    const round = game.current;
    if (round === null) return;
    const order = this.currentOrder(state, game);
    while (state.speakerIndex < order.length) {
      const id = order[state.speakerIndex]!;
      const player = state.players.find((candidate) => candidate.id === id);
      if (player?.connected || this.hasTurnGrace(state, game, id)) break;
      state.speakerIndex += 1;
    }
    this.dropStaleTurnGrace(state, order);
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

  private enterQuestionReveal(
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
    const order = this.currentOrder(state, game);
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

  private enterDrawPhase(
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

  private advanceDrawOrVote(
    state: StoredRoomState,
    game: Game,
    now: number,
    newStroke?: DrawStroke,
  ): void {
    const round = game.current;
    if (round === null) return;
    const order = this.currentOrder(state, game);
    for (;;) {
      while (state.speakerIndex < order.length) {
        const id = order[state.speakerIndex]!;
        const player = state.players.find((candidate) => candidate.id === id);
        if (player?.connected || this.hasTurnGrace(state, game, id)) {
          this.dropStaleTurnGrace(state, order);
          this.broadcastPhase(
            state,
            {
              type: 'phase',
              phase: 'draw',
              round: round.number,
              totalRounds: state.settings.rounds,
              speakerId: id,
              order,
              ...this.phaseExtras(state, round),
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

  private hasTurnGrace(state: StoredRoomState, game: Game, playerId: string): boolean {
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
  private dropStaleTurnGrace(state: StoredRoomState, order: string[]): void {
    if (state.turnGrace && order[state.speakerIndex] !== state.turnGrace.playerId) {
      state.turnGrace = null;
    }
  }

  private advanceTurn(state: StoredRoomState, game: Game, now: number): void {
    if (state.phase === 'clue') {
      this.advanceSpeakerOrVote(state, game, now);
    } else if (state.phase === 'draw') {
      this.advanceDrawOrVote(state, game, now);
    } else {
      this.advanceAnswerOrReveal(state, game, now);
    }
  }

  private enterQuestioningPhase(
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
      order: this.currentOrder(state, game),
      category: round.category.name,
      questionDeadline: state.questionDeadline,
    });
  }

  private enterVotePhase(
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
        order: this.currentOrder(state, game),
        votedIds: [],
        ...this.phaseExtras(state, round),
        ...(state.voteDeadline === null ? {} : { voteDeadline: state.voteDeadline }),
      },
      newStroke,
    );
  }

  private validateSettingsInput(
    raw: Record<string, unknown>,
    playerCount: number,
  ): { settings?: RoomSettings; error?: string } {
    const mode = raw.mode;
    if (typeof mode !== 'string' || !SUPPORTED_MODES.includes(mode as GameMode)) {
      return { error: 'El modo no es válido' };
    }
    const infiltrado = mode === 'infiltrado';
    const preguntas = mode === 'preguntas';
    let categories: string[] = [];
    if (!preguntas) {
      const categoriesRaw = raw.categories;
      if (!Array.isArray(categoriesRaw) || categoriesRaw.length === 0) {
        return { error: 'Elegí al menos una categoría' };
      }
      for (const entry of categoriesRaw) {
        if (typeof entry !== 'string' || !KNOWN_CATEGORIES.has(entry)) {
          return { error: 'Hay una categoría que no existe' };
        }
        if (!categories.includes(entry)) categories.push(entry);
      }
    }
    const mrWhite = raw.mrWhite === undefined ? false : raw.mrWhite;
    if (typeof mrWhite !== 'boolean') {
      return { error: 'Mr. White debe estar activado o desactivado' };
    }
    const bufon = raw.bufon === undefined ? false : raw.bufon;
    if (typeof bufon !== 'boolean') {
      return { error: 'El Bufón debe estar activado o desactivado' };
    }
    const contrarreloj =
      raw.contrarreloj === undefined ? false : raw.contrarreloj;
    if (typeof contrarreloj !== 'boolean') {
      return { error: 'Contrarreloj debe estar activado o desactivado' };
    }
    if (!infiltrado) {
      if (mrWhite && playerCount < MIN_PLAYERS_WITH_OPTIONAL_ROLE) {
        return {
          error: `Mr. White necesita al menos ${MIN_PLAYERS_WITH_OPTIONAL_ROLE} jugadores`,
        };
      }
      if (bufon && playerCount < MIN_PLAYERS_WITH_OPTIONAL_ROLE) {
        return {
          error: `Bufón necesita al menos ${MIN_PLAYERS_WITH_OPTIONAL_ROLE} jugadores`,
        };
      }
      if (
        mode === 'camaleon' &&
        !catalogByIds(categories).some(
          (category) => category.words.length >= CAMALEON_GRID_SIZE,
        )
      ) {
        return {
          error: `Camaleón necesita una categoría con al menos ${CAMALEON_GRID_SIZE} palabras`,
        };
      }
    }
    const rawImpostors = raw.impostors === undefined ? 1 : raw.impostors;
    let impostors: number;
    if (infiltrado) {
      if (
        typeof rawImpostors !== 'number' ||
        !Number.isInteger(rawImpostors) ||
        rawImpostors < 0
      ) {
        return { error: 'Los impostores deben ser un número válido' };
      }
      impostors = rawImpostors;
    } else {
      const maxImpostors = maxImpostorsFor(playerCount, mrWhite === true);
      if (
        typeof rawImpostors !== 'number' ||
        !Number.isInteger(rawImpostors) ||
        rawImpostors < 1 ||
        rawImpostors > maxImpostors
      ) {
        return { error: `Los impostores deben ser entre 1 y ${maxImpostors}` };
      }
      impostors = rawImpostors;
    }
    if (typeof raw.hint !== 'boolean') {
      return { error: 'La pista debe estar activada o desactivada' };
    }
    const rounds = raw.rounds;
    if (
      typeof rounds !== 'number' ||
      !Number.isInteger(rounds) ||
      rounds < 1 ||
      rounds > MAX_ROUNDS
    ) {
      return { error: `Las rondas deben ser entre 1 y ${MAX_ROUNDS}` };
    }
    return {
      settings: {
        mode: mode as GameMode,
        categories,
        impostors,
        hint: raw.hint,
        rounds,
        mrWhite,
        bufon,
        contrarreloj,
      },
    };
  }

  private async handleSettings(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
    raw: Record<string, unknown>,
  ): Promise<void> {
    if (state.started || state.phase !== 'lobby') {
      this.sendTo(ws, protocolError('started', 'La partida ya empezó'));
      return;
    }
    if (state.hostId !== player.id) {
      this.sendTo(ws, protocolError('not_host', 'Solo el anfitrión puede cambiar los ajustes'));
      return;
    }
    const parsed = this.validateSettingsInput(raw, this.activeCount(state));
    if (parsed.settings === undefined) {
      this.sendTo(ws, protocolError('invalid_settings', parsed.error ?? 'Los ajustes no son válidos'));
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
      this.sendTo(ws, protocolError('started', 'La partida ya empezó'));
      return;
    }
    if (state.hostId !== player.id) {
      this.sendTo(ws, protocolError('not_host', 'Solo el anfitrión puede empezar la partida'));
      return;
    }
    const active = this.activePlayers(state);
    const mode = state.settings.mode;
    const minPlayers = minPlayersForMode(mode);
    if (active.length < minPlayers) {
      const message =
        minPlayers === MIN_PLAYERS
          ? 'Se necesitan al menos 3 jugadores para empezar'
          : `${MODE_LABELS[mode]} necesita al menos ${minPlayers} jugadores`;
      this.sendTo(ws, protocolError('not_enough_players', message));
      return;
    }
    if (
      mode !== 'infiltrado' &&
      state.settings.mrWhite === true &&
      active.length < MIN_PLAYERS_WITH_OPTIONAL_ROLE
    ) {
      this.sendTo(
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
      this.sendTo(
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
      this.sendTo(ws, protocolError('invalid_settings', 'Los ajustes no son válidos'));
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
        order: this.currentOrder(state, game),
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
      order: this.currentOrder(state, game),
      ...this.phaseExtras(state, round),
    });
    void now;
  }

  private async handleReady(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
    now: number,
  ): Promise<void> {
    const game = this.currentGame(state);
    const round = game?.current ?? null;
    if (game === null || round === null || !state.started || state.phase !== 'ready') {
      this.sendTo(ws, protocolError('wrong_phase', 'No es momento de confirmar la carta'));
      return;
    }
    if (!this.currentOrder(state, game).includes(player.id)) {
      this.sendTo(ws, protocolError('wrong_phase', 'No estás en juego en esta ronda'));
      return;
    }
    if (state.readyIds.includes(player.id)) {
      this.sendTo(ws, protocolError('invalid_message', 'Ya confirmaste tu carta'));
      return;
    }
    state.readyIds.push(player.id);
    const readyIds = [...state.readyIds];
    this.broadcast(state, {
      type: 'ready',
      round: round.number,
      playerId: player.id,
      readyIds,
      total: this.currentOrder(state, game).length,
    });
    const activeIds = this.currentOrder(state, game);
    if (activeIds.every((id) => readyIds.includes(id))) {
      this.leaveReadyPhase(state, game, now);
    }
    await this.save();
  }

  private leaveReadyPhase(state: StoredRoomState, game: Game, now: number): void {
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

  private async handleDealCards(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
  ): Promise<void> {
    const game = this.currentGame(state);
    const round = game?.current ?? null;
    if (
      game === null ||
      round === null ||
      round.mode !== 'infiltrado' ||
      state.phase !== 'maestro'
    ) {
      this.sendTo(ws, protocolError('wrong_phase', 'No es momento de repartir cartas'));
      return;
    }
    if (state.hostId !== player.id) {
      this.sendTo(ws, protocolError('not_host', 'Solo el anfitrión puede repartir cartas'));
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
      order: this.currentOrder(state, game),
    });
  }

  private async handleNextAnswer(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
    now: number,
  ): Promise<void> {
    const game = this.currentGame(state);
    const round = game?.current ?? null;
    if (
      game === null ||
      round === null ||
      round.mode !== 'preguntas' ||
      (state.phase !== 'answer' && state.phase !== 'questionReveal')
    ) {
      this.sendTo(ws, protocolError('wrong_phase', 'No es momento de responder'));
      return;
    }
    if (state.hostId !== player.id) {
      this.sendTo(ws, protocolError('not_host', 'Solo el anfitrión puede avanzar las respuestas'));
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
    const game = this.currentGame(state);
    const round = game?.current ?? null;
    if (
      game === null ||
      round === null ||
      round.mode !== 'infiltrado' ||
      state.phase !== 'questioning'
    ) {
      this.sendTo(ws, protocolError('wrong_phase', 'No es momento de votar al infiltrado'));
      return;
    }
    if (state.hostId !== player.id) {
      this.sendTo(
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
    const game = this.currentGame(state);
    const round = game?.current ?? null;
    if (
      game === null ||
      round === null ||
      round.mode !== 'dibujo' ||
      state.phase !== 'draw'
    ) {
      this.sendTo(ws, protocolError('wrong_phase', 'No es momento de dibujar'));
      return;
    }
    const order = this.currentOrder(state, game);
    const speakerId = order[state.speakerIndex];
    if (speakerId !== player.id) {
      this.sendTo(ws, protocolError('not_your_turn', 'No es tu turno de dibujar'));
      return;
    }
    const points = parseStrokePoints(raw.points);
    if (points === null) {
      this.sendTo(ws, protocolError('invalid_stroke', 'El trazo no es válido'));
      return;
    }
    if (state.strokes.length >= MAX_STROKES) {
      this.sendTo(ws, protocolError('invalid_stroke', 'El dibujo está lleno'));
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
    const game = this.currentGame(state);
    const round = game?.current ?? null;
    if (game === null || round === null || state.phase !== 'clue') {
      this.sendTo(ws, protocolError('wrong_phase', 'No es momento de dar pistas'));
      return;
    }
    const textRaw = raw.text;
    if (typeof textRaw !== 'string') {
      this.sendTo(ws, protocolError('invalid_clue', 'La pista debe tener entre 1 y 24 caracteres'));
      return;
    }
    const text = textRaw.trim();
    if (text.length < 1 || text.length > MAX_CLUE_LENGTH) {
      this.sendTo(ws, protocolError('invalid_clue', 'La pista debe tener entre 1 y 24 caracteres'));
      return;
    }
    const order = this.currentOrder(state, game);
    const speakerId = order[state.speakerIndex];
    if (speakerId !== player.id) {
      this.sendTo(ws, protocolError('not_your_turn', 'No es tu turno de dar la pista'));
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
    now: number,
  ): Promise<void> {
    const game = this.currentGame(state);
    const round = game?.current ?? null;
    const phase = state.phase;
    if (
      game === null ||
      round === null ||
      (phase !== 'ready' && phase !== 'clue' && phase !== 'draw' && phase !== 'lastChance')
    ) {
      this.sendTo(ws, protocolError('wrong_phase', 'No es momento de saltar turnos'));
      return;
    }
    if (phase === 'ready' || phase === 'lastChance') {
      if (state.hostId !== player.id) {
        this.sendTo(ws, protocolError('not_host', 'Solo el anfitrión puede saltar este paso'));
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
    const order = this.currentOrder(state, game);
    const speakerId = order[state.speakerIndex];
    if (speakerId !== player.id && state.hostId !== player.id) {
      this.sendTo(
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
    const game = this.currentGame(state);
    const round = game?.current ?? null;
    if (game === null || round === null || state.phase !== 'vote') {
      this.sendTo(ws, protocolError('wrong_phase', 'No es momento de votar'));
      return;
    }
    const activeIds = this.currentOrder(state, game);
    if (!activeIds.includes(player.id)) {
      this.sendTo(ws, protocolError('not_your_turn', 'No estás en juego en esta ronda'));
      return;
    }
    const target = raw.target;
    if (typeof target !== 'string') {
      this.sendTo(ws, protocolError('invalid_target', 'Elegí a quién votar'));
      return;
    }
    if (target === player.id) {
      this.sendTo(ws, protocolError('self_vote', 'No te podés votar a vos mismo'));
      return;
    }
    if (!activeIds.includes(target)) {
      this.sendTo(ws, protocolError('invalid_target', 'Ese jugador no está en juego'));
      return;
    }
    if (round.mode === 'infiltrado' && round.maestro !== null) {
      const maestro = state.players[round.maestro];
      if (maestro !== undefined && target === maestro.id) {
        this.sendTo(ws, protocolError('invalid_target', 'El Maestro no puede ser votado'));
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
      ...this.phaseExtras(state, round),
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
    const game = this.currentGame(state);
    const round = game?.current ?? null;
    if (game === null || round === null || state.phase !== 'vote') {
      this.sendTo(ws, protocolError('wrong_phase', 'No es momento de cerrar la votación'));
      return;
    }
    if (state.hostId !== player.id) {
      this.sendTo(ws, protocolError('not_host', 'Solo el anfitrión puede cerrar la votación'));
      return;
    }
    if (Object.keys(state.votes).length === 0) {
      this.sendTo(ws, protocolError('no_votes', 'Todavía no hay votos para cerrar'));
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
    const activeIds = this.currentOrder(state, game);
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
    const chosenIndex = this.playerIndex(state, chosen);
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
        order: this.currentOrder(state, game),
        ...this.phaseExtras(state, round),
      });
    } else if (
      outcome === 'impostorsWin' ||
      outcome === 'bufonWins' ||
      outcome === 'citizensWin' ||
      outcome === 'infiltradoCaught' ||
      outcome === 'infiltradoWon'
    ) {
      state.phase = 'result';
      this.broadcast(state, this.resultMessage(state, game));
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
        order: this.currentOrder(state, game),
      });
      return;
    } else if (round.mode === 'dibujo') {
      this.enterDrawPhase(state, game, now, true);
    } else {
      this.enterCluePhase(state, game, now);
    }
    await this.save();
  }

  private isCorrectGuess(
    round: NonNullable<Game['current']>,
    caughtIndex: number,
    wordRaw: string,
  ): boolean {
    const key = guessKey(wordRaw);
    const matches = (word: string): boolean => guessKey(word) === key;
    if (round.mode === 'dosPalabras' && round.secondWord !== null) {
      if (caughtIndex === round.mrWhite) {
        return matches(round.word.word) || matches(round.secondWord.word);
      }
      const missing =
        round.impostorWord === round.word.word
          ? round.secondWord.word
          : round.word.word;
      return matches(missing);
    }
    return matches(round.word.word);
  }

  private async handleGuess(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
    raw: Record<string, unknown>,
    now: number,
  ): Promise<void> {
    const game = this.currentGame(state);
    const round = game?.current ?? null;
    if (game === null || round === null || state.phase !== 'lastChance' || !round.awaitingEscapeGuess) {
      this.sendTo(ws, protocolError('wrong_phase', 'No hay una última chance en este momento'));
      return;
    }
    if (state.lastElimination?.playerId !== player.id) {
      this.sendTo(ws, protocolError('not_your_turn', 'Solo quien fue atrapado puede intentar adivinar'));
      return;
    }
    const wordRaw = raw.word;
    if (typeof wordRaw !== 'string' || wordRaw.trim().length === 0) {
      this.sendTo(ws, protocolError('invalid_guess', 'Escribí la palabra que creés que era'));
      return;
    }
    const caughtIndex = this.playerIndex(state, player.id);
    const correct = this.isCorrectGuess(round, caughtIndex, wordRaw);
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
      this.broadcast(state, this.resultMessage(state, game));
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
    const game = this.currentGame(state);
    if (!state.started || game === null) {
      this.sendTo(ws, protocolError('wrong_phase', 'La partida no empezó'));
      return;
    }
    if (state.hostId !== player.id) {
      this.sendTo(ws, protocolError('not_host', 'Solo el anfitrión puede pasar de ronda'));
      return;
    }
    if (state.phase !== 'result') {
      this.sendTo(ws, protocolError('wrong_phase', 'La ronda todavía no terminó'));
      return;
    }
    const tooFew = this.activeCount(state) < minPlayersForMode(state.settings.mode);
    if (game.isOver || tooFew) {
      if (!game.isOver) {
        this.broadcastSystem(state, 'No quedan jugadores suficientes para otra ronda', now);
      }
      state.phase = 'final';
      state.voteDeadline = null;
      state.questionDeadline = null;
      this.broadcast(state, this.finalMessage(state, game));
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
        order: this.currentOrder(state, nextGame),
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
      order: this.currentOrder(state, nextGame),
      ...this.phaseExtras(state, round),
    });
    void now;
  }

  /** Turns off, for the rest of the game, optional roles that lost their minimum (F7). */
  private dropUnplayableRoles(state: StoredRoomState, game: Game, now: number): Game {
    const active = this.activeCount(state);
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
      this.sendTo(ws, protocolError('not_host', 'Solo el anfitrión puede jugar de nuevo'));
      return;
    }
    if (state.phase !== 'final') {
      this.sendTo(ws, protocolError('wrong_phase', 'La partida todavía no terminó'));
      return;
    }
    state.players = this.activePlayers(state);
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
      this.sendTo(ws, protocolError('invalid_chat', 'El mensaje debe tener entre 1 y 200 caracteres'));
      return;
    }
    const text = textRaw.trim();
    if (text.length < 1 || text.length > MAX_CHAT_LENGTH) {
      this.sendTo(ws, protocolError('invalid_chat', 'El mensaje debe tener entre 1 y 200 caracteres'));
      return;
    }
    const previous = state.chatRate[player.id] ?? [];
    const recent = previous.filter((timestamp) => now - timestamp < CHAT_WINDOW_MS);
    if (recent.length >= CHAT_LIMIT) {
      this.sendTo(ws, protocolError('rate_limited', 'Hablás demasiado rápido. Esperá unos segundos.'));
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
      const playerId = this.attachmentOf(ws).playerId;
      if (playerId === null) continue;
      if (!this.isActivePlayer(state, playerId)) continue;
      this.sendTo(ws, closed);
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
    const game = this.currentGame(state);
    if (game === null && !state.started) {
      const index = state.players.indexOf(player);
      if (index >= 0) state.players.splice(index, 1);
      player.left = true;
      player.connected = false;
      player.disconnectDeadline = null;
      state.readyIds = state.readyIds.filter((id) => id !== player.id);
      delete state.votes[player.id];
      this.broadcastSystem(state, `${player.name} salió de la sala`, now);
      if (this.connectedCount(state) === 0) {
        state.emptySince = now;
        state.expiryAt = now + ROOM_EXPIRY_MS;
      }
      this.broadcastLobby(state);
      return;
    }
    const index = this.playerIndex(state, player.id);
    player.left = true;
    player.connected = false;
    player.disconnectDeadline = null;
    state.readyIds = state.readyIds.filter((id) => id !== player.id);
    delete state.votes[player.id];
    for (const [voterId, targetId] of Object.entries(state.votes)) {
      if (voterId === player.id || targetId === player.id) delete state.votes[voterId];
    }
    this.broadcastSystem(state, `${player.name} salió de la sala`, now);
    if (this.connectedCount(state) === 0) {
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
    const oldOrder = roundBefore === null ? [] : this.currentOrder(state, game);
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
      this.broadcast(state, this.resultMessage(state, game));
    } else if (round !== null) {
      if (phaseBefore === 'clue' || phaseBefore === 'draw' || phaseBefore === 'answer') {
        if (wasActiveInRound || oldSpeakerId === player.id) {
          const newOrder = this.currentOrder(state, game);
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
            order: this.currentOrder(state, game),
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
            order: this.currentOrder(state, game),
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
            order: this.currentOrder(state, game),
          });
        }
      } else if (phaseBefore === 'vote') {
        if (wasActiveInRound) {
          const activeIds = this.currentOrder(state, game);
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
            ...this.phaseExtras(state, round),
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
        const activeIds = this.currentOrder(state, game);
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
            ...this.phaseExtras(state, round),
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
            order: this.currentOrder(state, game),
            targetId: state.lastElimination?.playerId,
            ...this.phaseExtras(state, round),
          });
        }
      }
    }
    this.broadcastLobby(state);
  }

  /* --------------------------------- voice (S45) ------------------------------- */

  private voiceMember(state: StoredRoomState, playerId: string): VoiceMember | undefined {
    return state.voice.find((member) => member.playerId === playerId);
  }

  private async handleVoiceJoin(
    ws: WebSocket,
    state: StoredRoomState,
    player: StoredPlayer,
  ): Promise<void> {
    if (this.voiceMember(state, player.id) === undefined) {
      if (state.voice.length >= MAX_VOICE_MEMBERS) {
        this.sendTo(ws, protocolError('voice_full', `La voz está llena (máximo ${MAX_VOICE_MEMBERS}).`));
        return;
      }
      state.voice.push({ playerId: player.id, muted: false });
      await this.save();
    }
    this.broadcastLobby(state);
  }

  private async handleVoiceLeave(state: StoredRoomState, player: StoredPlayer): Promise<void> {
    if (this.voiceMember(state, player.id) === undefined) return;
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
    const member = this.voiceMember(state, player.id);
    if (member === undefined || typeof parsed.muted !== 'boolean') {
      this.sendTo(ws, protocolError('invalid_voice', 'No estás en la voz'));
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
      this.voiceMember(state, player.id) === undefined ||
      this.voiceMember(state, to) === undefined
    ) {
      this.sendTo(ws, protocolError('invalid_voice', 'No se pudo enviar el audio a ese jugador'));
      return;
    }
    const message: ServerMessage = {
      type: 'voiceSignal',
      from: player.id,
      data: { kind: data.kind as 'offer' | 'answer', sdp: data.sdp as string },
    };
    for (const socket of this.ctx.getWebSockets()) {
      if (this.attachmentOf(socket).playerId === to) this.sendTo(socket, message);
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
      this.sendTo(ws, protocolError('rate_limited', 'Demasiados mensajes seguidos. Esperá un momento.'));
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
      this.sendTo(ws, protocolError('invalid_json', 'El mensaje no es JSON válido'));
      return;
    }
    if (!isRecord(parsed)) {
      this.sendTo(ws, protocolError('invalid_message', 'El mensaje no es válido'));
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
      this.sendTo(ws, protocolError('invalid_message', 'El mensaje no es válido'));
      return;
    }
    if (type === 'ping') {
      // Normally the auto-response answers; other spellings reach us (F13).
      this.sendTo(ws, { type: 'pong' });
      return;
    }
    const attachment = this.attachmentOf(ws);
    const playerId = attachment.playerId;
    if (playerId === null) {
      if (type !== 'join') {
        this.sendTo(ws, protocolError('join_required', 'Primero tenés que unirte a la sala'));
        return;
      }
      await this.handleJoin(ws, parsed, state, now);
      return;
    }
    const player = state.players.find((candidate) => candidate.id === playerId);
    if (!player || player.left) {
      this.sendTo(ws, protocolError('invalid_message', 'Tu jugador ya no está en la sala'));
      try {
        ws.close(1000, 'Ya no estás en la sala');
      } catch {
        // already closed
      }
      return;
    }
    switch (type) {
      case 'join':
        this.sendTo(ws, protocolError('invalid_message', 'Ya estás en la sala'));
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
        await this.handleSkip(ws, state, player, now);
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
        this.sendTo(ws, protocolError('unknown_message', 'Ese mensaje no existe'));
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
    const playerId = this.attachmentOf(ws).playerId;
    if (playerId === null) return;
    const stillConnected = this.ctx
      .getWebSockets()
      .some(
        (other) =>
          other !== ws && this.attachmentOf(other).playerId === playerId,
      );
    if (stillConnected) return;
    const player = state.players.find((candidate) => candidate.id === playerId);
    if (!player || player.left || !player.connected) return;
    const now = Date.now();
    player.connected = false;
    player.disconnectDeadline = now + RECONNECT_GRACE_MS;
    this.broadcastSystem(state, `${player.name} se desconectó`, now);
    if (this.connectedCount(state) === 0) {
      state.emptySince = now;
      state.expiryAt = now + ROOM_EXPIRY_MS;
    }
    const game = this.currentGame(state);
    if (
      game !== null &&
      (state.phase === 'clue' ||
        state.phase === 'draw' ||
        state.phase === 'answer')
    ) {
      const order = this.currentOrder(state, game);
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
      if (this.connectedCount(state) === 0) {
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
    const timedGame = this.currentGame(state);
    if (
      timedGame !== null &&
      state.phase === 'vote' &&
      state.voteDeadline !== null &&
      state.voteDeadline <= dueAt
    ) {
      await this.resolveVoteTimeout(state, timedGame);
    }
    const timedQuestion = this.currentGame(state);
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

  /** Skips the turn only if it is still the same one and its owner is away (F9). */
  private resolveTurnGrace(state: StoredRoomState, now: number): void {
    const grace = state.turnGrace;
    const game = this.currentGame(state);
    const stillHeld =
      !!grace &&
      game !== null &&
      this.hasTurnGrace(state, game, grace.playerId) &&
      this.currentOrder(state, game)[state.speakerIndex] === grace.playerId &&
      !state.players.some((player) => player.id === grace.playerId && player.connected);
    state.turnGrace = null;
    if (!stillHeld || game === null) return;
    state.speakerIndex += 1;
    this.advanceTurn(state, game, now);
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
    this.broadcast(state, this.resultMessage(state, game));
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
    this.broadcast(state, this.resultMessage(state, game));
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

function wsSetEmptyAttachment(ws: WebSocket): void {
  ws.serializeAttachment({ playerId: null, caps: [] } satisfies SocketAttachment);
}
