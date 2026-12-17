// Renders the launcher icon layers. Run with:
//   flutter test tool/icon/render_icon_test.dart --update-goldens
// then tool/icon/install_icon.sh copies them into android/app/src/main/res.
import 'dart:math' as math;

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
          _glow(const Alignment(-0.9, -0.9), _p.aurora[0], 900),
          _glow(const Alignment(1, 1), _p.aurora[1], 900),
          _glow(const Alignment(1, -1), _p.aurora[2], 520),
        ],
      ),
    );

Widget _glow(Alignment at, Color color, double diameter) => Align(
      alignment: at,
      child: Container(
        width: diameter,
        height: diameter,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color.withValues(alpha: 0.9), color.withValues(alpha: 0)]),
        ),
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
                      gradient: LinearGradient(colors: [_p.aurora[0], _p.aurora[1]]),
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
                      gradient: SweepGradient(
                        colors: [..._p.aurora, _p.aurora.first],
                        transform: const GradientRotation(math.pi / 5),
                      ),
                      boxShadow: const [
                        BoxShadow(color: Color(0x66000000), blurRadius: 40, offset: Offset(0, 20)),
                      ],
                    ),
                    child: Container(
                      decoration: BoxDecoration(
                        color: _p.card,
                        borderRadius: BorderRadius.circular(38),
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
  await expectLater(find.byType(RepaintBoundary).first, matchesGoldenFile('out/$name.png'));
}

void main() {
  testWidgets('background layer', (t) => _render(t, _background(), 'background'));
  testWidgets('foreground layer', (t) => _render(t, _foreground(), 'foreground'));
  testWidgets('full icon', (t) => _render(t, Stack(children: [_background(), _foreground()]), 'full'));
}
