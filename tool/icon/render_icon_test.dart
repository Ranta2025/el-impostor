// Renders the launcher icon layers from the in-app brand mark. Run with:
//   flutter test tool/icon/render_icon_test.dart --update-goldens
// then tool/icon/install_icon.sh copies them into Android and the web.
import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/characters/suspects.dart';
import 'package:impostor_app/ui/app_mark.dart';
import 'package:material_ui/material_ui.dart';

const _size = 1024.0;

Widget _mark(AppMarkLayer layer, Rect viewport) => CustomPaint(
  size: const Size.square(_size),
  painter: AppMarkPainter(layer: layer, viewport: viewport),
);

Future<void> _render(WidgetTester tester, Widget child, String name) async {
  tester.view.physicalSize = const Size(_size, _size);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    Directionality(
      textDirection: TextDirection.ltr,
      child: RepaintBoundary(child: child),
    ),
  );
  await expectLater(
    find.byType(RepaintBoundary).first,
    matchesGoldenFile('out/$name.png'),
  );
}

void main() {
  for (final layer in [
    AppMarkLayer.background,
    AppMarkLayer.foreground,
    AppMarkLayer.monochrome,
  ]) {
    testWidgets(
      '${layer.name} layer',
      (t) => _render(t, _mark(layer, AppMarkPainter.canvasArea), layer.name),
    );
  }
  testWidgets(
    'rounded icon for old launchers and the browser',
    (t) => _render(
      t,
      ClipRRect(
        borderRadius: BorderRadius.circular(_size * .22),
        child: _mark(AppMarkLayer.full, AppMarkPainter.visibleArea),
      ),
      'full',
    ),
  );
  testWidgets(
    'maskable web icon keeps the mask inside the safe circle',
    (t) => _render(
      t,
      _mark(AppMarkLayer.full, const Rect.fromLTWH(13, 13, 82, 82)),
      'maskable',
    ),
  );
  testWidgets(
    'splash character',
    (t) => _render(
      t,
      const Center(
        child: SuspectAvatar(
          suspect: Suspect.bolo,
          expression: Expression.impostor,
          size: _size * .62,
        ),
      ),
      'splash',
    ),
  );
}
