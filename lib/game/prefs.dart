import 'package:shared_preferences/shared_preferences.dart';

/// Device-local preferences (S9): theme, animations and recently used words.
class AppPrefs {
  AppPrefs._(this._prefs);

  static const maxRecentWords = 120;
  static const _theme = 'theme';
  static const _animations = 'animations';
  static const _recent = 'recent_words';

  final SharedPreferences _prefs;

  static Future<AppPrefs> load() async =>
      AppPrefs._(await SharedPreferences.getInstance());

  String get themeId => _prefs.getString(_theme) ?? 'aurora';
  bool get animations => _prefs.getBool(_animations) ?? true;
  List<String> get recentWords => _prefs.getStringList(_recent) ?? const [];

  Future<void> setThemeId(String id) => _prefs.setString(_theme, id);
  Future<void> setAnimations(bool on) => _prefs.setBool(_animations, on);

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
