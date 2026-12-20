import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/theme/palettes.dart';
import 'package:impostor_app/ui/countdown.dart';
import 'package:material_ui/material_ui.dart';

import 'test_helpers.dart';

Future<void> _pumpSeconds(WidgetTester tester, int seconds) async {
  for (var i = 0; i < seconds; i++) {
    await tester.pump(const Duration(seconds: 1));
  }
}

void main() {
  testWidgets(
    'la votación muestra 1:30; a 0:10 se resalta y al llegar a 0:00 ganan los impostores (S31)',
    (tester) async {
      final started = await startGame(
        tester,
        const ['Sofía', 'Nacho', 'Vale'],
        seed: 81,
        contrarreloj: true,
      );
      final game = started.game;
      final players = game.settings.players;
      final round = game.current!;
      final imp = round.impostors.single;
      await dealAll(tester, game);
      await talkAll(tester, game);

      final p = ImpostorPalette.aurora_;
      expect(find.text('¿Quién es el impostor?'), findsOneWidget);
      expect(find.text('1:30'), findsOneWidget);
      expect(tester.widget<Text>(find.text('1:30')).style!.color, p.foreground);

      await _pumpSeconds(tester, 79);
      expect(find.text('0:11'), findsOneWidget);
      expect(tester.widget<Text>(find.text('0:11')).style!.color, p.foreground);

      await tester.pump(const Duration(seconds: 1));
      expect(find.text('0:10'), findsOneWidget);
      expect(tester.widget<Text>(find.text('0:10')).style!.color, p.accent);

      await _pumpSeconds(tester, 10);
      expect(find.text('¡SE ACABÓ EL TIEMPO!'), findsOneWidget);
      expect(find.text('1:30'), findsNothing);
      expect(find.text('${players[imp].name} era el impostor'), findsOneWidget);
      expect(game.scores[imp], 1);
      for (var i = 0; i < players.length; i++) {
        expect(game.scores[i], i == imp ? 1 : 0, reason: players[i].name);
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'la cuenta se reinicia en 1:30 en la próxima votación y se detiene al salir de la partida (S31)',
    (tester) async {
      final started = await startGame(
        tester,
        const ['Sofía', 'Nacho', 'Vale', 'Lu'],
        seed: 82,
        contrarreloj: true,
      );
      final game = started.game;
      final round = game.current!;
      final citizen = List.generate(
        4,
        (i) => i,
      ).firstWhere((i) => !round.impostors.contains(i));
      await dealAll(tester, game);
      await talkAll(tester, game);
      expect(find.text('1:30'), findsOneWidget);

      await _pumpSeconds(tester, 5);
      expect(find.text('1:25'), findsOneWidget);
      await voteOut(tester, game, citizen);
      expect(find.text('1:25'), findsNothing);
      expect(find.text('¡ERA INOCENTE!'), findsOneWidget);

      await tester.tap(find.text('Otra ronda de pistas'));
      await tester.pumpAndSettle();
      await talkAll(tester, game);
      expect(find.text('1:30'), findsOneWidget);

      // Waiting on the vote screen is interrupted by leaving the game.
      await _pumpSeconds(tester, 5);
      expect(find.text('1:25'), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('¿Salir de la partida?'), findsOneWidget);
      await tester.tap(find.text('Salir'));
      await tester.pumpAndSettle();
      expect(find.text('¿Quién está mintiendo?'), findsOneWidget);

      await _pumpSeconds(tester, 100);
      expect(find.text('¿Quién está mintiendo?'), findsOneWidget);
      expect(find.text('¡SE ACABÓ EL TIEMPO!'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'sin Contrarreloj no hay cuenta regresiva ni derrota por tiempo (S31)',
    (tester) async {
      final started = await startGame(tester, const [
        'Sofía',
        'Nacho',
        'Vale',
      ], seed: 83);
      await dealAll(tester, started.game);
      await talkAll(tester, started.game);
      expect(find.byType(VoteCountdown), findsNothing);
      expect(find.text('1:30'), findsNothing);

      await _pumpSeconds(tester, 100);
      expect(find.text('¿Quién es el impostor?'), findsOneWidget);
      expect(find.text('¡SE ACABÓ EL TIEMPO!'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
