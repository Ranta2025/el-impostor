import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/game/prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('defaults: aurora theme, animations on, no recent words', () async {
    final prefs = await AppPrefs.load();
    expect(prefs.themeId, 'aurora');
    expect(prefs.animations, isTrue);
    expect(prefs.recentWords, isEmpty);
  });

  test('theme, animations and recent words survive a reload (S9)', () async {
    final prefs = await AppPrefs.load();
    await prefs.setThemeId('mazo');
    await prefs.setAnimations(false);
    await prefs.rememberWords(['pizza', 'sushi']);

    final reloaded = await AppPrefs.load();
    expect(reloaded.themeId, 'mazo');
    expect(reloaded.animations, isFalse);
    expect(reloaded.recentWords, ['pizza', 'sushi']);
  });

  test(
    'recent words keep only the newest entries without duplicates',
    () async {
      final prefs = await AppPrefs.load();
      await prefs.rememberWords([
        for (var i = 0; i < AppPrefs.maxRecentWords + 10; i++) 'w$i',
      ]);
      await prefs.rememberWords(['w15']);
      expect(prefs.recentWords.length, AppPrefs.maxRecentWords);
      expect(prefs.recentWords.last, 'w15');
      expect(prefs.recentWords.where((w) => w == 'w15').length, 1);
      expect(prefs.recentWords, isNot(contains('w0')));
    },
  );
}
