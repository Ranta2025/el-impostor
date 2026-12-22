import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/online/online_api.dart';
import 'package:material_ui/material_ui.dart';

import 'test_helpers.dart';

void main() {
  group('Online chat, reconnect banner and errors (S41)', () {
    testWidgets('chat badge counts unread, opens a sheet and sends messages', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness);
      await tester.pumpAndSettle();

      harness.client.emitMessage(
        const ChatBroadcastMessage(
          playerId: 'p2',
          name: 'Beto',
          text: 'Hola a todos',
          at: 1,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Chat (1 sin leer)'), findsOneWidget);
      expect(harness.controller.unreadChat, 1);

      await tester.tap(find.bySemanticsLabel('Chat (1 sin leer)'));
      await tester.pumpAndSettle();
      expect(find.text('Charla'), findsOneWidget);
      expect(find.text('Beto'), findsWidgets);
      expect(find.text('Hola a todos'), findsOneWidget);
      expect(harness.controller.unreadChat, 0);

      harness.client.emitMessage(
        const ChatBroadcastMessage(
          playerId: 'p3',
          name: 'Carla',
          text: 'Mientras está abierto',
          at: 2,
        ),
      );
      await tester.pumpAndSettle();
      expect(harness.controller.unreadChat, 0);

      await tester.enterText(
        find.byKey(const ValueKey('online-chat-input')),
        'Respuesta',
      );
      await tester.pump();
      await tester.tap(find.text('Enviar'));
      await tester.pumpAndSettle();
      expect((harness.client.sent.last as ChatMessage).text, 'Respuesta');
      expect(harness.controller.chatOpen, isTrue);

      harness.client.emitMessage(
        const SystemMessage(text: 'Carla entró a la sala', at: 3),
      );
      await tester.pumpAndSettle();
      expect(find.text('Carla entró a la sala'), findsOneWidget);

      await tester.tap(find.byTooltip('Cerrar chat'));
      await tester.pumpAndSettle();
      expect(harness.controller.chatOpen, isFalse);

      harness.client.emitMessage(
        const ChatBroadcastMessage(
          playerId: 'p2',
          name: 'Beto',
          text: 'Otro',
          at: 4,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Chat (1 sin leer)'), findsOneWidget);
    });

    testWidgets('chat is reachable from in-game screens', (tester) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitCard(harness);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Chat'), findsOneWidget);
    });

    testWidgets(
      'reconnect banner announces attempts and disappears when connected',
      (tester) async {
        final harness = await pumpOnlineApp(tester);
        joinRoom(harness, started: true);
        emitCard(harness);
        await tester.pumpAndSettle();
        expect(find.textContaining('Se perdió la conexión'), findsNothing);

        harness.client.simulateReconnecting(attempt: 2, delayMs: 2000);
        await tester.pumpAndSettle();
        expect(
          find.text('Se perdió la conexión; reconectando (intento 2)…'),
          findsOneWidget,
        );

        harness.client.simulateConnected();
        await tester.pumpAndSettle();
        expect(find.textContaining('Se perdió la conexión'), findsNothing);
      },
    );

    testWidgets(
      'in-room server errors are shown in Spanish and can be dismissed',
      (tester) async {
        final harness = await pumpOnlineApp(tester);
        joinRoom(harness);
        await tester.pumpAndSettle();
        harness.client.emitMessage(
          const ErrorMessage(
            code: 'rate_limited',
            message: 'Hablás demasiado rápido. Esperá unos segundos.',
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Hablás demasiado rápido. Esperá unos segundos.'),
          findsOneWidget,
        );
        await tester.tap(find.text('Cerrar'));
        await tester.pumpAndSettle();
        expect(
          find.text('Hablás demasiado rápido. Esperá unos segundos.'),
          findsNothing,
        );
      },
    );
  });
}
