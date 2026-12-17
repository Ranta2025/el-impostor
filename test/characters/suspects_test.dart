import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/characters/suspects.dart';

void main() {
  test('the cast is the six Sospechosos with five expressions (S5)', () {
    expect(Suspect.values.map((s) => s.displayName).toList(), [
      'Bolo',
      'Cubi',
      'Gota',
      'Tubi',
      'Fanti',
      'Michi',
    ]);
    expect(Expression.values.map((e) => e.name).toList(), [
      'normal',
      'closed',
      'suspicion',
      'impostor',
      'happy',
    ]);
    expect(Suspect.values.map((s) => s.color).toSet().length, 6);
  });

  testWidgets('every character paints every expression at the requested size', (
    tester,
  ) async {
    for (final s in Suspect.values) {
      for (final e in Expression.values) {
        await tester.pumpWidget(
          Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SuspectAvatar(suspect: s, expression: e, size: 64),
            ),
          ),
        );
        expect(tester.takeException(), isNull, reason: '${s.name}/${e.name}');
        expect(tester.getSize(find.byType(SuspectAvatar)), const Size(64, 64));
      }
    }
  });
}
