import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/app.dart';
import 'package:impostor_app/feedback/feedback.dart';
import 'package:impostor_app/game/prefs.dart';
import 'package:impostor_app/theme/palettes.dart';
import 'package:impostor_app/update/updater.dart';
import 'package:material_ui/material_ui.dart';

import 'test_helpers.dart';

Color? scaffoldBackground(WidgetTester tester) =>
    tester.widget<Scaffold>(find.byType(Scaffold).last).backgroundColor;

void main() {
  testWidgets('elegir un tema repinta la app y persiste en AppPrefs', (
    tester,
  ) async {
    final prefs = await testPrefs();
    await pumpImpostorApp(tester, prefs);
    expect(scaffoldBackground(tester), ImpostorPalette.aurora_.background);

    await tester.tap(find.byTooltip('Ajustes y tema'));
    await tester.pumpAndSettle();
    expect(find.text('Tema'), findsOneWidget);
    expect(find.text('Animaciones'), findsOneWidget);
    expect(find.text('Volteos, brillos y confeti'), findsOneWidget);
    expect(find.text('Mazo'), findsOneWidget);
    expect(find.text('Confeti'), findsOneWidget);

    await tester.ensureVisible(find.text('Mazo'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mazo'));
    await tester.pumpAndSettle();
    expect(scaffoldBackground(tester), ImpostorPalette.mazo.background);

    final reloaded = await AppPrefs.load();
    expect(reloaded.themeId, 'mazo');

    await tester.pumpWidget(ImpostorApp(prefs: reloaded));
    await tester.pumpAndSettle();
    expect(scaffoldBackground(tester), ImpostorPalette.mazo.background);
  });

  testWidgets('el switch de Animaciones persiste su valor', (tester) async {
    final prefs = await testPrefs();
    await pumpImpostorApp(tester, prefs);
    await tester.tap(find.byTooltip('Ajustes y tema'));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Animaciones'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Animaciones'));
    await tester.pump();
    expect(
      ImpostorScope.of(tester.element(find.byType(Scaffold).last)).animations,
      isTrue,
    );
    expect((await AppPrefs.load()).animations, isTrue);

    await tester.ensureVisible(find.text('Animaciones'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Animaciones'));
    await tester.pumpAndSettle();
    expect(
      ImpostorScope.of(tester.element(find.byType(Scaffold).last)).animations,
      isFalse,
    );
    expect((await AppPrefs.load()).animations, isFalse);
  });

  group('actualizaciones (S14)', () {
    Future<void> openSettings(WidgetTester tester, FakeUpdater updater) async {
      await pumpImpostorApp(tester, await testPrefs(), updater: updater);
      await tester.tap(find.byTooltip('Ajustes y tema'));
      await tester.pumpAndSettle();
      final button = find.text('Buscar actualizaciones');
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
    }

    testWidgets('muestra la versión instalada y avisa cuando está al día', (
      tester,
    ) async {
      await openSettings(tester, FakeUpdater());
      expect(find.text('ACTUALIZACIONES'), findsOneWidget);
      expect(find.text('Versión 0.1.0'), findsOneWidget);
      await tester.tap(find.text('Buscar actualizaciones'));
      await tester.pumpAndSettle();
      expect(find.text('Ya tenés la última versión.'), findsOneWidget);
    });

    testWidgets('muestra que está buscando mientras espera a GitHub (S22)', (
      tester,
    ) async {
      final hold = Completer<void>();
      await openSettings(tester, FakeUpdater(hold: hold));
      expect(find.text('Buscando actualizaciones…'), findsNothing);

      await tester.tap(find.text('Buscar actualizaciones'));
      await tester.pump();
      expect(find.text('Buscando actualizaciones…'), findsOneWidget);
      expect(find.text('Buscando…'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(
        tester
            .widget<LinearProgressIndicator>(
              find.byType(LinearProgressIndicator),
            )
            .value,
        isNull,
      );
      await tester.tap(find.text('Buscando…'));
      await tester.pump();

      hold.complete();
      await tester.pumpAndSettle();
      expect(find.text('Buscando actualizaciones…'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      expect(find.text('Ya tenés la última versión.'), findsOneWidget);
      expect(find.text('Buscar actualizaciones'), findsOneWidget);
    });

    testWidgets('ofrece la versión nueva y la instala', (tester) async {
      final updater = FakeUpdater(
        latest: UpdateInfo.parse(
          '{"versionName":"0.2.0","versionCode":2,"apkUrl":"https://github.com/Ranta2025/el-impostor/releases/download/v0.2.0/el-impostor.apk","sha256":"${'b' * 64}","notes":"Más categorías"}',
        ),
      );
      await openSettings(tester, updater);
      await tester.tap(find.text('Buscar actualizaciones'));
      await tester.pumpAndSettle();
      expect(find.text('Hay una versión nueva: 0.2.0'), findsOneWidget);
      expect(find.text('Más categorías'), findsOneWidget);
      await tester.ensureVisible(find.text('Descargar e instalar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Descargar e instalar'));
      await tester.pumpAndSettle();
      expect(updater.installed.single.versionName, '0.2.0');
      expect(find.text('Abriendo el instalador…'), findsOneWidget);
    });

    testWidgets('explica el permiso de instalar apps la primera vez', (
      tester,
    ) async {
      final updater = FakeUpdater(
        installStarts: false,
        latest: UpdateInfo.parse(
          '{"versionName":"0.2.0","versionCode":2,"apkUrl":"https://github.com/Ranta2025/el-impostor/releases/download/v0.2.0/el-impostor.apk","sha256":"${'b' * 64}"}',
        ),
      );
      await openSettings(tester, updater);
      await tester.tap(find.text('Buscar actualizaciones'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Descargar e instalar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Descargar e instalar'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Permití "Instalar apps desconocidas" para El Impostor y tocá de nuevo Descargar e instalar.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('muestra el error sin romper la pantalla', (tester) async {
      await openSettings(
        tester,
        FakeUpdater(
          error: const UpdateException(
            'No se pudo buscar. Revisá tu conexión.',
          ),
        ),
      );
      await tester.tap(find.text('Buscar actualizaciones'));
      await tester.pumpAndSettle();
      expect(
        find.text('No se pudo buscar. Revisá tu conexión.'),
        findsOneWidget,
      );
      expect(find.text('Buscar actualizaciones'), findsOneWidget);
    });
  });

  group('sugerencias y errores (S20)', () {
    Future<void> openFeedback(
      WidgetTester tester,
      FakeFeedback feedback,
    ) async {
      await pumpImpostorApp(
        tester,
        await testPrefs(),
        updater: FakeUpdater(),
        feedback: feedback,
      );
      await tester.tap(find.byTooltip('Ajustes y tema'));
      await tester.pumpAndSettle();
      expect(find.text('AYUDA'), findsOneWidget);
      expect(find.text('¿Un error o una idea?'), findsOneWidget);
      await tester.ensureVisible(find.text('Reportar un error'));
      await tester.pumpAndSettle();
    }

    testWidgets('Reportar un error abre un issue con la versión instalada', (
      tester,
    ) async {
      final feedback = FakeFeedback();
      await openFeedback(tester, feedback);
      await tester.tap(find.text('Reportar un error'));
      await tester.pumpAndSettle();
      expect(feedback.calls.single.$1, FeedbackKind.bug);
      expect(feedback.calls.single.$2.name, '0.1.0');
      expect(feedback.calls.single.$2.code, 1);
      expect(
        find.text('Se abrió GitHub en el navegador. Publicá el issue ahí.'),
        findsOneWidget,
      );
    });

    testWidgets('Sugerir una mejora abre un issue de idea', (tester) async {
      final feedback = FakeFeedback();
      await openFeedback(tester, feedback);
      await tester.ensureVisible(find.text('Sugerir una mejora'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Sugerir una mejora'));
      await tester.pumpAndSettle();
      expect(feedback.calls.single.$1, FeedbackKind.improvement);
      expect(feedback.calls.single.$2.name, '0.1.0');
    });

    testWidgets('muestra el error sin romper la pantalla', (tester) async {
      final feedback = FakeFeedback(
        error: const FeedbackException(
          'No se pudo abrir GitHub. Probá de nuevo.',
        ),
      );
      await openFeedback(tester, feedback);
      await tester.tap(find.text('Reportar un error'));
      await tester.pumpAndSettle();
      expect(feedback.calls, isEmpty);
      expect(
        find.text('No se pudo abrir GitHub. Probá de nuevo.'),
        findsOneWidget,
      );
    });
  });
}
