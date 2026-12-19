import 'dart:math';

import '../characters/suspects.dart';
import '../content/catalog.dart';

class Player {
  const Player({required this.name, required this.suspect});

  final String name;
  final Suspect suspect;
}

enum GameMode {
  classic('Clásico'),
  incognito('Incógnito'),
  chaos('Caos'),
  drawing('Dibujo');

  const GameMode(this.label);
  final String label;
}

const minPlayers = 3;
const maxPlayers = 20;
const defaultRounds = 5;

/// Dibujo starts as a fake-artist table and needs a fourth player (S24).
int minPlayersFor(GameMode mode) => mode == GameMode.drawing ? 4 : minPlayers;

/// Impostors always start outnumbered by citizens (they win at parity, S10);
/// never more than three.
int maxImpostorsFor(int players) => max(1, min(3, (players - 1) ~/ 2));

class GameSettings {
  GameSettings({
    required List<Player> players,
    required List<String> categoryIds,
    this.mode = GameMode.classic,
    int impostorCount = 1,
    this.hintsOn = true,
    this.rounds = defaultRounds,
  }) : players = List.unmodifiable(players),
       categoryIds = List.unmodifiable(categoryIds),
       impostorCount = impostorCount.clamp(1, maxImpostorsFor(players.length)) {
    if (players.length < minPlayersFor(mode) || players.length > maxPlayers) {
      throw ArgumentError(
        '${mode.label} needs between ${minPlayersFor(mode)} and $maxPlayers players',
      );
    }
    if (categoryIds.isEmpty) throw ArgumentError('Pick at least one category');
  }

  final List<Player> players;
  final List<String> categoryIds;
  final GameMode mode;
  final int impostorCount;
  final bool hintsOn;
  final int rounds;
}

/// What one player sees when they flip their card.
class RoleCard {
  const RoleCard({
    required this.isImpostor,
    required this.showsImpostorLabel,
    required this.text,
    required this.categoryName,
  });

  final bool isImpostor;

  /// False in Incógnito: the impostor thinks they are a citizen.
  final bool showsImpostorLabel;

  /// Secret word, hint or fake word; null for an impostor without hint.
  final String? text;
  final String categoryName;
}

class Round {
  Round({
    required this.number,
    required this.word,
    required this.category,
    required this.impostors,
    required this.speakingOrder,
    required this.mode,
    required this.hintsOn,
    this.fakeWord,
  });

  final int number;
  final WordEntry word;
  final Category category;
  final Set<int> impostors;
  final List<int> speakingOrder;
  final GameMode mode;
  final bool hintsOn;
  final String? fakeWord;

  /// Players voted out this round, in voting order (S10).
  final List<int> eliminated = [];

  /// Set when a caught impostor's last-chance guess is pending.
  bool awaitingEscapeGuess = false;

  RoundResult? result;

  /// Speaking order without the players already voted out.
  List<int> get activeOrder => [
    for (final i in speakingOrder)
      if (!eliminated.contains(i)) i,
  ];

  int get impostorsLeft =>
      impostors.where((i) => !eliminated.contains(i)).length;
  int get citizensLeft =>
      speakingOrder.length - eliminated.length - impostorsLeft;

  RoleCard cardFor(int player) {
    final isImpostor = impostors.contains(player);
    if (!isImpostor) {
      return RoleCard(
        isImpostor: false,
        showsImpostorLabel: false,
        text: word.word,
        categoryName: category.name,
      );
    }
    if (mode == GameMode.incognito) {
      return RoleCard(
        isImpostor: true,
        showsImpostorLabel: false,
        text: fakeWord,
        categoryName: category.name,
      );
    }
    return RoleCard(
      isImpostor: true,
      showsImpostorLabel: true,
      text: hintsOn ? word.hint : null,
      categoryName: category.name,
    );
  }
}

/// What a vote did to the round (S10).
enum VoteOutcome {
  /// Nobody won yet: another clue round with the same word.
  continues,

  /// Impostors reached parity with the citizens.
  impostorsWin,

  /// An impostor is out; call [Game.finishEscape] with their guess.
  impostorCaught,
}

class RoundResult {
  const RoundResult({
    required this.eliminated,
    required this.escapeGuessed,
    required this.citizensWin,
    required this.impostors,
  });

  /// Players voted out, in order; the last one ended the round.
  final List<int> eliminated;
  final bool escapeGuessed;
  final bool citizensWin;
  final Set<int> impostors;

  int get accused => eliminated.last;
  bool get accusedWasImpostor => impostors.contains(accused);
}

/// One game session of [GameSettings.rounds] rounds (S7).
class Game {
  Game(this.settings, {Random? random, Iterable<String> recentWords = const []})
    : _random = random ?? Random(),
      _recent = recentWords.toSet(),
      scores = {for (var i = 0; i < settings.players.length; i++) i: 0};

  final GameSettings settings;
  final Random _random;
  final Set<String> _recent;
  final List<Round> rounds = [];
  final Map<int, int> scores;
  final List<String> usedWords = [];

  Round? get current => rounds.isEmpty ? null : rounds.last;
  bool get isOver =>
      rounds.length >= settings.rounds && current?.result != null;

  Round startRound() {
    if (isOver) throw StateError('The game is over');
    if (current != null && current!.result == null) {
      throw StateError('Resolve the current round first');
    }
    final (category, word) = _pickWord();
    usedWords.add(word.word);

    final n = settings.players.length;
    final count = settings.mode == GameMode.chaos
        ? 1 + _random.nextInt(maxImpostorsFor(n))
        : settings.impostorCount;
    // Uniform draw, except whoever was impostor in both previous rounds sits
    // this one out (S12). maxImpostorsFor keeps enough eligible players.
    final blocked = rounds.length < 2
        ? const <int>{}
        : rounds[rounds.length - 1].impostors.intersection(
            rounds[rounds.length - 2].impostors,
          );
    final seats = [
      for (var i = 0; i < n; i++)
        if (!blocked.contains(i)) i,
    ]..shuffle(_random);
    final order = List.generate(n, (i) => i)..shuffle(_random);

    String? fake;
    if (settings.mode == GameMode.incognito) {
      final others = category.words.where((w) => w.word != word.word).toList();
      fake = others[_random.nextInt(others.length)].word;
    }

    final round = Round(
      number: rounds.length + 1,
      word: word,
      category: category,
      impostors: seats.take(count).toSet(),
      speakingOrder: order,
      mode: settings.mode,
      hintsOn: settings.hintsOn,
      fakeWord: fake,
    );
    rounds.add(round);
    return round;
  }

  /// Votes [player] out of the current round (S10). Impostors win at
  /// parity; voting out any impostor opens their last-chance guess.
  VoteOutcome eliminate(int player) {
    final round = current;
    if (round == null || round.result != null || round.awaitingEscapeGuess) {
      throw StateError('No vote is open');
    }
    if (player < 0 ||
        player >= settings.players.length ||
        round.eliminated.contains(player)) {
      throw StateError('Player $player cannot be voted out');
    }
    round.eliminated.add(player);
    if (round.impostors.contains(player)) {
      round.awaitingEscapeGuess = true;
      return VoteOutcome.impostorCaught;
    }
    if (round.impostorsLeft >= round.citizensLeft) {
      _finish(round, citizensWin: false, escapeGuessed: false);
      return VoteOutcome.impostorsWin;
    }
    return VoteOutcome.continues;
  }

  /// Settles a caught impostor's guess (L11): a correct guess wins the round
  /// for every impostor; a miss ends it only when no impostor is left.
  /// Returns null when the round goes on with the same word.
  RoundResult? finishEscape({required bool guessed}) {
    final round = current;
    if (round == null || !round.awaitingEscapeGuess) {
      throw StateError('No last-chance guess is pending');
    }
    round.awaitingEscapeGuess = false;
    if (guessed) return _finish(round, citizensWin: false, escapeGuessed: true);
    if (round.impostorsLeft == 0) {
      return _finish(round, citizensWin: true, escapeGuessed: false);
    }
    return null;
  }

  /// Every member of the winning team scores +1, eliminated ones included.
  RoundResult _finish(
    Round round, {
    required bool citizensWin,
    required bool escapeGuessed,
  }) {
    for (var i = 0; i < settings.players.length; i++) {
      if (round.impostors.contains(i) != citizensWin) {
        scores[i] = scores[i]! + 1;
      }
    }
    return round.result = RoundResult(
      eliminated: List.unmodifiable(round.eliminated),
      escapeGuessed: escapeGuessed,
      citizensWin: citizensWin,
      impostors: round.impostors,
    );
  }

  (Category, WordEntry) _pickWord() {
    final pool = [
      for (final c in Catalog.byIds(settings.categoryIds))
        for (final w in c.words) (c, w),
    ];
    final used = usedWords.map(normalizeWord).toSet();
    var options = pool
        .where(
          (e) =>
              !used.contains(normalizeWord(e.$2.word)) &&
              !_recent.contains(normalizeWord(e.$2.word)),
        )
        .toList();
    if (options.isEmpty) {
      options = pool
          .where((e) => !used.contains(normalizeWord(e.$2.word)))
          .toList();
    }
    if (options.isEmpty) options = pool;
    return options[_random.nextInt(options.length)];
  }
}
