import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../characters/suspects.dart';
import 'game.dart';

/// Device-local preferences (S9): theme, animations, recently used words and
/// the players added on the home screen (L9).
class AppPrefs {
  AppPrefs._(this._prefs);

  static const maxRecentWords = 120;
  static const _theme = 'theme';
  static const _animations = 'animations';
  static const _recent = 'recent_words';
  static const _players = 'players';
  static const _mode = 'mode';
  static const _mrWhite = 'mr_white';
  static const _bufon = 'bufon';
  static const _contrarreloj = 'contrarreloj';

  final SharedPreferences _prefs;

  static Future<AppPrefs> load() async =>
      AppPrefs._(await SharedPreferences.getInstance());

  String get themeId => _prefs.getString(_theme) ?? 'aurora';
  bool get animations => _prefs.getBool(_animations) ?? true;
  bool get mrWhite => _prefs.getBool(_mrWhite) ?? false;
  bool get bufon => _prefs.getBool(_bufon) ?? false;
  bool get contrarreloj => _prefs.getBool(_contrarreloj) ?? false;
  List<String> get recentWords => _prefs.getStringList(_recent) ?? const [];

  /// Chosen game mode; old saves without it or with an unknown value fall
  /// back to Clásico (S24).
  GameMode get mode {
    final raw = _prefs.getString(_mode);
    if (raw == null) return GameMode.classic;
    for (final mode in GameMode.values) {
      if (mode.name == raw || mode.label == raw) return mode;
    }
    return GameMode.classic;
  }

  /// Saved players; entries that do not parse are skipped so a corrupt
  /// value never blocks the app from opening.
  List<Player> get players {
    final raw = _prefs.getString(_players);
    if (raw == null) return const [];
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException {
      return const [];
    }
    if (decoded is! List) return const [];
    final suspects = {for (final s in Suspect.values) s.name: s};
    return [
      for (final entry in decoded)
        if (entry is Map &&
            entry['name'] is String &&
            (entry['name'] as String).trim().isNotEmpty &&
            suspects.containsKey(entry['suspect']))
          Player(
            name: entry['name'] as String,
            suspect: suspects[entry['suspect']]!,
          ),
    ].take(maxPlayers).toList();
  }

  Future<void> setPlayers(List<Player> players) => _prefs.setString(
    _players,
    jsonEncode([
      for (final p in players) {'name': p.name, 'suspect': p.suspect.name},
    ]),
  );

  Future<void> setThemeId(String id) => _prefs.setString(_theme, id);
  Future<void> setAnimations(bool on) => _prefs.setBool(_animations, on);
  Future<void> setMode(GameMode mode) => _prefs.setString(_mode, mode.name);
  Future<void> setMrWhite(bool on) => _prefs.setBool(_mrWhite, on);
  Future<void> setBufon(bool on) => _prefs.setBool(_bufon, on);
  Future<void> setContrarreloj(bool on) => _prefs.setBool(_contrarreloj, on);

  /// Appends [words] as the newest entries, dropping older duplicates and
  /// keeping only the last [maxRecentWords].
  Future<void> rememberWords(Iterable<String> words) {
    final list = [...recentWords];
    for (final w in words) {
      list
        ..remove(w)
        ..add(w);
    }
    final trimmed = list.length > maxRecentWords
        ? list.sublist(list.length - maxRecentWords)
        : list;
    return _prefs.setStringList(_recent, trimmed);
  }
}
