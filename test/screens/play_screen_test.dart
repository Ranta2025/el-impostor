import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:impostor_app/content/catalog.dart';
import 'package:impostor_app/game/game.dart';
import 'package:impostor_app/game/prefs.dart';
import 'package:impostor_app/ui/drawing_canvas.dart';
import 'package:impostor_app/ui/word_grid.dart';

import 'test_helpers.dart';

DrawingCanvas _canvas(WidgetTester tester) =>
    tester.widget<DrawingCanvas>(find.byKey(const ValueKey('drawing-canvas')));

int _strokeCount(WidgetTester tester) {
  final canvas = _canvas(tester);
  return canvas.strokes.length + (canvas.pendingStroke == null ? 0 : 1);
}

Future<TestGesture> _liftPeek(WidgetTester tester) async {
  final card = find.byKey(const ValueKey('handoff-card'));
  final gesture = await tester.startGesture(tester.getCenter(card));
  for (var i = 0; i < 10; i++) {
    await gesture.moveBy(const Offset(0, -40));
    await tester.pump();
  }
  return gesture;
}

Future<void> _dealRoleRounds(
  WidgetTester tester,
  Game game,
  Future<void> Function(int player) checkRole,
) async {
  final players = game.settings.players;
  for (var i = 0; i < players.length; i++) {
    await checkRole(i);
    await tester.tap(
      find.text(
        i == players.length - 1
            ? 'Empezar ronda de pistas'
            : 'Listo, pasar a ${players[i + 1].name}',
      ),
    );
    await tester.pumpAndSettle();
  }
}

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
      // The reveal comes first (S2); "Última chance" follows it.
      expect(find.text('¡Era el impostor!'), findsOneWidget);
      expect(find.text('Le queda una última chance'), findsOneWidget);
      expect(find.text('ÚLTIMA CHANCE'), findsNothing);
      await tester.tap(find.text('Continuar'));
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
      expect(find.text(round.word!.word), findsOneWidget);
      expect(find.text('Marcador'), findsNothing);
      expect(find.text('Otra ronda'), findsOneWidget);

      for (var i = 0; i < players.length; i++) {
        expect(game.scores[i], i == impostor ? 0 : 1, reason: players[i].name);
      }
      // Everyone's points are on this screen (S11): the two citizens tie at
      // 1 point and share the crown, the impostor stays at 0 without it.
      expect(find.text('👑'), findsNWidgets(2));
      for (var i = 0; i < players.length; i++) {
        Finder inRow(String text) => find.descendant(
          of: find.byKey(ValueKey('score-row-$i')),
          matching: find.text(text),
        );
        final reason = players[i].name;
        expect(inRow(players[i].name), findsOneWidget, reason: reason);
        expect(
          inRow('+1'),
          i == impostor ? findsNothing : findsOneWidget,
          reason: reason,
        );
        // Round points and total.
        expect(
          inRow(i == impostor ? '0' : '1'),
          i == impostor ? findsNWidgets(2) : findsOneWidget,
          reason: reason,
        );
        expect(
          inRow('👑'),
          i == impostor ? findsNothing : findsOneWidget,
          reason: reason,
        );
      }
      final reloaded = await AppPrefs.load();
      expect(reloaded.recentWords, contains(normalizeWord(round.word!.word)));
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
    expect(find.text('¿Quiénes juegan?'), findsOneWidget);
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

      expect(find.text('¡Era inocente!'), findsOneWidget);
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
      expect(find.text('¡Era impostor!'), findsOneWidget);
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
      await tester.ensureVisible(find.byTooltip('Ajustes y tema'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Ajustes y tema'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.bySemanticsLabel('Animaciones'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Animaciones'));
      await tester.pump();
      // Ajustes keeps its scroll position, so go back up to the button.
      await tester.ensureVisible(find.byTooltip('Volver'));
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

  testWidgets(
    'Dibujo: un trazo por turno, dos vueltas, votación y ronda extra en el mismo lienzo (S24)',
    (tester) async {
      final started = await startGame(
        tester,
        const ['Sofía', 'Nacho', 'Vale', 'Lu'],
        seed: 7,
        mode: GameMode.drawing,
      );
      final game = started.game;
      final round = game.current!;
      final players = game.settings.players;
      final order = round.activeOrder;
      expect(game.settings.mode, GameMode.drawing);

      await dealAll(tester, game);
      expect(find.text('Vuelta 1 de 2'), findsOneWidget);
      expect(find.text('Dibuja: ${players[order[0]].name}'), findsOneWidget);
      expect(_strokeCount(tester), 0);

      // Touches outside the canvas do not draw.
      await tester.drag(find.text('Vuelta 1 de 2'), const Offset(60, 20));
      await tester.pump();
      expect(_strokeCount(tester), 0);
      expect(_canvas(tester).pendingStroke, isNull);

      // First stroke in the player's character colour.
      await drawStroke(tester);
      final first = _canvas(tester);
      expect(first.pendingStroke, isNotNull);
      expect(first.pendingStroke!.player, order[0]);
      expect(first.pendingStroke!.color, players[order[0]].suspect.color);
      final firstPoints = first.pendingStroke!.points.length;

      // A second touch in the same turn adds nothing until "Borrar trazo".
      await drawStroke(
        tester,
        start: const Offset(20, 10),
        delta: const Offset(-40, -20),
      );
      expect(_canvas(tester).pendingStroke!.points.length, firstPoints);
      expect(_canvas(tester).strokes, isEmpty);

      await tester.tap(find.byTooltip('Borrar trazo'));
      await tester.pump();
      expect(_strokeCount(tester), 0);
      expect(_canvas(tester).pendingStroke, isNull);

      await drawStroke(tester);
      expect(_strokeCount(tester), 1);
      await tester.tap(find.text('Listo, sigue ${players[order[1]].name}'));
      await tester.pumpAndSettle();
      expect(find.text('Dibuja: ${players[order[1]].name}'), findsOneWidget);
      expect(_canvas(tester).strokes.length, 1);
      expect(_canvas(tester).pendingStroke, isNull);

      // Finish lap 1.
      for (var turn = 1; turn < order.length; turn++) {
        await drawStroke(tester);
        final last = turn == order.length - 1;
        final label = last
            ? 'Listo, sigue ${players[order.first].name}'
            : 'Listo, sigue ${players[order[turn + 1]].name}';
        expect(find.text(label), findsOneWidget);
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
      }
      expect(find.text('Vuelta 2 de 2'), findsOneWidget);
      expect(find.text('Dibuja: ${players[order[0]].name}'), findsOneWidget);
      expect(_canvas(tester).strokes.length, order.length);

      // Finish lap 2; the last turn opens the vote.
      for (var turn = 0; turn < order.length; turn++) {
        await drawStroke(tester);
        final last = turn == order.length - 1;
        if (last) {
          expect(find.text('Ir a votar'), findsOneWidget);
          await tester.tap(find.text('Ir a votar'));
        } else {
          final label = 'Listo, sigue ${players[order[turn + 1]].name}';
          expect(find.text(label), findsOneWidget);
          await tester.tap(find.text(label));
        }
        await tester.pumpAndSettle();
      }

      expect(find.text('¿Quién es el impostor?'), findsOneWidget);
      expect(find.byKey(const ValueKey('drawing-canvas')), findsOneWidget);
      expect(_canvas(tester).strokes.length, order.length * 2);
      expect(_canvas(tester).onStrokeComplete, isNull);
      // The vote screen drawing is read-only.
      final beforeVoteDrag = _canvas(tester).strokes.length;
      await drawStroke(tester);
      expect(_canvas(tester).strokes.length, beforeVoteDrag);

      // Vote out a citizen: the round continues with one more lap.
      final citizen = List.generate(
        4,
        (i) => i,
      ).firstWhere((i) => !round.impostors.contains(i));
      await voteOut(tester, game, citizen);
      expect(find.text('¡Era inocente!'), findsOneWidget);
      expect(find.text('Otra vuelta de dibujo'), findsOneWidget);
      expect(find.text('Otra ronda de pistas'), findsNothing);
      await tester.tap(find.text('Otra vuelta de dibujo'));
      await tester.pumpAndSettle();
      expect(find.text('Vuelta 3 de 3'), findsOneWidget);
      final remaining = round.activeOrder;
      expect(remaining, isNot(contains(citizen)));
      expect(remaining.length, 3);
      expect(
        find.text('Dibuja: ${players[remaining[0]].name}'),
        findsOneWidget,
      );
      expect(_canvas(tester).strokes.length, order.length * 2);

      // Exactly one extra lap with the remaining players.
      for (var turn = 0; turn < remaining.length; turn++) {
        await drawStroke(tester);
        final last = turn == remaining.length - 1;
        if (last) {
          expect(find.text('Ir a votar'), findsOneWidget);
          await tester.tap(find.text('Ir a votar'));
        } else {
          final label = 'Listo, sigue ${players[remaining[turn + 1]].name}';
          expect(find.text(label), findsOneWidget);
          await tester.tap(find.text(label));
        }
        await tester.pumpAndSettle();
      }
      expect(find.text('¿Quién es el impostor?'), findsOneWidget);
      expect(
        _canvas(tester).strokes.length,
        order.length * 2 + remaining.length,
      );

      // Catch the last impostor and fail the guess: the result keeps the
      // drawing next to the secret word.
      await voteOut(tester, game, round.impostors.single);
      expect(find.text('ÚLTIMA CHANCE'), findsOneWidget);
      await tester.tap(find.text('No acertó'));
      await tester.pumpAndSettle();
      expect(find.text('¡LO ATRAPARON!'), findsOneWidget);
      expect(find.text('LA PALABRA ERA'), findsOneWidget);
      expect(find.text(round.word!.word), findsOneWidget);
      expect(find.byKey(const ValueKey('drawing-canvas')), findsOneWidget);
      expect(
        _canvas(tester).strokes.length,
        order.length * 2 + remaining.length,
      );
      expect(_canvas(tester).onStrokeComplete, isNull);
    },
  );

  testWidgets(
    'Mr. White: peek sin palabra, revelación con última chance y gana solo con 2 (S25)',
    (tester) async {
      final started = await startGame(
        tester,
        const ['Sofía', 'Nacho', 'Vale', 'Lu', 'Tomi'],
        seed: 31,
        mrWhite: true,
      );
      final game = started.game;
      final round = game.current!;
      final players = game.settings.players;
      final mw = round.mrWhite!;

      await _dealRoleRounds(tester, game, (i) async {
        if (i == mw) {
          final gesture = await _liftPeek(tester);
          expect(find.text('Sos MR. WHITE'), findsOneWidget);
          expect(
            find.text('No tenés palabra. Escuchá a los demás y disimulá.'),
            findsOneWidget,
          );
          expect(find.text(round.word!.word), findsNothing);
          expect(find.text(round.category!.name.toUpperCase()), findsNothing);
          await gesture.up();
          await tester.pumpAndSettle();
        } else {
          await peekCard(tester);
        }
      });

      await talkAll(tester, game);
      await voteOut(tester, game, mw);
      expect(find.text('¡ERA MR. WHITE!'), findsOneWidget);
      expect(find.text('ÚLTIMA CHANCE'), findsOneWidget);

      await tester.tap(find.text('Sí, acertó'));
      await tester.pumpAndSettle();
      expect(find.text('¡GANÓ MR. WHITE!'), findsOneWidget);
      expect(game.scores[mw], 2);
      for (var i = 0; i < players.length; i++) {
        if (i != mw) expect(game.scores[i], 0, reason: players[i].name);
      }
      expect(find.text('2'), findsWidgets);
    },
  );

  testWidgets(
    'Bufón: peek con palabra y aviso, votarlo lo revela y gana solo con 3 (S25)',
    (tester) async {
      final started = await startGame(
        tester,
        const ['Sofía', 'Nacho', 'Vale', 'Lu', 'Tomi'],
        seed: 41,
        bufon: true,
      );
      final game = started.game;
      final round = game.current!;
      final players = game.settings.players;
      final bufon = round.bufon!;

      await _dealRoleRounds(tester, game, (i) async {
        if (i == bufon) {
          final gesture = await _liftPeek(tester);
          expect(find.text('Sos el BUFÓN'), findsOneWidget);
          expect(
            find.text('Tenés la palabra, pero ganás si te votan para afuera.'),
            findsOneWidget,
          );
          expect(find.text(round.word!.word), findsOneWidget);
          await gesture.up();
          await tester.pumpAndSettle();
        } else {
          await peekCard(tester);
        }
      });

      await talkAll(tester, game);
      await voteOut(tester, game, bufon);
      expect(find.text('¡ERA EL BUFÓN!'), findsOneWidget);
      expect(find.text('¡GANÓ EL BUFÓN!'), findsOneWidget);
      expect(game.scores[bufon], 3);
      for (var i = 0; i < players.length; i++) {
        if (i != bufon) expect(game.scores[i], 0, reason: players[i].name);
      }
      expect(find.text('3'), findsWidgets);
    },
  );

  testWidgets(
    'Preguntas: peek sin etiqueta, respuestas, revelación, voto sin última chance, nueva pareja y resultado (S28)',
    (tester) async {
      final started = await startGame(
        tester,
        const ['Sofía', 'Nacho', 'Vale', 'Lu'],
        seed: 61,
        mode: GameMode.questions,
      );
      final game = started.game;
      final round = game.current!;
      final players = game.settings.players;
      final pair = round.questionPair!;
      expect(game.settings.mode, GameMode.questions);

      for (var i = 0; i < players.length; i++) {
        final card = round.cardFor(i);
        final gesture = await _liftPeek(tester);
        expect(find.text('TU PREGUNTA'), findsOneWidget);
        expect(find.text(card.text!), findsOneWidget);
        expect(find.text('IMPOSTOR'), findsNothing);
        expect(find.text('Sos el IMPOSTOR'), findsNothing);
        expect(find.text('Sos el'), findsNothing);
        await gesture.up();
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(
            i == players.length - 1
                ? 'Empezar ronda de preguntas'
                : 'Listo, pasar a ${players[i + 1].name}',
          ),
        );
        await tester.pumpAndSettle();
      }

      final order = round.activeOrder;
      expect(find.text('AHORA RESPONDE'), findsOneWidget);
      expect(find.text('Respondé en voz alta, corto.'), findsOneWidget);
      expect(find.text(players[order.first].name), findsWidgets);
      for (var k = 0; k < order.length; k++) {
        if (k < order.length - 1) {
          final next = players[order[k + 1]].name;
          expect(find.text('Siguiente: $next'), findsOneWidget);
          await tester.tap(find.text('Siguiente: $next'));
          await tester.pump();
        } else {
          expect(find.text('Revelar la pregunta'), findsOneWidget);
          await tester.tap(find.text('Revelar la pregunta'));
          await tester.pumpAndSettle();
        }
      }
      expect(find.text('LA PREGUNTA ERA'), findsOneWidget);
      expect(find.text(pair.citizens), findsOneWidget);
      expect(find.text('Ir a votar'), findsOneWidget);
      await tester.tap(find.text('Ir a votar'));
      await tester.pumpAndSettle();
      expect(find.text('¿Quién es el impostor?'), findsOneWidget);

      final citizen = List.generate(
        4,
        (i) => i,
      ).firstWhere((i) => !round.impostors.contains(i));
      await voteOut(tester, game, citizen);
      expect(find.text('¡Era inocente!'), findsOneWidget);
      expect(find.text('Otra ronda de preguntas'), findsOneWidget);
      await tester.tap(find.text('Otra ronda de preguntas'));
      await tester.pumpAndSettle();
      expect(find.text('ESTA CARTA ES PARA'), findsOneWidget);
      expect(find.text('1/3'), findsOneWidget);
      final newPair = round.questionPair!;
      expect(newPair.key, isNot(pair.key));
      expect(newPair.citizens, isNot(pair.citizens));

      final alive = [
        for (var i = 0; i < 4; i++)
          if (i != citizen) i,
      ];
      for (var h = 0; h < alive.length; h++) {
        final card = round.cardFor(alive[h]);
        final gesture = await _liftPeek(tester);
        expect(find.text('TU PREGUNTA'), findsOneWidget);
        expect(find.text(card.text!), findsOneWidget);
        expect(card.text, isNot(pair.citizens));
        await gesture.up();
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(
            h == alive.length - 1
                ? 'Empezar ronda de preguntas'
                : 'Listo, pasar a ${players[alive[h + 1]].name}',
          ),
        );
        await tester.pumpAndSettle();
      }
      expect(find.text('AHORA RESPONDE'), findsOneWidget);
      expect(find.text(players[citizen].name), findsNothing);
      final remaining = round.activeOrder;
      for (var k = 0; k < remaining.length; k++) {
        if (k < remaining.length - 1) {
          final next = players[remaining[k + 1]].name;
          await tester.tap(find.text('Siguiente: $next'));
          await tester.pump();
        } else {
          await tester.tap(find.text('Revelar la pregunta'));
          await tester.pumpAndSettle();
        }
      }
      expect(find.text('LA PREGUNTA ERA'), findsOneWidget);
      expect(find.text(newPair.citizens), findsOneWidget);
      await tester.tap(find.text('Ir a votar'));
      await tester.pumpAndSettle();

      final impostor = round.impostors.single;
      await voteOut(tester, game, impostor);
      expect(find.text('ÚLTIMA CHANCE'), findsNothing);
      expect(find.text('¡LO ATRAPARON!'), findsOneWidget);
      expect(find.text('LA PALABRA ERA'), findsNothing);
      expect(find.text('LA PREGUNTA ERA'), findsOneWidget);
      expect(find.text(newPair.citizens), findsOneWidget);
      expect(find.text('Otra ronda'), findsOneWidget);
      for (var i = 0; i < 4; i++) {
        expect(game.scores[i], i == impostor ? 0 : 1, reason: players[i].name);
      }
      final reloaded = await AppPrefs.load();
      expect(reloaded.recentWords, contains(normalizeWord(newPair.citizens)));
    },
  );

  testWidgets(
    'Preguntas con Mr. White: peek sin pregunta y sin última chance al votarlo (S28)',
    (tester) async {
      final started = await startGame(
        tester,
        const ['Sofía', 'Nacho', 'Vale', 'Lu', 'Tomi'],
        seed: 62,
        mode: GameMode.questions,
        mrWhite: true,
      );
      final game = started.game;
      final round = game.current!;
      final players = game.settings.players;
      final mw = round.mrWhite!;

      for (var i = 0; i < players.length; i++) {
        if (i == mw) {
          final gesture = await _liftPeek(tester);
          expect(find.text('Sos MR. WHITE'), findsOneWidget);
          expect(find.text('TU PREGUNTA'), findsNothing);
          await gesture.up();
          await tester.pumpAndSettle();
        } else {
          await peekCard(tester);
        }
        await tester.tap(
          find.text(
            i == players.length - 1
                ? 'Empezar ronda de preguntas'
                : 'Listo, pasar a ${players[i + 1].name}',
          ),
        );
        await tester.pumpAndSettle();
      }
      await talkAll(tester, game);
      await voteOut(tester, game, mw);
      expect(find.text('¡ERA MR. WHITE!'), findsOneWidget);
      expect(find.text('ÚLTIMA CHANCE'), findsNothing);
      expect(find.text('Otra ronda de preguntas'), findsOneWidget);
    },
  );

  testWidgets(
    'Preguntas con Bufón: peek con su etiqueta y la pregunta; votarlo lo hace ganar (S28)',
    (tester) async {
      final started = await startGame(
        tester,
        const ['Sofía', 'Nacho', 'Vale', 'Lu', 'Tomi'],
        seed: 63,
        mode: GameMode.questions,
        bufon: true,
      );
      final game = started.game;
      final round = game.current!;
      final pair = round.questionPair!;
      final players = game.settings.players;
      final bufon = round.bufon!;

      for (var i = 0; i < players.length; i++) {
        if (i == bufon) {
          final gesture = await _liftPeek(tester);
          expect(find.text('Sos el BUFÓN'), findsOneWidget);
          expect(find.text(pair.citizens), findsOneWidget);
          await gesture.up();
          await tester.pumpAndSettle();
        } else {
          await peekCard(tester);
        }
        await tester.tap(
          find.text(
            i == players.length - 1
                ? 'Empezar ronda de preguntas'
                : 'Listo, pasar a ${players[i + 1].name}',
          ),
        );
        await tester.pumpAndSettle();
      }
      await talkAll(tester, game);
      await voteOut(tester, game, bufon);
      expect(find.text('¡GANÓ EL BUFÓN!'), findsOneWidget);
      expect(find.text('LA PREGUNTA ERA'), findsOneWidget);
      expect(find.text(pair.citizens), findsOneWidget);
    },
  );

  testWidgets(
    'Camaleón: grilla pública, peek por rol y grilla plana en la votación (S32)',
    (tester) async {
      final started = await startGame(
        tester,
        const ['Sofía', 'Nacho', 'Vale', 'Lu', 'Tomi'],
        seed: 71,
        mode: GameMode.camaleon,
        mrWhite: true,
        bufon: true,
      );
      final game = started.game;
      final round = game.current!;
      final players = game.settings.players;
      final grid = round.camaleonGrid!;
      expect(grid, hasLength(16));
      expect(find.text('ESTAS SON LAS 16 PALABRAS'), findsOneWidget);
      expect(find.text(round.category!.name), findsOneWidget);
      expect(find.text('Repartir cartas'), findsOneWidget);
      for (final word in grid) {
        expect(
          find.descendant(of: find.byType(WordGrid), matching: find.text(word)),
          findsOneWidget,
          reason: word,
        );
      }
      expect(
        tester.widget<WordGrid>(find.byType(WordGrid)).highlighted,
        isNull,
      );

      await tester.tap(find.text('Repartir cartas'));
      await tester.pumpAndSettle();
      expect(find.text('ESTA CARTA ES PARA'), findsOneWidget);

      final mw = round.mrWhite!;
      final bufon = round.bufon!;
      final imp = round.impostors.single;
      for (var i = 0; i < players.length; i++) {
        final gesture = await _liftPeek(tester);
        final peekGrid = tester.widget<WordGrid>(find.byType(WordGrid));
        expect(peekGrid.words, grid, reason: 'P$i grid');
        if (i == mw) {
          expect(find.text('Sos MR. WHITE'), findsOneWidget);
          expect(peekGrid.highlighted, isNull);
        } else if (i == imp) {
          expect(find.text('Sos el CAMALEÓN'), findsOneWidget);
          expect(
            find.text('Una de estas es la secreta. Disimulá.'),
            findsOneWidget,
          );
          expect(find.textContaining('TU PISTA'), findsNothing);
          expect(find.text('IMPOSTOR'), findsNothing);
          expect(peekGrid.highlighted, isNull);
        } else if (i == bufon) {
          expect(find.text('Sos el BUFÓN'), findsOneWidget);
          expect(
            find.text('Tenés la palabra, pero ganás si te votan para afuera.'),
            findsOneWidget,
          );
          expect(peekGrid.highlighted, round.word!.word);
          expect(find.text(round.word!.word), findsWidgets);
        } else {
          expect(peekGrid.highlighted, round.word!.word);
          expect(find.text(round.word!.word), findsWidgets);
          expect(find.text('IMPOSTOR'), findsNothing);
        }
        await gesture.up();
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(
            i == players.length - 1
                ? 'Empezar ronda de pistas'
                : 'Listo, pasar a ${players[i + 1].name}',
          ),
        );
        await tester.pumpAndSettle();
      }

      await talkAll(tester, game);
      expect(find.text('¿Quién es el impostor?'), findsOneWidget);
      final voteGrid = tester.widget<WordGrid>(find.byType(WordGrid));
      expect(voteGrid.words, grid);
      expect(voteGrid.highlighted, isNull);
      expect(voteGrid.onWordTap, isNull);
    },
  );

  testWidgets(
    'Camaleón: última chance tocando la grilla; fallar continúa y acertar gana a los impostores (S32)',
    (tester) async {
      final started = await startGame(
        tester,
        const ['Sofía', 'Nacho', 'Vale', 'Lu', 'Tomi'],
        seed: 72,
        mode: GameMode.camaleon,
        impostors: 2,
      );
      final game = started.game;
      final round = game.current!;
      final players = game.settings.players;
      final grid = round.camaleonGrid!;
      final secret = round.word!.word;
      final imps = round.impostors.toList();

      await tester.tap(find.text('Repartir cartas'));
      await tester.pumpAndSettle();
      await dealAll(tester, game);
      await talkAll(tester, game);
      await voteOut(tester, game, imps[0]);
      expect(find.text('ÚLTIMA CHANCE'), findsOneWidget);
      expect(find.text('Sí, acertó'), findsNothing);
      expect(find.text('No acertó'), findsNothing);
      final escapeGrid = find.byType(WordGrid);
      final wrong = grid.firstWhere((word) => word != secret);
      final wrongCell = find.descendant(
        of: escapeGrid,
        matching: find.text(wrong),
      );
      await tester.ensureVisible(wrongCell);
      await tester.pumpAndSettle();
      await tester.tap(wrongCell);
      await tester.pumpAndSettle();
      expect(find.text('¡Era impostor!'), findsOneWidget);
      expect(find.text('Otra ronda de pistas'), findsOneWidget);
      expect(round.result, isNull);
      expect(game.scores.values.every((s) => s == 0), isTrue);

      await tester.tap(find.text('Otra ronda de pistas'));
      await tester.pumpAndSettle();
      expect(find.text('AHORA HABLA'), findsOneWidget);
      await talkAll(tester, game);
      await voteOut(tester, game, imps[1]);
      expect(find.text('ÚLTIMA CHANCE'), findsOneWidget);
      final lastGrid = find.byType(WordGrid);
      final secretCell = find.descendant(
        of: lastGrid,
        matching: find.text(secret),
      );
      await tester.ensureVisible(secretCell);
      await tester.pumpAndSettle();
      await tester.tap(secretCell);
      await tester.pumpAndSettle();
      expect(find.text('¡ADIVINÓ LA PALABRA!'), findsOneWidget);
      expect(find.text('LA PALABRA ERA'), findsOneWidget);
      final resultGrid = tester.widget<WordGrid>(find.byType(WordGrid));
      expect(resultGrid.words, grid);
      expect(resultGrid.highlighted, secret);
      for (var i = 0; i < players.length; i++) {
        expect(
          game.scores[i],
          imps.contains(i) ? 1 : 0,
          reason: players[i].name,
        );
      }
    },
  );

  testWidgets(
    'Camaleón: fallar la última chance con el último impostor deja ganar a los inocentes y resalta la secreta (S32)',
    (tester) async {
      final started = await startGame(
        tester,
        const ['Sofía', 'Nacho', 'Vale', 'Lu'],
        seed: 76,
        mode: GameMode.camaleon,
      );
      final game = started.game;
      final round = game.current!;
      final players = game.settings.players;
      final grid = round.camaleonGrid!;
      final secret = round.word!.word;
      final imp = round.impostors.single;

      await tester.tap(find.text('Repartir cartas'));
      await tester.pumpAndSettle();
      await dealAll(tester, game);
      await talkAll(tester, game);
      await voteOut(tester, game, imp);
      expect(find.text('ÚLTIMA CHANCE'), findsOneWidget);
      final wrong = grid.firstWhere((word) => word != secret);
      await tester.tap(
        find.descendant(of: find.byType(WordGrid), matching: find.text(wrong)),
      );
      await tester.pumpAndSettle();
      expect(find.text('¡LO ATRAPARON!'), findsOneWidget);
      expect(find.text('LA PALABRA ERA'), findsOneWidget);
      final resultGrid = tester.widget<WordGrid>(find.byType(WordGrid));
      expect(resultGrid.words, grid);
      expect(resultGrid.highlighted, secret);
      for (var i = 0; i < players.length; i++) {
        expect(game.scores[i], i == imp ? 0 : 1, reason: players[i].name);
      }
    },
  );

  testWidgets(
    'Dos palabras: peek de ambas, pista del impostor, ronda extra y resultado con las dos (S33)',
    (tester) async {
      final started = await startGame(
        tester,
        const ['Sofía', 'Nacho', 'Vale', 'Lu', 'Tomi'],
        seed: 111,
        mode: GameMode.dosPalabras,
      );
      final game = started.game;
      final round = game.current!;
      final players = game.settings.players;
      final pair = round.dosPalabras!;
      final imp = round.impostors.single;
      final seenByImpostor = round.cardFor(imp).text!;
      final otherWord = pair.firstWhere((word) => word != seenByImpostor);
      expect(pair, hasLength(2));

      for (var i = 0; i < players.length; i++) {
        final gesture = await _liftPeek(tester);
        if (i == imp) {
          expect(find.text('Sos el IMPOSTOR'), findsOneWidget);
          expect(
            find.textContaining(round.category!.name.toUpperCase()),
            findsOneWidget,
          );
          expect(find.text(seenByImpostor), findsOneWidget);
          expect(find.text(otherWord), findsNothing);
          expect(
            find.text(
              'Te falta una. Tu pista tiene que servir también para la que no ves.',
            ),
            findsOneWidget,
          );
          expect(find.textContaining('TU PISTA'), findsNothing);
        } else {
          expect(find.text(pair[0]), findsOneWidget);
          expect(find.text(pair[1]), findsOneWidget);
          expect(
            find.text('Tu pista tiene que servir para las dos palabras.'),
            findsOneWidget,
          );
        }
        await gesture.up();
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(
            i == players.length - 1
                ? 'Empezar ronda de pistas'
                : 'Listo, pasar a ${players[i + 1].name}',
          ),
        );
        await tester.pumpAndSettle();
      }
      expect(find.text('AHORA HABLA'), findsOneWidget);
      await talkAll(tester, game);

      final citizen = List.generate(
        players.length,
        (i) => i,
      ).firstWhere((i) => !round.impostors.contains(i));
      await voteOut(tester, game, citizen);
      expect(find.text('¡Era inocente!'), findsOneWidget);
      expect(find.text('Otra ronda de pistas'), findsOneWidget);
      await tester.tap(find.text('Otra ronda de pistas'));
      await tester.pumpAndSettle();
      await talkAll(tester, game);

      await voteOut(tester, game, imp);
      expect(find.text('ÚLTIMA CHANCE'), findsOneWidget);
      expect(find.text('¿Adivinó la palabra que le faltaba?'), findsOneWidget);
      expect(find.text('Sí, acertó'), findsOneWidget);
      expect(find.text('No acertó'), findsOneWidget);
      await tester.tap(find.text('No acertó'));
      await tester.pumpAndSettle();

      expect(find.text('¡LO ATRAPARON!'), findsOneWidget);
      expect(find.text('LAS PALABRAS ERAN'), findsOneWidget);
      expect(find.text(pair[0]), findsOneWidget);
      expect(find.text(pair[1]), findsOneWidget);
      for (var i = 0; i < players.length; i++) {
        expect(game.scores[i], i == imp ? 0 : 1, reason: players[i].name);
      }
      final reloaded = await AppPrefs.load();
      expect(reloaded.recentWords, contains(normalizeWord(pair[0])));
      expect(reloaded.recentWords, contains(normalizeWord(pair[1])));
    },
  );

  testWidgets(
    'Dos palabras: Mr. White no ve palabras y el Bufón ve las dos con su etiqueta (S33)',
    (tester) async {
      final started = await startGame(
        tester,
        const ['Sofía', 'Nacho', 'Vale', 'Lu', 'Tomi'],
        seed: 112,
        mode: GameMode.dosPalabras,
        mrWhite: true,
        bufon: true,
      );
      final game = started.game;
      final round = game.current!;
      final players = game.settings.players;
      final pair = round.dosPalabras!;
      final mw = round.mrWhite!;
      final bufon = round.bufon!;
      final imp = round.impostors.single;
      final seenByImpostor = round.cardFor(imp).text!;
      final otherWord = pair.firstWhere((word) => word != seenByImpostor);

      for (var i = 0; i < players.length; i++) {
        final gesture = await _liftPeek(tester);
        if (i == mw) {
          expect(find.text('Sos MR. WHITE'), findsOneWidget);
          expect(find.text(pair[0]), findsNothing);
          expect(find.text(pair[1]), findsNothing);
        } else if (i == bufon) {
          expect(find.text('Sos el BUFÓN'), findsOneWidget);
          expect(find.text(pair[0]), findsOneWidget);
          expect(find.text(pair[1]), findsOneWidget);
          expect(
            find.text('Tu pista tiene que servir para las dos palabras.'),
            findsOneWidget,
          );
        } else if (i == imp) {
          expect(find.text('Sos el IMPOSTOR'), findsOneWidget);
          expect(find.text(seenByImpostor), findsOneWidget);
          expect(find.text(otherWord), findsNothing);
        } else {
          expect(find.text(pair[0]), findsOneWidget);
          expect(find.text(pair[1]), findsOneWidget);
        }
        await gesture.up();
        await tester.pumpAndSettle();
        if (i < players.length - 1) {
          await tester.tap(find.text('Listo, pasar a ${players[i + 1].name}'));
          await tester.pumpAndSettle();
        }
      }
    },
  );

  testWidgets(
    'Infiltrado: anuncio del Maestro, peek por rol, 4:00, voto sin Maestro y captura (S34)',
    (tester) async {
      final started = await startGame(
        tester,
        const ['Sofía', 'Nacho', 'Vale', 'Lu', 'Tomi'],
        seed: 121,
        mode: GameMode.infiltrado,
      );
      final game = started.game;
      final round = game.current!;
      final players = game.settings.players;
      final maestro = round.maestro!;
      final infiltrado = round.infiltrado!;

      expect(
        find.text('${players[maestro].name} es el MAESTRO'),
        findsOneWidget,
      );
      expect(
        find.text('El Maestro sabe la palabra y solo responde Sí, No o No sé.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Repartir cartas'));
      await tester.pumpAndSettle();

      for (var i = 0; i < players.length; i++) {
        final gesture = await _liftPeek(tester);
        if (i == maestro) {
          expect(find.text('Sos el MAESTRO'), findsOneWidget);
          expect(find.text(round.word!.word), findsOneWidget);
        } else if (i == infiltrado) {
          expect(find.text('Sos el INFILTRADO'), findsOneWidget);
          expect(find.text(round.word!.word), findsOneWidget);
          expect(
            find.text('Ayudá a adivinarla sin que se note.'),
            findsOneWidget,
          );
        } else {
          expect(find.text('No sabés la palabra'), findsOneWidget);
          expect(
            find.text('Preguntale al Maestro cosas de sí o no.'),
            findsOneWidget,
          );
          expect(find.text(round.word!.word), findsNothing);
        }
        await gesture.up();
        await tester.pumpAndSettle();
        await tester.tap(
          find.text(
            i == players.length - 1
                ? 'Empezar a preguntar'
                : 'Listo, pasar a ${players[i + 1].name}',
          ),
        );
        await tester.pumpAndSettle();
      }

      expect(find.text('4:00'), findsOneWidget);
      expect(find.text(round.category!.name), findsOneWidget);
      expect(find.text('¡La adivinaron!'), findsOneWidget);
      await tester.tap(find.text('¡La adivinaron!'));
      await tester.pumpAndSettle();

      expect(find.text('¿Quién es el infiltrado?'), findsOneWidget);
      expect(
        find.bySemanticsLabel('Votar a ${players[maestro].name}'),
        findsNothing,
      );
      await voteOut(tester, game, infiltrado);
      expect(find.text('¡ATRAPARON AL INFILTRADO!'), findsOneWidget);
      expect(find.text('LA PALABRA ERA'), findsOneWidget);
      expect(find.text(round.word!.word), findsOneWidget);
      expect(
        find.text('El infiltrado era ${players[infiltrado].name}'),
        findsOneWidget,
      );
      for (var i = 0; i < players.length; i++) {
        expect(
          game.scores[i],
          i == infiltrado ? 0 : 1,
          reason: players[i].name,
        );
      }
      final reloaded = await AppPrefs.load();
      expect(reloaded.recentWords, contains(normalizeWord(round.word!.word)));
    },
  );

  testWidgets(
    'Infiltrado: acusar a otro hace ganar al Infiltrado con +2 (S34)',
    (tester) async {
      final started = await startGame(
        tester,
        const ['Sofía', 'Nacho', 'Vale', 'Lu'],
        seed: 122,
        mode: GameMode.infiltrado,
      );
      final game = started.game;
      final round = game.current!;
      final players = game.settings.players;
      final maestro = round.maestro!;
      final infiltrado = round.infiltrado!;
      await tester.tap(find.text('Repartir cartas'));
      await tester.pumpAndSettle();
      await dealAll(tester, game);
      await tester.tap(find.text('¡La adivinaron!'));
      await tester.pumpAndSettle();
      expect(find.text('¿Quién es el infiltrado?'), findsOneWidget);

      final other = List.generate(
        players.length,
        (i) => i,
      ).firstWhere((i) => i != maestro && i != infiltrado);
      await voteOut(tester, game, other);
      expect(find.text('¡GANÓ EL INFILTRADO!'), findsOneWidget);
      expect(find.text('¡Era inocente!'), findsNothing);
      expect(find.text('LA PALABRA ERA'), findsOneWidget);
      expect(find.text(round.word!.word), findsOneWidget);
      expect(
        find.text('El infiltrado era ${players[infiltrado].name}'),
        findsOneWidget,
      );
      for (var i = 0; i < players.length; i++) {
        expect(
          game.scores[i],
          i == infiltrado ? 2 : 0,
          reason: players[i].name,
        );
      }
    },
  );

  testWidgets(
    'Infiltrado: al acabarse los 4:00 nadie adivina y nadie suma puntos (S34)',
    (tester) async {
      final started = await startGame(
        tester,
        const ['Sofía', 'Nacho', 'Vale', 'Lu'],
        seed: 123,
        mode: GameMode.infiltrado,
      );
      final game = started.game;
      final round = game.current!;
      final players = game.settings.players;
      final infiltrado = round.infiltrado!;
      await tester.tap(find.text('Repartir cartas'));
      await tester.pumpAndSettle();
      await dealAll(tester, game);
      expect(find.text('4:00'), findsOneWidget);

      for (var i = 0; i < 230; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text('0:10'), findsOneWidget);
      for (var i = 0; i < 10; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text('¡NADIE LA ADIVINÓ!'), findsOneWidget);
      expect(find.text('LA PALABRA ERA'), findsOneWidget);
      expect(find.text(round.word!.word), findsOneWidget);
      expect(
        find.text('El infiltrado era ${players[infiltrado].name}'),
        findsOneWidget,
      );
      for (var i = 0; i < players.length; i++) {
        expect(game.scores[i], 0, reason: players[i].name);
      }
      final reloaded = await AppPrefs.load();
      expect(reloaded.recentWords, contains(normalizeWord(round.word!.word)));
      expect(tester.takeException(), isNull);
    },
  );
}
