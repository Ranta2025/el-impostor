import 'suspects.dart';

final RegExp _playerId = RegExp(r'^p([1-9]\d*)$');

/// The character of an online player (S1): `(n - 1) % 6` of the numeric id
/// `p<n>` over [Suspect.values], so every client agrees without a protocol
/// change. An unknown id falls back to the roster position. It must match
/// `web/src/suspects.ts`.
Suspect suspectFor(String playerId, [int rosterIndex = 0]) {
  final match = _playerId.firstMatch(playerId);
  final number = match == null ? null : int.tryParse(match.group(1)!);
  final index = number != null
      ? number - 1
      : (rosterIndex < 0 ? 0 : rosterIndex);
  return Suspect.values[index % Suspect.values.length];
}
