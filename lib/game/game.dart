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
  chaos('Caos');

  const GameMode(this.label);
  final String label;
}

const minPlayers = 3;
const maxPlayers = 20;
const defaultRounds = 5;

/// At least half the table stays citizen; never more than three impostors.
int maxImpostorsFor(int players) => max(1, min(3, players ~/ 2));

class GameSettings {
  GameSettings({
    required List<Player> players,
    required List<String> categoryIds,
    this.mode = GameMode.classic,
    int impostorCount = 1,
    this.hintsOn = true,
    this.rounds = defaultRounds,
  })  : players = List.unmodifiable(players),
        categoryIds = List.unmodifiable(categoryIds),
        impostorCount = impostorCount.clamp(1, maxImpostorsFor(players.length)) {
    if (players.length < minPlayers || players.length > maxPlayers) {
      throw ArgumentError('Players must be between $minPlayers and $maxPlayers');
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

  RoundResult? result;

  RoleCard cardFor(int player) {
    final isImpostor = impostors.contains(player);
    if (!isImpostor) {
      return RoleCard(
          isImpostor: false, showsImpostorLabel: false, text: word.word, categoryName: category.name);
    }
    if (mode == GameMode.incognito) {
      return RoleCard(
          isImpostor: true, showsImpostorLabel: false, text: fakeWord, categoryName: category.name);
    }
    return RoleCard(
      isImpostor: true,
      showsImpostorLabel: true,
      text: hintsOn ? word.hint : null,
      categoryName: category.name,
    );
  }
}

class RoundResult {
  const RoundResult({
    required this.accused,
    required this.accusedWasImpostor,
    required this.escapeGuessed,
    required this.citizensWin,
    required this.impostors,
  });

  final int accused;
  final bool accusedWasImpostor;
  final bool escapeGuessed;
  final bool citizensWin;
  final Set<int> impostors;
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
  bool get isOver => rounds.length >= settings.rounds && current?.result != null;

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
    final seats = List.generate(n, (i) => i)..shuffle(_random);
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

  /// Citizens win only when the accused is an impostor and fails the
  /// last-chance guess; every winner scores +1.
  RoundResult resolve({required int accused, required bool escapeGuessed}) {
    final round = current;
    if (round == null || round.result != null) throw StateError('No round to resolve');
    final caught = round.impostors.contains(accused);
    final citizensWin = caught && !escapeGuessed;
    for (var i = 0; i < settings.players.length; i++) {
      if (round.impostors.contains(i) != citizensWin) scores[i] = scores[i]! + 1;
    }
    return round.result = RoundResult(
      accused: accused,
      accusedWasImpostor: caught,
      escapeGuessed: caught && escapeGuessed,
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
        .where((e) => !used.contains(normalizeWord(e.$2.word)) && !_recent.contains(normalizeWord(e.$2.word)))
        .toList();
    if (options.isEmpty) {
      options = pool.where((e) => !used.contains(normalizeWord(e.$2.word))).toList();
    }
    if (options.isEmpty) options = pool;
    return options[_random.nextInt(options.length)];
  }
}
