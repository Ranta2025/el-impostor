import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/app.dart';
import 'package:impostor_app/game/game.dart';
import 'package:impostor_app/game/prefs.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppPrefs> testPrefs([Map<String, Object> values = const {}]) async {
  SharedPreferences.setMockInitialValues({'animations': false, ...values});
  return AppPrefs.load();
}

Future<void> pumpImpostorApp(
  WidgetTester tester,
  AppPrefs prefs, {
  GameFactory? createGame,
}) async {
  await tester.pumpWidget(ImpostorApp(prefs: prefs, createGame: createGame));
  await tester.pumpAndSettle();
}

Future<void> addPlayer(WidgetTester tester, String name) async {
  await tester.tap(find.text('+'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), name);
  await tester.pump();
  await tester.tap(find.text('Agregar'));
  await tester.pumpAndSettle();
}

typedef StartedGame = ({Game game, AppPrefs prefs});

Future<StartedGame> startThreePlayerGame(WidgetTester tester, {int seed = 13}) async {
  final prefs = await testPrefs();
  late Game created;
  await pumpImpostorApp(
    tester,
    prefs,
    createGame: (settings, recent) {
      created = Game(settings, random: Random(seed), recentWords: recent);
      return created;
    },
  );
  for (final name in ['Sofía', 'Nacho', 'Vale']) {
    await addPlayer(tester, name);
  }
  await tester.tap(find.text('Repartir cartas'));
  await tester.pumpAndSettle();
  return (game: created, prefs: prefs);
}
