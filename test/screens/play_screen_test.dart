import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:impostor_app/content/catalog.dart';
import 'package:impostor_app/game/prefs.dart';

import 'test_helpers.dart';

void main() {
  testWidgets(
    'levantar la carta muestra el rol solo mientras se sostiene (S11)',
    (tester) async {
      final started = await startThreePlayerGame(tester, seed: 13);
      final round = started.game.current!;
      final card = round.cardFor(0);
      final roleText = card.showsImpostorLabel ? 'IMPOSTOR' : card.text!;

      expect(find.text('ESTA CARTA ES PARA'), findsOneWidget);
      expect(find.text('Sofía'), findsOneWidget);
      expect(find.text('Levantá la carta para espiar'), findsOneWidget);
      expect(
        find.text(
          'Los demás, ¡ojos afuera! Al soltar, la carta vuelve a su lugar.',
        ),
        findsOneWidget,
      );
      expect(find.text('Mantené para dar vuelta'), findsNothing);
      expect(find.text(roleText), findsNothing);

      final handoffCard = find.byKey(const ValueKey('handoff-card'));
      final gesture = await tester.startGesture(tester.getCenter(handoffCard));
      // A small lift shows the role underneath but does not count as seen.
      await gesture.moveBy(const Offset(0, -40));
      await tester.pump();
      expect(find.text(roleText), findsOneWidget);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text(roleText), findsNothing);
      expect(find.text('Listo, pasar a Nacho'), findsNothing);

      // Lifting the card most of the way counts as seen once it drops back.
      final full = await tester.startGesture(tester.getCenter(handoffCard));
      for (var i = 0; i < 10; i++) {
        await full.moveBy(const Offset(0, -40));
        await tester.pump();
      }
      expect(find.text(roleText), findsOneWidget);
      await full.up();
      await tester.pumpAndSettle();
      expect(find.text(roleText), findsNothing);
      expect(find.text('Listo, pasar a Nacho'), findsOneWidget);
    },
  );

  testWidgets(
    'una ronda completa con 3 jugadores llega al resultado y actualiza el marcador',
    (tester) async {
      final started = await startThreePlayerGame(tester, seed: 7);
      final game = started.game;
      final round = game.current!;
      final players = game.settings.players;
      final order = round.speakingOrder;

      for (var i = 0; i < players.length; i++) {
        expect(find.text('ESTA CARTA ES PARA'), findsOneWidget);
        expect(find.text(players[i].name), findsOneWidget);
        await peekCard(tester);
        if (i < players.length - 1) {
          await tester.tap(find.text('Listo, pasar a ${players[i + 1].name}'));
        } else {
          await tester.tap(find.text('Empezar ronda de pistas'));
        }
        await tester.pump();
      }

      expect(find.text('AHORA HABLA'), findsOneWidget);
      expect(find.text('Una palabra o una frase corta'), findsOneWidget);
      expect(find.text('HABLANDO'), findsOneWidget);

      for (var k = 0; k < order.length; k++) {
        if (k < order.length - 1) {
          final nextName = players[order[k + 1]].name;
          expect(find.text('Siguiente: $nextName'), findsOneWidget);
          await tester.tap(find.text('Siguiente: $nextName'));
          await tester.pump(const Duration(milliseconds: 200));
        } else {
          expect(find.text('Ir a votar'), findsOneWidget);
          await tester.tap(find.text('Ir a votar'));
          await tester.pump();
        }
      }

      expect(find.text('¿Quién es el impostor?'), findsOneWidget);
      expect(
        find.text('Decidan en voz alta y marquen al más votado.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Revelar a…'));
      await tester.pump();
      expect(find.text('ÚLTIMA CHANCE'), findsNothing);

      final impostor = round.impostors.single;
      final impostorName = players[impostor].name;
      await tester.tap(find.text(impostorName));
      await tester.pump();
      expect(find.text('ELEGIDO'), findsOneWidget);
      expect(find.text('Revelar a $impostorName'), findsOneWidget);

      await tester.tap(find.text('Revelar a $impostorName'));
      await tester.pump();
      expect(find.text('ÚLTIMA CHANCE'), findsOneWidget);
      expect(
        find.text(
          '$impostorName dice en voz alta cuál cree que era la palabra. ¿Acertó?',
        ),
        findsOneWidget,
      );
      expect(find.text('Sí, acertó'), findsOneWidget);
      expect(find.text('No acertó'), findsOneWidget);

      await tester.tap(find.text('No acertó'));
      await tester.pumpAndSettle();

      expect(find.text('¡LO ATRAPARON!'), findsOneWidget);
      expect(find.text('LA PALABRA ERA'), findsOneWidget);
      expect(find.text(round.word.word), findsOneWidget);
      expect(find.text('Marcador'), findsOneWidget);
      expect(find.text('Otra ronda'), findsOneWidget);

      for (var i = 0; i < players.length; i++) {
        expect(game.scores[i], i == impostor ? 0 : 1, reason: players[i].name);
      }
      // Podium: the two citizens tie at 1 point and share the crown; the
      // impostor with 0 points stays off the podium.
      expect(find.text('👑'), findsNWidgets(2));
      for (var i = 0; i < players.length; i++) {
        expect(
          find.text(players[i].name),
          i == impostor ? findsNothing : findsOneWidget,
          reason: players[i].name,
        );
      }
      final reloaded = await AppPrefs.load();
      expect(reloaded.recentWords, contains(normalizeWord(round.word.word)));
    },
  );

  testWidgets('volver atrás durante la partida pide confirmación', (
    tester,
  ) async {
    await startThreePlayerGame(tester, seed: 5);
    expect(find.text('ESTA CARTA ES PARA'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('¿Salir de la partida?'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('ESTA CARTA ES PARA'), findsOneWidget);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Salir'));
    await tester.pumpAndSettle();
    expect(find.text('¿Quién está mintiendo?'), findsOneWidget);
  });

  testWidgets(
    'votar a un inocente lo elimina y sigue otra ronda de pistas con la misma palabra (S10)',
    (tester) async {
      final started = await startGame(tester, const [
        'Sofía',
        'Nacho',
        'Vale',
        'Lu',
        'Tomi',
      ], seed: 3);
      final game = started.game;
      final round = game.current!;
      final players = game.settings.players;
      final citizen = List.generate(
        5,
        (i) => i,
      ).firstWhere((i) => !round.impostors.contains(i));
      final impostor = round.impostors.single;

      await dealAll(tester, game);
      await talkAll(tester, game);
      await voteOut(tester, game, citizen);

      expect(find.text('¡ERA INOCENTE!'), findsOneWidget);
      expect(
        find.text(
          '${players[citizen].name} queda afuera. Todavía queda 1 impostor.',
        ),
        findsOneWidget,
      );
      expect(round.result, isNull);
      expect(game.scores.values.every((s) => s == 0), isTrue);

      await tester.tap(find.text('Otra ronda de pistas'));
      await tester.pumpAndSettle();
      expect(find.text('AHORA HABLA'), findsOneWidget);
      expect(find.text(players[citizen].name), findsNothing);
      expect(game.current, same(round));

      await talkAll(tester, game);
      expect(
        find.bySemanticsLabel('Votar a ${players[citizen].name}'),
        findsNothing,
      );
      await voteOut(tester, game, impostor);
      expect(find.text('ÚLTIMA CHANCE'), findsOneWidget);
      await tester.tap(find.text('No acertó'));
      await tester.pumpAndSettle();
      expect(find.text('¡LO ATRAPARON!'), findsOneWidget);
      for (var i = 0; i < 5; i++) {
        expect(game.scores[i], i == impostor ? 0 : 1, reason: players[i].name);
      }
    },
  );

  testWidgets(
    'con dos impostores, el primero atrapado también tiene su última chance (L11)',
    (tester) async {
      final started = await startGame(
        tester,
        const ['Sofía', 'Nacho', 'Vale', 'Lu', 'Tomi'],
        seed: 4,
        impostors: 2,
      );
      final game = started.game;
      final round = game.current!;
      final players = game.settings.players;
      expect(round.impostors.length, 2);
      final first = round.impostors.first;

      await dealAll(tester, game);
      await talkAll(tester, game);
      await voteOut(tester, game, first);
      expect(find.text('ÚLTIMA CHANCE'), findsOneWidget);
      expect(
        find.text(
          '¡Era impostor! Si adivina la palabra, ganan los impostores.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('No acertó'));
      await tester.pumpAndSettle();
      expect(find.text('¡ERA IMPOSTOR!'), findsOneWidget);
      expect(
        find.text(
          '${players[first].name} queda afuera. Todavía queda 1 impostor.',
        ),
        findsOneWidget,
      );
      expect(round.result, isNull);

      await tester.tap(find.text('Otra ronda de pistas'));
      await tester.pumpAndSettle();
      await talkAll(tester, game);
      await voteOut(tester, game, round.impostors.last);
      expect(find.text('ÚLTIMA CHANCE'), findsOneWidget);
      await tester.tap(find.text('Sí, acertó'));
      await tester.pumpAndSettle();
      expect(find.text('¡ADIVINÓ LA PALABRA!'), findsOneWidget);
      for (var i = 0; i < players.length; i++) {
        expect(
          game.scores[i],
          round.impostors.contains(i) ? 1 : 0,
          reason: players[i].name,
        );
      }
    },
  );

  testWidgets(
    'dos toques rápidos en "Listo" pasan a un solo jugador (revisión)',
    (tester) async {
      await startThreePlayerGame(tester, seed: 13);
      await peekCard(tester);
      final next = find.text('Listo, pasar a Nacho');
      await tester.tap(next);
      await tester.tap(next, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Nacho'), findsOneWidget);
      expect(find.text('2/3'), findsOneWidget);
    },
  );

  testWidgets(
    'volver a agarrar la carta mientras cae no deja pasar al siguiente sin mirar (revisión)',
    (tester) async {
      // Set the table with animations off, then switch them on in Ajustes and
      // use plain pumps (the aurora loop never settles).
      await pumpImpostorApp(tester, await testPrefs());
      for (final name in ['Sofía', 'Nacho', 'Vale']) {
        await addPlayer(tester, name);
      }
      await tester.tap(find.byTooltip('Ajustes y tema'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.bySemanticsLabel('Animaciones'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Animaciones'));
      await tester.pump();
      await tester.tap(find.byTooltip('Volver'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      await tester.ensureVisible(find.text('Repartir cartas'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.text('Repartir cartas'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 700));

      final card = find.byKey(const ValueKey('handoff-card'));
      final full = await tester.startGesture(tester.getCenter(card));
      for (var i = 0; i < 10; i++) {
        await full.moveBy(const Offset(0, -40));
        await tester.pump();
      }
      await full.up();
      await tester.pump(const Duration(milliseconds: 100));
      // Grab it again mid-drop with a tiny move, then let go.
      final regrab = await tester.startGesture(tester.getCenter(card));
      await regrab.moveBy(const Offset(0, -20));
      await tester.pump();
      await regrab.up();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Listo, pasar a Nacho'), findsOneWidget);

      await tester.tap(find.text('Listo, pasar a Nacho'));
      await tester.pump(const Duration(seconds: 1));
      final tiny = await tester.startGesture(tester.getCenter(card));
      await tiny.moveBy(const Offset(0, -20));
      await tester.pump();
      await tiny.up();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Listo, pasar a Vale'), findsNothing);
    },
  );
}
