import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/online/online_api.dart';
import 'package:impostor_app/online/voice_rtc.dart';

import 'fakes.dart';
import 'test_helpers.dart';

void main() {
  group('Online voice controls (S45)', () {
    testWidgets(
      'enable, indicators, mute, unmute, in-game visibility and leave',
      (tester) async {
        final engine = FakeVoiceRtcEngine();
        final harness = await pumpOnlineApp(tester, voiceRtc: engine);
        joinRoom(harness, myId: 'p1', myName: 'Ana');
        await tester.pumpAndSettle();

        // The controls live behind the header icon.
        expect(find.text('Activar voz'), findsNothing);
        await tester.tap(find.byTooltip('Voz apagada'));
        await tester.pumpAndSettle();
        expect(find.text('Activar voz'), findsOneWidget);
        expect(find.textContaining('datos móviles'), findsOneWidget);
        expect(find.text('Silenciar'), findsNothing);
        expect(find.text('Salir de la voz'), findsNothing);

        await tapText(tester, 'Activar voz');
        expect(harness.client.sent.whereType<VoiceJoinMessage>(), hasLength(1));
        expect(find.text('Silenciar'), findsOneWidget);
        expect(find.text('Salir de la voz'), findsOneWidget);
        expect(find.text('≈ 0.0 MB'), findsOneWidget);

        harness.client.simulateLobby(
          hostId: 'p1',
          players: const [ana, beto, carla],
          voice: const [
            VoiceMember(playerId: 'p1', muted: false),
            VoiceMember(playerId: 'p2', muted: false),
          ],
        );
        await tester.pumpAndSettle();
        expect(find.text('conectando'), findsWidgets);

        engine.peers.single.emitState(VoicePeerState.connected);
        await tester.pumpAndSettle();
        expect(find.text('con voz'), findsWidgets);

        await tapText(tester, 'Silenciar');
        expect(
          harness.client.sent.whereType<VoiceMuteMessage>().last.muted,
          isTrue,
        );
        expect(engine.localStream!.muted, isTrue);
        expect(find.text('Activar micrófono'), findsOneWidget);
        expect(find.text('silenciado'), findsWidgets);

        await tapText(tester, 'Activar micrófono');
        expect(
          harness.client.sent.whereType<VoiceMuteMessage>().last.muted,
          isFalse,
        );
        expect(engine.localStream!.muted, isFalse);
        expect(find.text('Silenciar'), findsOneWidget);

        emitPhase(harness, phase: OnlineRoomPhase.clue, speakerId: 'p1');
        await tester.pumpAndSettle();
        expect(find.text('Salir de la voz'), findsOneWidget);
        expect(find.textContaining('datos móviles'), findsOneWidget);

        await tapText(tester, 'Salir de la voz');
        expect(
          harness.client.sent.whereType<VoiceLeaveMessage>(),
          hasLength(1),
        );
        expect(find.text('Activar voz'), findsOneWidget);
        expect(engine.localStream!.disposed, isTrue);
        expect(engine.peers.single.closed, isTrue);
      },
    );

    testWidgets('mic denied shows the permission message in the voice panel', (
      tester,
    ) async {
      final engine = FakeVoiceRtcEngine()..denyMic = true;
      final harness = await pumpOnlineApp(tester, voiceRtc: engine);
      joinRoom(harness, myId: 'p1', myName: 'Ana');
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Voz apagada'));
      await tester.pumpAndSettle();
      await tapText(tester, 'Activar voz');
      expect(
        find.text('No pudimos usar el micrófono. Dale permiso en Ajustes.'),
        findsOneWidget,
      );
      expect(find.text('Activar voz'), findsOneWidget);
      expect(harness.client.sent.whereType<VoiceJoinMessage>(), isEmpty);
    });
  });
}
