import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/characters/online_suspects.dart';
import 'package:impostor_app/characters/suspects.dart';

// The same cases as web/test/redesign.test.tsx, so both clients agree.
void main() {
  test('derives the character from the numeric player id', () {
    expect(
      [
        for (final id in ['p1', 'p2', 'p6', 'p7']) suspectFor(id, 3),
      ],
      [Suspect.bolo, Suspect.cubi, Suspect.michi, Suspect.bolo],
    );
  });

  test('falls back to the roster position for unknown ids', () {
    expect(suspectFor('abc', 2), Suspect.values[2]);
    expect(suspectFor('p0', 8), Suspect.values[2]);
    expect(suspectFor('abc', -1), Suspect.bolo);
    expect(suspectFor('abc'), Suspect.bolo);
  });
}
