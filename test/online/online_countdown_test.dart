import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/screens/online_common.dart';
import 'package:impostor_app/theme/palettes.dart';
import 'package:impostor_app/ui/scope.dart';
import 'package:impostor_app/update/update_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../screens/test_helpers.dart' as app;

void main() {
  testWidgets('online countdown ticks from deadline and expires', (
    tester,
  ) async {
    final prefs = await app.testPrefs();
    final updater = app.FakeUpdater();
    final updateController = UpdateController(updater);
    addTearDown(updateController.dispose);
    var now = 1000000;
    var expired = 0;
    await tester.pumpWidget(
      ImpostorScope(
        palette: ImpostorPalette.aurora_,
        animations: false,
        prefs: prefs,
        setThemeId: (_) {},
        setAnimations: (_) {},
        updater: updater,
        updateController: updateController,
        feedback: app.FakeFeedback(),
        child: MaterialApp(
          home: Scaffold(
            body: OnlineVoteCountdown(
              deadlineMs: 1000000 + 90000,
              nowMs: () => now,
              onExpired: () => expired++,
            ),
          ),
        ),
      ),
    );
    expect(find.text('1:30'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('1:30')).style?.color,
      ImpostorPalette.aurora_.foreground,
    );
    now += 79000;
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('0:11'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('0:11')).style?.color,
      ImpostorPalette.aurora_.foreground,
    );
    now += 1000;
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('0:10'), findsOneWidget);
    expect(
      tester.widget<Text>(find.text('0:10')).style?.color,
      ImpostorPalette.aurora_.accent,
    );
    expect(expired, 0);
    now += 10000;
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('0:00'), findsOneWidget);
    expect(expired, 1);
  });
}
