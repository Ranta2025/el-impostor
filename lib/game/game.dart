import 'dart:math';

import '../characters/suspects.dart';
import '../content/catalog.dart';
import '../content/questions.dart';

class Player {
  const Player({required this.name, required this.suspect});

  final String name;
  final Suspect suspect;
}

enum GameMode {
  classic('Clásico'),
  incognito('Incógnito'),
  chaos('Caos'),
  drawing('Dibujo'),
  questions('Preguntas'),
  camaleon('Camaleón'),
  dosPalabras('Dos palabras'),
  infiltrado('Infiltrado');

  const GameMode(this.label);
  final String label;
}

const minPlayers = 3;
const maxPlayers = 20;
const defaultRounds = 5;

/// Optional roles need room for their extra seat (S25).
const minPlayersMrWhite = 5;
const minPlayersBufon = 5;

/// Camaleón shows a 4×4 grid from one category (S32).
const camaleonGridSize = 16;

/// Dibujo and Infiltrado need a fourth player (S24, S34).
int minPlayersFor(GameMode mode) =>
    mode == GameMode.drawing || mode == GameMode.infiltrado ? 4 : minPlayers;

/// Impostors always start outnumbered by citizens (they win at parity, S10);
/// never more than three. Mr. White counts with the impostors, so his seat
/// also has to be left out of the clamp (S25).
int maxImpostorsFor(int players, {bool mrWhite = false}) {
  if (mrWhite) return min(3, max(0, (players - 3) ~/ 2));
  return max(1, min(3, (players - 1) ~/ 2));
}

class GameSettings {
  factory GameSettings({
    required List<Player> players,
    required List<String> categoryIds,
    GameMode mode = GameMode.classic,
    int impostorCount = 1,
    bool hintsOn = true,
    bool mrWhite = false,
    bool bufon = false,
    bool contrarreloj = false,
    int rounds = defaultRounds,
  }) {
    // Infiltrado has no impostors, optional roles, hint or vote timer (S34);
    // its own two roles drive the round instead.
    final infiltrado = mode == GameMode.infiltrado;
    final effectiveMrWhite = infiltrado ? false : mrWhite;
    final effectiveBufon = infiltrado ? false : bufon;
    final effectiveContrarreloj = infiltrado ? false : contrarreloj;
    final effectiveHints = infiltrado ? false : hintsOn;
    final maxImpostors = maxImpostorsFor(
      players.length,
      mrWhite: effectiveMrWhite,
    );
    final minImpostors = maxImpostors == 0 ? 0 : 1;
    final effectiveImpostors = infiltrado
        ? 0
        : impostorCount.clamp(minImpostors, maxImpostors);

    if (players.length < minPlayersFor(mode) || players.length > maxPlayers) {
      throw ArgumentError(
        '${mode.label} needs between ${minPlayersFor(mode)} and $maxPlayers players',
      );
    }
    if (effectiveMrWhite && players.length < minPlayersMrWhite) {
      throw ArgumentError(
        'Mr. White needs at least $minPlayersMrWhite players',
      );
    }
    if (effectiveBufon && players.length < minPlayersBufon) {
      throw ArgumentError('Bufón needs at least $minPlayersBufon players');
    }
    if (mode != GameMode.questions && categoryIds.isEmpty) {
      throw ArgumentError('Pick at least one category');
    }
    if (mode == GameMode.camaleon &&
        !Catalog.byIds(categoryIds)
            .any((c) => c.words.length >= camaleonGridSize)) {
      throw ArgumentError(
        'Camaleón needs a category with at least $camaleonGridSize words',
      );
    }
    return GameSettings._(
      players: List.unmodifiable(players),
      categoryIds: List.unmodifiable(categoryIds),
      mode: mode,
      impostorCount: effectiveImpostors,
      hintsOn: effectiveHints,
      mrWhite: effectiveMrWhite,
      bufon: effectiveBufon,
      contrarreloj: effectiveContrarreloj,
      rounds: rounds,
    );
  }

  GameSettings._({
    required this.players,
    required this.categoryIds,
    required this.mode,
    required this.impostorCount,
    required this.hintsOn,
    required this.mrWhite,
    required this.bufon,
    required this.contrarreloj,
    required this.rounds,
  });

  final List<Player> players;
  final List<String> categoryIds;
  final GameMode mode;
  final int impostorCount;
  final bool hintsOn;
  final bool mrWhite;
  final bool bufon;
  final bool contrarreloj;
  final int rounds;
}

/// What one player sees when they flip their card.
class RoleCard {
  const RoleCard({
    required this.isImpostor,
    required this.showsImpostorLabel,
    required this.text,
    required this.categoryName,
    this.secondWord,
    this.isMrWhite = false,
    this.isBufon = false,
    this.isMaestro = false,
    this.isInfiltrado = false,
  });

  final bool isImpostor;

  /// False in Incógnito: the impostor thinks they are a citizen.
  final bool showsImpostorLabel;

  /// Secret word, hint, fake word or the first Dos palabras word; null for
  /// an impostor without hint, for Mr. White and for Infiltrado bystanders.
  final String? text;

  /// The second word citizens and Bufón see in Dos palabras (S33).
  final String? secondWord;

  /// Category shown on the card; null for Mr. White (S25).
  final String? categoryName;

  /// Mr. White receives no word, category or hint (S25).
  final bool isMrWhite;

  /// Bufón receives the citizens' word but wins if voted out (S25).
  final bool isBufon;

  /// Public Maestro who knows the word in Infiltrado (S34).
  final bool isMaestro;

  /// Secret Infiltrado who also knows the word in Infiltrado (S34).
  final bool isInfiltrado;
}

class Round {
  Round({
    required this.number,
    this.word,
    this.secondWord,
    this.impostorWord,
    this.category,
    this.questionPair,
    required this.impostors,
    required this.speakingOrder,
    required this.mode,
    required this.hintsOn,
    this.mrWhite,
    this.bufon,
    this.maestro,
    this.infiltrado,
    this.fakeWord,
    this.camaleonGrid,
  });

  final int number;
  final WordEntry? word;

  /// Second secret word in Dos palabras (S33).
  final WordEntry? secondWord;

  /// The one of the two words the impostor sees in Dos palabras (S33).
  final String? impostorWord;
  final Category? category;

  /// The current Preguntas pair; the impostor gets [QuestionPair.impostor]
  /// and everyone else [QuestionPair.citizens] (S28). Redealt when a round
  /// continues after an elimination.
  QuestionPair? questionPair;
  final Set<int> impostors;
  final List<int> speakingOrder;
  final GameMode mode;
  final bool hintsOn;
  final int? mrWhite;
  final int? bufon;

  /// Public Maestro who knows the word in Infiltrado (S34).
  final int? maestro;

  /// Secret Infiltrado who also knows the word in Infiltrado (S34).
  final int? infiltrado;
  final String? fakeWord;

  /// The 16 words shown in Camaleón, including the secret word (S32).
  final List<String>? camaleonGrid;

  /// Both secret words in Dos palabras, in card order (S33).
  List<String>? get dosPalabras =>
      secondWord == null ? null : [word!.word, secondWord!.word];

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

  /// Mr. White plays on the impostors' side for parity while still in (S25).
  bool get mrWhiteAlive => mrWhite != null && !eliminated.contains(mrWhite);

  /// Remaining players on the impostors' side, Mr. White included (S25).
  int get evilLeft => impostorsLeft + (mrWhiteAlive ? 1 : 0);

  /// Remaining citizens; Bufón counts as a citizen while alive (S25).
  int get citizensLeft => speakingOrder.length - eliminated.length - evilLeft;

  RoleCard cardFor(int player) {
    if (player == mrWhite) {
      return const RoleCard(
        isImpostor: false,
        showsImpostorLabel: false,
        text: null,
        categoryName: null,
        isMrWhite: true,
      );
    }
    if (mode == GameMode.questions) {
      final pair = questionPair!;
      if (player == bufon) {
        return RoleCard(
          isImpostor: false,
          showsImpostorLabel: false,
          text: pair.citizens,
          categoryName: null,
          isBufon: true,
        );
      }
      final isImpostor = impostors.contains(player);
      return RoleCard(
        isImpostor: isImpostor,
        showsImpostorLabel: false,
        text: isImpostor ? pair.impostor : pair.citizens,
        categoryName: null,
      );
    }
    if (mode == GameMode.infiltrado) {
      if (player == maestro) {
        return RoleCard(
          isImpostor: false,
          showsImpostorLabel: false,
          text: word!.word,
          categoryName: category?.name,
          isMaestro: true,
        );
      }
      if (player == infiltrado) {
        return RoleCard(
          isImpostor: false,
          showsImpostorLabel: false,
          text: word!.word,
          categoryName: category?.name,
          isInfiltrado: true,
        );
      }
      return const RoleCard(
        isImpostor: false,
        showsImpostorLabel: false,
        text: null,
        categoryName: null,
      );
    }
    if (player == bufon) {
      return RoleCard(
        isImpostor: false,
        showsImpostorLabel: false,
        text: word!.word,
        secondWord: secondWord?.word,
        categoryName: category!.name,
        isBufon: true,
      );
    }
    final isImpostor = impostors.contains(player);
    if (!isImpostor) {
      return RoleCard(
        isImpostor: false,
        showsImpostorLabel: false,
        text: word!.word,
        secondWord: secondWord?.word,
        categoryName: category!.name,
      );
    }
    if (mode == GameMode.camaleon) {
      return RoleCard(
        isImpostor: true,
        showsImpostorLabel: true,
        text: null,
        categoryName: category!.name,
      );
    }
    if (mode == GameMode.incognito) {
      return RoleCard(
        isImpostor: true,
        showsImpostorLabel: false,
        text: fakeWord,
        categoryName: category!.name,
      );
    }
    if (mode == GameMode.dosPalabras) {
      return RoleCard(
        isImpostor: true,
        showsImpostorLabel: true,
        text: impostorWord,
        categoryName: category!.name,
      );
    }
    return RoleCard(
      isImpostor: true,
      showsImpostorLabel: true,
      text: hintsOn ? word!.hint : null,
      categoryName: category!.name,
    );
  }
}

/// What a vote did to the round (S10, S25).
enum VoteOutcome {
  /// Nobody won yet: another clue round with the same word.
  continues,

  /// Impostors reached parity with the citizens.
  impostorsWin,

  /// An impostor is out; call [Game.finishEscape] with their guess.
  impostorCaught,

  /// Mr. White is out; call [Game.finishEscape] with his guess (S25).
  mrWhiteCaught,

  /// Bufón was voted out: he wins the round alone (S25).
  bufonWins,

  /// The last evil player was voted out in Preguntas (S28).
  citizensWin,

  /// The Infiltrado was voted out: everyone else scores +1 (S34).
  infiltradoCaught,

  /// Someone else was voted out: only the Infiltrado scores +2 (S34).
  infiltradoWon,
}

enum RoundWinner { citizens, impostors, mrWhite, bufon }

class RoundResult {
  const RoundResult({
    required this.eliminated,
    required this.escapeGuessed,
    required this.citizensWin,
    required this.impostors,
    this.mrWhiteWon = false,
    this.bufonWon = false,
    this.timedOut = false,
    this.infiltradoCaught = false,
    this.infiltradoWon = false,
    this.infiltradoTimedOut = false,
    this.gains = const {},
  });

  /// Players voted out, in order; the last one ended the round.
  final List<int> eliminated;
  final bool escapeGuessed;
  final bool citizensWin;
  final Set<int> impostors;

  /// Mr. White guessed the word and won the round alone (S25).
  final bool mrWhiteWon;

  /// Bufón was voted out and won the round alone (S25).
  final bool bufonWon;

  /// Contrarreloj reached 0:00 before a vote was confirmed (S31).
  final bool timedOut;

  /// Infiltrado outcome flags (S34).
  final bool infiltradoCaught;
  final bool infiltradoWon;
  final bool infiltradoTimedOut;

  /// Points each player earned this round, keyed by player index.
  final Map<int, int> gains;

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
  final List<String> usedQuestions = [];
  int? _lastMaestro;

  Round? get current => rounds.isEmpty ? null : rounds.last;
  bool get isOver =>
      rounds.length >= settings.rounds && current?.result != null;

  Round startRound() {
    if (isOver) throw StateError('The game is over');
    if (current != null && current!.result == null) {
      throw StateError('Resolve the current round first');
    }
    final questions = settings.mode == GameMode.questions;
    Category? category;
    WordEntry? word;
    WordEntry? secondWord;
    String? impostorWord;
    QuestionPair? questionPair;
    List<String>? camaleonGrid;
    if (questions) {
      questionPair = _pickQuestion();
      usedQuestions.add(questionPair.key);
    } else if (settings.mode == GameMode.camaleon) {
      final picked = _pickCamaleon();
      category = picked.$1;
      word = picked.$2;
      camaleonGrid = picked.$3;
      usedWords.add(word.word);
    } else if (settings.mode == GameMode.dosPalabras) {
      final picked = _pickDosPalabras();
      category = picked.$1;
      word = picked.$2;
      secondWord = picked.$3;
      usedWords
        ..add(word.word)
        ..add(secondWord.word);
      impostorWord = _random.nextBool() ? word.word : secondWord.word;
    } else {
      final picked = _pickWord();
      category = picked.$1;
      word = picked.$2;
      usedWords.add(word.word);
    }

    final n = settings.players.length;
    final maxImps = maxImpostorsFor(n, mrWhite: settings.mrWhite);
    final count = settings.mode == GameMode.infiltrado
        ? 0
        : settings.mode == GameMode.chaos
        ? (maxImps <= 0 ? 0 : 1 + _random.nextInt(maxImps))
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
    final impostors = settings.mode == GameMode.infiltrado
        ? <int>{}
        : seats.take(count).toSet();
    final order = List.generate(n, (i) => i)..shuffle(_random);

    int? maestroSeat;
    int? infiltradoSeat;
    if (settings.mode == GameMode.infiltrado) {
      final candidates = [
        for (var i = 0; i < n; i++)
          if (i != _lastMaestro) i,
      ];
      final pool = candidates.isEmpty ? List.generate(n, (i) => i) : candidates;
      maestroSeat = pool[_random.nextInt(pool.length)];
      _lastMaestro = maestroSeat;
      final rest = [
        for (var i = 0; i < n; i++)
          if (i != maestroSeat) i,
      ];
      infiltradoSeat = rest[_random.nextInt(rest.length)];
    }

    int? mrWhiteSeat;
    int? bufonSeat;
    if (settings.mrWhite || settings.bufon) {
      final rest = [
        for (var i = 0; i < n; i++)
          if (!impostors.contains(i)) i,
      ]..shuffle(_random);
      var cursor = 0;
      if (settings.mrWhite) mrWhiteSeat = rest[cursor++];
      if (settings.bufon) bufonSeat = rest[cursor++];
    }

    String? fake;
    if (settings.mode == GameMode.incognito) {
      final others = category!.words
          .where((w) => w.word != word!.word)
          .toList();
      fake = others[_random.nextInt(others.length)].word;
    }

    final round = Round(
      number: rounds.length + 1,
      word: word,
      secondWord: secondWord,
      impostorWord: impostorWord,
      category: category,
      questionPair: questionPair,
      impostors: impostors,
      speakingOrder: order,
      mode: settings.mode,
      hintsOn: settings.hintsOn,
      mrWhite: mrWhiteSeat,
      bufon: bufonSeat,
      maestro: maestroSeat,
      infiltrado: infiltradoSeat,
      fakeWord: fake,
      camaleonGrid: camaleonGrid,
    );
    rounds.add(round);
    return round;
  }

  /// Votes [player] out of the current round (S10, S25). Impostors win at
  /// parity; voting out any impostor opens their last-chance guess; voting
  /// out Mr. White opens his; voting out Bufón ends the round in his favor.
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
    if (round.mode == GameMode.infiltrado) {
      if (player == round.maestro) {
        throw StateError('The Maestro cannot be voted out');
      }
      round.eliminated.add(player);
      if (player == round.infiltrado) {
        _finishInfiltrado(round, caught: true);
        return VoteOutcome.infiltradoCaught;
      }
      _finishInfiltrado(round, won: true);
      return VoteOutcome.infiltradoWon;
    }
    round.eliminated.add(player);
    if (round.bufon == player) {
      _finish(round, RoundWinner.bufon);
      return VoteOutcome.bufonWins;
    }
    if (round.mode == GameMode.questions) {
      // Preguntas has no word to guess: caught impostors and Mr. White just
      // leave, with no last chance (S28).
      final wasEvil =
          round.mrWhite == player || round.impostors.contains(player);
      if (!wasEvil && round.evilLeft >= round.citizensLeft) {
        _finish(round, RoundWinner.impostors);
        return VoteOutcome.impostorsWin;
      }
      if (round.impostorsLeft == 0 && !round.mrWhiteAlive) {
        _finish(round, RoundWinner.citizens);
        return VoteOutcome.citizensWin;
      }
      _dealQuestion(round);
      return VoteOutcome.continues;
    }
    if (round.mrWhite == player) {
      round.awaitingEscapeGuess = true;
      return VoteOutcome.mrWhiteCaught;
    }
    if (round.impostors.contains(player)) {
      round.awaitingEscapeGuess = true;
      return VoteOutcome.impostorCaught;
    }
    if (round.evilLeft >= round.citizensLeft) {
      _finish(round, RoundWinner.impostors);
      return VoteOutcome.impostorsWin;
    }
    return VoteOutcome.continues;
  }

  /// Settles a caught impostor's or Mr. White's guess (L11, S16, S25).
  /// Returns null when the round goes on with the same word.
  RoundResult? finishEscape({required bool guessed}) {
    final round = current;
    if (round == null || !round.awaitingEscapeGuess) {
      throw StateError('No last-chance guess is pending');
    }
    round.awaitingEscapeGuess = false;
    final caught = round.eliminated.last;
    if (round.mrWhite == caught) {
      if (guessed) {
        return _finish(round, RoundWinner.mrWhite, escapeGuessed: true);
      }
      if (round.impostorsLeft == 0) {
        return _finish(round, RoundWinner.citizens);
      }
      return null;
    }
    if (guessed) {
      return _finish(round, RoundWinner.impostors, escapeGuessed: true);
    }
    if (round.impostorsLeft == 0 && !round.mrWhiteAlive) {
      return _finish(round, RoundWinner.citizens);
    }
    return null;
  }

  /// Ends the round on a Contrarreloj timeout: the impostors' team wins with
  /// the usual scoring, including a surviving Mr. White, never the Bufón
  /// (S31).
  RoundResult timeOut() {
    final round = current;
    if (round == null ||
        round.mode == GameMode.infiltrado ||
        round.result != null ||
        round.awaitingEscapeGuess) {
      throw StateError('No vote is open');
    }
    return _finish(round, RoundWinner.impostors, timedOut: true);
  }

  /// Ends an Infiltrado question phase on 4:00 timeout: nobody scores
  /// (S34).
  RoundResult infiltradoTimeOut() {
    final round = current;
    if (round == null ||
        round.mode != GameMode.infiltrado ||
        round.result != null ||
        round.awaitingEscapeGuess) {
      throw StateError('No Infiltrado round is open');
    }
    return _finishInfiltrado(round, timedOut: true);
  }

  RoundResult _finishInfiltrado(
    Round round, {
    bool caught = false,
    bool won = false,
    bool timedOut = false,
  }) {
    final gains = <int, int>{};
    void award(int player, int points) {
      scores[player] = scores[player]! + points;
      gains[player] = (gains[player] ?? 0) + points;
    }

    final infiltrado = round.infiltrado!;
    if (caught) {
      for (var i = 0; i < settings.players.length; i++) {
        if (i != infiltrado) award(i, 1);
      }
    } else if (won) {
      award(infiltrado, 2);
    }
    return round.result = RoundResult(
      eliminated: List.unmodifiable(round.eliminated),
      escapeGuessed: false,
      citizensWin: caught,
      impostors: const {},
      infiltradoCaught: caught,
      infiltradoWon: won,
      infiltradoTimedOut: timedOut,
      gains: Map.unmodifiable(gains),
    );
  }

  /// Awards the round's points. Impostors and citizens get +1 each
  /// (eliminated winners included); a surviving Mr. White scores +1 with a
  /// winning impostor side; Mr. White alone gets +2 and Bufón alone +3 (S25).
  RoundResult _finish(
    Round round,
    RoundWinner winner, {
    bool escapeGuessed = false,
    bool timedOut = false,
  }) {
    final gains = <int, int>{};
    void award(int player, int points) {
      scores[player] = scores[player]! + points;
      gains[player] = (gains[player] ?? 0) + points;
    }

    switch (winner) {
      case RoundWinner.citizens:
        for (var i = 0; i < settings.players.length; i++) {
          if (!round.impostors.contains(i) && i != round.mrWhite) award(i, 1);
        }
      case RoundWinner.impostors:
        for (final i in round.impostors) {
          award(i, 1);
        }
        if (round.mrWhiteAlive) award(round.mrWhite!, 1);
      case RoundWinner.mrWhite:
        award(round.mrWhite!, 2);
      case RoundWinner.bufon:
        award(round.bufon!, 3);
    }
    return round.result = RoundResult(
      eliminated: List.unmodifiable(round.eliminated),
      escapeGuessed: escapeGuessed,
      citizensWin: winner == RoundWinner.citizens,
      impostors: round.impostors,
      mrWhiteWon: winner == RoundWinner.mrWhite,
      bufonWon: winner == RoundWinner.bufon,
      timedOut: timedOut,
      gains: Map.unmodifiable(gains),
    );
  }

  QuestionPair _dealQuestion(Round round) {
    final pair = _pickQuestion();
    usedQuestions.add(pair.key);
    round.questionPair = pair;
    return pair;
  }

  QuestionPair _pickQuestion() {
    final used = usedQuestions.toSet();
    var options = QuestionBank.all
        .where((q) => !used.contains(q.key) && !_recent.contains(q.key))
        .toList();
    if (options.isEmpty) {
      options = QuestionBank.all.where((q) => !used.contains(q.key)).toList();
    }
    if (options.isEmpty) options = QuestionBank.all;
    return options[_random.nextInt(options.length)];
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

  /// Picks two different words from the same selected category, avoiding
  /// recent and already used words when possible (S33).
  (Category, WordEntry, WordEntry) _pickDosPalabras() {
    final categories = [
      for (final c in Catalog.byIds(settings.categoryIds))
        if (c.words.length >= 2) c,
    ];
    final used = usedWords.map(normalizeWord).toSet();
    final freshPairs = <(Category, WordEntry, WordEntry)>[];
    final unusedPairs = <(Category, WordEntry, WordEntry)>[];
    final allPairs = <(Category, WordEntry, WordEntry)>[];
    for (final c in categories) {
      for (var i = 0; i < c.words.length; i++) {
        for (var j = i + 1; j < c.words.length; j++) {
          final a = c.words[i];
          final b = c.words[j];
          final aNorm = normalizeWord(a.word);
          final bNorm = normalizeWord(b.word);
          if (aNorm == bNorm) continue;
          final pair = (c, a, b);
          allPairs.add(pair);
          final aUsed = used.contains(aNorm);
          final bUsed = used.contains(bNorm);
          if (!aUsed && !bUsed) {
            unusedPairs.add(pair);
            if (!_recent.contains(aNorm) && !_recent.contains(bNorm)) {
              freshPairs.add(pair);
            }
          }
        }
      }
    }
    final pool = freshPairs.isNotEmpty
        ? freshPairs
        : unusedPairs.isNotEmpty
        ? unusedPairs
        : allPairs;
    if (pool.isEmpty) {
      throw StateError('Dos palabras needs a category with two words');
    }
    final picked = pool[_random.nextInt(pool.length)];
    return _random.nextBool()
        ? (picked.$1, picked.$2, picked.$3)
        : (picked.$1, picked.$3, picked.$2);
  }

  /// Picks one selected category with at least 16 words, one secret word
  /// (avoiding recent and already used secrets) and 15 other distinct words
  /// from that category, shuffled into the 4×4 grid (S32).
  (Category, WordEntry, List<String>) _pickCamaleon() {
    final eligible = [
      for (final c in Catalog.byIds(settings.categoryIds))
        if (c.words.length >= camaleonGridSize) c,
    ];
    final category = eligible[_random.nextInt(eligible.length)];
    final used = usedWords.map(normalizeWord).toSet();
    var secretOptions = category.words
        .where(
          (w) =>
              !used.contains(normalizeWord(w.word)) &&
              !_recent.contains(normalizeWord(w.word)),
        )
        .toList();
    if (secretOptions.isEmpty) {
      secretOptions = category.words
          .where((w) => !used.contains(normalizeWord(w.word)))
          .toList();
    }
    if (secretOptions.isEmpty) secretOptions = category.words.toList();
    final secret = secretOptions[_random.nextInt(secretOptions.length)];
    final secretNorm = normalizeWord(secret.word);
    final others =
        category.words
            .where((w) => normalizeWord(w.word) != secretNorm)
            .toList()
          ..shuffle(_random);
    final grid = [
      secret.word,
      ...others.take(camaleonGridSize - 1).map((w) => w.word),
    ]..shuffle(_random);
    return (category, secret, List.unmodifiable(grid));
  }
}
