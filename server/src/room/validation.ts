/** Checks for everything a client sends. */

import {
  CAMALEON_GRID_SIZE,
  MAX_STROKE_POINTS,
  MIN_PLAYERS_WITH_OPTIONAL_ROLE,
  STROKE_DECIMALS,
  type ClientCapability,
  type GameMode,
  type RoomSettings,
} from '../../../shared/protocol';
import { CATALOG, catalogByIds, normalizeWord } from '../catalog';
import { Game, maxImpostorsFor } from '../engine/game';

export const KNOWN_CATEGORIES = new Set(CATALOG.map((category) => category.id));

export const SUPPORTED_MODES: readonly GameMode[] = [
  'classic',
  'incognito',
  'chaos',
  'dosPalabras',
  'camaleon',
  'preguntas',
  'infiltrado',
  'dibujo',
];
export const MAX_ROUNDS = 50;
export const MAX_NAME_LENGTH = 16;

export const KNOWN_CAPS: readonly ClientCapability[] = ['strokeDelta'];

export function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

export function isValidCode(code: string): boolean {
  return /^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$/.test(code);
}

export function codePointLength(value: string): number {
  return Array.from(value).length;
}

export function parseCaps(raw: unknown): ClientCapability[] {
  if (!Array.isArray(raw)) return [];
  return KNOWN_CAPS.filter((cap) => raw.includes(cap));
}

export function guessKey(value: string): string {
  return normalizeWord(value).replace(/\s+/g, '');
}

export function roundCoordinate(value: number): number {
  const scale = 10 ** STROKE_DECIMALS;
  return Math.round(value * scale) / scale;
}

export function parseStrokePoints(raw: unknown): Array<[number, number]> | null {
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

export function validateSettingsInput(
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

export function isCorrectGuess(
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
