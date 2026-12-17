import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/painting.dart';
import 'package:impostor_app/theme/palettes.dart';

void main() {
  group('built-in themes (S4)', () {
    test('ships the five aurora themes plus the A, B and C palettes', () {
      expect(ImpostorPalette.all.map((p) => p.id).toList(), [
        'aurora',
        'chicle',
        'lima',
        'sunset',
        'noche',
        'medianoche',
        'confeti',
        'mazo',
      ]);
      expect(ImpostorPalette.all.map((p) => p.name).toSet().length, 8);
    });

    test('aurora is the default and unknown ids fall back to it', () {
      expect(ImpostorPalette.defaultPalette.id, 'aurora');
      expect(ImpostorPalette.byId('nope').id, 'aurora');
      expect(ImpostorPalette.byId('mazo').name, 'Mazo');
    });

    for (final p in ImpostorPalette.all) {
      test('${p.name} passes WCAG AA for its text pairs', () {
        expect(
          contrastRatio(p.foreground, p.background),
          greaterThanOrEqualTo(4.5),
          reason: 'body text on background',
        );
        expect(
          contrastRatio(p.onAccent, p.accent),
          greaterThanOrEqualTo(4.5),
          reason: 'button label on accent',
        );
        expect(
          contrastRatio(p.cardInk, p.card),
          greaterThanOrEqualTo(4.5),
          reason: 'card text on card face',
        );
        expect(
          contrastRatio(p.accent, p.background),
          greaterThanOrEqualTo(3.0),
          reason: 'large accent titles on background',
        );
      });
    }
  });

  test('contrastRatio matches known WCAG values', () {
    expect(
      contrastRatio(const Color(0xFF000000), const Color(0xFFFFFFFF)),
      closeTo(21, 0.01),
    );
    expect(
      contrastRatio(const Color(0xFF777777), const Color(0xFFFFFFFF)),
      closeTo(4.48, 0.02),
    );
  });
}
