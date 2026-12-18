// Renders the launcher icon layers. Run with:
//   flutter test tool/icon/render_icon_test.dart --update-goldens
// then tool/icon/install_icon.sh copies them into android/app/src/main/res.
import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/characters/suspects.dart';
import 'package:impostor_app/theme/palettes.dart';
import 'package:material_ui/material_ui.dart';

const _size = 1024.0;
final _p = ImpostorPalette.aurora_;

Widget _background() => Container(
  width: _size,
  height: _size,
  color: _p.background,
  child: Stack(
    children: [
      // Solid poster shapes: a violet disc top-right and an accent ring
      // bottom-left, clipped by the canvas like a printed poster.
      Positioned(
        right: -180,
        top: -180,
        width: 520,
        height: 520,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: _p.aurora[0].withValues(alpha: 0.55),
          ),
        ),
      ),
      Positioned(
        left: -110,
        bottom: -110,
        width: 340,
        height: 340,
        child: DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: _p.accent.withValues(alpha: 0.5),
              width: 10,
            ),
          ),
        ),
      ),
    ],
  ),
);

/// Two stacked cards inside the 66% adaptive-icon safe zone.
Widget _foreground() => SizedBox(
  width: _size,
  height: _size,
  child: Center(
    child: SizedBox(
      width: 600,
      height: 600,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.translate(
            offset: const Offset(-70, 10),
            child: Transform.rotate(
              angle: -0.26,
              child: Container(
                width: 300,
                height: 400,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(44),
                  color: _p.aurora[0],
                  border: Border.all(color: _p.cardInk, width: 10),
                ),
              ),
            ),
          ),
          Transform.translate(
            offset: const Offset(40, 0),
            child: Transform.rotate(
              angle: 0.14,
              child: Container(
                width: 330,
                height: 440,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(48),
                  color: _p.cardInk,
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x80000000),
                      blurRadius: 0,
                      offset: Offset(0, 18),
                    ),
                  ],
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: _p.card,
                    borderRadius: BorderRadius.circular(38),
                    border: Border.all(color: _p.cardInk, width: 3),
                  ),
                  child: const Center(
                    child: SuspectAvatar(
                      suspect: Suspect.bolo,
                      expression: Expression.impostor,
                      size: 270,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  ),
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
  testWidgets(
    'background layer',
    (t) => _render(t, _background(), 'background'),
  );
  testWidgets(
    'foreground layer',
    (t) => _render(t, _foreground(), 'foreground'),
  );
  testWidgets(
    'full icon',
    (t) => _render(t, Stack(children: [_background(), _foreground()]), 'full'),
  );
}
