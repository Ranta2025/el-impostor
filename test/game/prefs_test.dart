import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/game/prefs.dart';
import 'package:impostor_app/characters/suspects.dart';
import 'package:impostor_app/game/game.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('defaults: aurora theme, animations on, no recent words', () async {
    final prefs = await AppPrefs.load();
    expect(prefs.themeId, 'aurora');
    expect(prefs.animations, isTrue);
    expect(prefs.recentWords, isEmpty);
    expect(prefs.mode, GameMode.classic);
    expect(prefs.contrarreloj, isFalse);
  });

  test(
    'mode choice survives a reload and old or unknown values load (S24)',
    () async {
      final prefs = await AppPrefs.load();
      await prefs.setMode(GameMode.drawing);
      expect((await AppPrefs.load()).mode, GameMode.drawing);
      await prefs.setMode(GameMode.chaos);
      expect((await AppPrefs.load()).mode, GameMode.chaos);

      SharedPreferences.setMockInitialValues({
        'theme': 'mazo',
        'animations': false,
        'recent_words': ['pizza'],
      });
      final older = await AppPrefs.load();
      expect(older.mode, GameMode.classic);
      expect(older.themeId, 'mazo');
      expect(older.animations, isFalse);
      expect(older.recentWords, ['pizza']);

      SharedPreferences.setMockInitialValues({'mode': 'modo_desconocido'});
      expect((await AppPrefs.load()).mode, GameMode.classic);
    },
  );

  test('Preguntas mode persists like the others (S28)', () async {
    final prefs = await AppPrefs.load();
    expect(prefs.mode, GameMode.classic);
    await prefs.setMode(GameMode.questions);
    expect((await AppPrefs.load()).mode, GameMode.questions);
    await prefs.setMode(GameMode.drawing);
    await prefs.setMode(GameMode.questions);
    expect((await AppPrefs.load()).mode, GameMode.questions);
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

  test(
    'players survive a reload in their order with their character (L9)',
    () async {
      final prefs = await AppPrefs.load();
      expect(prefs.players, isEmpty);
      await prefs.setPlayers(const [
        Player(name: 'Sofía', suspect: Suspect.fanti),
        Player(name: 'Nacho', suspect: Suspect.michi),
      ]);

      final reloaded = await AppPrefs.load();
      expect(
        [for (final p in reloaded.players) '${p.name}:${p.suspect.name}'],
        ['Sofía:fanti', 'Nacho:michi'],
      );
    },
  );

  test(
    'a corrupt saved player list loads as empty instead of crashing',
    () async {
      SharedPreferences.setMockInitialValues({'players': 'no es json'});
      expect((await AppPrefs.load()).players, isEmpty);
      SharedPreferences.setMockInitialValues({
        'players': '[{"name":"Lu","suspect":"gota"},{"name":"X","suspect":"dragon"},{"name":"","suspect":"bolo"},7]',
      });
      expect([for (final p in (await AppPrefs.load()).players) p.name], ['Lu']);
    },
  );

  test('Mr. White and Bufón default off and persist (S25)', () async {
    final prefs = await AppPrefs.load();
    expect(prefs.mrWhite, isFalse);
    expect(prefs.bufon, isFalse);
    await prefs.setMrWhite(true);
    await prefs.setBufon(true);
    final reloaded = await AppPrefs.load();
    expect(reloaded.mrWhite, isTrue);
    expect(reloaded.bufon, isTrue);
    await reloaded.setMrWhite(false);
    final again = await AppPrefs.load();
    expect(again.mrWhite, isFalse);
    expect(again.bufon, isTrue);
  });

  test('older saves without role switches load both roles off (S25)', () async {
    SharedPreferences.setMockInitialValues({
      'theme': 'mazo',
      'animations': false,
      'mode': 'classic',
      'recent_words': ['pizza'],
    });
    final older = await AppPrefs.load();
    expect(older.mrWhite, isFalse);
    expect(older.bufon, isFalse);
    expect(older.contrarreloj, isFalse);
  });

  test(
    'Contrarreloj defaults off and persists like the other switches (S31)',
    () async {
      final prefs = await AppPrefs.load();
      expect(prefs.contrarreloj, isFalse);
      await prefs.setContrarreloj(true);
      expect((await AppPrefs.load()).contrarreloj, isTrue);
      await prefs.setContrarreloj(false);
      final reloaded = await AppPrefs.load();
      expect(reloaded.contrarreloj, isFalse);
      expect(reloaded.mrWhite, isFalse);
      expect(reloaded.bufon, isFalse);
    },
  );

  test('Camaleón mode persists like the others (S32)', () async {
    final prefs = await AppPrefs.load();
    await prefs.setMode(GameMode.camaleon);
    expect((await AppPrefs.load()).mode, GameMode.camaleon);
    await prefs.setMode(GameMode.questions);
    await prefs.setMode(GameMode.camaleon);
    final reloaded = await AppPrefs.load();
    expect(reloaded.mode, GameMode.camaleon);
    expect(reloaded.contrarreloj, isFalse);
  });

  test(
    'Dos palabras and Infiltrado persist like the others (S33, S34)',
    () async {
      final prefs = await AppPrefs.load();
      await prefs.setMode(GameMode.dosPalabras);
      expect((await AppPrefs.load()).mode, GameMode.dosPalabras);
      await prefs.setMode(GameMode.infiltrado);
      expect((await AppPrefs.load()).mode, GameMode.infiltrado);
      await prefs.setMode(GameMode.classic);
      expect((await AppPrefs.load()).mode, GameMode.classic);
    },
  );

  test(
    'saved roles and Contrarreloj survive selecting Infiltrado (S34)',
    () async {
      final prefs = await AppPrefs.load();
      await prefs.setMrWhite(true);
      await prefs.setBufon(true);
      await prefs.setContrarreloj(true);
      await prefs.setMode(GameMode.infiltrado);
      final reloaded = await AppPrefs.load();
      expect(reloaded.mode, GameMode.infiltrado);
      expect(reloaded.mrWhite, isTrue);
      expect(reloaded.bufon, isTrue);
      expect(reloaded.contrarreloj, isTrue);
      await reloaded.setMode(GameMode.classic);
      final classic = await AppPrefs.load();
      expect(classic.mode, GameMode.classic);
      expect(classic.mrWhite, isTrue);
      expect(classic.bufon, isTrue);
      expect(classic.contrarreloj, isTrue);
    },
  );
}
