import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/app.dart';
import 'package:impostor_app/characters/suspects.dart';
import 'package:impostor_app/theme/palettes.dart';
import 'package:impostor_app/ui/role_reveal.dart';
import 'package:impostor_app/update/update_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../screens/test_helpers.dart';

void main() {
  late List<MethodCall> haptics;

  Future<void> pumpReveal(
    WidgetTester tester, {
    required bool animations,
    bool reducedMotion = false,
    VoidCallback? onAction,
    RevealTone tone = RevealTone.danger,
  }) async {
    haptics = [];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') haptics.add(call);
        return null;
      },
    );
    final prefs = await testPrefs();
    await tester.pumpWidget(
      ImpostorScope(
        palette: ImpostorPalette.aurora_,
        animations: animations,
        prefs: prefs,
        setThemeId: (_) {},
        setAnimations: (_) {},
        updater: FakeUpdater(),
        updateController: UpdateController(FakeUpdater()),
        feedback: FakeFeedback(),
        child: MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: reducedMotion),
            child: Scaffold(
              body: RoleReveal(
                suspect: Suspect.cubi,
                name: 'Nacho',
                headline: '¡Era el impostor!',
                tone: tone,
                details: const ['Le queda una última chance'],
                actionLabel: 'Continuar',
                onAction: onAction ?? () {},
              ),
            ),
          ),
        ),
      ),
    );
  }

  Color background(WidgetTester tester) => tester
      .widget<ColoredBox>(find.byKey(const ValueKey('role-reveal')))
      .color;

  testWidgets('con animaciones hay suspenso y después se revela', (
    tester,
  ) async {
    var continued = 0;
    await pumpReveal(tester, animations: true, onAction: () => continued++);
    final semantics = tester.ensureSemantics();

    expect(find.text('Nacho…'), findsOneWidget);
    expect(find.text('¡Era el impostor!'), findsNothing);
    expect(find.text('Le queda una última chance'), findsNothing);
    expect(find.text('Continuar'), findsNothing);
    expect(find.bySemanticsLabel(RegExp('impostor|inocente')), findsNothing);
    expect(background(tester), ImpostorPalette.aurora_.background);
    final face = tester.widget<SuspectAvatar>(find.byType(SuspectAvatar));
    expect(face.expression, Expression.normal);
    await tester.pump(const Duration(milliseconds: 900));
    expect(find.text('¡Era el impostor!'), findsNothing);
    expect(haptics, isEmpty);

    await tester.pumpAndSettle();
    expect(find.text('¡Era el impostor!'), findsOneWidget);
    expect(find.text('Le queda una última chance'), findsOneWidget);
    expect(background(tester), ImpostorPalette.aurora_.danger);
    expect(haptics, hasLength(1));
    await tester.tap(find.text('Continuar'));
    expect(continued, 1);
    semantics.dispose();
  });

  testWidgets('un toque saltea el suspenso', (tester) async {
    await pumpReveal(tester, animations: true, tone: RevealTone.accent);
    await tester.tap(find.text('Nacho…'));
    await tester.pumpAndSettle();
    expect(background(tester), ImpostorPalette.aurora_.accent);
    expect(haptics, hasLength(1));
  });

  for (final (name, animations, reduced) in [
    ('animaciones apagadas', false, false),
    ('movimiento reducido', true, true),
  ]) {
    testWidgets('con $name se ve el final al instante y sin vibrar', (
      tester,
    ) async {
      await pumpReveal(tester, animations: animations, reducedMotion: reduced);
      expect(find.text('¡Era el impostor!'), findsOneWidget);
      expect(find.text('Continuar'), findsOneWidget);
      expect(haptics, isEmpty);
    });
  }
}
