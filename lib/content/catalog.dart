import 'catalog_data.dart';

/// Icon key drawn by the category tile; the UI maps each key to artwork.
enum CategoryIcon {
  food,
  movie,
  football,
  place,
  animal,
  game,
  star,
  party,
  job,
  home,
  sport,
  music,
  vehicle,
  school,
  hero,
  flag,
  random,
}

class WordEntry {
  const WordEntry({
    required this.word,
    required this.hint,
    this.difficulty = 1,
  });

  /// Parses the compact `word|hint|difficulty` form used in catalog_data.dart.
  factory WordEntry.parse(String raw) {
    final parts = raw.split('|');
    return WordEntry(
      word: parts[0].trim(),
      hint: parts.length > 1 ? parts[1].trim() : '',
      difficulty: parts.length > 2 ? int.parse(parts[2]) : 1,
    );
  }

  final String word;

  /// Related word shown to the impostor when hints are on; never the word.
  final String hint;

  /// 1 easy, 2 medium, 3 hard.
  final int difficulty;
}

class Category {
  const Category({
    required this.id,
    required this.name,
    required this.icon,
    required this.words,
    this.spicy = false,
  });

  final String id;
  final String name;
  final CategoryIcon icon;
  final List<WordEntry> words;

  /// Adult-leaning category ("Picante" filter).
  final bool spicy;
}

const minWordsPerCategory = 20;

class Catalog {
  static final List<Category> builtIn = buildCatalog();

  static List<Category> byIds(Iterable<String> ids) {
    final wanted = ids.toSet();
    return builtIn.where((c) => wanted.contains(c.id)).toList();
  }
}

const _accents = {
  'á': 'a',
  'é': 'e',
  'í': 'i',
  'ó': 'o',
  'ú': 'u',
  'ü': 'u',
  'ñ': 'n',
};

/// Lower-case, accent-free, single-spaced form used for uniqueness and
/// "hint reveals the word" checks.
String normalizeWord(String s) {
  final lower = s.toLowerCase().trim().replaceAll(RegExp(r'\s+'), ' ');
  return lower.split('').map((ch) => _accents[ch] ?? ch).join();
}

/// Returns every rule violation in [categories]; empty means valid (S8).
List<String> validateCatalog(List<Category> categories) {
  final problems = <String>[];
  final ids = <String>{};
  final words = <String>{};
  for (final c in categories) {
    if (!ids.add(c.id)) problems.add('Duplicate category id "${c.id}"');
    if (c.words.length < minWordsPerCategory) {
      problems.add(
        'Category "${c.id}" has ${c.words.length} words, needs $minWordsPerCategory',
      );
    }
    for (final w in c.words) {
      final norm = normalizeWord(w.word);
      if (!words.add(norm)) problems.add('Duplicate word "$norm" in "${c.id}"');
      final hint = normalizeWord(w.hint);
      if (hint.isEmpty) {
        problems.add('Empty hint for "${w.word}" in "${c.id}"');
      } else if (hint.contains(norm)) {
        problems.add('Hint reveals the word "${w.word}" in "${c.id}"');
      }
      if (w.difficulty < 1 || w.difficulty > 3) {
        problems.add(
          'Difficulty ${w.difficulty} out of range for "${w.word}" in "${c.id}"',
        );
      }
    }
  }
  return problems;
}
