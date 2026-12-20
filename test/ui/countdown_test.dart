import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/theme/palettes.dart';
import 'package:impostor_app/ui/countdown.dart';
import 'package:impostor_app/ui/scope.dart';
import 'package:impostor_app/update/update_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../screens/test_helpers.dart';

Future<void> _pumpCountdown(
  WidgetTester tester, {
  required bool animations,
  required VoidCallback onTimeout,
}) async {
  final prefs = await testPrefs({'animations': animations});
  final updater = FakeUpdater();
  final controller = UpdateController(updater);
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    ImpostorScope(
      palette: ImpostorPalette.aurora_,
      animations: animations,
      prefs: prefs,
      setThemeId: (_) {},
      setAnimations: (_) {},
      updater: updater,
      updateController: controller,
      feedback: FakeFeedback(),
      child: MaterialApp(
        home: Scaffold(
          backgroundColor: ImpostorPalette.aurora_.background,
          body: Center(child: VoteCountdown(onTimeout: onTimeout)),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets(
    'cuenta de 1:30 a 0:00, resalta los últimos 10 s y vibra cada segundo con animaciones (S31)',
    (tester) async {
      final haptics = <MethodCall>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'HapticFeedback.vibrate') haptics.add(call);
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      var timeouts = 0;
      await _pumpCountdown(
        tester,
        animations: true,
        onTimeout: () => timeouts++,
      );

      final p = ImpostorPalette.aurora_;
      expect(find.text('1:30'), findsOneWidget);
      expect(tester.widget<Text>(find.text('1:30')).style!.color, p.foreground);
      for (var i = 0; i < 79; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text('0:11'), findsOneWidget);
      expect(haptics, isEmpty);

      await tester.pump(const Duration(seconds: 1));
      expect(find.text('0:10'), findsOneWidget);
      expect(tester.widget<Text>(find.text('0:10')).style!.color, p.accent);
      expect(haptics, hasLength(1));

      for (var i = 0; i < 9; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.text('0:01'), findsOneWidget);
      expect(haptics, hasLength(10));
      expect(timeouts, 0);

      await tester.pump(const Duration(seconds: 1));
      expect(find.text('0:00'), findsOneWidget);
      expect(timeouts, 1);
      expect(haptics, hasLength(10));

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
      expect(timeouts, 1);
    },
  );

  testWidgets('sin animaciones la cuenta no vibra (S31)', (tester) async {
    final haptics = <MethodCall>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'HapticFeedback.vibrate') haptics.add(call);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    var timeouts = 0;
    await _pumpCountdown(
      tester,
      animations: false,
      onTimeout: () => timeouts++,
    );
    for (var i = 0; i < 90; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(timeouts, 1);
    expect(haptics, isEmpty);
    expect(find.text('0:00'), findsOneWidget);
  });

  testWidgets('salir de la pantalla cancela la cuenta regresiva (S31)', (
    tester,
  ) async {
    var timeouts = 0;
    await _pumpCountdown(
      tester,
      animations: false,
      onTimeout: () => timeouts++,
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(find.text('1:25'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(timeouts, 0);
    expect(tester.takeException(), isNull);
  });
}
