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

Future<StartedGame> startThreePlayerGame(
  WidgetTester tester, {
  int seed = 13,
}) => startGame(tester, const ['Sofía', 'Nacho', 'Vale'], seed: seed);

Future<StartedGame> startGame(
  WidgetTester tester,
  List<String> names, {
  int seed = 13,
}) async {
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
  for (final name in names) {
    await addPlayer(tester, name);
  }
  await tester.tap(find.text('Repartir cartas'));
  await tester.pumpAndSettle();
  return (game: created, prefs: prefs);
}

/// Lifts the current card all the way and drops it, the way a player
/// peeks at their role on the handoff screen (S11).
Future<void> peekCard(WidgetTester tester) async {
  final card = find.byKey(const ValueKey('handoff-card'));
  final gesture = await tester.startGesture(tester.getCenter(card));
  for (var i = 0; i < 10; i++) {
    await gesture.moveBy(const Offset(0, -40));
    await tester.pump();
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

/// Passes the phone around until every player has seen their card.
Future<void> dealAll(WidgetTester tester, Game game) async {
  final players = game.settings.players;
  for (var i = 0; i < players.length; i++) {
    await peekCard(tester);
    await tester.tap(
      find.text(
        i < players.length - 1
            ? 'Listo, pasar a ${players[i + 1].name}'
            : 'Empezar ronda de pistas',
      ),
    );
    await tester.pumpAndSettle();
  }
}

/// Lets everybody still in the round speak, then opens the vote.
Future<void> talkAll(WidgetTester tester, Game game) async {
  final players = game.settings.players;
  final order = game.current!.activeOrder;
  for (var i = 1; i < order.length; i++) {
    await tester.tap(find.text('Siguiente: ${players[order[i]].name}'));
    await tester.pump();
  }
  await tester.tap(find.text('Ir a votar'));
  await tester.pumpAndSettle();
}

/// Votes [player] out through the vote screen.
Future<void> voteOut(WidgetTester tester, Game game, int player) async {
  final name = game.settings.players[player].name;
  await tester.tap(
    find.bySemanticsLabel(RegExp('^Votar a ${RegExp.escape(name)}')),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('Revelar a $name'));
  await tester.pumpAndSettle();
}
