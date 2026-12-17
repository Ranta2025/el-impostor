import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/characters/suspects.dart';
import 'package:impostor_app/content/catalog.dart';
import 'package:impostor_app/game/game.dart';

List<Player> _players(int n) => [
      for (var i = 0; i < n; i++)
        Player(name: 'P$i', suspect: Suspect.values[i % Suspect.values.length]),
    ];

GameSettings _settings({
  int players = 6,
  GameMode mode = GameMode.classic,
  int impostors = 1,
  bool hints = true,
  List<String> categories = const ['comida'],
}) =>
    GameSettings(
      players: _players(players),
      mode: mode,
      impostorCount: impostors,
      hintsOn: hints,
      categoryIds: categories,
    );

void main() {
  group('settings (S7)', () {
    test('max impostors keeps at least half the table as citizens, capped at 3', () {
      expect(maxImpostorsFor(3), 1);
      expect(maxImpostorsFor(4), 2);
      expect(maxImpostorsFor(7), 3);
      expect(maxImpostorsFor(20), 3);
    });

    test('impostor count is clamped to 1..max', () {
      expect(_settings(players: 3, impostors: 3).impostorCount, 1);
      expect(_settings(players: 8, impostors: 0).impostorCount, 1);
    });

    test('accepts 3 to 20 players and at least one category', () {
      expect(() => _settings(players: 2), throwsArgumentError);
      expect(() => _settings(players: 21), throwsArgumentError);
      expect(() => _settings(categories: const []), throwsArgumentError);
      expect(_settings(players: 20).players.length, 20);
      expect(_settings().rounds, 5);
    });
  });

  group('dealing', () {
    test('classic with hints: impostors get the hint, citizens the word', () {
      final game = Game(_settings(players: 6, impostors: 2), random: Random(1));
      final round = game.startRound();
      expect(round.impostors.length, 2);
      for (var i = 0; i < 6; i++) {
        final card = round.cardFor(i);
        if (round.impostors.contains(i)) {
          expect(card.isImpostor, isTrue);
          expect(card.showsImpostorLabel, isTrue);
          expect(card.text, round.word.hint);
          expect(normalizeWord(card.text!), isNot(contains(normalizeWord(round.word.word))));
        } else {
          expect(card.isImpostor, isFalse);
          expect(card.text, round.word.word);
        }
        expect(card.categoryName, 'Comida');
      }
    });

    test('classic without hints: the impostor gets no word', () {
      final round = Game(_settings(hints: false), random: Random(2)).startRound();
      final i = round.impostors.single;
      expect(round.cardFor(i).text, isNull);
      expect(round.cardFor(i).showsImpostorLabel, isTrue);
    });

    test('incognito: the impostor gets a different word of the same category and no label', () {
      final round = Game(_settings(mode: GameMode.incognito), random: Random(3)).startRound();
      final card = round.cardFor(round.impostors.single);
      expect(card.isImpostor, isTrue);
      expect(card.showsImpostorLabel, isFalse);
      expect(card.text, isNot(round.word.word));
      final comida = Catalog.byIds(['comida']).single.words.map((w) => w.word);
      expect(comida, contains(card.text));
    });

    test('chaos: impostor count varies per round within 1..max', () {
      final counts = <int>{};
      for (var seed = 0; seed < 30; seed++) {
        final round = Game(_settings(players: 10, mode: GameMode.chaos), random: Random(seed)).startRound();
        expect(round.impostors.length, inInclusiveRange(1, 3));
        counts.add(round.impostors.length);
      }
      expect(counts.length, greaterThan(1));
    });

    test('speaking order is a shuffled permutation of all players', () {
      final round = Game(_settings(players: 8), random: Random(4)).startRound();
      expect(round.speakingOrder.toSet(), {for (var i = 0; i < 8; i++) i});
      expect(round.speakingOrder.length, 8);
    });
  });

  group('words', () {
    test('no word repeats within a game and recent words are avoided', () {
      final comida = Catalog.byIds(['comida']).single.words;
      final recent = comida.take(comida.length - 5).map((w) => normalizeWord(w.word)).toList();
      final game = Game(_settings(), random: Random(5), recentWords: recent);
      final seen = <String>{};
      for (var r = 0; r < 5; r++) {
        final round = game.startRound();
        expect(seen.add(round.word.word), isTrue);
        expect(recent, isNot(contains(normalizeWord(round.word.word))));
        game.resolve(accused: round.impostors.first, escapeGuessed: false);
      }
      expect(game.usedWords.length, 5);
    });

    test('when every word is recent it still deals a word', () {
      final all = Catalog.byIds(['comida']).single.words.map((w) => normalizeWord(w.word)).toList();
      final round = Game(_settings(), random: Random(6), recentWords: all).startRound();
      expect(round.word.word, isNotEmpty);
    });
  });

  group('scoring (S7)', () {
    test('citizens win when they catch the impostor and the escape guess fails', () {
      final game = Game(_settings(players: 4), random: Random(7));
      final round = game.startRound();
      final imp = round.impostors.single;
      final result = game.resolve(accused: imp, escapeGuessed: false);
      expect(result.citizensWin, isTrue);
      expect(result.accusedWasImpostor, isTrue);
      for (var i = 0; i < 4; i++) {
        expect(game.scores[i], i == imp ? 0 : 1);
      }
    });

    test('a correct escape guess gives the round to the impostor', () {
      final game = Game(_settings(players: 4), random: Random(8));
      final imp = game.startRound().impostors.single;
      final result = game.resolve(accused: imp, escapeGuessed: true);
      expect(result.citizensWin, isFalse);
      expect(game.scores[imp], 1);
      expect(game.scores.values.reduce((a, b) => a + b), 1);
    });

    test('accusing a citizen gives the round to the impostors and reveals them', () {
      final game = Game(_settings(players: 5), random: Random(9));
      final round = game.startRound();
      final citizen = List.generate(5, (i) => i).firstWhere((i) => !round.impostors.contains(i));
      final result = game.resolve(accused: citizen, escapeGuessed: false);
      expect(result.citizensWin, isFalse);
      expect(result.accusedWasImpostor, isFalse);
      expect(result.impostors, round.impostors);
      expect(game.scores[round.impostors.single], 1);
      expect(game.scores[citizen], 0);
    });

    test('the game ends after the configured rounds', () {
      final game = Game(_settings(), random: Random(10));
      for (var r = 1; r <= 5; r++) {
        expect(game.isOver, isFalse);
        final round = game.startRound();
        expect(round.number, r);
        game.resolve(accused: round.impostors.first, escapeGuessed: false);
      }
      expect(game.isOver, isTrue);
      expect(game.startRound, throwsStateError);
    });

    test('a round must be resolved before the next one starts', () {
      final game = Game(_settings(), random: Random(11));
      game.startRound();
      expect(game.startRound, throwsStateError);
    });
  });
}
