import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import {
  SESSION_STORAGE_KEY,
  clearSession,
  clearSessionOnServerError,
  loadSession,
  saveSession,
  type StorageLike,
  type StoredSession,
} from '../src/session';

class MemoryStorage implements StorageLike {
  readonly values = new Map<string, string>();
  getItem(key: string): string | null {
    return this.values.get(key) ?? null;
  }
  setItem(key: string, value: string): void {
    this.values.set(key, value);
  }
  removeItem(key: string): void {
    this.values.delete(key);
  }
}

const session: StoredSession = {
  code: 'ABC234',
  playerId: 'p1',
  token: 'tok123',
  name: 'Ana',
};

describe('session storage (S11)', () => {
  beforeEach(() => {
    window.localStorage.clear();
  });

  afterEach(() => {
    vi.restoreAllMocks();
    window.localStorage.clear();
  });

  it('saves, loads and clears a session', () => {
    const storage = new MemoryStorage();
    expect(loadSession(storage)).toBeNull();
    saveSession(session, storage);
    expect(storage.values.has(SESSION_STORAGE_KEY)).toBe(true);
    expect(loadSession(storage)).toEqual(session);
    clearSession(storage);
    expect(storage.getItem(SESSION_STORAGE_KEY)).toBeNull();
    expect(loadSession(storage)).toBeNull();
  });

  it('uses localStorage by default', () => {
    saveSession(session);
    expect(loadSession()).toEqual(session);
    clearSession();
    expect(loadSession()).toBeNull();
  });

  it('removes corrupt or invalid stored sessions', () => {
    const storage = new MemoryStorage();
    storage.setItem(SESSION_STORAGE_KEY, '{not json');
    expect(loadSession(storage)).toBeNull();
    expect(storage.getItem(SESSION_STORAGE_KEY)).toBeNull();

    storage.setItem(SESSION_STORAGE_KEY, JSON.stringify({ code: 'bad', token: '', name: 'Ana', playerId: 'p1' }));
    expect(loadSession(storage)).toBeNull();
    expect(storage.getItem(SESSION_STORAGE_KEY)).toBeNull();

    storage.setItem(SESSION_STORAGE_KEY, JSON.stringify({ ...session, token: 123 }));
    expect(loadSession(storage)).toBeNull();
    expect(storage.getItem(SESSION_STORAGE_KEY)).toBeNull();
  });

  it('clears the session on room expiry or an invalid token, but not on other errors', () => {
    let storage = new MemoryStorage();
    saveSession(session, storage);
    expect(clearSessionOnServerError({ code: 'rate_limited' }, storage)).toBe(false);
    expect(loadSession(storage)).toEqual(session);

    expect(clearSessionOnServerError({ code: 'invalid_token' }, storage)).toBe(true);
    expect(loadSession(storage)).toBeNull();

    storage = new MemoryStorage();
    saveSession(session, storage);
    expect(clearSessionOnServerError({ code: 'not_found' }, storage)).toBe(true);
    expect(loadSession(storage)).toBeNull();
  });

  it('survives a storage that throws on access', () => {
    const broken: StorageLike = {
      getItem() {
        throw new Error('blocked');
      },
      setItem() {
        throw new Error('blocked');
      },
      removeItem() {
        throw new Error('blocked');
      },
    };
    expect(loadSession(broken)).toBeNull();
    expect(() => saveSession(session, broken)).not.toThrow();
    expect(() => clearSession(broken)).not.toThrow();
  });
});
