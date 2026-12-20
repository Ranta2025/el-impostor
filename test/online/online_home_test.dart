import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/online/online_api.dart';
import 'package:impostor_app/online/online_controller.dart';
import 'package:impostor_app/ui/widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'test_helpers.dart';

PillButton _button(WidgetTester tester, String label) =>
    tester.widget<PillButton>(
      find.ancestor(of: find.text(label), matching: find.byType(PillButton)),
    );

void main() {
  group('OnlineHomeScreen (S41)', () {
    testWidgets('remembers the name and creates a room then enters the lobby', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(
        tester,
        prefValues: {OnlineSessionStore.nameKey: 'Sofía'},
      );
      final nameField = tester.widget<TextField>(
        find.byKey(const ValueKey('online-name')),
      );
      expect(nameField.controller?.text, 'Sofía');
      expect(_button(tester, 'Crear sala').onPressed, isNotNull);

      await tester.enterText(
        find.byKey(const ValueKey('online-name')),
        'Nacho',
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Crear sala'));
      await tester.pumpAndSettle();
      expect(harness.api.createCalls, 1);
      expect(harness.client.connects.single.code, 'ABC234');
      expect(harness.client.connects.single.name, 'Nacho');
      expect(await const OnlineSessionStore().loadName(), 'Nacho');

      harness.client.simulateJoined(playerId: 'p1', name: 'Nacho');
      harness.client.simulateLobby(hostId: 'p1');
      await tester.pumpAndSettle();
      expect(find.text('ABC234'), findsWidgets);
      expect(find.text('AJUSTES'), findsOneWidget);
    });

    testWidgets('joins with a 6-character code, uppercased and validated', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      await tester.enterText(find.byKey(const ValueKey('online-name')), 'Ana');
      await tester.pump();
      expect(_button(tester, 'Unirme con código').onPressed, isNull);

      await tester.enterText(
        find.byKey(const ValueKey('online-code')),
        'abc23',
      );
      await tester.pump();
      expect(_button(tester, 'Unirme con código').onPressed, isNull);

      await tester.enterText(
        find.byKey(const ValueKey('online-code')),
        'abc234',
      );
      await tester.pump();
      final field = tester.widget<TextField>(
        find.byKey(const ValueKey('online-code')),
      );
      expect(field.controller?.text, 'ABC234');
      expect(_button(tester, 'Unirme con código').onPressed, isNotNull);
      await tester.tap(find.text('Unirme con código'));
      await tester.pumpAndSettle();
      expect(harness.client.connects.single.code, 'ABC234');
      expect(harness.client.connects.single.name, 'Ana');
      expect(harness.client.connects.single.token, isNull);
    });

    testWidgets('create room failures are shown in Spanish', (tester) async {
      final api = FakeOnlineApi(
        createError: const OnlineApiException(
          429,
          'rate_limited',
          'Demasiadas salas creadas desde esta conexión. Probá de nuevo más tarde.',
        ),
      );
      await pumpOnlineApp(tester, api: api);
      await tester.enterText(find.byKey(const ValueKey('online-name')), 'Ana');
      await tester.pump();
      await tester.tap(find.text('Crear sala'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Demasiadas salas creadas desde esta conexión. Probá de nuevo más tarde.',
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'saved session offers Volver a la sala and rejoins with token',
      (tester) async {
        final harness = await pumpOnlineApp(
          tester,
          prefValues: {
            OnlineSessionStore.nameKey: 'Sofía',
            OnlineSessionStore.sessionKey: jsonEncode({
              'code': 'ABC234',
              'playerId': 'p1',
              'token': 'tok-guardado',
              'name': 'Sofía',
            }),
          },
        );
        final back = find.text('Volver a la sala ABC234');
        expect(back, findsOneWidget);
        await tester.ensureVisible(back);
        await tester.pumpAndSettle();
        await tester.tap(back);
        await tester.pumpAndSettle();
        expect(harness.client.connects.single.code, 'ABC234');
        expect(harness.client.connects.single.token, 'tok-guardado');
        expect(harness.client.connects.single.name, 'Sofía');

        harness.client.simulateJoined(
          playerId: 'p1',
          name: 'Sofía',
          token: 'tok-guardado',
        );
        harness.client.simulateLobby(hostId: 'p1');
        await tester.pumpAndSettle();
        expect(find.text('AJUSTES'), findsOneWidget);
      },
    );

    testWidgets('not_found clears the saved session and returns home', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(
        tester,
        prefValues: {
          OnlineSessionStore.sessionKey: jsonEncode({
            'code': 'ABC234',
            'playerId': 'p1',
            'token': 'tok-viejo',
            'name': 'Sofía',
          }),
        },
      );
      await tester.tap(find.text('Volver a la sala ABC234'));
      await tester.pumpAndSettle();
      harness.client.emitMessage(
        const ErrorMessage(code: 'not_found', message: 'No existe esa sala'),
      );
      await tester.pumpAndSettle();
      expect(find.text('No existe esa sala'), findsOneWidget);
      expect(find.text('Volver a la sala ABC234'), findsNothing);
      expect(find.text('Crear sala'), findsOneWidget);
      expect(await const OnlineSessionStore().loadSession(), isNull);
    });

    testWidgets('leaving a room asks for confirmation and clears the session', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      await tester.enterText(find.byKey(const ValueKey('online-name')), 'Ana');
      await tester.pump();
      await tester.tap(find.text('Unirme con código'), warnIfMissed: false);
      await tester.enterText(
        find.byKey(const ValueKey('online-code')),
        'abc234',
      );
      await tester.pump();
      await tester.tap(find.text('Unirme con código'));
      await tester.pumpAndSettle();
      harness.client.simulateJoined();
      harness.client.simulateLobby();
      await tester.pumpAndSettle();
      expect(find.text('AJUSTES'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Salir de la sala'));
      await tester.pumpAndSettle();
      expect(find.text('¿Salir de la sala?'), findsOneWidget);
      expect(
        find.text('Si salís, se cierra la sala para todos.'),
        findsOneWidget,
      );
      expect(find.text('Cancelar'), findsOneWidget);
      await tester.tap(find.text('Salir'));
      await tester.pumpAndSettle();
      expect(find.text('Crear sala'), findsOneWidget);
      expect(harness.client.sent.whereType<LeaveMessage>(), isNotEmpty);
      expect(await const OnlineSessionStore().loadSession(), isNull);
    });

    testWidgets('guests keep the existing leave copy', (tester) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        myId: 'p2',
        myName: 'Beto',
        hostId: 'p1',
        players: const [ana, beto, carla],
      );
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Salir de la sala'));
      await tester.pumpAndSettle();
      expect(find.text('¿Salir de la sala?'), findsOneWidget);
      expect(
        find.text('Podés volver a entrar con el código de la sala.'),
        findsOneWidget,
      );
      expect(
        find.text('Si salís, se cierra la sala para todos.'),
        findsNothing,
      );
      await tester.tap(find.text('Cancelar'));
      await tester.pumpAndSettle();
      expect(harness.client.sent.whereType<LeaveMessage>(), isEmpty);
    });

    testWidgets('roomClosed returns home with the notice and clears session', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, players: const [ana, beto, carla]);
      await tester.pumpAndSettle();
      expect(find.text('AJUSTES'), findsOneWidget);

      harness.client.emitMessage(
        const RoomClosedMessage(
          reason: 'host_left',
          message: 'El anfitrión cerró la sala.',
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('El anfitrión cerró la sala.'), findsOneWidget);
      expect(find.text('Crear sala'), findsOneWidget);
      expect(find.text('Volver a la sala ABC234'), findsNothing);
      expect(await const OnlineSessionStore().loadSession(), isNull);
    });

    testWidgets('shows the web address importor.vercel.app (S43)', (
      tester,
    ) async {
      await pumpOnlineApp(tester);
      expect(find.text('DESDE LA WEB'), findsOneWidget);
      expect(find.text('importor.vercel.app'), findsOneWidget);
      expect(find.text('Copiar'), findsOneWidget);
      expect(defaultOnlineBaseUrl, 'https://importor.vercel.app');
    });
  });
}
