import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/theme/palettes.dart';
import 'package:impostor_app/ui/aurora_background.dart';
import 'package:impostor_app/ui/scope.dart';
import 'package:impostor_app/update/update_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../screens/test_helpers.dart' as app;

class _Probe extends StatelessWidget {
  const _Probe(this.builds);

  final List<int> builds;

  @override
  Widget build(BuildContext context) {
    builds.add(1);
    return const SizedBox.expand();
  }
}

Future<Widget Function({bool animations, bool tickers})> _builder(
  List<int> builds,
) async {
  final prefs = await app.testPrefs();
  final updater = app.FakeUpdater();
  final updateController = UpdateController(updater);
  addTearDown(updateController.dispose);
  final child = _Probe(builds);
  return ({bool animations = true, bool tickers = true}) => ImpostorScope(
    palette: ImpostorPalette.aurora_,
    animations: animations,
    prefs: prefs,
    setThemeId: (_) {},
    setAnimations: (_) {},
    updater: updater,
    updateController: updateController,
    feedback: app.FakeFeedback(),
    child: MaterialApp(
      home: TickerMode(
        enabled: tickers,
        child: AuroraBackground(child: child),
      ),
    ),
  );
}

double _progress(WidgetTester tester) {
  final paint = tester.widget<CustomPaint>(
    find.descendant(
      of: find.byType(AuroraBackground),
      matching: find.byType(CustomPaint),
    ),
  );
  // The painter is private; only its drift position is read here.
  return ((paint.painter as dynamic).progress.value as num).toDouble();
}

void main() {
  testWidgets('drifts at most 10 times per second without rebuilding (F21)', (
    tester,
  ) async {
    final builds = <int>[];
    final build = await _builder(builds);
    await tester.pumpWidget(build());
    var repaints = 0;
    var last = _progress(tester);
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      // No frame is requested between ticks.
      expect(tester.binding.hasScheduledFrame, isFalse);
      final current = _progress(tester);
      if (current != last) repaints++;
      last = current;
    }
    expect(repaints, inInclusiveRange(1, 10));
    expect(builds, hasLength(1));
    expect(_progress(tester), closeTo(1 / 14, 0.01));
  });

  testWidgets('stops in background and with tickers off (F21)', (tester) async {
    final build = await _builder([]);
    await tester.pumpWidget(build());
    await tester.pump(const Duration(seconds: 1));

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    var frozen = _progress(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(_progress(tester), frozen);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));
    expect(_progress(tester), greaterThan(frozen));

    await tester.pumpWidget(build(tickers: false));
    frozen = _progress(tester);
    await tester.pump(const Duration(seconds: 3));
    expect(_progress(tester), frozen);
    await tester.pumpWidget(build());
    await tester.pump(const Duration(seconds: 1));
    expect(_progress(tester), greaterThan(frozen));
  });

  testWidgets('stays still with animations off (F21)', (tester) async {
    final build = await _builder([]);
    await tester.pumpWidget(build(animations: false));
    await tester.pump(const Duration(seconds: 2));
    expect(_progress(tester), 0);
    expect(tester.binding.hasScheduledFrame, isFalse);
  });
}
