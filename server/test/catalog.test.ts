import { describe, expect, it } from 'vitest';
import { CATALOG, normalizeWord, validateCatalog } from '../src/catalog';

describe('generated catalog (S9/S8)', () => {
  it('has at least 16 categories', () => {
    expect(CATALOG.length).toBeGreaterThanOrEqual(16);
  });

  it('every word has a non-empty hint', () => {
    for (const category of CATALOG) {
      expect(category.words.length, category.id).toBeGreaterThan(0);
      for (const entry of category.words) {
        expect(entry.hint.trim(), `${category.id}/${entry.word}`).not.toBe('');
      }
    }
  });

  it('passes the catalog validator', () => {
    expect(validateCatalog(CATALOG)).toEqual([]);
  });

  it('ships the named categories with at least 20 words each', () => {
    const names = CATALOG.map((category) => category.name);
    for (const name of [
      'Comida',
      'Cine y series',
      'Fútbol',
      'Lugares',
      'Animales',
      'Videojuegos',
      'Famosos',
      'Previa del finde',
    ]) {
      expect(names).toContain(name);
    }
    for (const category of CATALOG) {
      expect(category.words.length, category.id).toBeGreaterThanOrEqual(20);
    }
  });

  it('normalizes case, accents and spacing', () => {
    expect(normalizeWord('  Pingüino Ácido ')).toBe('pinguino acido');
  });
});
