import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/online/online_api.dart';
import 'package:impostor_app/ui/widgets.dart';

import 'fakes.dart';
import 'test_helpers.dart';

PillButton _button(WidgetTester tester, String label) =>
    tester.widget<PillButton>(
      find.ancestor(of: find.text(label), matching: find.byType(PillButton)),
    );

void main() {
  group('OnlineLobbyScreen (S41)', () {
    testWidgets(
      'host sees code, copy, players, only the 3 online modes and settings',
      (tester) async {
        String? copied;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copied = (call.arguments as Map)['text'] as String?;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );

        final harness = await pumpOnlineApp(tester);
        joinRoom(
          harness,
          players: const [
            ana,
            beto,
            carla,
            dani,
            PublicPlayer(id: 'p5', name: 'Eva', connected: true),
          ],
          settings: defaultOnlineSettings(categories: const ['comida', 'cine']),
        );
        await tester.pumpAndSettle();

        expect(find.text('CÓDIGO DE SALA'), findsOneWidget);
        expect(find.text('ABC234'), findsOneWidget);
        await tester.ensureVisible(find.text('Copiar código'));
        await tester.tap(find.text('Copiar código'));
        await tester.pumpAndSettle();
        expect(copied, 'ABC234');
        expect(find.text('Código copiado'), findsOneWidget);

        expect(find.bySemanticsLabel('Anfitrión'), findsOneWidget);
        expect(find.bySemanticsLabel('Conectado'), findsNWidgets(5));
        expect(find.text('JUGADORES · 5'), findsOneWidget);

        expect(find.text('Clásico'), findsOneWidget);
        expect(find.text('Incógnito'), findsOneWidget);
        expect(find.text('Caos'), findsOneWidget);
        for (final offlineMode in [
          'Dibujo',
          'Preguntas',
          'Camaleón',
          'Dos palabras',
          'Infiltrado',
          'Contrarreloj',
          'Mr. White',
          'Bufón',
        ]) {
          expect(find.text(offlineMode), findsNothing, reason: offlineMode);
        }

        expect(find.text('Comida'), findsOneWidget);
        expect(find.text('Cine'), findsOneWidget);
        expect(find.text('Fútbol'), findsOneWidget);
        expect(find.text('Animales'), findsOneWidget);
        expect(find.text('45'), findsNothing);
        expect(find.textContaining('(45)'), findsOneWidget);

        await tapText(tester, 'Caos');
        expect(
          (harness.client.sent.last as SettingsMessage).settings.mode,
          OnlineGameMode.chaos,
        );

        await tapText(tester, 'Cine');
        final categoriesAfter =
            (harness.client.sent.last as SettingsMessage).settings.categories;
        expect(categoriesAfter, ['comida']);

        // The last selected category cannot be removed.
        await tapText(tester, 'Comida');
        expect(
          (harness.client.sent.last as SettingsMessage).settings.categories,
          ['comida'],
        );

        await tester.ensureVisible(find.bySemanticsLabel('Más impostores'));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Más impostores'));
        await tester.pumpAndSettle();
        expect(
          (harness.client.sent.last as SettingsMessage).settings.impostors,
          2,
        );

        final hintSwitch = find.byType(ToggleSwitch);
        await tester.ensureVisible(hintSwitch);
        await tester.pumpAndSettle();
        await tester.tap(hintSwitch);
        await tester.pumpAndSettle();
        expect(
          (harness.client.sent.last as SettingsMessage).settings.hint,
          isFalse,
        );

        await tester.ensureVisible(find.bySemanticsLabel('Más rondas'));
        await tester.pumpAndSettle();
        await tester.tap(find.bySemanticsLabel('Más rondas'));
        await tester.pumpAndSettle();
        expect(
          (harness.client.sent.last as SettingsMessage).settings.rounds,
          6,
        );
      },
    );

    testWidgets('Empezar stays disabled below 3 players and starts with 3', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, players: const [ana, beto]);
      await tester.pumpAndSettle();
      expect(
        find.text('Se necesitan al menos 3 jugadores para empezar'),
        findsOneWidget,
      );
      expect(_button(tester, 'Empezar').onPressed, isNull);
      await tester.ensureVisible(find.text('Empezar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Empezar'));
      await tester.pumpAndSettle();
      expect(harness.client.sent.whereType<StartMessage>(), isEmpty);

      harness.client.simulateLobby(
        hostId: 'p1',
        players: const [ana, beto, carla],
        settings: defaultOnlineSettings(),
      );
      await tester.pumpAndSettle();
      expect(_button(tester, 'Empezar').onPressed, isNotNull);
      await tester.ensureVisible(find.text('Empezar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Empezar'));
      await tester.pumpAndSettle();
      expect(harness.client.sent.whereType<StartMessage>(), hasLength(1));
    });

    testWidgets('guests see read-only settings and the waiting line', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        myId: 'p2',
        myName: 'Beto',
        hostId: 'p1',
        players: const [ana, beto],
        settings: defaultOnlineSettings(
          mode: OnlineGameMode.incognito,
          categories: const ['comida', 'cine'],
          impostors: 1,
          hint: false,
          rounds: 4,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Solo el anfitrión'), findsOneWidget);
      expect(find.text('Empezar'), findsNothing);
      expect(find.bySemanticsLabel('Más impostores'), findsNothing);
      expect(find.bySemanticsLabel('Pista al impostor'), findsNothing);
      expect(find.text('Modo: Incógnito'), findsOneWidget);
      expect(find.text('Impostores: 1'), findsOneWidget);
      expect(find.text('Rondas: 4'), findsOneWidget);
      expect(find.text('Pista al impostor: No'), findsOneWidget);
      expect(find.text('Comida'), findsOneWidget);
      expect(find.text('Cine'), findsOneWidget);
      expect(
        find.text('Esperando que el anfitrión empiece… Hay 2 de 3 jugadores.'),
        findsOneWidget,
      );
    });

    testWidgets('lobby list reflects disconnections and removals', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, players: const [ana, beto, carla]);
      await tester.pumpAndSettle();
      expect(find.text('JUGADORES · 3'), findsOneWidget);
      expect(find.text('Beto'), findsOneWidget);

      harness.client.simulateLobby(
        hostId: 'p1',
        players: const [
          ana,
          PublicPlayer(id: 'p2', name: 'Beto', connected: false),
          carla,
        ],
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Desconectado'), findsOneWidget);
      expect(find.text('Beto'), findsOneWidget);

      harness.client.simulateLobby(hostId: 'p1', players: const [ana, carla]);
      await tester.pumpAndSettle();
      expect(find.text('JUGADORES · 2'), findsOneWidget);
      expect(find.text('Beto'), findsNothing);
    });

    testWidgets('categories load failure shows a Spanish message and retry', (
      tester,
    ) async {
      final api = FakeOnlineApi(
        categoriesError: const OnlineApiException(
          0,
          'network',
          'No se pudo conectar con el servidor. Revisá tu conexión.',
        ),
      );
      final harness = await pumpOnlineApp(tester, api: api);
      joinRoom(harness);
      await tester.pumpAndSettle();
      expect(find.text('No se pudieron cargar las categorías'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
    });
  });
}
