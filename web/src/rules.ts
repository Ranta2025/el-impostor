import type { GameMode, Role } from '../../shared/protocol';

export const MODE_LABELS: Record<GameMode, string> = {
  classic: 'Clásico',
  incognito: 'Incógnito',
  chaos: 'Caos',
  dosPalabras: 'Dos palabras',
  camaleon: 'Camaleón',
};

export const MODE_DESCRIPTIONS: Record<GameMode, string> = {
  classic: 'Palabra para todos; pista para el impostor.',
  incognito: 'El impostor ve una palabra falsa.',
  chaos: 'Los impostores se sortean cada ronda.',
  dosPalabras: 'Dos palabras por ronda; el impostor ve solo una.',
  camaleon: '16 palabras en la grilla; hay que descubrir la secreta.',
};

export const GAME_MODES: readonly GameMode[] = [
  'classic',
  'incognito',
  'chaos',
  'dosPalabras',
  'camaleon',
];

export const MIN_ROUNDS = 1;
export const MAX_ROUNDS = 50;
export const MIN_IMPOSTORS = 1;

/** Same rule as lib/game/game.dart and server/src/engine/game.ts. */
export function maxImpostorsFor(players: number, mrWhite = false): number {
  if (mrWhite) return Math.min(3, Math.max(0, Math.floor((players - 3) / 2)));
  return Math.max(1, Math.min(3, Math.floor((players - 1) / 2)));
}

export function roleLabel(role: Role): string {
  switch (role) {
    case 'impostor':
      return 'IMPOSTOR';
    case 'mrWhite':
      return 'MR. WHITE';
    case 'bufon':
      return 'BUFÓN';
    case 'citizen':
      return 'INOCENTE';
  }
}

export function modeAppliesHint(mode: GameMode): boolean {
  return mode !== 'dosPalabras' && mode !== 'camaleon';
}

export function joinNames(names: readonly string[]): string {
  if (names.length <= 1) return names[0] ?? '';
  if (names.length === 2) return `${names[0]} y ${names[1]}`;
  return `${names.slice(0, -1).join(', ')} y ${names[names.length - 1]}`;
}

export function sharedRank(score: number, rows: readonly { score: number }[]): number {
  return 1 + rows.filter((row) => row.score > score).length;
}

export function pointsLabel(points: number): string {
  return points === 1 ? '1 punto' : `${points} puntos`;
}
