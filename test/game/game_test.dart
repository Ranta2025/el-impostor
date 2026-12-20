import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/characters/suspects.dart';
import 'package:impostor_app/content/catalog.dart';
import 'package:impostor_app/content/questions.dart';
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
  bool mrWhite = false,
  bool bufon = false,
  bool contrarreloj = false,
  List<String> categories = const ['comida'],
  int rounds = defaultRounds,
}) => GameSettings(
  players: _players(players),
  mode: mode,
  impostorCount: impostors,
  hintsOn: hints,
  mrWhite: mrWhite,
  bufon: bufon,
  contrarreloj: contrarreloj,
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

/// Votes out every impostor in Preguntas, where there is no last chance.
RoundResult _catchAllQuestions(Game game) {
  final round = game.current!;
  for (final i in round.impostors.toList()) {
    game.eliminate(i);
  }
  return round.result!;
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

    test('Camaleón is the sixth mode, accepts 3 players with categories and needs a category of 16+ words (S32)', () {
      expect(GameMode.values[5], GameMode.camaleon);
      expect(GameMode.camaleon.label, 'Camaleón');
      expect(minPlayersFor(GameMode.camaleon), 3);
      final settings = GameSettings(
        players: _players(3),
        categoryIds: const ['comida'],
        mode: GameMode.camaleon,
      );
      expect(settings.mode, GameMode.camaleon);
      expect(
        () => _settings(mode: GameMode.camaleon, categories: const []),
        throwsArgumentError,
      );
      expect(
        () =>
            _settings(mode: GameMode.camaleon, categories: const ['no_existe']),
        throwsArgumentError,
      );
      expect(settings.contrarreloj, isFalse);
    });

    test('Contrarreloj is off by default and combines with every mode and role (S31)', () {
      expect(_settings().contrarreloj, isFalse);
      for (final mode in GameMode.values.where(
        (m) => m != GameMode.infiltrado,
      )) {
        final settings = _settings(
          players: 5,
          mode: mode,
          mrWhite: true,
          bufon: true,
          contrarreloj: true,
        );
        expect(settings.contrarreloj, isTrue, reason: mode.label);
      }
      expect(
        _settings(
          players: 5,
          mode: GameMode.infiltrado,
          contrarreloj: true,
        ).contrarreloj,
        isFalse,
      );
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
          expect(card.text, round.word!.hint);
          expect(
            normalizeWord(card.text!),
            isNot(contains(normalizeWord(round.word!.word))),
          );
        } else {
          expect(card.isImpostor, isFalse);
          expect(card.text, round.word!.word);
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
          expect(card.text, withHint.word!.hint);
          expect(
            normalizeWord(card.text!),
            isNot(contains(normalizeWord(withHint.word!.word))),
          );
        } else {
          expect(card.isImpostor, isFalse);
          expect(card.text, withHint.word!.word);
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
      expect(card.text, isNot(round.word!.word));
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
        expect(seen.add(round.word!.word), isTrue);
        expect(recent, isNot(contains(normalizeWord(round.word!.word))));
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
      expect(round.word!.word, isNotEmpty);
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

  group('optional roles (S25)', () {
    test(
      'Mr. White and Bufón need 5 players, and both combine with every mode',
      () {
        expect(() => _settings(players: 4, mrWhite: true), throwsArgumentError);
        expect(_settings(players: 5, mrWhite: true).players.length, 5);
        expect(() => _settings(players: 4, bufon: true), throwsArgumentError);
        expect(_settings(players: 5, bufon: true).players.length, 5);
        for (final mode in GameMode.values.where(
          (m) => m != GameMode.infiltrado,
        )) {
          final settings = _settings(
            players: 5,
            mode: mode,
            mrWhite: true,
            bufon: true,
          );
          expect(settings.mrWhite, isTrue, reason: mode.label);
          expect(settings.bufon, isTrue, reason: mode.label);
          final round = Game(settings, random: Random(30)).startRound();
          expect(round.mrWhite, isNotNull, reason: mode.label);
          expect(round.bufon, isNotNull, reason: mode.label);
        }
        final infiltrated = _settings(
          players: 5,
          mode: GameMode.infiltrado,
          mrWhite: true,
          bufon: true,
        );
        expect(infiltrated.mrWhite, isFalse);
        expect(infiltrated.bufon, isFalse);
      },
    );

    test('clamp keeps citizens (Bufón included) strictly more than impostors plus Mr. White', () {
      expect(maxImpostorsFor(5, mrWhite: true), 1);
      expect(maxImpostorsFor(7, mrWhite: true), 2);
      for (var n = minPlayersMrWhite; n <= maxPlayers; n++) {
        final settings = _settings(players: n, mrWhite: true, impostors: 3);
        final citizens = n - settings.impostorCount - 1;
        expect(
          citizens,
          greaterThan(settings.impostorCount + 1),
          reason: '$n players',
        );
      }
      for (var n = minPlayersMrWhite; n <= 12; n++) {
        expect(
          _settings(players: n, mrWhite: true).impostorCount,
          greaterThanOrEqualTo(1),
          reason:
              'Mr. White never leaves a game without impostors ($n players)',
        );
      }
      expect(
        _settings(players: 5, mrWhite: true, impostors: 3).impostorCount,
        1,
      );
      expect(_settings(players: 5, bufon: true, impostors: 3).impostorCount, 2);
    });

    test('deal: Mr. White gets nothing; Bufón gets the citizens word; seats are random and distinct', () {
      final mwSeats = <int>{};
      final bufonSeats = <int>{};
      for (var seed = 0; seed < 60; seed++) {
        final round = Game(
          _settings(players: 6, mrWhite: true, bufon: true),
          random: Random(seed),
        ).startRound();
        final mw = round.mrWhite;
        final bufon = round.bufon;
        expect(mw, isNotNull);
        expect(bufon, isNotNull);
        expect(mw, isNot(bufon));
        expect(round.impostors, isNot(contains(mw)));
        expect(round.impostors, isNot(contains(bufon)));
        mwSeats.add(mw!);
        bufonSeats.add(bufon!);
        final mwCard = round.cardFor(mw);
        expect(mwCard.isMrWhite, isTrue);
        expect(mwCard.isImpostor, isFalse);
        expect(mwCard.text, isNull);
        expect(mwCard.categoryName, isNull);
        final bufonCard = round.cardFor(bufon);
        expect(bufonCard.isBufon, isTrue);
        expect(bufonCard.isImpostor, isFalse);
        expect(bufonCard.text, round.word!.word);
        expect(bufonCard.categoryName, round.category!.name);
        for (var i = 0; i < 6; i++) {
          if (i == mw || i == bufon || round.impostors.contains(i)) continue;
          expect(round.cardFor(i).text, round.word!.word, reason: 'P$i');
        }
      }
      expect(mwSeats.length, greaterThan(1));
      expect(bufonSeats.length, greaterThan(1));
    });

    test('Dibujo: Mr. White sees no category either', () {
      final round = Game(
        _settings(players: 5, mode: GameMode.drawing, mrWhite: true),
        random: Random(21),
      ).startRound();
      final card = round.cardFor(round.mrWhite!);
      expect(card.isMrWhite, isTrue);
      expect(card.text, isNull);
      expect(card.categoryName, isNull);
    });

    test('Mr. White counts with impostors for parity', () {
      final game = Game(
        _settings(players: 5, mrWhite: true),
        random: Random(20),
      );
      final round = game.startRound();
      final imp = round.impostors.single;
      final mw = round.mrWhite!;
      final citizens = [
        for (var i = 0; i < 5; i++)
          if (i != imp && i != mw) i,
      ];
      expect(game.eliminate(citizens[0]), VoteOutcome.impostorsWin);
      final result = round.result!;
      expect(result.citizensWin, isFalse);
      expect(result.mrWhiteWon, isFalse);
      for (var i = 0; i < 5; i++) {
        expect(game.scores[i], i == imp || i == mw ? 1 : 0, reason: 'P$i');
      }
    });

    test('citizens only win when every impostor and Mr. White are out', () {
      final game = Game(
        _settings(players: 6, mrWhite: true),
        random: Random(23),
      );
      final round = game.startRound();
      final imp = round.impostors.single;
      final mw = round.mrWhite!;
      expect(game.eliminate(imp), VoteOutcome.impostorCaught);
      expect(game.finishEscape(guessed: false), isNull);
      expect(round.result, isNull);
      expect(game.eliminate(mw), VoteOutcome.mrWhiteCaught);
      final result = game.finishEscape(guessed: false)!;
      expect(result.citizensWin, isTrue);
      expect(result.mrWhiteWon, isFalse);
      for (var i = 0; i < 6; i++) {
        expect(game.scores[i], i != imp && i != mw ? 1 : 0, reason: 'P$i');
      }
    });

    test(
      'Mr. White caught: correct guess is a solo win worth +2 only for him',
      () {
        final game = Game(
          _settings(players: 6, mrWhite: true),
          random: Random(24),
        );
        final round = game.startRound();
        final mw = round.mrWhite!;
        expect(game.eliminate(mw), VoteOutcome.mrWhiteCaught);
        final result = game.finishEscape(guessed: true)!;
        expect(result.mrWhiteWon, isTrue);
        expect(result.citizensWin, isFalse);
        expect(result.gains, {mw: 2});
        for (var i = 0; i < 6; i++) {
          expect(game.scores[i], i == mw ? 2 : 0, reason: 'P$i');
        }
      },
    );

    test('Mr. White caught: a miss eliminates him and the round continues while impostors remain', () {
      final game = Game(
        _settings(players: 6, mrWhite: true),
        random: Random(25),
      );
      final round = game.startRound();
      final mw = round.mrWhite!;
      expect(game.eliminate(mw), VoteOutcome.mrWhiteCaught);
      expect(game.finishEscape(guessed: false), isNull);
      expect(round.result, isNull);
      expect(round.eliminated, [mw]);
      expect(game.scores.values.every((s) => s == 0), isTrue);
    });

    test('impostors win with a surviving Mr. White gives him +1 too', () {
      final game = Game(
        _settings(players: 6, mrWhite: true),
        random: Random(26),
      );
      final round = game.startRound();
      final imp = round.impostors.single;
      final mw = round.mrWhite!;
      game.eliminate(imp);
      final result = game.finishEscape(guessed: true)!;
      expect(result.citizensWin, isFalse);
      expect(result.mrWhiteWon, isFalse);
      for (var i = 0; i < 6; i++) {
        expect(game.scores[i], i == imp || i == mw ? 1 : 0, reason: 'P$i');
      }
    });

    test(
      'Mr. White eliminated earlier does not score when impostors later win',
      () {
        final game = Game(
          _settings(players: 6, mrWhite: true),
          random: Random(27),
        );
        final round = game.startRound();
        final mw = round.mrWhite!;
        final imp = round.impostors.single;
        game.eliminate(mw);
        expect(game.finishEscape(guessed: false), isNull);
        final citizens = [
          for (var i = 0; i < 6; i++)
            if (i != mw && i != imp) i,
        ];
        expect(game.eliminate(citizens[0]), VoteOutcome.continues);
        expect(game.eliminate(citizens[1]), VoteOutcome.continues);
        expect(game.eliminate(citizens[2]), VoteOutcome.impostorsWin);
        for (var i = 0; i < 6; i++) {
          expect(game.scores[i], i == imp ? 1 : 0, reason: 'P$i');
        }
      },
    );

    test('Bufón is a citizen for parity; voted out he wins alone with +3', () {
      final game = Game(_settings(players: 5, bufon: true), random: Random(28));
      final round = game.startRound();
      final bufon = round.bufon!;
      final imp = round.impostors.single;
      final others = [
        for (var i = 0; i < 5; i++)
          if (i != bufon && i != imp) i,
      ];
      expect(game.eliminate(others[0]), VoteOutcome.continues);
      expect(game.eliminate(others[1]), VoteOutcome.continues);
      expect(game.eliminate(others[2]), VoteOutcome.impostorsWin);
      expect(round.result!.citizensWin, isFalse);

      final solo = Game(_settings(players: 6, bufon: true), random: Random(29));
      final soloRound = solo.startRound();
      final soloBufon = soloRound.bufon!;
      expect(solo.eliminate(soloBufon), VoteOutcome.bufonWins);
      final result = soloRound.result!;
      expect(result.bufonWon, isTrue);
      expect(result.citizensWin, isFalse);
      expect(result.gains, {soloBufon: 3});
      for (var i = 0; i < 6; i++) {
        expect(solo.scores[i], i == soloBufon ? 3 : 0, reason: 'P$i');
      }
    });

    test('roles off keeps the old deal and outcomes unchanged', () {
      final round = Game(
        _settings(players: 6),
        random: Random(30),
      ).startRound();
      expect(round.mrWhite, isNull);
      expect(round.bufon, isNull);
      for (var i = 0; i < 6; i++) {
        final card = round.cardFor(i);
        expect(card.isMrWhite, isFalse);
        expect(card.isBufon, isFalse);
      }
    });

    test('no third consecutive impostor still holds with roles on', () {
      for (var seed = 0; seed < 40; seed++) {
        final game = Game(
          _settings(players: 7, rounds: 6, mrWhite: true, bufon: true),
          random: Random(seed),
        );
        final history = <Set<int>>[];
        for (var r = 0; r < 6; r++) {
          final round = game.startRound();
          history.add(round.impostors);
          while (round.result == null) {
            if (round.awaitingEscapeGuess) {
              game.finishEscape(guessed: false);
              continue;
            }
            final alive = [
              for (var i = 0; i < 7; i++)
                if (!round.eliminated.contains(i)) i,
            ];
            final target = alive.firstWhere(
              (i) => !round.impostors.contains(i),
            );
            game.eliminate(target);
          }
        }
        for (var r = 2; r < history.length; r++) {
          expect(
            history[r]
                .intersection(history[r - 1])
                .intersection(history[r - 2]),
            isEmpty,
            reason: 'seed $seed round ${r + 1}',
          );
        }
      }
    });
  });

  group('Preguntas (S28)', () {
    test(
      'Preguntas is the fifth mode and accepts 3 players without categories',
      () {
        expect(GameMode.values[4], GameMode.questions);
        expect(GameMode.questions.label, 'Preguntas');
        expect(minPlayersFor(GameMode.questions), 3);
        final settings = GameSettings(
          players: _players(3),
          categoryIds: const [],
          mode: GameMode.questions,
        );
        expect(settings.mode, GameMode.questions);
        final round = Game(settings, random: Random(50)).startRound();
        expect(round.questionPair, isNotNull);
      },
    );

    test('deal: citizens and Bufón get the citizens question; the impostor gets a similar different one with no label', () {
      final round = Game(
        _settings(players: 6, mode: GameMode.questions, bufon: true),
        random: Random(51),
      ).startRound();
      final pair = round.questionPair!;
      expect(QuestionBank.all, contains(pair));
      expect(pair.citizens, endsWith('?'));
      expect(pair.impostor, endsWith('?'));
      expect(pair.citizens, isNot(pair.impostor));
      expect(normalizeWord(pair.citizens), isNot(normalizeWord(pair.impostor)));
      for (var i = 0; i < 6; i++) {
        final card = round.cardFor(i);
        expect(card.showsImpostorLabel, isFalse, reason: 'P$i');
        expect(card.categoryName, isNull, reason: 'P$i');
        if (round.bufon == i) {
          expect(card.isBufon, isTrue);
          expect(card.text, pair.citizens);
        } else if (round.impostors.contains(i)) {
          expect(card.isImpostor, isTrue);
          expect(card.text, pair.impostor);
        } else {
          expect(card.isImpostor, isFalse);
          expect(card.text, pair.citizens);
        }
      }
    });

    test('deal: Mr. White gets no question; Bufón gets the citizens question with his label', () {
      final round = Game(
        _settings(
          players: 5,
          mode: GameMode.questions,
          mrWhite: true,
          bufon: true,
        ),
        random: Random(52),
      ).startRound();
      final pair = round.questionPair!;
      final mwCard = round.cardFor(round.mrWhite!);
      expect(mwCard.isMrWhite, isTrue);
      expect(mwCard.text, isNull);
      expect(mwCard.categoryName, isNull);
      final bufonCard = round.cardFor(round.bufon!);
      expect(bufonCard.isBufon, isTrue);
      expect(bufonCard.text, pair.citizens);
    });

    test('caught impostor is eliminated with no last chance; citizens win when all evil are out', () {
      final game = Game(
        _settings(players: 3, mode: GameMode.questions),
        random: Random(53),
      );
      final round = game.startRound();
      final imp = round.impostors.single;
      expect(game.eliminate(imp), VoteOutcome.citizensWin);
      expect(round.awaitingEscapeGuess, isFalse);
      expect(round.result!.citizensWin, isTrue);
      expect(round.result!.escapeGuessed, isFalse);
      expect(() => game.finishEscape(guessed: false), throwsStateError);
      for (var i = 0; i < 3; i++) {
        expect(game.scores[i], i == imp ? 0 : 1, reason: 'P$i');
      }
    });

    test('with another impostor still in, catching one continues with a new pair and no last chance', () {
      final game = Game(
        _settings(players: 6, mode: GameMode.questions, impostors: 2),
        random: Random(54),
      );
      final round = game.startRound();
      final before = round.questionPair!;
      final imps = round.impostors.toList();
      expect(game.eliminate(imps[0]), VoteOutcome.continues);
      expect(round.awaitingEscapeGuess, isFalse);
      expect(round.result, isNull);
      expect(round.questionPair!.key, isNot(before.key));
      expect(round.eliminated, [imps[0]]);
      expect(round.number, 1);
      expect(game.eliminate(imps[1]), VoteOutcome.citizensWin);
      expect(round.result!.citizensWin, isTrue);
    });

    test('Mr. White gets no last chance in Preguntas: he just leaves', () {
      final game = Game(
        _settings(players: 6, mode: GameMode.questions, mrWhite: true),
        random: Random(55),
      );
      final round = game.startRound();
      final mw = round.mrWhite!;
      final before = round.questionPair!.key;
      expect(game.eliminate(mw), VoteOutcome.continues);
      expect(round.awaitingEscapeGuess, isFalse);
      expect(round.questionPair!.key, isNot(before));
      expect(() => game.finishEscape(guessed: false), throwsStateError);
      expect(game.eliminate(round.impostors.single), VoteOutcome.citizensWin);
    });

    test('voting out a citizen keeps the round going with a new pair for the remaining players', () {
      final game = Game(
        _settings(players: 5, mode: GameMode.questions),
        random: Random(56),
      );
      final round = game.startRound();
      final before = round.questionPair!;
      final citizen = List.generate(
        5,
        (i) => i,
      ).firstWhere((i) => !round.impostors.contains(i));
      expect(game.eliminate(citizen), VoteOutcome.continues);
      expect(round.result, isNull);
      expect(round.number, 1);
      expect(round.eliminated, [citizen]);
      expect(round.activeOrder, isNot(contains(citizen)));
      final after = round.questionPair!;
      expect(after.key, isNot(before.key));
      expect(after.citizens, isNot(before.citizens));
    });

    test('impostors still win at parity in Preguntas', () {
      final game = Game(
        _settings(players: 4, mode: GameMode.questions),
        random: Random(57),
      );
      final round = game.startRound();
      final imp = round.impostors.single;
      final citizens = [
        for (var i = 0; i < 4; i++)
          if (i != imp) i,
      ];
      final first = round.questionPair!.key;
      expect(game.eliminate(citizens[0]), VoteOutcome.continues);
      expect(round.questionPair!.key, isNot(first));
      expect(game.eliminate(citizens[1]), VoteOutcome.impostorsWin);
      expect(round.result!.citizensWin, isFalse);
      for (var i = 0; i < 4; i++) {
        expect(game.scores[i], i == imp ? 1 : 0, reason: 'P$i');
      }
    });

    test('no pair repeats within a game while the pool allows, and recent pairs are avoided', () {
      final recent = QuestionBank.all
          .take(QuestionBank.all.length - 5)
          .map((q) => q.key)
          .toList();
      final game = Game(
        _settings(players: 5, mode: GameMode.questions),
        random: Random(58),
        recentWords: recent,
      );
      final seen = <String>{};
      for (var r = 0; r < 5; r++) {
        final round = game.startRound();
        final pair = round.questionPair!;
        expect(seen.add(pair.key), isTrue, reason: 'round ${r + 1}');
        expect(recent, isNot(contains(pair.key)), reason: 'round ${r + 1}');
        _catchAllQuestions(game);
      }
      expect(game.usedQuestions.length, 5);
    });

    test('when every pair is recent it still deals a pair', () {
      final all = QuestionBank.all.map((q) => q.key).toList();
      final round = Game(
        _settings(players: 3, mode: GameMode.questions),
        random: Random(59),
        recentWords: all,
      ).startRound();
      expect(QuestionBank.all, contains(round.questionPair));
    });

    test(
      'other modes keep their deal unchanged: no question pair in classic',
      () {
        final round = Game(_settings(), random: Random(60)).startRound();
        expect(round.questionPair, isNull);
        expect(round.camaleonGrid, isNull);
        expect(round.word, isNotNull);
        expect(round.category, isNotNull);
      },
    );
  });

  group('Contrarreloj (S31)', () {
    test(
      'timeout ends the round with an impostors win and their usual points',
      () {
        final game = Game(
          _settings(players: 6, mode: GameMode.classic, impostors: 2),
          random: Random(81),
        );
        final round = game.startRound();
        final result = game.timeOut();
        expect(result.timedOut, isTrue);
        expect(result.citizensWin, isFalse);
        expect(result.escapeGuessed, isFalse);
        expect(result.eliminated, isEmpty);
        expect(round.result, same(result));
        for (var i = 0; i < 6; i++) {
          expect(
            game.scores[i],
            round.impostors.contains(i) ? 1 : 0,
            reason: 'P$i',
          );
        }
      },
    );

    test(
      'timeout includes a surviving Mr. White and never the Bufón (S25)',
      () {
        final game = Game(
          _settings(
            players: 6,
            mode: GameMode.classic,
            mrWhite: true,
            bufon: true,
          ),
          random: Random(82),
        );
        final round = game.startRound();
        final mw = round.mrWhite!;
        final bufon = round.bufon!;
        final imp = round.impostors.single;
        final result = game.timeOut();
        expect(result.timedOut, isTrue);
        expect(result.mrWhiteWon, isFalse);
        expect(result.bufonWon, isFalse);
        for (var i = 0; i < 6; i++) {
          expect(game.scores[i], (i == imp || i == mw) ? 1 : 0, reason: 'P$i');
        }
        expect(game.scores[bufon], 0);
      },
    );

    test('an eliminated Mr. White does not score on timeout', () {
      final game = Game(
        _settings(players: 6, mode: GameMode.classic, mrWhite: true),
        random: Random(83),
      );
      final round = game.startRound();
      final mw = round.mrWhite!;
      final imp = round.impostors.single;
      expect(game.eliminate(mw), VoteOutcome.mrWhiteCaught);
      expect(game.finishEscape(guessed: false), isNull);
      final result = game.timeOut();
      expect(result.timedOut, isTrue);
      expect(game.scores[mw], 0);
      expect(game.scores[imp], 1);
    });

    test('timeout combines with every mode and cannot settle a closed or pending round', () {
      for (final mode in GameMode.values.where(
        (m) => m != GameMode.infiltrado,
      )) {
        final game = Game(
          _settings(players: 5, mode: mode, mrWhite: true, bufon: true),
          random: Random(84),
        );
        game.startRound();
        expect(game.timeOut().timedOut, isTrue, reason: mode.label);
        expect(game.timeOut, throwsStateError, reason: mode.label);
      }
      final infiltrated = Game(
        _settings(players: 5, mode: GameMode.infiltrado, contrarreloj: true),
        random: Random(84),
      );
      infiltrated.startRound();
      expect(infiltrated.timeOut, throwsStateError);
      final pending = Game(
        _settings(players: 6, mode: GameMode.camaleon),
        random: Random(85),
      );
      final round = pending.startRound();
      pending.eliminate(round.impostors.single);
      expect(pending.timeOut, throwsStateError);
    });
  });

  group('Camaleón (S32)', () {
    test('grid: 16 distinct words from one selected category with the secret among them', () {
      for (var seed = 0; seed < 20; seed++) {
        final round = Game(
          _settings(
            players: 5,
            mode: GameMode.camaleon,
            categories: const ['comida', 'cine'],
          ),
          random: Random(seed),
        ).startRound();
        final category = round.category!;
        expect(['comida', 'cine'], contains(category.id));
        expect(category.words.length, greaterThanOrEqualTo(16));
        final grid = round.camaleonGrid!;
        expect(grid, hasLength(16));
        expect(grid.map(normalizeWord).toSet(), hasLength(16));
        final wordsInCategory = category.words
            .map((w) => normalizeWord(w.word))
            .toSet();
        for (final word in grid) {
          expect(
            wordsInCategory,
            contains(normalizeWord(word)),
            reason: 'seed $seed: $word',
          );
        }
        expect(grid, contains(round.word!.word));
        expect(category.words.map((w) => w.word), contains(round.word!.word));
      }
    });

    test('secret avoids recent words and repeats while the pool allows', () {
      final comida = Catalog.byIds(['comida']).single.words;
      final recent = comida.take(6).map((w) => normalizeWord(w.word)).toList();
      final game = Game(
        _settings(players: 5, mode: GameMode.camaleon),
        random: Random(71),
        recentWords: recent,
      );
      final seen = <String>{};
      for (var r = 0; r < 5; r++) {
        final round = game.startRound();
        final secret = normalizeWord(round.word!.word);
        expect(seen.add(secret), isTrue, reason: 'round ${r + 1}');
        expect(recent, isNot(contains(secret)), reason: 'round ${r + 1}');
        expect(round.camaleonGrid, hasLength(16));
        expect(round.camaleonGrid!.map(normalizeWord).toSet(), hasLength(16));
        _catchAll(game);
      }
    });

    test('deal: citizens and Bufón get the secret; the camaleón gets no hint and Mr. White nothing', () {
      final round = Game(
        _settings(
          players: 5,
          mode: GameMode.camaleon,
          hints: true,
          mrWhite: true,
          bufon: true,
        ),
        random: Random(72),
      ).startRound();
      final secret = round.word!.word;
      expect(round.camaleonGrid, contains(secret));
      for (var i = 0; i < 5; i++) {
        final card = round.cardFor(i);
        if (i == round.mrWhite) {
          expect(card.isMrWhite, isTrue);
          expect(card.text, isNull);
          expect(card.categoryName, isNull);
        } else if (i == round.bufon) {
          expect(card.isBufon, isTrue);
          expect(card.isImpostor, isFalse);
          expect(card.text, secret);
        } else if (round.impostors.contains(i)) {
          expect(card.isImpostor, isTrue);
          expect(card.text, isNull);
          expect(card.text, isNot(round.word!.hint));
          expect(card.categoryName, round.category!.name);
        } else {
          expect(card.isImpostor, isFalse);
          expect(card.text, secret);
          expect(card.categoryName, round.category!.name);
        }
      }
    });

    test('last chance: a right guess wins for the impostors; a miss continues or ends by the usual rules', () {
      final right = Game(
        _settings(players: 6, mode: GameMode.camaleon, impostors: 2),
        random: Random(73),
      );
      final rightRound = right.startRound();
      final first = rightRound.impostors.first;
      expect(right.eliminate(first), VoteOutcome.impostorCaught);
      final won = right.finishEscape(guessed: true)!;
      expect(won.escapeGuessed, isTrue);
      expect(won.citizensWin, isFalse);
      for (var i = 0; i < 6; i++) {
        expect(
          right.scores[i],
          rightRound.impostors.contains(i) ? 1 : 0,
          reason: 'P$i',
        );
      }

      final miss = Game(
        _settings(players: 6, mode: GameMode.camaleon, impostors: 2),
        random: Random(74),
      );
      final missRound = miss.startRound();
      final imps = missRound.impostors.toList();
      expect(miss.eliminate(imps[0]), VoteOutcome.impostorCaught);
      expect(miss.finishEscape(guessed: false), isNull);
      expect(missRound.result, isNull);
      expect(missRound.eliminated, [imps[0]]);
      expect(miss.eliminate(imps[1]), VoteOutcome.impostorCaught);
      final lost = miss.finishEscape(guessed: false)!;
      expect(lost.citizensWin, isTrue);
      expect(lost.escapeGuessed, isFalse);
      for (var i = 0; i < 6; i++) {
        expect(miss.scores[i], imps.contains(i) ? 0 : 1, reason: 'P$i');
      }
    });

    test(
      'Mr. White caught in Camaleón uses the same single-word guess rules',
      () {
        final game = Game(
          _settings(players: 6, mode: GameMode.camaleon, mrWhite: true),
          random: Random(75),
        );
        final round = game.startRound();
        final mw = round.mrWhite!;
        expect(game.eliminate(mw), VoteOutcome.mrWhiteCaught);
        final result = game.finishEscape(guessed: true)!;
        expect(result.mrWhiteWon, isTrue);
        expect(game.scores[mw], 2);
      },
    );
  });

  group('Dos palabras (S33)', () {
    test(
      'is the seventh mode, accepts 3 players and still needs a category',
      () {
        expect(GameMode.values[6], GameMode.dosPalabras);
        expect(GameMode.dosPalabras.label, 'Dos palabras');
        expect(minPlayersFor(GameMode.dosPalabras), 3);
        final settings = _settings(
          players: 3,
          mode: GameMode.dosPalabras,
          hints: true,
        );
        expect(settings.mode, GameMode.dosPalabras);
        expect(
          () => _settings(mode: GameMode.dosPalabras, categories: const []),
          throwsArgumentError,
        );
      },
    );

    test('deal: two different words from one selected category, citizens and Bufón see both', () {
      for (var seed = 0; seed < 20; seed++) {
        final round = Game(
          _settings(
            players: 6,
            mode: GameMode.dosPalabras,
            hints: true,
            mrWhite: true,
            bufon: true,
            categories: const ['comida', 'cine'],
          ),
          random: Random(seed),
        ).startRound();
        final pair = round.dosPalabras!;
        expect(pair, hasLength(2));
        expect(normalizeWord(pair[0]), isNot(normalizeWord(pair[1])));
        expect(round.secondWord, isNotNull);
        expect(round.category!.id, anyOf('comida', 'cine'));
        final categoryWords = round.category!.words
            .map((w) => normalizeWord(w.word))
            .toSet();
        for (final word in pair) {
          expect(categoryWords, contains(normalizeWord(word)));
        }
        for (var i = 0; i < 6; i++) {
          final card = round.cardFor(i);
          if (i == round.mrWhite) {
            expect(card.isMrWhite, isTrue);
            expect(card.text, isNull);
            expect(card.secondWord, isNull);
            expect(card.categoryName, isNull);
          } else if (i == round.bufon) {
            expect(card.isBufon, isTrue);
            expect(card.isImpostor, isFalse);
            expect(card.text, pair[0]);
            expect(card.secondWord, pair[1]);
            expect(card.categoryName, round.category!.name);
          } else if (round.impostors.contains(i)) {
            expect(card.isImpostor, isTrue);
            expect(card.showsImpostorLabel, isTrue);
            expect(pair, contains(card.text));
            expect(card.secondWord, isNull);
            expect(card.categoryName, round.category!.name);
            expect(card.text, isNot(round.word!.hint));
            expect(card.text, isNot(round.secondWord!.hint));
          } else {
            expect(card.isImpostor, isFalse);
            expect(card.text, pair[0]);
            expect(card.secondWord, pair[1]);
            expect(card.categoryName, round.category!.name);
          }
        }
      }
    });

    test('the impostor receives a random one of the two words', () {
      final seen = <String>{};
      for (var seed = 0; seed < 60; seed++) {
        final round = Game(
          _settings(players: 5, mode: GameMode.dosPalabras),
          random: Random(seed),
        ).startRound();
        final card = round.cardFor(round.impostors.single);
        seen.add(card.text!);
      }
      expect(seen.length, greaterThan(2));
      for (final word in seen) {
        expect(word, isNotEmpty);
      }
    });

    test('avoids recent and repeated words for both words', () {
      final comida = Catalog.byIds(['comida']).single.words;
      final recent = comida.take(10).map((w) => normalizeWord(w.word)).toList();
      final game = Game(
        _settings(players: 5, mode: GameMode.dosPalabras),
        random: Random(91),
        recentWords: recent,
      );
      final seen = <String>{};
      for (var r = 0; r < 5; r++) {
        final round = game.startRound();
        final pair = round.dosPalabras!;
        expect(pair, hasLength(2));
        for (final word in pair) {
          final norm = normalizeWord(word);
          expect(seen.add(norm), isTrue, reason: 'round ${r + 1}: $word');
          expect(
            recent,
            isNot(contains(norm)),
            reason: 'round ${r + 1}: $word',
          );
        }
        _catchAll(game);
      }
    });

    test('every caught impostor gets the missing-word last chance; Mr. White can guess and win solo', () {
      final right = Game(
        _settings(players: 6, mode: GameMode.dosPalabras, impostors: 2),
        random: Random(92),
      );
      final rightRound = right.startRound();
      final first = rightRound.impostors.first;
      expect(right.eliminate(first), VoteOutcome.impostorCaught);
      final won = right.finishEscape(guessed: true)!;
      expect(won.escapeGuessed, isTrue);
      expect(won.citizensWin, isFalse);
      for (var i = 0; i < 6; i++) {
        expect(
          right.scores[i],
          rightRound.impostors.contains(i) ? 1 : 0,
          reason: 'P$i',
        );
      }

      final miss = Game(
        _settings(players: 6, mode: GameMode.dosPalabras, impostors: 2),
        random: Random(93),
      );
      final missRound = miss.startRound();
      final imps = missRound.impostors.toList();
      expect(miss.eliminate(imps[0]), VoteOutcome.impostorCaught);
      expect(miss.finishEscape(guessed: false), isNull);
      expect(missRound.result, isNull);
      expect(miss.eliminate(imps[1]), VoteOutcome.impostorCaught);
      final lost = miss.finishEscape(guessed: false)!;
      expect(lost.citizensWin, isTrue);
      expect(lost.escapeGuessed, isFalse);
      for (var i = 0; i < 6; i++) {
        expect(miss.scores[i], imps.contains(i) ? 0 : 1, reason: 'P$i');
      }

      final mw = Game(
        _settings(players: 6, mode: GameMode.dosPalabras, mrWhite: true),
        random: Random(94),
      );
      final mwRound = mw.startRound();
      final mwSeat = mwRound.mrWhite!;
      expect(mw.eliminate(mwSeat), VoteOutcome.mrWhiteCaught);
      final mwWon = mw.finishEscape(guessed: true)!;
      expect(mwWon.mrWhiteWon, isTrue);
      expect(mw.scores[mwSeat], 2);
      for (var i = 0; i < 6; i++) {
        if (i != mwSeat) expect(mw.scores[i], 0, reason: 'P$i');
      }
    });
  });

  group('Infiltrado (S34)', () {
    test(
      'is the eighth mode, needs 4 players and ignores role and timer settings',
      () {
        expect(GameMode.values[7], GameMode.infiltrado);
        expect(GameMode.infiltrado.label, 'Infiltrado');
        expect(minPlayersFor(GameMode.infiltrado), 4);
        expect(
          () => _settings(players: 3, mode: GameMode.infiltrado),
          throwsArgumentError,
        );
        final settings = _settings(
          players: 4,
          mode: GameMode.infiltrado,
          impostors: 3,
          hints: true,
          mrWhite: true,
          bufon: true,
          contrarreloj: true,
        );
        expect(settings.mode, GameMode.infiltrado);
        expect(settings.impostorCount, 0);
        expect(settings.mrWhite, isFalse);
        expect(settings.bufon, isFalse);
        expect(settings.contrarreloj, isFalse);
        expect(settings.hintsOn, isFalse);
        final round = Game(settings, random: Random(101)).startRound();
        expect(round.impostors, isEmpty);
        expect(round.mrWhite, isNull);
        expect(round.bufon, isNull);
        expect(round.maestro, isNotNull);
        expect(round.infiltrado, isNotNull);
        expect(round.maestro, isNot(round.infiltrado));
        expect(round.infiltrado, inInclusiveRange(0, 3));
        expect(round.maestro, inInclusiveRange(0, 3));
        expect(round.category!.id, 'comida');
      },
    );

    test('deal: only Maestro and Infiltrado see the word; everyone else sees nothing', () {
      final round = Game(
        _settings(players: 6, mode: GameMode.infiltrado),
        random: Random(102),
      ).startRound();
      final word = round.word!.word;
      final maestro = round.maestro!;
      final infiltrado = round.infiltrado!;
      for (var i = 0; i < 6; i++) {
        final card = round.cardFor(i);
        expect(card.isImpostor, isFalse, reason: 'P$i');
        expect(card.showsImpostorLabel, isFalse, reason: 'P$i');
        expect(card.isMrWhite, isFalse, reason: 'P$i');
        expect(card.isBufon, isFalse, reason: 'P$i');
        if (i == maestro) {
          expect(card.isMaestro, isTrue);
          expect(card.isInfiltrado, isFalse);
          expect(card.text, word);
        } else if (i == infiltrado) {
          expect(card.isInfiltrado, isTrue);
          expect(card.isMaestro, isFalse);
          expect(card.text, word);
        } else {
          expect(card.isMaestro, isFalse);
          expect(card.isInfiltrado, isFalse);
          expect(card.text, isNull);
        }
      }
    });

    test('Maestro and Infiltrado are random each round and the Maestro never repeats twice in a row', () {
      final maestros = <int>{};
      final infiltrados = <int>{};
      for (var seed = 0; seed < 30; seed++) {
        final game = Game(
          _settings(players: 6, mode: GameMode.infiltrado, rounds: 6),
          random: Random(seed),
        );
        int? previousMaestro;
        for (var r = 0; r < 6; r++) {
          final round = game.startRound();
          final maestro = round.maestro!;
          final infiltrado = round.infiltrado!;
          expect(maestro, isNot(infiltrado));
          if (previousMaestro != null) {
            expect(
              maestro,
              isNot(previousMaestro),
              reason: 'seed $seed round ${r + 1}',
            );
          }
          previousMaestro = maestro;
          maestros.add(maestro);
          infiltrados.add(infiltrado);
          game.infiltradoTimeOut();
        }
      }
      expect(maestros.length, greaterThan(1));
      expect(infiltrados.length, greaterThan(1));
    });

    test(
      'timeout: nobody scores, the word is kept and the round is closed',
      () {
        final game = Game(
          _settings(players: 5, mode: GameMode.infiltrado),
          random: Random(103),
        );
        final round = game.startRound();
        final result = game.infiltradoTimeOut();
        expect(result.infiltradoTimedOut, isTrue);
        expect(result.infiltradoCaught, isFalse);
        expect(result.infiltradoWon, isFalse);
        expect(result.gains, isEmpty);
        expect(result.eliminated, isEmpty);
        expect(round.result, same(result));
        expect(round.word, isNotNull);
        for (var i = 0; i < 5; i++) {
          expect(game.scores[i], 0, reason: 'P$i');
        }
        expect(game.infiltradoTimeOut, throwsStateError);
        expect(game.timeOut, throwsStateError);
        final next = game.startRound();
        expect(next.number, 2);
        expect(next.maestro, isNot(round.maestro));
      },
    );

    test('catching the Infiltrado gives everyone else +1; revealing someone else gives only the Infiltrado +2', () {
      final caught = Game(
        _settings(players: 5, mode: GameMode.infiltrado),
        random: Random(104),
      );
      final caughtRound = caught.startRound();
      final infiltrado = caughtRound.infiltrado!;
      expect(caught.eliminate(infiltrado), VoteOutcome.infiltradoCaught);
      final caughtResult = caughtRound.result!;
      expect(caughtResult.infiltradoCaught, isTrue);
      expect(caughtResult.infiltradoWon, isFalse);
      expect(caughtResult.infiltradoTimedOut, isFalse);
      expect(caughtResult.citizensWin, isTrue);
      for (var i = 0; i < 5; i++) {
        expect(caught.scores[i], i == infiltrado ? 0 : 1, reason: 'P$i');
      }
      expect(() => caught.eliminate(0), throwsStateError);
      expect(caught.infiltradoTimeOut, throwsStateError);

      final wrong = Game(
        _settings(players: 5, mode: GameMode.infiltrado),
        random: Random(105),
      );
      final wrongRound = wrong.startRound();
      final secret = wrongRound.infiltrado!;
      final other = [
        for (var i = 0; i < 5; i++)
          if (i != secret && i != wrongRound.maestro) i,
      ].first;
      expect(wrong.eliminate(other), VoteOutcome.infiltradoWon);
      final wrongResult = wrongRound.result!;
      expect(wrongResult.infiltradoWon, isTrue);
      expect(wrongResult.infiltradoCaught, isFalse);
      expect(wrongResult.infiltradoTimedOut, isFalse);
      expect(wrongResult.citizensWin, isFalse);
      for (var i = 0; i < 5; i++) {
        expect(wrong.scores[i], i == secret ? 2 : 0, reason: 'P$i');
      }
    });

    test('the Maestro cannot be voted and a rejected vote changes nothing', () {
      final game = Game(
        _settings(players: 5, mode: GameMode.infiltrado),
        random: Random(106),
      );
      final round = game.startRound();
      expect(() => game.eliminate(round.maestro!), throwsStateError);
      expect(round.eliminated, isEmpty);
      expect(round.result, isNull);
      expect(game.scores.values.every((s) => s == 0), isTrue);
      expect(() => game.eliminate(-1), throwsStateError);
      expect(() => game.eliminate(9), throwsStateError);
      expect(round.eliminated, isEmpty);
      expect(round.result, isNull);
    });
  });
}
