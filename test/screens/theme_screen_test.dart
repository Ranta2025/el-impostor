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

class _InstalledVersionUpdater extends FakeUpdater {
  _InstalledVersionUpdater(this.version);

  final String version;

  @override
  Future<AppVersion> currentVersion() async =>
      AppVersion(name: version, code: 1);
}

class _HeldDownloadUpdater implements Updater {
  _HeldDownloadUpdater({required this.latest});

  final UpdateInfo latest;
  final downloadGate = Completer<void>();
  void Function(double)? onProgress;
  int downloads = 0;
  UpdateInfo? installed;

  @override
  Future<AppVersion> currentVersion() async =>
      const AppVersion(name: '0.1.0', code: 1);

  @override
  Future<UpdateInfo> fetchLatest() async => latest;

  @override
  Future<bool> downloadAndInstall(
    UpdateInfo info, {
    void Function(double)? onProgress,
  }) async {
    downloads++;
    this.onProgress = onProgress;
    installed = info;
    onProgress?.call(0.4);
    await downloadGate.future;
    return true;
  }
}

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

    testWidgets('una descarga sigue y se ve al volver a Ajustes (S27)', (
      tester,
    ) async {
      final updater = _HeldDownloadUpdater(
        latest: UpdateInfo.parse(
          '{"versionName":"0.2.0","versionCode":2,"apkUrl":"https://github.com/Ranta2025/el-impostor/releases/download/v0.2.0/el-impostor.apk","sha256":"${'b' * 64}","notes":"Más categorías"}',
        ),
      );
      await pumpImpostorApp(tester, await testPrefs(), updater: updater);
      await tester.tap(find.byTooltip('Ajustes y tema'));
      await tester.pumpAndSettle();
      final check = find.text('Buscar actualizaciones');
      await tester.ensureVisible(check);
      await tester.pumpAndSettle();
      await tester.tap(check);
      await tester.pumpAndSettle();
      final install = find.text('Descargar e instalar');
      await tester.ensureVisible(install);
      await tester.pumpAndSettle();
      await tester.tap(install);
      await tester.pump();
      expect(find.text('Descargando… 40%'), findsOneWidget);

      final back = find.byTooltip('Volver');
      await tester.ensureVisible(back);
      await tester.pumpAndSettle();
      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(find.text('Tema'), findsNothing);

      await tester.tap(find.byTooltip('Ajustes y tema'));
      await tester.pumpAndSettle();
      final downloading = find.text('Descargando… 40%');
      expect(downloading, findsOneWidget);
      expect(find.text('Descargar e instalar'), findsNothing);
      await tester.ensureVisible(downloading);
      await tester.pumpAndSettle();
      await tester.tap(downloading);
      await tester.pump();
      expect(updater.downloads, 1);

      updater.downloadGate.complete();
      await tester.pumpAndSettle();
      expect(updater.downloads, 1);
      expect(updater.installed?.versionName, '0.2.0');
      expect(find.text('Abriendo el instalador…'), findsOneWidget);
      expect(find.text('Descargar e instalar'), findsOneWidget);
    });
  });

  group('novedades (S26)', () {
    testWidgets('sin entrada de la versión instalada muestra lo último', (
      tester,
    ) async {
      await pumpImpostorApp(tester, await testPrefs(), updater: FakeUpdater());
      await tester.tap(find.byTooltip('Ajustes y tema'));
      await tester.pumpAndSettle();

      expect(find.text('NOVEDADES'), findsOneWidget);
      expect(find.text('Lo último:'), findsOneWidget);
      expect(find.text('Dos palabras e Infiltrado'), findsOneWidget);
      expect(
        find.text(
          'Nuevo modo Dos palabras: tu pista tiene que servir para dos palabras a la vez, y el impostor ve solo una.',
        ),
        findsOneWidget,
      );
      // NOVEDADES sits above ACTUALIZACIONES.
      expect(
        tester.getTopLeft(find.text('NOVEDADES')).dy,
        lessThan(tester.getTopLeft(find.text('ACTUALIZACIONES')).dy),
      );
    });

    testWidgets('muestra la entrada de la versión instalada', (tester) async {
      await pumpImpostorApp(
        tester,
        await testPrefs(),
        updater: _InstalledVersionUpdater('0.1.5'),
      );
      await tester.tap(find.byTooltip('Ajustes y tema'));
      await tester.pumpAndSettle();

      expect(find.text('Lo último:'), findsNothing);
      expect(find.text('Modo Dibujo'), findsOneWidget);
      expect(
        find.text('El dibujo se ve en la votación y en el resultado.'),
        findsOneWidget,
      );
      expect(find.text('Mr. White y Bufón'), findsNothing);
    });

    testWidgets('Ver todas las novedades lista todo y Volver regresa', (
      tester,
    ) async {
      await pumpImpostorApp(tester, await testPrefs(), updater: FakeUpdater());
      await tester.tap(find.byTooltip('Ajustes y tema'));
      await tester.pumpAndSettle();

      final all = find.text('Ver todas las novedades');
      await tester.ensureVisible(all);
      await tester.pumpAndSettle();
      await tester.tap(all);
      await tester.pumpAndSettle();

      expect(find.text('Novedades'), findsOneWidget);
      for (final version in [
        '0.1.9',
        '0.1.8',
        '0.1.7',
        '0.1.6',
        '0.1.5',
        '0.1.4',
        '0.1.3',
        '0.1.2',
        '0.1.1',
      ]) {
        expect(find.text('Versión $version'), findsOneWidget);
      }
      expect(find.text('2026-12-19'), findsNWidgets(2));
      expect(find.text('2026-12-18'), findsNWidgets(3));
      final newest = tester.getTopLeft(find.text('Versión 0.1.9')).dy;
      final oldest = tester.getTopLeft(find.text('Versión 0.1.1')).dy;
      expect(newest, lessThan(oldest));

      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(find.text('NOVEDADES'), findsOneWidget);
    });
  });

  group('sugerencias y errores (S23)', () {
    Future<FakeFeedback> openForm(
      WidgetTester tester,
      FeedbackKind kind, {
      FakeFeedback? feedback,
    }) async {
      final fake = feedback ?? FakeFeedback();
      await pumpImpostorApp(
        tester,
        await testPrefs(),
        updater: FakeUpdater(),
        feedback: fake,
      );
      await tester.tap(find.byTooltip('Ajustes y tema'));
      await tester.pumpAndSettle();
      expect(find.text('AYUDA'), findsOneWidget);
      expect(find.text('¿Un error o una idea?'), findsOneWidget);
      final button = find.text(
        kind == FeedbackKind.bug ? 'Reportar un error' : 'Sugerir una mejora',
      );
      await tester.ensureVisible(button);
      await tester.pumpAndSettle();
      await tester.tap(button);
      await tester.pumpAndSettle();
      return fake;
    }

    testWidgets('abre el formulario de error y no envía texto vacío', (
      tester,
    ) async {
      final feedback = await openForm(tester, FeedbackKind.bug);
      expect(find.text('Reportar un error'), findsOneWidget);
      expect(find.text('¿QUÉ PASÓ?'), findsOneWidget);
      await tester.ensureVisible(find.text('Enviar reporte'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar reporte'));
      await tester.pump();
      expect(find.text('Contá un poco más qué pasó.'), findsOneWidget);
      expect(feedback.reports, isEmpty);
    });

    testWidgets('envía lo escrito con la versión y muestra el issue creado', (
      tester,
    ) async {
      final feedback = await openForm(tester, FeedbackKind.bug);
      await tester.enterText(
        find.byKey(const ValueKey('feedback-main')),
        'Se cierra al votar con 5 jugadores',
      );
      await tester.enterText(
        find.byKey(const ValueKey('feedback-extra')),
        'Debería volver a la ronda',
      );
      await tester.ensureVisible(find.text('Enviar reporte'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar reporte'));
      await tester.pumpAndSettle();
      final report = feedback.reports.single;
      expect(report.kind, FeedbackKind.bug);
      expect(report.message, 'Se cierra al votar con 5 jugadores');
      expect(report.extra, 'Debería volver a la ronda');
      expect(report.version.name, '0.1.0');
      expect(report.version.code, 1);
      expect(find.text('¡Gracias!'), findsOneWidget);
      expect(
        find.text('Tu reporte quedó como issue #42 en GitHub.'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Volver a Ajustes'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Volver a Ajustes'));
      await tester.pumpAndSettle();
      expect(find.text('¿Un error o una idea?'), findsOneWidget);
    });

    testWidgets('la sugerencia de mejora usa su propio formulario', (
      tester,
    ) async {
      final feedback = await openForm(tester, FeedbackKind.improvement);
      expect(find.text('¿QUÉ TE GUSTARÍA MEJORAR?'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('feedback-main')),
        'Más categorías',
      );
      await tester.ensureVisible(find.text('Enviar sugerencia'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar sugerencia'));
      await tester.pumpAndSettle();
      expect(feedback.reports.single.kind, FeedbackKind.improvement);
      expect(feedback.reports.single.message, 'Más categorías');
      expect(
        find.text('Tu sugerencia quedó como issue #42 en GitHub.'),
        findsOneWidget,
      );
    });

    testWidgets('muestra el error sin perder el texto escrito', (tester) async {
      final feedback = await openForm(
        tester,
        FeedbackKind.bug,
        feedback: FakeFeedback(
          error: const FeedbackException(
            'No se pudo enviar. Revisá tu conexión.',
          ),
        ),
      );
      await tester.enterText(
        find.byKey(const ValueKey('feedback-main')),
        'Se cierra al votar',
      );
      await tester.ensureVisible(find.text('Enviar reporte'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enviar reporte'));
      await tester.pumpAndSettle();
      expect(feedback.reports, isEmpty);
      expect(
        find.text('No se pudo enviar. Revisá tu conexión.'),
        findsOneWidget,
      );
      expect(find.text('Se cierra al votar'), findsOneWidget);
      expect(find.text('Enviar reporte'), findsOneWidget);
    });
  });
}
