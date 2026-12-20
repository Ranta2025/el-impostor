import type { StorageLike } from './session';

export const NAME_STORAGE_KEY = 'impostor.name.v1';
export const MAX_NAME_LENGTH = 16;
export const ROOM_CODE_PATTERN = /^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$/;

function defaultStorage(): StorageLike | null {
  try {
    if (typeof window !== 'undefined' && window.localStorage) return window.localStorage;
  } catch {
    // Storage access can throw in restricted browser contexts.
  }
  return null;
}

export function loadPlayerName(storage: StorageLike | null = defaultStorage()): string {
  if (storage === null) return '';
  try {
    return (storage.getItem(NAME_STORAGE_KEY) ?? '').trim().slice(0, MAX_NAME_LENGTH);
  } catch {
    return '';
  }
}

export function savePlayerName(
  name: string,
  storage: StorageLike | null = defaultStorage(),
): void {
  if (storage === null) return;
  const trimmed = name.trim();
  try {
    if (trimmed.length === 0) storage.removeItem(NAME_STORAGE_KEY);
    else storage.setItem(NAME_STORAGE_KEY, trimmed);
  } catch {
    // Storage may be full or blocked; the live name still works.
  }
}

export function buildRoomLink(code: string, origin?: string): string {
  const resolvedOrigin =
    origin ?? (typeof location !== 'undefined' ? location.origin : '');
  return `${resolvedOrigin}/?sala=${encodeURIComponent(code)}`;
}

export function roomCodeFromSearch(search: string): string {
  const raw = new URLSearchParams(search).get('sala');
  if (raw === null) return '';
  return raw.trim().toUpperCase();
}
