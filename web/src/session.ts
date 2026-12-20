import type { ErrorCode } from '../../shared/protocol';

export const SESSION_STORAGE_KEY = 'impostor.session.v1';

export interface StoredSession {
  code: string;
  playerId: string;
  token: string;
  name: string;
}

export interface StorageLike {
  getItem(key: string): string | null;
  setItem(key: string, value: string): void;
  removeItem(key: string): void;
}

const SESSION_CODE_PATTERN = /^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$/;

function defaultStorage(): StorageLike | null {
  try {
    if (typeof window !== 'undefined' && window.localStorage) return window.localStorage;
  } catch {
    // Storage access can throw in restricted browser contexts.
  }
  return null;
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function isStoredSession(value: unknown): value is StoredSession {
  if (!isRecord(value)) return false;
  return (
    typeof value.code === 'string' &&
    SESSION_CODE_PATTERN.test(value.code) &&
    typeof value.playerId === 'string' &&
    value.playerId.length > 0 &&
    typeof value.token === 'string' &&
    value.token.length > 0 &&
    typeof value.name === 'string' &&
    value.name.length > 0
  );
}

export function loadSession(storage: StorageLike | null = defaultStorage()): StoredSession | null {
  if (storage === null) return null;
  let raw: string | null;
  try {
    raw = storage.getItem(SESSION_STORAGE_KEY);
  } catch {
    return null;
  }
  if (raw === null) return null;
  try {
    const parsed: unknown = JSON.parse(raw);
    if (isStoredSession(parsed)) {
      return {
        code: parsed.code,
        playerId: parsed.playerId,
        token: parsed.token,
        name: parsed.name,
      };
    }
  } catch {
    // Fall through to clearing corrupt storage.
  }
  clearSession(storage);
  return null;
}

export function saveSession(
  session: StoredSession,
  storage: StorageLike | null = defaultStorage(),
): void {
  if (storage === null) return;
  try {
    storage.setItem(SESSION_STORAGE_KEY, JSON.stringify(session));
  } catch {
    // Storage may be full or blocked; the live session still works.
  }
}

export function clearSession(storage: StorageLike | null = defaultStorage()): void {
  if (storage === null) return;
  try {
    storage.removeItem(SESSION_STORAGE_KEY);
  } catch {
    // Ignore blocked storage.
  }
}

/** Room expiry/not-found and invalid tokens invalidate a persisted session. */
export function clearSessionOnServerError(
  error: { code: ErrorCode | string },
  storage: StorageLike | null = defaultStorage(),
): boolean {
  if (error.code === 'invalid_token' || error.code === 'not_found') {
    clearSession(storage);
    return true;
  }
  return false;
}
