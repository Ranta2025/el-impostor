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
  int rounds = defaultRounds,
}) => GameSettings(
  players: _players(players),
  mode: mode,
  impostorCount: impostors,
  hintsOn: hints,
  categoryIds: categories,
  rounds: rounds,
);

/// Votes out every impostor of the current round and fails the last guess.
RoundResult _catchAll(Game game) {
  RoundResult? result;
  for (final i in game.current!.impostors) {
    game.eliminate(i);
    result = game.finishEscape(guessed: false);
  }
  return result!;
}

void main() {
  group('settings (S7)', () {
    test(
      'impostors always start outnumbered by citizens, capped at 3 (S10)',
      () {
        expect(maxImpostorsFor(3), 1);
        expect(maxImpostorsFor(4), 1);
        expect(maxImpostorsFor(5), 2);
        expect(maxImpostorsFor(6), 2);
        expect(maxImpostorsFor(7), 3);
        expect(maxImpostorsFor(20), 3);
        for (var n = minPlayers; n <= maxPlayers; n++) {
          expect(
            maxImpostorsFor(n),
            lessThan(n - maxImpostorsFor(n)),
            reason: '$n players',
          );
        }
      },
    );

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

    test('Dibujo needs at least 4 players; other modes keep 3 (S24)', () {
      expect(
        () => _settings(players: 3, mode: GameMode.drawing),
        throwsArgumentError,
      );
      expect(_settings(players: 4, mode: GameMode.drawing).players.length, 4);
      for (final mode in [
        GameMode.classic,
        GameMode.incognito,
        GameMode.chaos,
      ]) {
        expect(
          _settings(players: 3, mode: mode).players.length,
          3,
          reason: mode.label,
        );
      }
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
          expect(
            normalizeWord(card.text!),
            isNot(contains(normalizeWord(round.word.word))),
          );
        } else {
          expect(card.isImpostor, isFalse);
          expect(card.text, round.word.word);
        }
        expect(card.categoryName, 'Comida');
      }
    });

    test('classic without hints: the impostor gets no word', () {
      final round = Game(
        _settings(hints: false),
        random: Random(2),
      ).startRound();
      final i = round.impostors.single;
      expect(round.cardFor(i).text, isNull);
      expect(round.cardFor(i).showsImpostorLabel, isTrue);
    });

    test('Dibujo: citizens get the word; the impostor only the category and optional hint (S24)', () {
      final withHint = Game(
        _settings(players: 4, mode: GameMode.drawing),
        random: Random(21),
      ).startRound();
      for (var i = 0; i < 4; i++) {
        final card = withHint.cardFor(i);
        expect(card.categoryName, 'Comida');
        if (withHint.impostors.contains(i)) {
          expect(card.isImpostor, isTrue);
          expect(card.showsImpostorLabel, isTrue);
          expect(card.text, withHint.word.hint);
          expect(
            normalizeWord(card.text!),
            isNot(contains(normalizeWord(withHint.word.word))),
          );
        } else {
          expect(card.isImpostor, isFalse);
          expect(card.text, withHint.word.word);
        }
      }

      final noHint = Game(
        _settings(players: 4, mode: GameMode.drawing, hints: false),
        random: Random(22),
      ).startRound();
      final card = noHint.cardFor(noHint.impostors.single);
      expect(card.isImpostor, isTrue);
      expect(card.showsImpostorLabel, isTrue);
      expect(card.text, isNull);
      expect(card.categoryName, 'Comida');
    });

    test('incognito: the impostor gets a different word of the same category and no label', () {
      final round = Game(
        _settings(mode: GameMode.incognito),
        random: Random(3),
      ).startRound();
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
        final round = Game(
          _settings(players: 10, mode: GameMode.chaos),
          random: Random(seed),
        ).startRound();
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
      final recent = comida
          .take(comida.length - 5)
          .map((w) => normalizeWord(w.word))
          .toList();
      final game = Game(_settings(), random: Random(5), recentWords: recent);
      final seen = <String>{};
      for (var r = 0; r < 5; r++) {
        final round = game.startRound();
        expect(seen.add(round.word.word), isTrue);
        expect(recent, isNot(contains(normalizeWord(round.word.word))));
        _catchAll(game);
      }
      expect(game.usedWords.length, 5);
    });

    test('when every word is recent it still deals a word', () {
      final all = Catalog.byIds(['comida']).single.words
          .map((w) => normalizeWord(w.word))
          .toList();
      final round = Game(
        _settings(),
        random: Random(6),
        recentWords: all,
      ).startRound();
      expect(round.word.word, isNotEmpty);
    });
  });

  group('elimination (S10)', () {
    test('voting out a citizen keeps the same word while impostors are outnumbered', () {
      final game = Game(_settings(players: 6), random: Random(7));
      final round = game.startRound();
      final citizen = List.generate(
        6,
        (i) => i,
      ).firstWhere((i) => !round.impostors.contains(i));
      expect(game.eliminate(citizen), VoteOutcome.continues);
      expect(round.result, isNull);
      expect(round.eliminated, [citizen]);
      expect(round.activeOrder, isNot(contains(citizen)));
      expect(round.activeOrder.length, 5);
      expect(game.scores.values.every((s) => s == 0), isTrue);
    });

    test('impostors win as soon as they reach parity with the citizens', () {
      final game = Game(_settings(players: 4), random: Random(8));
      final round = game.startRound();
      final imp = round.impostors.single;
      final citizens = [
        for (var i = 0; i < 4; i++)
          if (i != imp) i,
      ];
      expect(game.eliminate(citizens[0]), VoteOutcome.continues);
      expect(game.eliminate(citizens[1]), VoteOutcome.impostorsWin);
      final result = round.result!;
      expect(result.citizensWin, isFalse);
      expect(result.escapeGuessed, isFalse);
      expect(result.eliminated, citizens.take(2).toList());
      for (var i = 0; i < 4; i++) {
        expect(game.scores[i], i == imp ? 1 : 0, reason: 'P$i');
      }
    });

    test('every caught impostor gets a last chance; a miss keeps the round going (L11)', () {
      final game = Game(_settings(players: 6, impostors: 2), random: Random(9));
      final round = game.startRound();
      final imps = round.impostors.toList();
      expect(game.eliminate(imps[0]), VoteOutcome.impostorCaught);
      expect(() => game.eliminate(imps[1]), throwsStateError);
      expect(game.finishEscape(guessed: false), isNull);
      expect(round.result, isNull);
      expect(game.eliminate(imps[1]), VoteOutcome.impostorCaught);
      expect(game.finishEscape(guessed: false)!.citizensWin, isTrue);
    });

    test('the first caught impostor guessing the word wins for every impostor (L11)', () {
      final game = Game(
        _settings(players: 6, impostors: 2),
        random: Random(15),
      );
      final round = game.startRound();
      final imps = round.impostors.toList();
      game.eliminate(imps[0]);
      final result = game.finishEscape(guessed: true)!;
      expect(result.citizensWin, isFalse);
      expect(result.escapeGuessed, isTrue);
      expect(result.eliminated, [imps[0]]);
      for (var i = 0; i < 6; i++) {
        expect(
          game.scores[i],
          round.impostors.contains(i) ? 1 : 0,
          reason: 'P$i',
        );
      }
    });

    test('citizens win when every impostor is out and the last guess fails; the whole team scores', () {
      final game = Game(
        _settings(players: 6, impostors: 2),
        random: Random(10),
      );
      final round = game.startRound();
      final citizen = List.generate(
        6,
        (i) => i,
      ).firstWhere((i) => !round.impostors.contains(i));
      game.eliminate(citizen);
      final result = _catchAll(game);
      expect(result.citizensWin, isTrue);
      for (var i = 0; i < 6; i++) {
        expect(
          game.scores[i],
          round.impostors.contains(i) ? 0 : 1,
          reason: 'P$i',
        );
      }
    });

    test('a correct last guess gives the round to every impostor', () {
      final game = Game(
        _settings(players: 6, impostors: 2),
        random: Random(11),
      );
      final round = game.startRound();
      final imps = round.impostors.toList();
      game.eliminate(imps[0]);
      expect(game.finishEscape(guessed: false), isNull);
      game.eliminate(imps[1]);
      final result = game.finishEscape(guessed: true)!;
      expect(result.citizensWin, isFalse);
      expect(result.escapeGuessed, isTrue);
      for (var i = 0; i < 6; i++) {
        expect(
          game.scores[i],
          round.impostors.contains(i) ? 1 : 0,
          reason: 'P$i',
        );
      }
    });

    test('invalid votes are rejected without changing the round', () {
      final game = Game(_settings(players: 6), random: Random(12));
      final round = game.startRound();
      final citizen = List.generate(
        6,
        (i) => i,
      ).firstWhere((i) => !round.impostors.contains(i));
      game.eliminate(citizen);
      expect(() => game.eliminate(citizen), throwsStateError);
      expect(() => game.finishEscape(guessed: false), throwsStateError);
      expect(round.eliminated, [citizen]);
      game.eliminate(round.impostors.single);
      expect(() => game.eliminate(citizen), throwsStateError);
      expect(game.startRound, throwsStateError);
      game.finishEscape(guessed: false);
      expect(() => game.finishEscape(guessed: false), throwsStateError);
    });

    test('the game ends after the configured rounds', () {
      final game = Game(_settings(), random: Random(13));
      for (var r = 1; r <= 5; r++) {
        expect(game.isOver, isFalse);
        expect(game.startRound().number, r);
        _catchAll(game);
      }
      expect(game.isOver, isTrue);
      expect(game.startRound, throwsStateError);
    });
  });

  group('draw (S12)', () {
    test('nobody is impostor three rounds in a row, but twice in a row is still possible', () {
      var twiceInARow = 0;
      final everImpostor = <int>{};
      for (var seed = 0; seed < 300; seed++) {
        final game = Game(
          _settings(players: 3, rounds: 8),
          random: Random(seed),
        );
        final history = <Set<int>>[];
        for (var r = 0; r < 8; r++) {
          history.add(game.startRound().impostors);
          _catchAll(game);
        }
        for (var r = 2; r < history.length; r++) {
          final streak = history[r]
              .intersection(history[r - 1])
              .intersection(history[r - 2]);
          expect(streak, isEmpty, reason: 'seed $seed round ${r + 1}');
        }
        for (var r = 1; r < history.length; r++) {
          if (history[r].intersection(history[r - 1]).isNotEmpty) twiceInARow++;
        }
        everImpostor.addAll(history.expand((s) => s));
      }
      expect(twiceInARow, greaterThan(0));
      expect(everImpostor, {0, 1, 2});
    });

    test('the rule also holds in Caos with several impostors', () {
      for (var seed = 0; seed < 100; seed++) {
        final game = Game(
          _settings(players: 7, mode: GameMode.chaos, rounds: 8),
          random: Random(seed),
        );
        final history = <Set<int>>[];
        for (var r = 0; r < 8; r++) {
          history.add(game.startRound().impostors);
          _catchAll(game);
        }
        for (var r = 2; r < history.length; r++) {
          expect(
            history[r]
                .intersection(history[r - 1])
                .intersection(history[r - 2]),
            isEmpty,
          );
        }
      }
    });

    test('every player can be the first to speak, impostors included', () {
      final firstWasImpostor = <bool>{};
      for (var seed = 0; seed < 60; seed++) {
        final round = Game(
          _settings(players: 4),
          random: Random(seed),
        ).startRound();
        firstWasImpostor.add(
          round.impostors.contains(round.speakingOrder.first),
        );
      }
      expect(firstWasImpostor, {true, false});
    });

    test('a round must be resolved before the next one starts', () {
      final game = Game(_settings(), random: Random(14));
      game.startRound();
      expect(game.startRound, throwsStateError);
    });
  });
}
