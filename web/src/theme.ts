import type { StorageLike } from './session';

export interface Palette {
  id: string;
  name: string;
  tagline: string;
  aurora: readonly [string, string, string, string];
  background: string;
  foreground: string;
  accent: string;
  onAccent: string;
  card: string;
  cardInk: string;
  danger: string;
  light: boolean;
}

/** The 8 palettes from lib/theme/palettes.dart (S12). */
export const PALETTES: readonly Palette[] = [
  {
    id: 'aurora',
    name: 'Aurora',
    tagline: 'Negro + lima neón',
    aurora: ['#7C5CFF', '#FF2E63', '#C6FF3E', '#00E5FF'],
    background: '#0A0A10',
    foreground: '#F5F1E8',
    accent: '#C6FF3E',
    onAccent: '#101204',
    card: '#F4EFE4',
    cardInk: '#121016',
    danger: '#FF2E63',
    light: false,
  },
  {
    id: 'chicle',
    name: 'Chicle',
    tagline: 'Rojo oscuro + rosa neón',
    aurora: ['#FF2E63', '#FF6EC7', '#B57BFF', '#FF8FAB'],
    background: '#12040A',
    foreground: '#FFEFF3',
    accent: '#FF4D8D',
    onAccent: '#2A0A18',
    card: '#FFE9F0',
    cardInk: '#260A18',
    danger: '#FF2E63',
    light: false,
  },
  {
    id: 'lima',
    name: 'Lima',
    tagline: 'Lima fresca',
    aurora: ['#00C853', '#69F0AE', '#B8FF3C', '#00B0FF'],
    background: '#EAF7DC',
    foreground: '#0C1F10',
    accent: '#3F7D0A',
    onAccent: '#FFFFFF',
    card: '#FFFFFF',
    cardInk: '#12240C',
    danger: '#E53935',
    light: true,
  },
  {
    id: 'sunset',
    name: 'Sunset',
    tagline: 'Rojo sangre + naranja neón',
    aurora: ['#FF1744', '#FF5A2A', '#FFB347', '#FF2E63'],
    background: '#120308',
    foreground: '#FFF0E6',
    accent: '#FF6B2A',
    onAccent: '#261005',
    card: '#FFE8D2',
    cardInk: '#200A0C',
    danger: '#FF1744',
    light: false,
  },
  {
    id: 'noche',
    name: 'Noche',
    tagline: 'Negro azul + cian neón',
    aurora: ['#2979FF', '#7C5CFF', '#00E5FF', '#FF4FD8'],
    background: '#030712',
    foreground: '#EAF2FF',
    accent: '#00E5FF',
    onAccent: '#03202B',
    card: '#E6EEFF',
    cardInk: '#050A1E',
    danger: '#FF4FD8',
    light: false,
  },
  {
    id: 'medianoche',
    name: 'Medianoche',
    tagline: 'Negro + violeta neón',
    aurora: ['#651FFF', '#D500F9', '#00E5FF', '#C6FF3E'],
    background: '#070510',
    foreground: '#F3EFFF',
    accent: '#B57BFF',
    onAccent: '#1A0A2E',
    card: '#F0E8FF',
    cardInk: '#120A24',
    danger: '#FF2E63',
    light: false,
  },
  {
    id: 'confeti',
    name: 'Confeti',
    tagline: 'Crema confeti',
    aurora: ['#FFC800', '#FF5A36', '#00C853', '#2F5BFF'],
    background: '#FFF3D6',
    foreground: '#171106',
    accent: '#D92E12',
    onAccent: '#FFFFFF',
    card: '#FFFDF6',
    cardInk: '#171106',
    danger: '#2F5BFF',
    light: true,
  },
  {
    id: 'mazo',
    name: 'Mazo',
    tagline: 'Negro casino + dorado',
    aurora: ['#00A676', '#FF1744', '#F2B84B', '#69F0AE'],
    background: '#050B09',
    foreground: '#F1F7F3',
    accent: '#F2B84B',
    onAccent: '#241A00',
    card: '#F6EDDA',
    cardInk: '#131009',
    danger: '#FF3B30',
    light: false,
  },
];

export const DEFAULT_THEME_ID = 'aurora';
export const THEME_STORAGE_KEY = 'impostor.theme.v1';

function defaultStorage(): StorageLike | null {
  try {
    if (typeof window !== 'undefined' && window.localStorage) return window.localStorage;
  } catch {
    // Storage can be blocked in restricted browser contexts.
  }
  return null;
}

export function paletteById(id: string | null | undefined): Palette {
  return PALETTES.find((palette) => palette.id === id) ?? PALETTES[0]!;
}

export function loadThemeId(storage: StorageLike | null = defaultStorage()): string {
  if (storage === null) return DEFAULT_THEME_ID;
  try {
    const stored = storage.getItem(THEME_STORAGE_KEY);
    return PALETTES.some((palette) => palette.id === stored) ? stored! : DEFAULT_THEME_ID;
  } catch {
    return DEFAULT_THEME_ID;
  }
}

export function saveThemeId(id: string, storage: StorageLike | null = defaultStorage()): void {
  if (storage === null) return;
  try {
    storage.setItem(THEME_STORAGE_KEY, paletteById(id).id);
  } catch {
    // Storage may be full or blocked; the live theme still applies.
  }
}

export function applyTheme(id: string, root?: HTMLElement): void {
  if (typeof document === 'undefined' && root === undefined) return;
  const target = root ?? document.documentElement;
  const palette = paletteById(id);
  target.setAttribute('data-theme', palette.id);
  target.style.colorScheme = palette.light ? 'light' : 'dark';
}
