import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/online/online_api.dart';
import 'package:material_ui/material_ui.dart';

import 'test_helpers.dart';

void main() {
  for (final scale in [1.0, 1.3, 1.6, 2.0]) {
    testWidgets('no online screen overflows at 360x640 with text x$scale', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      final harness = await pumpOnlineApp(tester);
      final players = [
        for (var i = 1; i <= 20; i++)
          PublicPlayer(id: 'p$i', name: 'Maximiliano $i', connected: i != 4),
      ];
      final ids = [for (final player in players) player.id];
      Future<void> settle(String screen, String action) async {
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: screen);
        expect(find.text(action).hitTestable(), findsOneWidget, reason: screen);
      }

      joinRoom(harness, players: players);
      await settle('lobby', 'Empezar');
      emitCard(harness);
      emitPhase(
        harness,
        phase: OnlineRoomPhase.ready,
        order: ids,
        readyIds: const [],
      );
      await settle('card', 'Listo');
      emitPhase(
        harness,
        phase: OnlineRoomPhase.clue,
        order: ids,
        speakerId: 'p1',
      );
      await settle('clues', 'Enviar pista');
      emitPhase(harness, phase: OnlineRoomPhase.vote, order: ids);
      await settle('vote', 'Confirmar voto');
      harness.client.emitMessage(sampleResult());
      await settle('result', 'Siguiente ronda');
    });
  }
}
