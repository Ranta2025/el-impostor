import {
  DIBUJO_MIN_PLAYERS,
  INFILTRADO_MIN_PLAYERS,
  MIN_PLAYERS,
  type GameMode,
  type Role,
} from '../../shared/protocol';

export const MODE_LABELS: Record<GameMode, string> = {
  classic: 'Clásico',
  incognito: 'Incógnito',
  chaos: 'Caos',
  dosPalabras: 'Dos palabras',
  camaleon: 'Camaleón',
  preguntas: 'Preguntas',
  infiltrado: 'Infiltrado',
  dibujo: 'Dibujo',
};

export const MODE_DESCRIPTIONS: Record<GameMode, string> = {
  classic: 'Palabra para todos; pista para el impostor.',
  incognito: 'El impostor ve una palabra falsa.',
  chaos: 'Los impostores se sortean cada ronda.',
  dosPalabras: 'Dos palabras por ronda; el impostor ve solo una.',
  camaleon: '16 palabras en la grilla; hay que descubrir la secreta.',
  preguntas: 'Todos responden una pregunta; el impostor recibe otra parecida.',
  infiltrado: 'Un Maestro y un infiltrado secreto; adivinen la palabra.',
  dibujo: 'Un trazo por turno en dos vueltas; el impostor solo ve la categoría.',
};

export const GAME_MODES: readonly GameMode[] = [
  'classic',
  'incognito',
  'chaos',
  'dosPalabras',
  'camaleon',
  'preguntas',
  'infiltrado',
  'dibujo',
];

export const MIN_ROUNDS = 1;
export const MAX_ROUNDS = 50;
export const MIN_IMPOSTORS = 1;

/** Same rule as lib/game/game.dart and server/src/engine/game.ts. */
export function maxImpostorsFor(players: number, mrWhite = false): number {
  if (mrWhite) return Math.min(3, Math.max(0, Math.floor((players - 3) / 2)));
  return Math.max(1, Math.min(3, Math.floor((players - 1) / 2)));
}

/** Same minimums as the offline app (S24, S34). */
export function minPlayersForMode(mode: GameMode): number {
  switch (mode) {
    case 'dibujo':
      return DIBUJO_MIN_PLAYERS;
    case 'infiltrado':
      return INFILTRADO_MIN_PLAYERS;
    default:
      return MIN_PLAYERS;
  }
}

export function modeNeedsCategories(mode: GameMode): boolean {
  return mode !== 'preguntas';
}

export function modeAppliesImpostors(mode: GameMode): boolean {
  return mode !== 'infiltrado';
}

export function modeAppliesOptionalRoles(mode: GameMode): boolean {
  return mode !== 'infiltrado';
}

export function modeAppliesContrarreloj(mode: GameMode): boolean {
  return mode !== 'infiltrado';
}

export function roleLabel(role: Role | 'none'): string {
  switch (role) {
    case 'impostor':
      return 'IMPOSTOR';
    case 'citizen':
      return 'INOCENTE';
    case 'mrWhite':
      return 'MR. WHITE';
    case 'bufon':
      return 'BUFÓN';
    case 'maestro':
      return 'MAESTRO';
    case 'infiltrado':
      return 'INFILTRADO';
    case 'bystander':
      return 'INOCENTE';
    case 'none':
      return 'NADIE';
  }
}

export function modeAppliesHint(mode: GameMode): boolean {
  return (
    mode !== 'dosPalabras' &&
    mode !== 'camaleon' &&
    mode !== 'preguntas' &&
    mode !== 'infiltrado'
  );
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
