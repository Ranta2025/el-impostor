import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/characters/suspects.dart';
import 'package:impostor_app/game/game.dart';
import 'package:impostor_app/share/share_channel.dart';
import 'package:impostor_app/ui/drawing_canvas.dart';
import 'package:impostor_app/ui/widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'test_helpers.dart';

const _longNames = [
  'Maximiliano Aaaa',
  'Bernardinaaaaaaa',
  'Guadalupe Sofíaa',
  'Constantinopolio',
];

/// Nothing overflows and no text is cut with "…" or a line limit.
void _expectNothingCut(WidgetTester tester, String screen) {
  expect(tester.takeException(), isNull, reason: screen);
  for (final paragraph in tester.renderObjectList<RenderParagraph>(
    find.byType(RichText),
  )) {
    expect(
      paragraph.didExceedMaxLines,
      isFalse,
      reason: '$screen: ${paragraph.text.toPlainText()}',
    );
  }
}

/// Lets the citizens catch the impostor in every round of the match.
Future<void> _playMatch(WidgetTester tester, Game game) async {
  for (var round = 1; round <= game.settings.rounds; round++) {
    await dealAll(tester, game);
    await talkAll(tester, game);
    await voteOut(tester, game, game.current!.impostors.first);
    await tester.tap(find.text('No acertó'));
    await tester.pumpAndSettle();
    if (round < game.settings.rounds) {
      await tester.tap(find.text('Otra ronda'));
      await tester.pumpAndSettle();
    }
  }
}

Future<void> _openPodium(
  WidgetTester tester,
  Game game,
  List<int> scores,
) async {
  for (var i = 0; i < scores.length; i++) {
    game.scores[i] = scores[i];
  }
  expect(find.text('Siguiente ronda'), findsNothing);
  await tester.tap(find.text('Ver el podio'));
  await tester.pumpAndSettle();
}

/// Taps the share button and waits for the image to reach the channel.
Future<List<MethodCall>> _share(WidgetTester tester, bool accepted) async {
  final calls = <MethodCall>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(shareChannel, (
    call,
  ) async {
    calls.add(call);
    return accepted;
  });
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      shareChannel,
      null,
    ),
  );
  await tester.runAsync(() async {
    await tester.tap(find.text('Compartir resultado'));
    for (var i = 0; i < 200 && calls.isEmpty; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  });
  await tester.pumpAndSettle();
  return calls;
}

void _smallPhone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1.0;
  tester.platformDispatcher.textScaleFactorTestValue = 1.3;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
}

void main() {
  testWidgets('podio con un ganador y compartir por el canal', (tester) async {
    final started = await startThreePlayerGame(tester, seed: 7);
    await _playMatch(tester, started.game);
    await _openPodium(tester, started.game, [5, 3, 2]);

    expect(find.text('¡Ganó Sofía!'), findsOneWidget);
    expect(find.text('Sofía ganó con 5 puntos'), findsOneWidget);
    expect(find.text('👑'), findsOneWidget);
    final calls = await _share(tester, true);
    expect(calls.single.method, 'shareImage');
    final arguments = calls.single.arguments as Map;
    expect(arguments['text'], '¡Ganó Sofía! · importor.vercel.app');
    expect(find.byType(SnackBar), findsNothing);
    expect(find.text('Jugar de nuevo'), findsOneWidget);
  });

  testWidgets('podio con empate y aviso si no se puede compartir', (
    tester,
  ) async {
    final started = await startThreePlayerGame(tester, seed: 7);
    await _playMatch(tester, started.game);
    await _openPodium(tester, started.game, [4, 4, 2]);

    expect(find.text('¡Empate!'), findsOneWidget);
    expect(find.text('Sofía y Nacho empataron con 4 puntos'), findsOneWidget);
    expect(find.text('👑'), findsNWidgets(2));
    await _share(tester, false);
    expect(find.text('No se pudo compartir el resultado.'), findsOneWidget);
    await tester.tap(find.byTooltip('Volver al inicio'));
    await tester.pumpAndSettle();
    expect(find.text('¿Quiénes juegan?'), findsOneWidget);
  });

  testWidgets('el resultado muestra los puntos de 20 jugadores sin cortar', (
    tester,
  ) async {
    _smallPhone(tester);
    final prefs = await testPrefs();
    await prefs.setPlayers([
      for (var i = 0; i < 20; i++)
        Player(
          name: 'Jugador $i'.padRight(16, 'a'),
          suspect: Suspect.values[i % Suspect.values.length],
        ),
    ]);
    late Game game;
    await pumpImpostorApp(
      tester,
      prefs,
      createGame: (settings, recent) => game = Game(settings),
    );
    await tester.tap(find.text('Repartir cartas'));
    await tester.pumpAndSettle();
    await dealAll(tester, game);
    for (var i = 1; i < 20; i++) {
      await tester.tap(find.textContaining('Siguiente: '));
      await tester.pump();
    }
    await tester.tap(find.text('Ir a votar'));
    await tester.pumpAndSettle();
    _expectNothingCut(tester, 'voto');
    await voteOut(tester, game, game.current!.impostors.first, proceed: false);
    _expectNothingCut(tester, 'revelación');
    await tester.tap(find.text('Continuar'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('No acertó'));
    await tester.tap(find.text('No acertó'));
    await tester.pumpAndSettle();
    for (var i = 0; i < 20; i++) {
      expect(find.byKey(ValueKey('score-row-$i')), findsOneWidget);
    }
    _expectNothingCut(tester, 'resultado');
  });

  for (final mode in GameMode.values) {
    testWidgets('${mode.label}: nada se corta a 360x640 con texto grande', (
      tester,
    ) async {
      _smallPhone(tester);
      final started = await startGame(tester, _longNames, mode: mode);
      final game = started.game;
      _expectNothingCut(tester, 'inicio de ronda');
      if (mode == GameMode.camaleon || mode == GameMode.infiltrado) {
        await tester.tap(find.text('Repartir cartas'));
        await tester.pumpAndSettle();
      }
      await dealAll(tester, game);
      _expectNothingCut(tester, 'turno');
      if (mode == GameMode.drawing) {
        for (var turn = 0; turn < 8; turn++) {
          await drawStroke(tester);
          await tester.tap(
            find.textContaining(turn == 7 ? 'Ir a votar' : 'Listo, sigue'),
          );
          await tester.pumpAndSettle();
        }
      } else if (mode == GameMode.infiltrado) {
        await tester.tap(find.text('¡La adivinaron!'));
        await tester.pumpAndSettle();
      } else {
        await talkAll(tester, game);
      }
      _expectNothingCut(tester, 'voto');
      final accused = mode == GameMode.infiltrado
          ? game.current!.infiltrado!
          : game.current!.impostors.first;
      await voteOut(tester, game, accused);
      _expectNothingCut(tester, 'tras la revelación');
      if (find.text('ÚLTIMA CHANCE').evaluate().isNotEmpty) {
        final option = mode == GameMode.camaleon
            ? find.text(
                game.current!.camaleonGrid!.firstWhere(
                  (w) => w != game.current!.word!.word,
                ),
              )
            : find.text('No acertó');
        await tester.ensureVisible(option);
        await tester.pumpAndSettle();
        await tester.tap(option);
        await tester.pumpAndSettle();
        _expectNothingCut(tester, 'resultado');
      }
    });
  }

  testWidgets('Dibujo usa el alto libre y la votación conserva la forma', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final started = await startGame(tester, _longNames, mode: GameMode.drawing);
    await dealAll(tester, started.game);
    final canvas = find.byKey(const ValueKey('drawing-canvas'));
    final size = tester.getSize(canvas);
    expect(size.height, greaterThan(size.width * 1.2));
    final ratio = tester.widget<DrawingCanvas>(canvas).aspectRatio;
    for (var turn = 0; turn < 8; turn++) {
      await drawStroke(tester, start: const Offset(0, 180));
      await tester.tap(
        find.textContaining(turn == 7 ? 'Ir a votar' : 'Listo, sigue'),
      );
      await tester.pumpAndSettle();
    }
    final copy = tester.widget<DrawingCanvas>(canvas);
    expect(copy.aspectRatio, ratio);
    // Strokes near the bottom of the tall canvas are not clamped away.
    expect(copy.strokes.first.points.first.dy, greaterThan(1));
  });

  testWidgets('hojas del inicio y la ayuda a 360x640 con texto grande', (
    tester,
  ) async {
    _smallPhone(tester);
    await pumpImpostorApp(tester, await testPrefs());
    for (final name in _longNames) {
      await addPlayer(tester, name);
    }
    for (final row in ['Modo', 'Impostores', 'Roles extra']) {
      await openSetupRow(tester, row);
      _expectNothingCut(tester, row);
      await closeSheet(tester);
    }
    await openNewPlayer(tester);
    _expectNothingCut(tester, 'jugador nuevo');
    await closeSheet(tester);

    await tester.ensureVisible(find.byTooltip('Cómo se juega'));
    await tester.tap(find.byTooltip('Cómo se juega'));
    await tester.pumpAndSettle();
    _expectNothingCut(tester, 'ayuda');
    await tester.ensureVisible(find.text('Ver los otros modos'));
    await tester.tap(find.text('Ver los otros modos'));
    await tester.pumpAndSettle();
    _expectNothingCut(tester, 'ayuda completa');
  });

  testWidgets('una palabra larga se achica en vez de partirse', (tester) async {
    const style = TextStyle(fontSize: 20);
    await tester.pumpWidget(
      const Directionality(
        textDirection: TextDirection.ltr,
        child: Center(
          child: SizedBox(
            width: 100,
            child: IntrinsicHeight(
              child: WholeWords('Constantinopolio', style: style),
            ),
          ),
        ),
      ),
    );
    final paragraph = tester.renderObject<RenderParagraph>(
      find.byType(RichText),
    );
    expect(paragraph.size.height, lessThan(30), reason: 'a single line');
    expect(tester.getRect(find.byType(RichText)).width, closeTo(100, 0.5));
    expect(tester.takeException(), isNull);
  });
}
