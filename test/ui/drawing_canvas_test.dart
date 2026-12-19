import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/app.dart';
import 'package:impostor_app/theme/palettes.dart';
import 'package:impostor_app/ui/drawing_canvas.dart';
import 'package:impostor_app/update/update_controller.dart';
import 'package:material_ui/material_ui.dart';

import '../screens/test_helpers.dart';

void main() {
  testWidgets(
    'strokes are stored relative to the square canvas so smaller copies show the whole drawing (S24)',
    (tester) async {
      final prefs = await testPrefs();
      List<Offset>? captured;
      final updater = FakeUpdater();
      final controller = UpdateController(updater);
      addTearDown(controller.dispose);
      await tester.pumpWidget(
        ImpostorScope(
          palette: ImpostorPalette.aurora_,
          animations: false,
          prefs: prefs,
          setThemeId: (_) {},
          setAnimations: (_) {},
          updater: updater,
          updateController: controller,
          feedback: FakeFeedback(),
          child: MaterialApp(
            home: Scaffold(
              body: SizedBox(
                width: 300,
                height: 500,
                child: DrawingCanvas(
                  strokes: const [],
                  onStrokeComplete: (points) => captured = points,
                ),
              ),
            ),
          ),
        ),
      );
      final box = tester.getRect(find.byType(CustomPaint).last);
      expect(box.width, closeTo(box.height, 0.01));
      final gesture = await tester.startGesture(
        box.topLeft + const Offset(1, 1),
      );
      await gesture.moveTo(box.center);
      await gesture.moveTo(box.bottomRight - const Offset(1, 1));
      await gesture.up();
      await tester.pump();

      expect(captured, isNotNull);
      for (final point in captured!) {
        expect(point.dx, inInclusiveRange(0, 1));
        expect(point.dy, inInclusiveRange(0, 1));
      }
      expect(captured!.last.dx, greaterThan(0.95));
      expect(captured!.last.dy, greaterThan(0.95));
    },
  );
}
