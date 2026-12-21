import type { ClientMessage, ServerMessage } from '../../../shared/protocol';

export type ConnectionStatus = 'idle' | 'connecting' | 'connected' | 'reconnecting' | 'closed';

export type ClientEvent =
  | { type: 'connection'; status: ConnectionStatus; attempt?: number; delayMs?: number }
  | { type: 'protocolError'; message: string }
  | { type: 'chatVisibility'; open: boolean }
  | { type: 'clearError' };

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
}

export const RECONNECT_BASE_MS = 1000;
export const RECONNECT_MAX_MS = 10000;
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

export function resolveServerBaseUrl(options?: { search?: string; origin?: string }): string {
  const search =
    options?.search ?? (typeof location !== 'undefined' ? location.search : '');
  const origin =
    options?.origin ?? (typeof location !== 'undefined' ? location.origin : '');
  const override = new URLSearchParams(search).get('server')?.trim();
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

  constructor(options: RoomClientOptions = {}) {
    this.baseUrl = options.baseUrl ?? resolveServerBaseUrl();
    this.createSocket =
      options.createSocket ??
      ((url: string): SocketLike => new WebSocket(url) as unknown as SocketLike);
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

    socket.addEventListener('open', () => {
      if (this.socket !== socket) return;
      this.setStatus('connected');
      const join: ClientMessage =
        this.storedToken === undefined
          ? { type: 'join', name: credentials.name }
          : { type: 'join', name: credentials.name, token: this.storedToken };
      this.send(join);
    });

    socket.addEventListener('message', (event) => {
      if (this.socket !== socket) return;
      const data = isRecord(event) ? event.data : undefined;
      if (typeof data !== 'string') {
        this.emit({ type: 'protocolError', message: 'El servidor envió un mensaje inválido' });
        return;
      }
      this.handleFrame(data);
    });

    socket.addEventListener('close', () => {
      if (this.socket !== socket) return;
      this.socket = null;
      if (this.manualClose) {
        this.setStatus('closed');
        return;
      }
      this.scheduleReconnect();
    });
  }

  private handleFrame(raw: string): void {
    let parsed: unknown;
    try {
      parsed = JSON.parse(raw);
    } catch {
      this.emit({ type: 'protocolError', message: 'El servidor envió un mensaje inválido' });
      return;
    }
    if (!isServerMessage(parsed)) {
      this.emit({ type: 'protocolError', message: 'El servidor envió un mensaje inválido' });
      return;
    }
    if (parsed.type === 'roomClosed') {
      this.manualClose = true;
      this.clearReconnectTimer();
      this.credentials = null;
      this.storedToken = undefined;
      this.currentPlayerId = null;
      this.emit(parsed);
      return;
    }
    if (parsed.type === 'joined') {
      this.storedToken = parsed.token;
      this.currentPlayerId = parsed.playerId;
      this.attempt = 0;
    }
    this.emit(parsed);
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
