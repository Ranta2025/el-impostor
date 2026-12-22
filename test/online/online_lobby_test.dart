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

Finder _toggleFinder(String label) => find.byWidgetPredicate(
  (widget) => widget is ToggleSwitch && widget.semanticLabel == label,
);

ToggleSwitch _toggle(WidgetTester tester, String label) =>
    tester.widget<ToggleSwitch>(_toggleFinder(label));

void main() {
  group('OnlineLobbyScreen (S41)', () {
    testWidgets('host sees code, copy, players, online modes and settings', (
      tester,
    ) async {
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

      await openSettings(tester);
      expect(inSettings('Clásico'), findsOneWidget);
      expect(inSettings('Incógnito'), findsOneWidget);
      expect(inSettings('Caos'), findsOneWidget);
      expect(inSettings('Dos palabras'), findsOneWidget);
      expect(inSettings('Camaleón'), findsOneWidget);
      expect(inSettings('Mr. White'), findsOneWidget);
      expect(inSettings('Bufón'), findsOneWidget);
      expect(inSettings('Contrarreloj'), findsOneWidget);
      for (final mode in ['Dibujo', 'Preguntas', 'Infiltrado']) {
        expect(inSettings(mode), findsOneWidget, reason: mode);
      }

      expect(inSettings('Comida'), findsOneWidget);
      expect(inSettings('Cine'), findsOneWidget);
      expect(inSettings('Fútbol'), findsOneWidget);
      expect(inSettings('Animales'), findsOneWidget);
      expect(find.text('45'), findsNothing);
      expect(find.textContaining('(45)'), findsOneWidget);

      await tapSetting(tester, 'Caos');
      expect(
        (harness.client.sent.last as SettingsMessage).settings.mode,
        OnlineGameMode.chaos,
      );

      await tapSetting(tester, 'Cine');
      final categoriesAfter =
          (harness.client.sent.last as SettingsMessage).settings.categories;
      expect(categoriesAfter, ['comida']);

      // The last selected category cannot be removed.
      await tapSetting(tester, 'Comida');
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

      final hintSwitch = _toggleFinder('Pista al impostor');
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
      expect((harness.client.sent.last as SettingsMessage).settings.rounds, 6);
    });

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
      expect(find.text('Mr. White: No'), findsOneWidget);
      expect(find.text('Bufón: No'), findsOneWidget);
      expect(find.text('Contrarreloj: No'), findsOneWidget);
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

    testWidgets(
      'host toggles Mr. White, Bufón and Contrarreloj; mode hint annotations',
      (tester) async {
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
        );
        await tester.pumpAndSettle();
        await openSettings(tester);
        expect(inSettings('Dos palabras'), findsOneWidget);
        expect(inSettings('Camaleón'), findsOneWidget);

        for (final label in ['Mr. White', 'Bufón', 'Contrarreloj']) {
          final finder = _toggleFinder(label);
          expect(finder, findsOneWidget, reason: label);
          await tester.ensureVisible(finder);
          await tester.pumpAndSettle();
          await tester.tap(finder);
          await tester.pumpAndSettle();
        }
        var last = harness.client.sent.last as SettingsMessage;
        expect(last.toJson()['mrWhite'], isTrue);
        expect(last.toJson()['bufon'], isTrue);
        expect(last.toJson()['contrarreloj'], isTrue);

        await tapSetting(tester, 'Dos palabras');
        last = harness.client.sent.last as SettingsMessage;
        expect(last.toJson()['mode'], 'dosPalabras');
        expect(find.text('No aplica en Dos palabras'), findsOneWidget);
        expect(_toggle(tester, 'Pista al impostor').onChanged, isNull);

        await tapSetting(tester, 'Camaleón');
        last = harness.client.sent.last as SettingsMessage;
        expect(last.toJson()['mode'], 'camaleon');
        expect(find.text('No aplica en Camaleón'), findsOneWidget);
        expect(_toggle(tester, 'Pista al impostor').onChanged, isNull);
      },
    );

    testWidgets('turning on Mr. White clamps the impostor limit', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        players: const [
          ana,
          beto,
          carla,
          dani,
          PublicPlayer(id: 'p5', name: 'Eva', connected: true),
          PublicPlayer(id: 'p6', name: 'Fede', connected: true),
          PublicPlayer(id: 'p7', name: 'Gabi', connected: true),
        ],
      );
      await tester.pumpAndSettle();
      await openSettings(tester);
      for (var i = 0; i < 2; i++) {
        final more = find.bySemanticsLabel('Más impostores');
        await tester.ensureVisible(more);
        await tester.pumpAndSettle();
        await tester.tap(more);
        await tester.pumpAndSettle();
      }
      expect(
        (harness.client.sent.last as SettingsMessage).toJson()['impostors'],
        3,
      );
      final toggle = _toggleFinder('Mr. White');
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      final json = (harness.client.sent.last as SettingsMessage).toJson();
      expect(json['mrWhite'], isTrue);
      expect(json['impostors'], 2);
    });

    testWidgets(
      'Camaleón filters and disables categories with fewer than 16 words',
      (tester) async {
        final api = FakeOnlineApi(
          categoriesList: const [
            CategoryInfo(id: 'comida', name: 'Comida', wordCount: 45),
            CategoryInfo(id: 'familia', name: 'Familia', wordCount: 8),
          ],
        );
        final harness = await pumpOnlineApp(tester, api: api);
        joinRoom(
          harness,
          settings: defaultOnlineSettings(
            categories: const ['comida', 'familia'],
          ),
        );
        await tester.pumpAndSettle();
        await openSettings(tester);
        await tapSetting(tester, 'Camaleón');
        final last = harness.client.sent.last as SettingsMessage;
        expect(last.toJson()['mode'], 'camaleon');
        expect(last.toJson()['categories'], ['comida']);

        expect(inSettings('Familia'), findsOneWidget);
        final sentBefore = harness.client.sent.length;
        await tester.ensureVisible(inSettings('Familia'));
        await tester.pumpAndSettle();
        await tester.tap(inSettings('Familia'));
        await tester.pumpAndSettle();
        expect(harness.client.sent.length, sentBefore);
        expect(
          (harness.client.sent.last as SettingsMessage).toJson()['categories'],
          ['comida'],
        );
      },
    );

    testWidgets(
      'roles need five players: toggles locked, hint shown and server error visible',
      (tester) async {
        final harness = await pumpOnlineApp(tester);
        joinRoom(harness, players: const [ana, beto, carla]);
        await tester.pumpAndSettle();
        await openSettings(tester);
        expect(
          find.text('Mr. White necesita al menos 5 jugadores'),
          findsOneWidget,
        );
        expect(
          find.text('Bufón necesita al menos 5 jugadores'),
          findsOneWidget,
        );
        expect(_toggle(tester, 'Mr. White').onChanged, isNull);
        expect(_toggle(tester, 'Bufón').onChanged, isNull);

        final sentBefore = harness.client.sent.length;
        final mrWhiteToggle = _toggleFinder('Mr. White');
        await tester.ensureVisible(mrWhiteToggle);
        await tester.pumpAndSettle();
        await tester.tap(mrWhiteToggle);
        await tester.pumpAndSettle();
        expect(harness.client.sent.length, sentBefore);

        harness.client.emitMessage(
          const ErrorMessage(
            code: 'invalid_settings',
            message: 'Mr. White necesita al menos 5 jugadores',
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Mr. White necesita al menos 5 jugadores'),
          findsNWidgets(2),
        );
        expect(find.text('AJUSTES'), findsOneWidget);
      },
    );

    testWidgets(
      'Empezar stays disabled when an optional role lacks five players',
      (tester) async {
        final harness = await pumpOnlineApp(tester);
        joinRoom(harness, players: const [ana, beto, carla, dani]);
        await tester.pumpAndSettle();
        emitRawServer(harness, {
          'type': 'lobby',
          'code': 'ABC234',
          'hostId': 'p1',
          'started': false,
          'players': [
            for (final player in [ana, beto, carla, dani])
              {
                'id': player.id,
                'name': player.name,
                'connected': player.connected,
              },
          ],
          'settings': {
            'mode': 'classic',
            'categories': ['comida'],
            'impostors': 1,
            'hint': true,
            'rounds': 5,
            'mrWhite': true,
            'bufon': false,
            'contrarreloj': false,
          },
        });
        await tester.pumpAndSettle();
        expect(
          find.text('Mr. White necesita al menos 5 jugadores'),
          findsOneWidget,
        );
        expect(_button(tester, 'Empezar').onPressed, isNull);
      },
    );

    testWidgets('guest sees enabled roles and timer read-only', (tester) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        myId: 'p2',
        myName: 'Beto',
        hostId: 'p1',
        players: const [
          ana,
          beto,
          carla,
          dani,
          PublicPlayer(id: 'p5', name: 'Eva', connected: true),
        ],
      );
      emitRawServer(harness, {
        'type': 'lobby',
        'code': 'ABC234',
        'hostId': 'p1',
        'started': false,
        'players': const [
          {'id': 'p1', 'name': 'Ana', 'connected': true},
          {'id': 'p2', 'name': 'Beto', 'connected': true},
          {'id': 'p3', 'name': 'Carla', 'connected': true},
          {'id': 'p4', 'name': 'Dani', 'connected': true},
          {'id': 'p5', 'name': 'Eva', 'connected': true},
        ],
        'settings': {
          'mode': 'camaleon',
          'categories': ['comida'],
          'impostors': 1,
          'hint': false,
          'rounds': 5,
          'mrWhite': true,
          'bufon': true,
          'contrarreloj': true,
        },
      });
      await tester.pumpAndSettle();
      expect(find.text('Modo: Camaleón'), findsOneWidget);
      expect(find.text('Mr. White: Sí'), findsOneWidget);
      expect(find.text('Bufón: Sí'), findsOneWidget);
      expect(find.text('Contrarreloj: Sí'), findsOneWidget);
      expect(_toggleFinder('Mr. White'), findsNothing);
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
      await openSettings(tester);
      expect(find.text('No se pudieron cargar las categorías'), findsOneWidget);
      expect(find.text('Reintentar'), findsOneWidget);
    });

    testWidgets(
      'Preguntas hides categories, sends [], keeps roles/timer and dims hint',
      (tester) async {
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
          settings: defaultOnlineSettings(
            categories: const ['comida', 'cine'],
          ),
        );
        await tester.pumpAndSettle();
        await openSettings(tester);
        await tapSetting(tester, 'Preguntas');
        var last = harness.client.sent.last as SettingsMessage;
        expect(last.settings.mode, OnlineGameMode.preguntas);
        expect(last.settings.categories, isEmpty);
        expect(find.text('No aplica en Preguntas'), findsOneWidget);
        expect(inSettings('Comida'), findsNothing);
        expect(_toggle(tester, 'Pista al impostor').onChanged, isNull);
        expect(_toggle(tester, 'Mr. White').onChanged, isNotNull);
        expect(_toggle(tester, 'Bufón').onChanged, isNotNull);
        expect(_toggle(tester, 'Contrarreloj').onChanged, isNotNull);
        expect(find.bySemanticsLabel('Más impostores'), findsOneWidget);

        // Switching back restores a valid category so the server accepts it.
        await tapSetting(tester, 'Clásico');
        last = harness.client.sent.last as SettingsMessage;
        expect(last.settings.mode, OnlineGameMode.classic);
        expect(last.settings.categories, isNotEmpty);
      },
    );

    testWidgets(
      'Infiltrado needs 4 players and disables impostors, hint, roles and timer',
      (tester) async {
        final harness = await pumpOnlineApp(tester);
        joinRoom(
          harness,
          players: const [ana, beto, carla],
          settings: defaultOnlineSettings(categories: const ['comida']),
        );
        await tester.pumpAndSettle();
        await openSettings(tester);
        await tapSetting(tester, 'Infiltrado');
        final last = harness.client.sent.last as SettingsMessage;
        expect(last.settings.mode, OnlineGameMode.infiltrado);
        expect(last.settings.categories, ['comida']);
        expect(
          find.text('Infiltrado necesita al menos 4 jugadores'),
          findsOneWidget,
        );
        expect(_button(tester, 'Empezar').onPressed, isNull);
        for (final label in ['Pista al impostor', 'Mr. White', 'Bufón', 'Contrarreloj']) {
          expect(_toggle(tester, label).onChanged, isNull, reason: label);
        }
        expect(find.text('No aplica en Infiltrado'), findsWidgets);
        expect(find.bySemanticsLabel('Más impostores'), findsOneWidget);
        final plus = tester.widget<GlassIconButton>(
          find.ancestor(
            of: find.bySemanticsLabel('Más impostores'),
            matching: find.byType(GlassIconButton),
          ),
        );
        expect(plus.onTap, isNull);

        harness.client.simulateLobby(
          hostId: 'p1',
          players: const [ana, beto, carla, dani],
          settings: defaultOnlineSettings(
            mode: OnlineGameMode.infiltrado,
            categories: const ['comida'],
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Infiltrado necesita al menos 4 jugadores'),
          findsNothing,
        );
        expect(_button(tester, 'Empezar').onPressed, isNotNull);
      },
    );

    testWidgets('Dibujo needs 4 players and keeps classic controls', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        players: const [ana, beto, carla],
        settings: defaultOnlineSettings(categories: const ['comida']),
      );
      await tester.pumpAndSettle();
      await openSettings(tester);
      await tapSetting(tester, 'Dibujo');
      final last = harness.client.sent.last as SettingsMessage;
      expect(last.settings.mode, OnlineGameMode.dibujo);
      expect(last.settings.categories, ['comida']);
      expect(
        find.text('Dibujo necesita al menos 4 jugadores'),
        findsOneWidget,
      );
      expect(_button(tester, 'Empezar').onPressed, isNull);
      expect(_toggle(tester, 'Pista al impostor').onChanged, isNotNull);
      expect(find.textContaining('No aplica'), findsNothing);
      expect(find.bySemanticsLabel('Más impostores'), findsOneWidget);

      harness.client.simulateLobby(
        hostId: 'p1',
        players: const [ana, beto, carla, dani],
        settings: defaultOnlineSettings(
          mode: OnlineGameMode.dibujo,
          categories: const ['comida'],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Dibujo necesita al menos 4 jugadores'), findsNothing);
      expect(_button(tester, 'Empezar').onPressed, isNotNull);

      harness.client.simulateLobby(
        hostId: 'p1',
        players: const [
          ana,
          beto,
          carla,
          dani,
          PublicPlayer(id: 'p5', name: 'Eva', connected: true),
        ],
        settings: defaultOnlineSettings(
          mode: OnlineGameMode.dibujo,
          categories: const ['comida'],
        ),
      );
      await tester.pumpAndSettle();
      expect(_toggle(tester, 'Mr. White').onChanged, isNotNull);
      expect(_toggle(tester, 'Contrarreloj').onChanged, isNotNull);
    });

    testWidgets('guests see new modes read-only with not-applicable copy', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        myId: 'p2',
        myName: 'Beto',
        hostId: 'p1',
        players: const [ana, beto, carla, dani],
        settings: defaultOnlineSettings(
          mode: OnlineGameMode.preguntas,
          categories: const [],
          hint: false,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Solo el anfitrión'), findsOneWidget);
      expect(find.text('Modo: Preguntas'), findsOneWidget);
      expect(find.textContaining('No aplica en Preguntas'), findsWidgets);
      expect(_toggleFinder('Pista al impostor'), findsNothing);

      harness.client.simulateLobby(
        hostId: 'p1',
        players: const [ana, beto, carla, dani],
        settings: defaultOnlineSettings(
          mode: OnlineGameMode.infiltrado,
          categories: const ['comida'],
          mrWhite: true,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Modo: Infiltrado'), findsOneWidget);
      expect(find.textContaining('No aplica en Infiltrado'), findsWidgets);
      expect(find.text('Comida'), findsOneWidget);
      expect(
        find.text('Esperando que el anfitrión empiece… Hay 4 de 4 jugadores.'),
        findsOneWidget,
      );
    });
  });
}
