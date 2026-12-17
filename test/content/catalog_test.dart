import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/content/catalog.dart';

Category _cat(String id, List<WordEntry> words, {String name = 'X'}) =>
    Category(id: id, name: name, icon: CategoryIcon.random, words: words);

WordEntry _w(String word, String hint, [int difficulty = 1]) =>
    WordEntry(word: word, hint: hint, difficulty: difficulty);

List<WordEntry> _filler(String prefix, int n) => [
  for (var i = 0; i < n; i++) _w('$prefix$i', 'pista$prefix$i'),
];

void main() {
  group('validateCatalog (S8)', () {
    test('the bundled catalog has no problems', () {
      expect(validateCatalog(Catalog.builtIn), isEmpty);
    });

    test('ships the named categories with enough words each', () {
      final names = Catalog.builtIn.map((c) => c.name).toList();
      for (final n in [
        'Comida',
        'Cine y series',
        'Fútbol',
        'Lugares',
        'Animales',
        'Videojuegos',
        'Famosos',
        'Previa del finde',
      ]) {
        expect(names, contains(n));
      }
      expect(Catalog.builtIn.length, greaterThanOrEqualTo(16));
      for (final c in Catalog.builtIn) {
        expect(
          c.words.length,
          greaterThanOrEqualTo(minWordsPerCategory),
          reason: c.name,
        );
      }
    });

    test('rejects duplicate category ids', () {
      final problems = validateCatalog([
        _cat('a', _filler('a', 20)),
        _cat('a', _filler('b', 20)),
      ]);
      expect(problems, contains('Duplicate category id "a"'));
    });

    test(
      'rejects a word repeated across categories, ignoring case and accents',
      () {
        final problems = validateCatalog([
          _cat('a', [..._filler('a', 19), _w('Pingüino', 'hielo')]),
          _cat('b', [..._filler('b', 19), _w('pinguino', 'frío')]),
        ]);
        expect(problems, contains('Duplicate word "pinguino" in "b"'));
      },
    );

    test(
      'rejects empty hints, hint equal to the word and hints containing it',
      () {
        final problems = validateCatalog([
          _cat('a', [
            ..._filler('a', 17),
            _w('Mate', ''),
            _w('Pizza', 'pizza'),
            _w('Sol', 'Sol de mayo'),
          ]),
        ]);
        expect(
          problems,
          containsAll([
            'Empty hint for "Mate" in "a"',
            'Hint reveals the word "Pizza" in "a"',
            'Hint reveals the word "Sol" in "a"',
          ]),
        );
      },
    );

    test('rejects difficulty outside 1-3 and categories below the minimum', () {
      final problems = validateCatalog([
        _cat('a', [..._filler('a', 19), _w('Tren', 'vías', 4)]),
        _cat('small', _filler('s', 3)),
      ]);
      expect(
        problems,
        containsAll([
          'Difficulty 4 out of range for "Tren" in "a"',
          'Category "small" has 3 words, needs $minWordsPerCategory',
        ]),
      );
    });
  });

  test('normalizeWord folds case, accents and spacing', () {
    expect(normalizeWord('  Pingüino Ácido '), 'pinguino acido');
  });

  test('Catalog.byIds keeps the requested categories only', () {
    final picked = Catalog.byIds(['comida', 'futbol', 'missing']);
    expect(picked.map((c) => c.id), ['comida', 'futbol']);
  });
}
