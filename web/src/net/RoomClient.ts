import {
  CLOSE_REPLACED,
  CLOSE_ROOM_NOT_FOUND,
  PING_FRAME,
  type ClientMessage,
  type RoomInfoResponse,
  type ServerMessage,
} from '../../../shared/protocol';
import { ApiError, getRoomInfo } from './api';

export type ConnectionStatus = 'idle' | 'connecting' | 'connected' | 'reconnecting' | 'closed';

export type ClientEvent =
  | { type: 'connection'; status: ConnectionStatus; attempt?: number; delayMs?: number }
  | { type: 'protocolError'; message: string }
  | { type: 'chatVisibility'; open: boolean }
  | { type: 'clearError' }
  /** The room was opened elsewhere; this client stops until `resume()` (F4). */
  | { type: 'replaced' }
  /** The room does not exist; this client stops for good (F4). */
  | { type: 'roomNotFound' };

export type RoomEvent = ServerMessage | ClientEvent;

export interface SocketLike {
  readonly readyState: number;
  send(data: string): void;
  close(code?: number, reason?: string): void;
  addEventListener(type: string, listener: (event: unknown) => void): void;
}

export type SocketFactory = (url: string) => SocketLike;

export interface RoomClientOptions {
  baseUrl?: string;
  createSocket?: SocketFactory;
  getRoomInfo?: (code: string) => Promise<RoomInfoResponse>;
}

export const RECONNECT_BASE_MS = 1000;
export const RECONNECT_MAX_MS = 10000;
export const HEARTBEAT_INTERVAL_MS = 25 * 1000;
export const PONG_TIMEOUT_MS = 10 * 1000;
const SOCKET_OPEN = 1;

const SERVER_MESSAGE_TYPES: ReadonlySet<string> = new Set([
  'joined',
  'lobby',
  'card',
  'phase',
  'ready',
  'clue',
  'vote',
  'eliminated',
  'guessResult',
  'result',
  'final',
  'chat',
  'system',
  'roomClosed',
  'voiceSignal',
  'pong',
  'error',
]);

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function isServerMessage(value: unknown): value is ServerMessage {
  return (
    isRecord(value) &&
    typeof value.type === 'string' &&
    SERVER_MESSAGE_TYPES.has(value.type)
  );
}

/** Rewrites server deadlines to the local clock, using the offset at arrival (F11). */
function toLocalClock(message: ServerMessage): ServerMessage {
  if (message.type !== 'phase' && message.type !== 'vote') return message;
  if (typeof message.serverNow !== 'number') return message;
  const offset = message.serverNow - Date.now();
  const next = { ...message };
  delete next.serverNow;
  if (next.voteDeadline !== undefined) next.voteDeadline -= offset;
  if (next.type === 'phase' && next.questionDeadline !== undefined) {
    next.questionDeadline -= offset;
  }
  return next;
}

export function resolveServerBaseUrl(options?: {
  search?: string;
  origin?: string;
  dev?: boolean;
}): string {
  const search =
    options?.search ?? (typeof location !== 'undefined' ? location.search : '');
  const origin =
    options?.origin ?? (typeof location !== 'undefined' ? location.origin : '');
  // `?server=` would let a shared link send the session token elsewhere (F20).
  const dev = options?.dev ?? import.meta.env.DEV;
  const override = dev ? new URLSearchParams(search).get('server')?.trim() : undefined;
  if (override) {
    try {
      const parsed = new URL(override);
      if (
        parsed.protocol === 'http:' ||
        parsed.protocol === 'https:' ||
        parsed.protocol === 'ws:' ||
        parsed.protocol === 'wss:'
      ) {
        return override.replace(/\/+$/, '');
      }
    } catch {
      // Invalid override: fall back to the page origin.
    }
  }
  return origin.replace(/\/+$/, '');
}

export function buildSocketUrl(baseUrl: string, code: string): string {
  const socketBase = baseUrl
    .replace(/^https:/i, 'wss:')
    .replace(/^http:/i, 'ws:');
  return `${socketBase.replace(/\/+$/, '')}/api/rooms/${encodeURIComponent(code)}/ws`;
}

export function reconnectDelayMs(attempt: number): number {
  const exponent = Math.max(0, attempt - 1);
  return Math.min(RECONNECT_MAX_MS, RECONNECT_BASE_MS * 2 ** exponent);
}

interface Credentials {
  code: string;
  name: string;
  token?: string;
}

export class RoomClient {
  private readonly baseUrl: string;
  private readonly createSocket: SocketFactory;
  private readonly listeners = new Set<(event: RoomEvent) => void>();
  private socket: SocketLike | null = null;
  private credentials: Credentials | null = null;
  private manualClose = true;
  private reconnectTimer: ReturnType<typeof setTimeout> | null = null;
  private attempt = 0;
  private currentStatus: ConnectionStatus = 'idle';
  private storedToken: string | undefined;
  private currentPlayerId: string | null = null;
  private readonly lookupRoom: (code: string) => Promise<RoomInfoResponse>;
  private joinCount = 0;
  private pingTimer: ReturnType<typeof setInterval> | null = null;
  private pongTimer: ReturnType<typeof setTimeout> | null = null;
  private sawPong = false;

  constructor(options: RoomClientOptions = {}) {
    this.baseUrl = options.baseUrl ?? resolveServerBaseUrl();
    this.createSocket =
      options.createSocket ??
      ((url: string): SocketLike => new WebSocket(url) as unknown as SocketLike);
    this.lookupRoom = options.getRoomInfo ?? ((code) => getRoomInfo(code, this.baseUrl));
  }

  get status(): ConnectionStatus {
    return this.currentStatus;
  }

  get token(): string | undefined {
    return this.storedToken;
  }

  get playerId(): string | null {
    return this.currentPlayerId;
  }

  subscribe(listener: (event: RoomEvent) => void): () => void {
    this.listeners.add(listener);
    return () => {
      this.listeners.delete(listener);
    };
  }

  connect(code: string, name: string, token?: string): void {
    this.clearReconnectTimer();
    this.closeCurrentSocket();
    this.credentials = { code, name, token };
    this.storedToken = token;
    this.currentPlayerId = null;
    this.attempt = 0;
    this.manualClose = false;
    this.setStatus('connecting');
    this.openSocket();
  }

  /** Reconnects a client that stopped because it was replaced (F4). */
  resume(): void {
    if (this.credentials === null || this.socket !== null) return;
    this.attempt = 0;
    this.manualClose = false;
    this.setStatus('connecting');
    this.openSocket();
  }

  send(message: ClientMessage): boolean {
    if (this.socket === null || this.socket.readyState !== SOCKET_OPEN) return false;
    try {
      this.socket.send(JSON.stringify(message));
      return true;
    } catch {
      return false;
    }
  }

  close(): void {
    this.manualClose = true;
    this.clearReconnectTimer();
    this.closeCurrentSocket();
    this.credentials = null;
    this.storedToken = undefined;
    this.currentPlayerId = null;
    this.attempt = 0;
    this.setStatus('closed');
  }

  private openSocket(): void {
    const credentials = this.credentials;
    if (credentials === null || this.manualClose) return;
    const socket = this.createSocket(buildSocketUrl(this.baseUrl, credentials.code));
    this.socket = socket;

    let joined = false;

    socket.addEventListener('open', () => {
      if (this.socket !== socket) return;
      this.startHeartbeat(socket);
      this.setStatus('connected');
      this.send({
        type: 'join',
        name: credentials.name,
        ...(this.storedToken === undefined ? {} : { token: this.storedToken }),
        caps: ['strokeDelta'],
      });
    });

    socket.addEventListener('message', (event) => {
      if (this.socket !== socket) return;
      this.clearPongTimer();
      const data = isRecord(event) ? event.data : undefined;
      if (typeof data !== 'string') {
        this.emit({ type: 'protocolError', message: 'El servidor envió un mensaje inválido' });
        return;
      }
      const type = this.handleFrame(data);
      if (type === 'joined') joined = true;
    });

    socket.addEventListener('close', (event) => {
      if (this.socket !== socket) return;
      const code = isRecord(event) && typeof event.code === 'number' ? event.code : undefined;
      this.handleSocketEnd(code, joined);
    });
  }

  private handleSocketEnd(code: number | undefined, joined: boolean): void {
    this.socket = null;
    this.stopHeartbeat();
    if (this.manualClose) {
      this.setStatus('closed');
      return;
    }
    if (code === CLOSE_REPLACED) {
      this.manualClose = true;
      this.setStatus('closed');
      this.emit({ type: 'replaced' });
      return;
    }
    this.scheduleReconnect();
    if (!joined || code === CLOSE_ROOM_NOT_FOUND) void this.checkRoomExists();
  }

  /** Runs beside the backoff and only stops it when the room is surely gone (F4). */
  private async checkRoomExists(): Promise<void> {
    const credentials = this.credentials;
    const joinCount = this.joinCount;
    if (credentials === null) return;
    try {
      if ((await this.lookupRoom(credentials.code)).exists) return;
    } catch (error) {
      if (!(error instanceof ApiError) || error.status !== 404) return;
    }
    // A newer connection, a join or close() make this answer stale.
    if (this.manualClose || this.credentials !== credentials || this.joinCount !== joinCount) {
      return;
    }
    this.close();
    this.emit({ type: 'roomNotFound' });
  }

  private startHeartbeat(socket: SocketLike): void {
    this.stopHeartbeat();
    this.pingTimer = setInterval(() => {
      if (this.socket !== socket || socket.readyState !== SOCKET_OPEN) return;
      try {
        socket.send(PING_FRAME);
      } catch {
        return;
      }
      if (!this.sawPong || this.pongTimer !== null) return;
      this.pongTimer = setTimeout(() => {
        this.pongTimer = null;
        if (this.socket !== socket) return;
        // A dead socket may take minutes to fire `close`, so end it here.
        this.closeCurrentSocket();
        this.handleSocketEnd(undefined, true);
      }, PONG_TIMEOUT_MS);
    }, HEARTBEAT_INTERVAL_MS);
  }

  private stopHeartbeat(): void {
    if (this.pingTimer !== null) {
      clearInterval(this.pingTimer);
      this.pingTimer = null;
    }
    this.clearPongTimer();
    this.sawPong = false;
  }

  private clearPongTimer(): void {
    if (this.pongTimer !== null) {
      clearTimeout(this.pongTimer);
      this.pongTimer = null;
    }
  }

  private handleFrame(raw: string): ServerMessage['type'] | null {
    let parsed: unknown;
    try {
      parsed = JSON.parse(raw);
    } catch {
      this.emit({ type: 'protocolError', message: 'El servidor envió un mensaje inválido' });
      return null;
    }
    if (!isServerMessage(parsed)) {
      this.emit({ type: 'protocolError', message: 'El servidor envió un mensaje inválido' });
      return null;
    }
    if (parsed.type === 'pong') {
      this.sawPong = true;
      return parsed.type;
    }
    if (parsed.type === 'roomClosed') {
      this.manualClose = true;
      this.clearReconnectTimer();
      this.stopHeartbeat();
      this.credentials = null;
      this.storedToken = undefined;
      this.currentPlayerId = null;
      this.emit(parsed);
      return parsed.type;
    }
    if (parsed.type === 'joined') {
      this.storedToken = parsed.token;
      this.currentPlayerId = parsed.playerId;
      this.joinCount += 1;
      this.attempt = 0;
    }
    this.emit(toLocalClock(parsed));
    return parsed.type;
  }

  private scheduleReconnect(): void {
    if (this.manualClose || this.credentials === null || this.reconnectTimer !== null) return;
    this.attempt += 1;
    const delayMs = reconnectDelayMs(this.attempt);
    const attempt = this.attempt;
    this.setStatus('reconnecting', attempt, delayMs);
    this.reconnectTimer = setTimeout(() => {
      this.reconnectTimer = null;
      if (this.manualClose || this.credentials === null) return;
      this.openSocket();
    }, delayMs);
  }

  private clearReconnectTimer(): void {
    if (this.reconnectTimer !== null) {
      clearTimeout(this.reconnectTimer);
      this.reconnectTimer = null;
    }
  }

  private closeCurrentSocket(): void {
    const socket = this.socket;
    this.socket = null;
    this.stopHeartbeat();
    if (socket === null) return;
    try {
      socket.close(1000, 'leave');
    } catch {
      // Socket may already be closed.
    }
  }

  private setStatus(
    status: ConnectionStatus,
    attempt?: number,
    delayMs?: number,
  ): void {
    this.currentStatus = status;
    if (status === 'connected') {
      this.emit({ type: 'connection', status });
    } else if (status === 'reconnecting') {
      this.emit({
        type: 'connection',
        status,
        attempt: attempt ?? this.attempt,
        delayMs: delayMs ?? reconnectDelayMs(this.attempt),
      });
    } else {
      this.emit({ type: 'connection', status });
    }
  }

  private emit(event: RoomEvent): void {
    for (const listener of [...this.listeners]) listener(event);
  }
}
