import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/app.dart';
import 'package:impostor_app/game/prefs.dart';
import 'package:impostor_app/theme/palettes.dart';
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
}
