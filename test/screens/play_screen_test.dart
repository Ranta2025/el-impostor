import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/content/catalog.dart';
import 'package:impostor_app/game/prefs.dart';

import 'test_helpers.dart';

void main() {
  testWidgets(
    'hold-to-reveal muestra el rol solo mientras se mantiene apretado',
    (tester) async {
      final started = await startThreePlayerGame(tester, seed: 13);
      final round = started.game.current!;
      final card = round.cardFor(0);
      final roleText = card.showsImpostorLabel ? 'IMPOSTOR' : card.text!;

      expect(find.text('ESTA CARTA ES PARA'), findsOneWidget);
      expect(find.text('Sofía'), findsOneWidget);
      expect(find.text('Mantené para dar vuelta'), findsOneWidget);
      expect(
        find.text('Los demás, ¡ojos afuera! Al soltar, vuelve boca abajo.'),
        findsOneWidget,
      );
      expect(find.text(roleText), findsNothing);

      final hold = find.text('Mantené para dar vuelta');
      await tester.ensureVisible(hold);
      await tester.pumpAndSettle();
      final gesture = await tester.startGesture(tester.getCenter(hold));
      await tester.pump();
      expect(find.text(roleText), findsOneWidget);

      await gesture.up();
      await tester.pump();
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
        final hold = find.text('Mantené para dar vuelta');
        await tester.ensureVisible(hold);
        await tester.pumpAndSettle();
        final gesture = await tester.startGesture(tester.getCenter(hold));
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();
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
}
