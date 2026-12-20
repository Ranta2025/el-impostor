import { afterEach, beforeEach, describe, expect, it } from 'vitest';
import {
  DEFAULT_THEME_ID,
  PALETTES,
  THEME_STORAGE_KEY,
  applyTheme,
  loadThemeId,
  paletteById,
  saveThemeId,
} from '../src/theme';
import { NAME_STORAGE_KEY, buildRoomLink, loadPlayerName, savePlayerName } from '../src/prefs';

describe('theme and local preferences (S12)', () => {
  beforeEach(() => {
    window.localStorage.clear();
    document.documentElement.removeAttribute('data-theme');
  });

  afterEach(() => {
    window.localStorage.clear();
    document.documentElement.removeAttribute('data-theme');
  });

  it('ports all 8 palettes with their names, taglines and colors', () => {
    expect(PALETTES.map((palette) => palette.id)).toEqual([
      'aurora',
      'chicle',
      'lima',
      'sunset',
      'noche',
      'medianoche',
      'confeti',
      'mazo',
    ]);
    expect(PALETTES.map((palette) => palette.name)).toEqual([
      'Aurora',
      'Chicle',
      'Lima',
      'Sunset',
      'Noche',
      'Medianoche',
      'Confeti',
      'Mazo',
    ]);
    expect(PALETTES.map((palette) => palette.tagline)).toEqual([
      'Negro + lima neón',
      'Rojo oscuro + rosa neón',
      'Lima fresca',
      'Rojo sangre + naranja neón',
      'Negro azul + cian neón',
      'Negro + violeta neón',
      'Crema confeti',
      'Negro casino + dorado',
    ]);
    expect(paletteById('aurora')).toMatchObject({
      background: '#0A0A10',
      foreground: '#F5F1E8',
      accent: '#C6FF3E',
      onAccent: '#101204',
      card: '#F4EFE4',
      cardInk: '#121016',
      danger: '#FF2E63',
    });
    expect(paletteById('confeti')).toMatchObject({
      background: '#FFF3D6',
      accent: '#D92E12',
      light: true,
    });
    expect(paletteById('desconocido').id).toBe(DEFAULT_THEME_ID);
  });

  it('applies data-theme to the document and persists the selection', () => {
    expect(loadThemeId()).toBe('aurora');
    applyTheme('noche');
    expect(document.documentElement.getAttribute('data-theme')).toBe('noche');
    expect(document.documentElement.style.colorScheme).toBe('dark');

    saveThemeId('lima');
    expect(window.localStorage.getItem(THEME_STORAGE_KEY)).toBe('lima');
    expect(loadThemeId()).toBe('lima');
    applyTheme('lima');
    expect(document.documentElement.style.colorScheme).toBe('light');

    saveThemeId('no-existe');
    expect(loadThemeId()).toBe('aurora');
  });

  it('remembers the player name and builds the room deep link', () => {
    expect(loadPlayerName()).toBe('');
    savePlayerName('  Ana  ');
    expect(window.localStorage.getItem(NAME_STORAGE_KEY)).toBe('Ana');
    expect(loadPlayerName()).toBe('Ana');
    savePlayerName('   ');
    expect(loadPlayerName()).toBe('');
    expect(buildRoomLink('ABC234', 'https://app.test')).toBe('https://app.test/?sala=ABC234');
  });
});
