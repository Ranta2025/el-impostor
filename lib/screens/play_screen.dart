import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../characters/suspects.dart';
import '../content/catalog.dart';
import '../game/game.dart';
import '../game/prefs.dart';
import '../theme/palettes.dart';
import '../ui/aurora_background.dart';
import '../ui/countdown.dart';
import '../ui/drawing_canvas.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import '../ui/word_grid.dart';

enum _Phase {
  grid,
  maestro,
  handoff,
  clue,
  drawing,
  answering,
  revealQuestion,
  infiltradoQuestions,
  vote,
  eliminated,
  result,
  finalPodium,
}

class PlayScreen extends StatefulWidget {
  const PlayScreen({
    super.key,
    required this.game,
    required this.prefs,
    required this.createGame,
  });

  final Game game;
  final AppPrefs prefs;
  final GameFactory createGame;

  @override
  State<PlayScreen> createState() => _PlayScreenState();
}

class _PlayScreenState extends State<PlayScreen>
    with SingleTickerProviderStateMixin {
  late Game _game;
  late Round _round;
  _Phase _phase = _Phase.handoff;
  int _handoffIndex = 0;
  bool _pressing = false;

  /// How far the handoff card is lifted, in pixels (S11).
  double _lift = 0;
  double _maxLift = 1;
  bool _liftedFar = false;
  late final AnimationController _drop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 420),
  );
  Animation<double>? _dropAnimation;
  bool _confirmingExit = false;

  /// Set by a button handler until the next frame, so a second tap that
  /// lands before the rebuild cannot run a transition twice.
  bool _locked = false;
  bool _revealedOnce = false;
  int _speakerIndex = 0;
  int _secondsLeft = 30;
  Timer? _timer;
  int? _selectedAccused;
  int? _accused;

  /// Dibujo state (S24): the canvas strokes live only for the current round.
  int _lap = 0;
  int _lapTotal = 2;
  int _drawTurn = 0;
  List<DrawingStroke> _strokes = [];
  DrawingStroke? _pendingStroke;
  int _voteSerial = 0;

  @override
  void initState() {
    super.initState();
    _game = widget.game;
    _round = _game.current ?? _game.startRound();
    if (_game.settings.mode == GameMode.camaleon) {
      _phase = _Phase.grid;
    } else if (_game.settings.mode == GameMode.infiltrado) {
      _phase = _Phase.maestro;
    }
  }

  @override
  void dispose() {
    _drop.dispose();
    _timer?.cancel();
    super.dispose();
  }

  bool _takeLock() {
    if (_locked) return false;
    _locked = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _locked = false);
    return true;
  }

  void _resetRoundState(Round next) {
    _round = next;
    _phase = _game.settings.mode == GameMode.camaleon
        ? _Phase.grid
        : _game.settings.mode == GameMode.infiltrado
        ? _Phase.maestro
        : _Phase.handoff;
    _handoffIndex = 0;
    _pressing = false;
    _lift = 0;
    _liftedFar = false;
    _drop.stop();
    _dropAnimation = null;
    _revealedOnce = false;
    _speakerIndex = 0;
    _secondsLeft = 30;
    _selectedAccused = null;
    _accused = null;
    _lap = 0;
    _lapTotal = 2;
    _drawTurn = 0;
    _strokes = [];
    _pendingStroke = null;
  }

  void _startTimer() {
    _timer?.cancel();
    _secondsLeft = 30;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_secondsLeft <= 1) {
        timer.cancel();
        setState(() => _secondsLeft = 0);
      } else {
        setState(() => _secondsLeft--);
      }
    });
  }

  void _liftStart(DragStartDetails _) {
    if (_phase != _Phase.handoff) return;
    // Grabbing the card mid-drop keeps whatever the last lift earned.
    _cancelDrop(keepSeen: true);
    setState(() => _pressing = true);
  }

  /// Stops a running drop animation and releases its listener. A drop that
  /// was interrupted counts as finished when [keepSeen] is true.
  void _cancelDrop({required bool keepSeen}) {
    final animation = _dropAnimation;
    if (animation == null) return;
    _dropAnimation = null;
    animation.removeListener(_onDropTick);
    _drop.stop();
    if (keepSeen && _liftedFar) _revealedOnce = true;
  }

  void _onDropTick() {
    final animation = _dropAnimation;
    if (animation == null || !mounted) return;
    setState(() => _lift = animation.value);
  }

  void _liftUpdate(DragUpdateDetails details) {
    if (!_pressing) return;
    final next = (_lift - details.delta.dy).clamp(0.0, _maxLift);
    final crossed = !_liftedFar && next >= _maxLift * 0.45;
    setState(() {
      _lift = next;
      if (crossed) _liftedFar = true;
    });
    if (crossed) HapticFeedback.selectionClick();
  }

  void _liftEnd([DragEndDetails? _]) {
    if (!_pressing) return;
    final seen = _liftedFar;
    void settle() {
      if (!mounted) return;
      setState(() {
        _lift = 0;
        _pressing = false;
        _liftedFar = false;
        if (seen) _revealedOnce = true;
      });
    }

    if (!ImpostorScope.of(context).animations || _lift == 0) {
      settle();
      return;
    }
    final animation = Tween<double>(begin: _lift, end: 0).animate(
      CurvedAnimation(parent: _drop, curve: Curves.bounceOut),
    )..addListener(_onDropTick);
    _dropAnimation = animation;
    _drop.forward(from: 0).whenCompleteOrCancel(() {
      if (!mounted || _dropAnimation != animation) return;
      animation.removeListener(_onDropTick);
      _dropAnimation = null;
      settle();
    });
  }

  List<int> get _handoffPlayers => [
    for (var i = 0; i < _game.settings.players.length; i++)
      if (!_round.eliminated.contains(i)) i,
  ];

  void _advanceHandoff() {
    if (_phase != _Phase.handoff || !_revealedOnce || !_takeLock()) return;
    if (_handoffIndex >= _handoffPlayers.length - 1) {
      _startClue();
      return;
    }
    setState(() {
      _handoffIndex++;
      _pressing = false;
      _lift = 0;
      _liftedFar = false;
      _drop.stop();
      _dropAnimation = null;
      _revealedOnce = false;
    });
  }

  void _enterClue() {
    if (!_takeLock()) return;
    final mode = _game.settings.mode;
    if (mode == GameMode.questions && _phase == _Phase.eliminated) {
      // Continuing Preguntas re-deals a new pair and repeats the peek handoff
      // for the remaining players (S28).
      setState(() => _resetRoundState(_round));
      return;
    }
    if (mode == GameMode.drawing) {
      _startDrawing(continueRound: _phase == _Phase.eliminated);
      return;
    }
    _startClue();
  }

  /// Starts a clue round without taking the tap lock (internal transitions).
  void _startClue() {
    if (_phase != _Phase.handoff &&
        _phase != _Phase.clue &&
        _phase != _Phase.eliminated) {
      return;
    }
    if (_game.settings.mode == GameMode.drawing) {
      _startDrawing(continueRound: _phase == _Phase.eliminated);
      return;
    }
    if (_game.settings.mode == GameMode.questions) {
      _startAnswer();
      return;
    }
    if (_game.settings.mode == GameMode.infiltrado) {
      _startInfiltradoQuestions();
      return;
    }
    _startTimer();
    setState(() {
      _phase = _Phase.clue;
      _speakerIndex = 0;
      _pressing = false;
    });
  }

  void _startInfiltradoQuestions() {
    _timer?.cancel();
    _timer = null;
    setState(() {
      _phase = _Phase.infiltradoQuestions;
      _pressing = false;
      _selectedAccused = null;
    });
  }

  void _infiltradoGuessed() {
    if (_phase != _Phase.infiltradoQuestions ||
        _game.current?.result != null ||
        !_takeLock()) {
      return;
    }
    setState(() {
      _phase = _Phase.vote;
      _selectedAccused = null;
      _pressing = false;
      _voteSerial++;
    });
  }

  void _timeOutInfiltrado() {
    if (_phase != _Phase.infiltradoQuestions || _game.current?.result != null) {
      return;
    }
    _game.infiltradoTimeOut();
    _rememberWord();
    setState(() {
      _selectedAccused = null;
      _phase = _Phase.result;
    });
  }

  void _startAnswer() {
    _timer?.cancel();
    _timer = null;
    setState(() {
      _phase = _Phase.answering;
      _speakerIndex = 0;
      _pressing = false;
    });
  }

  void _nextAnswer() {
    if (_phase != _Phase.answering || !_takeLock()) return;
    if (_speakerIndex >= _round.activeOrder.length - 1) {
      setState(() => _phase = _Phase.revealQuestion);
      return;
    }
    setState(() {
      _speakerIndex++;
      _pressing = false;
    });
  }

  void _startDrawing({required bool continueRound}) {
    _timer?.cancel();
    _timer = null;
    setState(() {
      if (continueRound) {
        _lap++;
        _lapTotal++;
      } else {
        _lap = 0;
        _lapTotal = 2;
        _strokes = [];
      }
      _pendingStroke = null;
      _drawTurn = 0;
      _phase = _Phase.drawing;
      _pressing = false;
    });
  }

  void _onStrokeComplete(List<Offset> points) {
    if (_phase != _Phase.drawing || _pendingStroke != null) return;
    final order = _round.activeOrder;
    if (_drawTurn < 0 || _drawTurn >= order.length) return;
    final playerIndex = order[_drawTurn];
    setState(() {
      _pendingStroke = DrawingStroke(
        player: playerIndex,
        color: _game.settings.players[playerIndex].suspect.color,
        points: points,
      );
    });
  }

  void _clearStroke() {
    if (_phase != _Phase.drawing || _pendingStroke == null || !_takeLock()) {
      return;
    }
    setState(() => _pendingStroke = null);
  }

  void _confirmStroke() {
    if (_phase != _Phase.drawing || _pendingStroke == null || !_takeLock()) {
      return;
    }
    final order = _round.activeOrder;
    final lastTurn = _drawTurn == order.length - 1;
    final lastLap = _lap == _lapTotal - 1;
    final pending = _pendingStroke!;
    if (lastTurn && lastLap) {
      setState(() {
        _strokes = [..._strokes, pending];
        _pendingStroke = null;
      });
      _openVote();
      return;
    }
    setState(() {
      _strokes = [..._strokes, pending];
      _pendingStroke = null;
      if (lastTurn) {
        _lap++;
        _drawTurn = 0;
      } else {
        _drawTurn++;
      }
    });
  }

  void _nextSpeaker() {
    if (_phase != _Phase.clue || !_takeLock()) return;
    if (_speakerIndex >= _round.activeOrder.length - 1) {
      _openVote();
      return;
    }
    _startTimer();
    setState(() {
      _speakerIndex++;
      _pressing = false;
    });
  }

  void _enterVote() {
    if (!_takeLock()) return;
    _openVote();
  }

  void _startHandoff() {
    if ((_phase != _Phase.grid && _phase != _Phase.maestro) || !_takeLock()) {
      return;
    }
    setState(() {
      _phase = _Phase.handoff;
      _handoffIndex = 0;
      _pressing = false;
      _lift = 0;
      _liftedFar = false;
      _drop.stop();
      _dropAnimation = null;
      _revealedOnce = false;
    });
  }

  void _openVote() {
    if (_phase != _Phase.clue &&
        _phase != _Phase.drawing &&
        _phase != _Phase.revealQuestion) {
      return;
    }
    _timer?.cancel();
    _timer = null;
    setState(() {
      _phase = _Phase.vote;
      _selectedAccused = null;
      _pressing = false;
      _voteSerial++;
    });
  }

  void _timeOutVote() {
    if (_phase != _Phase.vote || _game.current?.result != null) return;
    _game.timeOut();
    _rememberWord();
    setState(() {
      _selectedAccused = null;
      _phase = _Phase.result;
    });
  }

  void _revealAccused() {
    final accused = _selectedAccused;
    if (_phase != _Phase.vote || accused == null || !_takeLock()) return;
    _selectedAccused = null;
    final outcome = _game.eliminate(accused);
    if (outcome == VoteOutcome.impostorsWin ||
        outcome == VoteOutcome.citizensWin ||
        outcome == VoteOutcome.bufonWins ||
        outcome == VoteOutcome.infiltradoCaught ||
        outcome == VoteOutcome.infiltradoWon) {
      _rememberWord();
    }
    setState(() {
      _accused = accused;
      _phase = outcome == VoteOutcome.continues
          ? _Phase.eliminated
          : _Phase.result;
    });
  }

  void _finishEscape(bool guessed) {
    if (_phase != _Phase.result ||
        !_round.awaitingEscapeGuess ||
        !_takeLock()) {
      return;
    }
    final result = _game.finishEscape(guessed: guessed);
    if (result != null) _rememberWord();
    setState(() => _phase = result == null ? _Phase.eliminated : _Phase.result);
  }

  void _rememberWord() {
    final keys = switch (_game.settings.mode) {
      GameMode.questions => [normalizeWord(_round.questionPair!.citizens)],
      GameMode.dosPalabras => [
        normalizeWord(_round.word!.word),
        normalizeWord(_round.secondWord!.word),
      ],
      _ => [normalizeWord(_round.word!.word)],
    };
    unawaited(widget.prefs.rememberWords(keys));
  }

  void _nextRound() {
    if (_phase != _Phase.result ||
        _game.isOver ||
        _game.current?.result == null ||
        !_takeLock()) {
      return;
    }
    _timer?.cancel();
    _timer = null;
    final next = _game.startRound();
    setState(() => _resetRoundState(next));
  }

  void _playAgain() {
    if (_phase != _Phase.finalPodium || !_takeLock()) return;
    _timer?.cancel();
    _timer = null;
    final fresh = widget.createGame(_game.settings, widget.prefs.recentWords);
    final next = fresh.startRound();
    setState(() {
      _game = fresh;
      _resetRoundState(next);
    });
  }

  void _showFinalPodium() {
    if (_phase != _Phase.result ||
        _game.current?.result == null ||
        !_takeLock()) {
      return;
    }
    _timer?.cancel();
    _timer = null;
    setState(() => _phase = _Phase.finalPodium);
  }

  Future<bool> _confirmExit() async {
    if (_confirmingExit) return false;
    _confirmingExit = true;
    final p = ImpostorScope.of(context).palette;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: p.background,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: p.edge),
        ),
        title: Text('¿Salir de la partida?', style: titleStyle(p, size: 20)),
        content: Text(
          'Se pierde la ronda actual.',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: p.soft,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(
              'Cancelar',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: p.foreground,
              ),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              'Salir',
              style: TextStyle(fontWeight: FontWeight.w900, color: p.accent),
            ),
          ),
        ],
      ),
    );
    _confirmingExit = false;
    return result ?? false;
  }

  void _showScoreSheet() {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final p = ImpostorScope.of(sheetContext).palette;
        final players = _game.settings.players;
        final entries =
            [
              for (var i = 0; i < players.length; i++)
                (index: i, score: _game.scores[i]!),
            ]..sort((a, b) {
              final byScore = b.score.compareTo(a.score);
              return byScore != 0 ? byScore : a.index.compareTo(b.index);
            });
        return Container(
          decoration: BoxDecoration(
            color: p.background,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border.all(color: p.edge),
          ),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Text('Marcador', style: titleStyle(p, size: 22)),
                    const Spacer(),
                    GlassIconButton(
                      icon: Icon(Icons.close, size: 18, color: p.foreground),
                      tooltip: 'Cerrar',
                      onTap: () => Navigator.of(sheetContext).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.6,
                  ),
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        for (var rank = 0; rank < entries.length; rank++)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 24,
                                  child: Text(
                                    '${1 + entries.where((e) => e.score > entries[rank].score).length}',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w900,
                                      color: p.soft,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                SuspectAvatar(
                                  suspect: players[entries[rank].index].suspect,
                                  size: 32,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    players[entries[rank].index].name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w800,
                                      color: p.foreground,
                                    ),
                                  ),
                                ),
                                Text(
                                  '${entries[rank].score}',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    color: p.accent,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (_phase == _Phase.finalPodium) {
          navigator.pop();
          return;
        }
        final leave = await _confirmExit();
        if (leave && mounted) navigator.pop();
      },
      child: Scaffold(
        backgroundColor: p.background,
        body: AuroraBackground(
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: switch (_phase) {
                  _Phase.grid => _buildGrid(context, p),
                  _Phase.maestro => _buildMaestro(context, p),
                  _Phase.handoff => _buildHandoff(context, p),
                  _Phase.clue => _buildClue(context, p),
                  _Phase.drawing => _buildDrawing(context, p),
                  _Phase.answering => _buildAnswer(context, p),
                  _Phase.revealQuestion => _buildRevealQuestion(context, p),
                  _Phase.infiltradoQuestions => _buildInfiltradoQuestions(
                    context,
                    p,
                  ),
                  _Phase.vote => _buildVote(context, p),
                  _Phase.eliminated => _buildEliminated(context, p),
                  _Phase.result => _buildResult(context, p),
                  _Phase.finalPodium => _buildFinalPodium(context, p),
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _roundChip(ImpostorPalette p) {
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: p.foreground.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.edge, width: 1.5),
        ),
        child: Text(
          'RONDA ${_round.number} DE ${_game.settings.rounds}',
          style: kickerStyle(p, color: p.foreground).copyWith(letterSpacing: 1),
        ),
      ),
    );
  }

  Widget _buildGrid(BuildContext context, ImpostorPalette p) {
    final grid = _round.camaleonGrid!;
    return Column(
      children: [
        Expanded(
          child: _FillScroll(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
            children: [
              _roundChip(p),
              const Spacer(),
              const SizedBox(height: 14),
              Text(
                'ESTAS SON LAS 16 PALABRAS',
                textAlign: TextAlign.center,
                style: kickerStyle(p, color: p.accent).copyWith(fontSize: 13),
              ),
              const SizedBox(height: 8),
              Text(
                _round.category!.name,
                textAlign: TextAlign.center,
                style: titleStyle(p, size: 36),
              ),
              const SizedBox(height: 16),
              WordGrid(
                key: const ValueKey('word-grid'),
                words: grid,
                cellHeight: 46,
              ),
              const Spacer(flex: 2),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: PillButton(
            label: 'Repartir cartas',
            expand: true,
            onPressed: _startHandoff,
          ),
        ),
      ],
    );
  }

  Widget _buildMaestro(BuildContext context, ImpostorPalette p) {
    final maestro = _game.settings.players[_round.maestro!];
    return Column(
      children: [
        Expanded(
          child: _FillScroll(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
            children: [
              _roundChip(p),
              const Spacer(),
              const SizedBox(height: 14),
              Center(
                child: _ImpostorBadge(
                  player: maestro,
                  size: 132,
                  expression: Expression.normal,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '${maestro.name} es el MAESTRO',
                textAlign: TextAlign.center,
                style: titleStyle(p, size: 36),
              ),
              const SizedBox(height: 10),
              Text(
                'El Maestro sabe la palabra y solo responde Sí, No o No sé.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: p.soft,
                ),
              ),
              const Spacer(flex: 2),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: PillButton(
            label: 'Repartir cartas',
            expand: true,
            onPressed: _startHandoff,
          ),
        ),
      ],
    );
  }

  Widget _buildInfiltradoQuestions(BuildContext context, ImpostorPalette p) {
    final category = _round.category!;
    return Column(
      children: [
        Expanded(
          child: _FillScroll(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
            children: [
              _roundChip(p),
              const Spacer(),
              const SizedBox(height: 14),
              Text(
                'CATEGORÍA',
                textAlign: TextAlign.center,
                style: kickerStyle(p, color: p.accent).copyWith(fontSize: 13),
              ),
              const SizedBox(height: 6),
              Text(
                category.name,
                textAlign: TextAlign.center,
                style: titleStyle(p, size: 38),
              ),
              const SizedBox(height: 20),
              VoteCountdown(
                key: ValueKey('infiltrado-countdown-$_voteSerial'),
                seconds: 240,
                onTimeout: _timeOutInfiltrado,
              ),
              const Spacer(flex: 2),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: PillButton(
            label: '¡La adivinaron!',
            expand: true,
            onPressed: _infiltradoGuessed,
          ),
        ),
      ],
    );
  }

  Widget _buildHandoff(BuildContext context, ImpostorPalette p) {
    final players = _game.settings.players;
    final alive = _handoffPlayers;
    final playerIndex = alive[_handoffIndex];
    final player = players[playerIndex];
    final card = _round.cardFor(playerIndex);
    final isLast = _handoffIndex == alive.length - 1;
    final nextName = isLast ? null : players[alive[_handoffIndex + 1]].name;
    final isDrawing = _game.settings.mode == GameMode.drawing;
    final isQuestions = _game.settings.mode == GameMode.questions;
    final isInfiltrado = _game.settings.mode == GameMode.infiltrado;
    const liftLabel = 'Levantá la carta para espiar';

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GlassIconButton(
                icon: Icon(Icons.close, size: 18, color: p.foreground),
                tooltip: 'Salir de la partida',
                onTap: () => Navigator.of(context).maybePop(),
              ),
              const SizedBox(width: 10),
              Expanded(child: _roundChip(p)),
              Text(
                '${_handoffIndex + 1}/${alive.length}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: p.soft,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < alive.length; i++)
                Expanded(
                  child: Container(
                    height: 6,
                    margin: EdgeInsets.only(
                      right: i == alive.length - 1 ? 0 : 5,
                    ),
                    decoration: BoxDecoration(
                      color: i <= _handoffIndex
                          ? p.accent
                          : p.foreground.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'ESTA CARTA ES PARA',
            textAlign: TextAlign.center,
            style: kickerStyle(p).copyWith(fontSize: 12),
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                player.name,
                style: TextStyle(
                  fontSize: 58,
                  height: 0.95,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -2.4,
                  color: p.accent,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final height = box.maxHeight;
                final width = math.min(box.maxWidth * 0.86, height * 0.74);
                final cardHeight = math.min(height, width / 0.74);
                _maxLift = cardHeight * 0.92;
                final progress = (_lift / _maxLift).clamp(0.0, 1.0);
                return GestureDetector(
                  key: const ValueKey('handoff-card'),
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragStart: _liftStart,
                  onVerticalDragUpdate: _liftUpdate,
                  onVerticalDragEnd: _liftEnd,
                  onVerticalDragCancel: _liftEnd,
                  child: Center(
                    child: SizedBox(
                      width: width,
                      height: cardHeight,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // The role sits under the card and only exists while
                          // the card is lifted, so nothing leaks at rest.
                          if (_lift > 0)
                            Positioned.fill(
                              child: _RevealedCard(
                                card: card,
                                player: player,
                                category: _round.category,
                                mode: _game.settings.mode,
                                gridWords: _round.camaleonGrid,
                              ),
                            ),
                          Positioned.fill(
                            child: Transform.translate(
                              offset: Offset(0, -_lift),
                              child: Transform.rotate(
                                angle: -0.12 * progress,
                                alignment: Alignment.bottomLeft,
                                child: _FaceDownCard(player: player),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          Semantics(
            label: liftLabel,
            child: Container(
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: _pressing ? p.card : p.glass,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: _pressing ? p.accent : p.edge,
                  width: _pressing ? 2 : 1,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: p.accent,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: p.cardInk, width: 1.5),
                    ),
                    child: Icon(
                      Icons.keyboard_double_arrow_up,
                      size: 24,
                      color: p.onAccent,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      liftLabel,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.2,
                        color: _pressing ? p.cardInk : p.foreground,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Los demás, ¡ojos afuera! Al soltar, la carta vuelve a su lugar.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: p.soft,
            ),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 56,
            child: _revealedOnce
                ? PillButton(
                    label: isLast
                        ? (isDrawing
                              ? 'Empezar a dibujar'
                              : isQuestions
                              ? 'Empezar ronda de preguntas'
                              : isInfiltrado
                              ? 'Empezar a preguntar'
                              : 'Empezar ronda de pistas')
                        : 'Listo, pasar a $nextName',
                    expand: true,
                    onPressed: isLast ? _enterClue : _advanceHandoff,
                  )
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildClue(BuildContext context, ImpostorPalette p) {
    final players = _game.settings.players;
    final order = _round.activeOrder;
    final speaker = players[order[_speakerIndex]];
    final isLast = _speakerIndex == order.length - 1;

    return Column(
      children: [
        Expanded(
          child: _FillScroll(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
            children: [
              _roundChip(p),
              const SizedBox(height: 10),
              GlassPanel(
                borderRadius: 28,
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    SuspectAvatar(
                      suspect: speaker.suspect,
                      expression: Expression.normal,
                      size: 92,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('AHORA HABLA', style: kickerStyle(p)),
                          const SizedBox(height: 3),
                          Text(
                            speaker.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: titleStyle(p, size: 34),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Una palabra o una frase corta',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: p.soft,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              const SizedBox(height: 14),
              _CountdownRing(secondsLeft: _secondsLeft),
              const SizedBox(height: 14),
              const Spacer(),
              for (var i = 0; i < order.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: _QueueItem(
                    number: i + 1,
                    player: players[order[i]],
                    isCurrent: i == _speakerIndex,
                    isDone: i < _speakerIndex,
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: PillButton(
            label: isLast
                ? 'Ir a votar'
                : 'Siguiente: ${players[order[_speakerIndex + 1]].name}',
            expand: true,
            onPressed: isLast ? _enterVote : _nextSpeaker,
          ),
        ),
      ],
    );
  }

  Widget _buildAnswer(BuildContext context, ImpostorPalette p) {
    final players = _game.settings.players;
    final order = _round.activeOrder;
    final speaker = players[order[_speakerIndex]];
    final isLast = _speakerIndex == order.length - 1;

    return Column(
      children: [
        Expanded(
          child: _FillScroll(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
            children: [
              _roundChip(p),
              const SizedBox(height: 10),
              GlassPanel(
                borderRadius: 28,
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    SuspectAvatar(
                      suspect: speaker.suspect,
                      expression: Expression.normal,
                      size: 92,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('AHORA RESPONDE', style: kickerStyle(p)),
                          const SizedBox(height: 3),
                          Text(
                            speaker.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: titleStyle(p, size: 34),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Respondé en voz alta, corto.',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: p.soft,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              const SizedBox(height: 14),
              for (var i = 0; i < order.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: _QueueItem(
                    number: i + 1,
                    player: players[order[i]],
                    isCurrent: i == _speakerIndex,
                    isDone: i < _speakerIndex,
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: PillButton(
            label: isLast
                ? 'Revelar la pregunta'
                : 'Siguiente: ${players[order[_speakerIndex + 1]].name}',
            expand: true,
            onPressed: _nextAnswer,
          ),
        ),
      ],
    );
  }

  Widget _buildRevealQuestion(BuildContext context, ImpostorPalette p) {
    final question = _round.questionPair!.citizens;
    return Column(
      children: [
        Expanded(
          child: _FillScroll(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            children: [
              _roundChip(p),
              const Spacer(),
              const SizedBox(height: 16),
              Text(
                'LA PREGUNTA ERA',
                textAlign: TextAlign.center,
                style: kickerStyle(p, color: p.accent).copyWith(fontSize: 13),
              ),
              const SizedBox(height: 14),
              HoloFrame(
                borderRadius: 24,
                borderWidth: 3,
                padding: const EdgeInsets.all(18),
                child: Text(
                  question,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 26,
                    height: 1.15,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.8,
                    color: p.cardInk,
                  ),
                ),
              ),
              const Spacer(flex: 2),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: PillButton(
            label: 'Ir a votar',
            expand: true,
            onPressed: _enterVote,
          ),
        ),
      ],
    );
  }

  Widget _buildDrawing(BuildContext context, ImpostorPalette p) {
    final players = _game.settings.players;
    final order = _round.activeOrder;
    final playerIndex = order[_drawTurn];
    final player = players[playerIndex];
    final lastTurn = _drawTurn == order.length - 1;
    final lastLap = _lap == _lapTotal - 1;
    final nextIndex = !lastTurn
        ? order[_drawTurn + 1]
        : (!lastLap ? order.first : null);
    final confirmLabel = nextIndex == null
        ? 'Ir a votar'
        : 'Listo, sigue ${players[nextIndex].name}';
    final hasStroke = _pendingStroke != null;

    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    GlassIconButton(
                      icon: Icon(Icons.close, size: 18, color: p.foreground),
                      tooltip: 'Salir de la partida',
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: _roundChip(p)),
                  ],
                ),
                const SizedBox(height: 8),
                GlassPanel(
                  borderRadius: 22,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      SuspectAvatar(
                        suspect: player.suspect,
                        expression: Expression.normal,
                        size: 48,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Vuelta ${_lap + 1} de $_lapTotal',
                              style: kickerStyle(p),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Dibuja: ${player.name}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: titleStyle(p, size: 24),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: DrawingCanvas(
                    key: const ValueKey('drawing-canvas'),
                    strokes: _strokes,
                    pendingStroke: _pendingStroke,
                    activeColor: player.suspect.color,
                    onStrokeComplete: _onStrokeComplete,
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: Row(
            children: [
              Expanded(
                child: PillButton(
                  label: 'Borrar trazo',
                  ghost: true,
                  height: 54,
                  onPressed: hasStroke ? _clearStroke : null,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: PillButton(
                  label: confirmLabel,
                  height: 54,
                  onPressed: hasStroke ? _confirmStroke : null,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildVote(BuildContext context, ImpostorPalette p) {
    final players = _game.settings.players;
    final selected = _selectedAccused;
    final isInfiltrado = _game.settings.mode == GameMode.infiltrado;
    final alive = [
      for (var i = 0; i < players.length; i++)
        if (!_round.eliminated.contains(i) &&
            !(isInfiltrado && i == _round.maestro))
          i,
    ];
    final twoColumns = alive.length <= 4;
    final avatarSize = twoColumns ? 96.0 : 66.0;

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _roundChip(p),
                const SizedBox(height: 12),
                Text(
                  isInfiltrado
                      ? '¿Quién es el infiltrado?'
                      : '¿Quién es el impostor?',
                  style: titleStyle(p, size: 36),
                ),
                const SizedBox(height: 6),
                Text(
                  'Decidan en voz alta y marquen al más votado.',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: p.soft,
                  ),
                ),
                if (_game.settings.contrarreloj) ...[
                  const SizedBox(height: 12),
                  VoteCountdown(
                    key: ValueKey('vote-countdown-$_voteSerial'),
                    onTimeout: _timeOutVote,
                  ),
                ],
                if (_game.settings.mode == GameMode.camaleon) ...[
                  const SizedBox(height: 14),
                  WordGrid(
                    key: const ValueKey('word-grid'),
                    words: _round.camaleonGrid!,
                    cellHeight: 40,
                  ),
                ],
                if (_game.settings.mode == GameMode.drawing) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 160,
                    child: DrawingCanvas(
                      key: const ValueKey('drawing-canvas'),
                      strokes: _strokes,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  clipBehavior: Clip.none,
                  itemCount: alive.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: twoColumns ? 2 : 3,
                    mainAxisExtent: twoColumns ? 200 : 158,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 14,
                  ),
                  itemBuilder: (context, slot) {
                    final index = alive[slot];
                    final isSelected = selected == index;
                    return Padding(
                      padding: EdgeInsets.only(top: isSelected ? 0 : 6),
                      child: Transform.translate(
                        offset: isSelected ? const Offset(0, -8) : Offset.zero,
                        child: Transform.rotate(
                          angle: isSelected ? -0.03 : 0,
                          child: HoloFrame(
                            borderRadius: 20,
                            borderWidth: 2.5,
                            padding: const EdgeInsets.all(8),
                            onTap: () =>
                                setState(() => _selectedAccused = index),
                            semanticLabel: 'Votar a ${players[index].name}',
                            child: Stack(
                              children: [
                                Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SuspectAvatar(
                                        suspect: players[index].suspect,
                                        expression: Expression.suspicion,
                                        size: avatarSize,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        players[index].name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w900,
                                          color: p.cardInk,
                                        ),
                                      ),
                                      if (isSelected) ...[
                                        const SizedBox(height: 4),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: p.accent,
                                            borderRadius: BorderRadius.circular(
                                              99,
                                            ),
                                          ),
                                          child: Text(
                                            'ELEGIDO',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w900,
                                              letterSpacing: 0.7,
                                              color: p.onAccent,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: PillButton(
            label: selected == null
                ? 'Revelar a…'
                : 'Revelar a ${players[selected].name}',
            expand: true,
            onPressed: selected == null ? null : _revealAccused,
          ),
        ),
      ],
    );
  }

  Widget _buildEliminated(BuildContext context, ImpostorPalette p) {
    final players = _game.settings.players;
    final out = players[_accused!];
    final wasImpostor = _round.impostors.contains(_accused);
    final wasMrWhite = _round.mrWhite == _accused;
    final wasBufon = _round.bufon == _accused;
    final special = wasImpostor || wasMrWhite || wasBufon;
    final left = _round.impostorsLeft;
    final leftText = left == 1
        ? 'Todavía queda 1 impostor.'
        : 'Todavía quedan $left impostores.';

    return Column(
      children: [
        Expanded(
          child: _FillScroll(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            children: [
              _roundChip(p),
              const Spacer(),
              const SizedBox(height: 16),
              Center(
                child: Container(
                  width: 150,
                  height: 150,
                  decoration: BoxDecoration(
                    color: p.card,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: (special ? p.accent : p.foreground).withValues(
                          alpha: 0.35,
                        ),
                        spreadRadius: 5,
                      ),
                    ],
                  ),
                  child: Center(
                    child: SuspectAvatar(
                      suspect: out.suspect,
                      expression: wasBufon
                          ? Expression.happy
                          : special
                          ? Expression.impostor
                          : Expression.closed,
                      size: 116,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                wasImpostor
                    ? '¡ERA IMPOSTOR!'
                    : wasBufon
                    ? '¡ERA EL BUFÓN!'
                    : wasMrWhite
                    ? '¡ERA MR. WHITE!'
                    : '¡ERA INOCENTE!',
                textAlign: TextAlign.center,
                style: titleStyle(
                  p,
                  size: 40,
                  color: special ? p.accent : p.foreground,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '${out.name} queda afuera. $leftText',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  height: 1.3,
                  fontWeight: FontWeight.w800,
                  color: p.soft,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _game.settings.mode == GameMode.drawing
                    ? 'Misma palabra: den otra vuelta de dibujo.'
                    : _game.settings.mode == GameMode.questions
                    ? 'Nueva pregunta para los que quedan.'
                    : 'Misma palabra: den otra vuelta de pistas.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: p.dim,
                ),
              ),
              const Spacer(flex: 2),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: PillButton(
            label: _game.settings.mode == GameMode.drawing
                ? 'Otra vuelta de dibujo'
                : _game.settings.mode == GameMode.questions
                ? 'Otra ronda de preguntas'
                : 'Otra ronda de pistas',
            expand: true,
            onPressed: _enterClue,
          ),
        ),
      ],
    );
  }

  Widget _buildResult(BuildContext context, ImpostorPalette p) {
    final result = _round.result;
    if (result == null) return _buildEscapeGuess(context, p);
    final players = _game.settings.players;
    final accused = _accused == null ? null : players[_accused!];
    final mrWhiteWon = result.mrWhiteWon;
    final bufonWon = result.bufonWon;
    final isInfiltrado = _game.settings.mode == GameMode.infiltrado;
    final isDosPalabras = _game.settings.mode == GameMode.dosPalabras;
    final infiltradoSeat = _round.infiltrado;
    final soloWinner = mrWhiteWon
        ? _round.mrWhite
        : bufonWon
        ? _round.bufon
        : null;
    final headline = isInfiltrado
        ? (result.infiltradoTimedOut
              ? '¡NADIE LA ADIVINÓ!'
              : result.infiltradoCaught
              ? '¡ATRAPARON AL INFILTRADO!'
              : '¡GANÓ EL INFILTRADO!')
        : result.timedOut
        ? '¡SE ACABÓ EL TIEMPO!'
        : mrWhiteWon
        ? '¡GANÓ MR. WHITE!'
        : bufonWon
        ? '¡GANÓ EL BUFÓN!'
        : result.citizensWin
        ? '¡LO ATRAPARON!'
        : result.escapeGuessed
        ? '¡ADIVINÓ LA PALABRA!'
        : _round.impostors.length > 1
        ? '¡SE ESCAPARON!'
        : '¡SE ESCAPÓ!';
    final impostors = _round.impostors.toList()..sort();
    final badgePlayers = isInfiltrado
        ? [infiltradoSeat!]
        : soloWinner != null
        ? [soloWinner]
        : impostors;
    final badgeExpression = isInfiltrado
        ? (result.infiltradoWon ? Expression.happy : Expression.impostor)
        : bufonWon
        ? Expression.happy
        : Expression.impostor;
    final winners = result.gains.keys.toSet();
    final badgeSize = badgePlayers.length > 1 ? 96.0 : 132.0;

    final content = Column(
      children: [
        Expanded(
          child: _FillScroll(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
            children: [
              _roundChip(p),
              const Spacer(),
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  for (final index in badgePlayers)
                    _ImpostorBadge(
                      player: players[index],
                      size: badgeSize,
                      expression: badgeExpression,
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                headline,
                textAlign: TextAlign.center,
                style: titleStyle(p, size: 40, color: p.accent),
              ),
              const SizedBox(height: 6),
              if (isInfiltrado)
                Text(
                  'El infiltrado era ${players[infiltradoSeat!].name}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: p.foreground,
                  ),
                )
              else if (mrWhiteWon)
                Text(
                  '${players[soloWinner!].name} adivinó la palabra y ganó solo con ${result.gains[soloWinner]} puntos.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: p.foreground,
                  ),
                )
              else if (bufonWon)
                Text(
                  '¡ERA EL BUFÓN!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: p.foreground,
                  ),
                )
              else
                Text(
                  _impostorSentence(players, impostors),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: p.foreground,
                  ),
                ),
              if (!result.citizensWin &&
                  !result.escapeGuessed &&
                  soloWinner == null &&
                  accused != null)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    'Acusaron a ${accused.name}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: p.soft,
                    ),
                  ),
                ),
              const Spacer(),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: p.foreground.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(
                    (_game.settings.mode == GameMode.questions || isDosPalabras)
                        ? 24
                        : 99,
                  ),
                  border: Border.all(color: p.edge),
                ),
                child: _game.settings.mode == GameMode.questions
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('LA PREGUNTA ERA', style: kickerStyle(p)),
                          const SizedBox(height: 6),
                          Text(
                            _round.questionPair!.citizens,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 20,
                              height: 1.2,
                              fontWeight: FontWeight.w900,
                              color: p.accent,
                            ),
                          ),
                        ],
                      )
                    : isDosPalabras
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('LAS PALABRAS ERAN', style: kickerStyle(p)),
                          const SizedBox(height: 6),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 12,
                            runSpacing: 4,
                            children: [
                              for (final word in _round.dosPalabras!)
                                Text(
                                  word,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w900,
                                    color: p.accent,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: Text(
                              'LA PALABRA ERA',
                              style: kickerStyle(p),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            flex: 2,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                _round.word!.word,
                                style: TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w900,
                                  color: p.accent,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
              if (_game.settings.mode == GameMode.camaleon) ...[
                const SizedBox(height: 14),
                WordGrid(
                  key: const ValueKey('word-grid'),
                  words: _round.camaleonGrid!,
                  highlighted: _round.word!.word,
                  cellHeight: 38,
                ),
              ],
              if (_game.settings.mode == GameMode.drawing) ...[
                const SizedBox(height: 14),
                SizedBox(
                  height: 170,
                  child: DrawingCanvas(
                    key: const ValueKey('drawing-canvas'),
                    strokes: _strokes,
                  ),
                ),
              ],
              const Spacer(),
              const SizedBox(height: 14),
              _Podium(
                players: players,
                scores: _game.scores,
                winners: winners,
                gains: result.gains,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: Row(
            children: [
              Expanded(
                child: PillButton(
                  label: 'Marcador',
                  ghost: true,
                  height: 54,
                  onPressed: _showScoreSheet,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: PillButton(
                  label: _game.isOver ? 'Ver ganadores' : 'Otra ronda',
                  height: 54,
                  onPressed: _game.isOver ? _showFinalPodium : _nextRound,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    if (!ImpostorScope.of(context).animations) return content;
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(child: _ConfettiOverlay(palette: p)),
        ),
        content,
      ],
    );
  }

  Widget _buildEscapeGuess(BuildContext context, ImpostorPalette p) {
    final players = _game.settings.players;
    final accused = players[_accused!];
    final isMrWhite = _round.mrWhite == _accused;
    final isDosPalabras = _game.settings.mode == GameMode.dosPalabras;
    final escapePrompt = isDosPalabras
        ? (isMrWhite
              ? '¿Adivinó alguna de las dos palabras?'
              : '¿Adivinó la palabra que le faltaba?')
        : _game.settings.mode == GameMode.camaleon
        ? '${accused.name} toca en la grilla cuál cree que era la palabra.'
        : '${accused.name} dice en voz alta cuál cree que era la palabra. ¿Acertó?';

    return _FillScroll(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      children: [
        _roundChip(p),
        const Spacer(),
        const SizedBox(height: 16),
        Center(child: _ImpostorBadge(player: accused, size: 150)),
        const SizedBox(height: 14),
        if (isMrWhite) ...[
          Text(
            '¡ERA MR. WHITE!',
            textAlign: TextAlign.center,
            style: titleStyle(p, size: 36, color: p.accent),
          ),
          const SizedBox(height: 6),
          Center(child: Text(accused.name, style: titleStyle(p, size: 26))),
          const SizedBox(height: 6),
          Text(
            'Si adivina la palabra, gana solo.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: p.soft,
            ),
          ),
        ] else ...[
          Center(child: Text(accused.name, style: titleStyle(p, size: 42))),
          const SizedBox(height: 6),
          Text(
            '¡Era impostor! Si adivina la palabra, ganan los impostores.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: p.soft,
            ),
          ),
        ],
        const Spacer(),
        const SizedBox(height: 16),
        GlassPanel(
          borderRadius: 28,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'ÚLTIMA CHANCE',
                style: kickerStyle(p, color: p.accent).copyWith(fontSize: 12),
              ),
              const SizedBox(height: 8),
              Text(
                escapePrompt,
                style: TextStyle(
                  fontSize: 18,
                  height: 1.3,
                  fontWeight: FontWeight.w800,
                  color: p.foreground,
                ),
              ),
              const SizedBox(height: 16),
              if (_game.settings.mode == GameMode.camaleon)
                WordGrid(
                  key: const ValueKey('word-grid'),
                  words: _round.camaleonGrid!,
                  cellHeight: 44,
                  onWordTap: (word) => _finishEscape(
                    normalizeWord(word) == normalizeWord(_round.word!.word),
                  ),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: _ChoiceButton(
                        label: 'Sí, acertó',
                        primary: false,
                        onTap: () => _finishEscape(true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ChoiceButton(
                        label: 'No acertó',
                        primary: true,
                        onTap: () => _finishEscape(false),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFinalPodium(BuildContext context, ImpostorPalette p) {
    final players = _game.settings.players;
    final entries =
        [
          for (var i = 0; i < players.length; i++)
            (index: i, score: _game.scores[i]!),
        ]..sort((a, b) {
          final byScore = b.score.compareTo(a.score);
          return byScore != 0 ? byScore : a.index.compareTo(b.index);
        });
    final topScore = entries.first.score;
    final winnerNames = [
      for (final e in entries)
        if (e.score == topScore) players[e.index].name,
    ];
    final winnerSentence = winnerNames.length == 1
        ? '${winnerNames.first} ganó con $topScore puntos'
        : '${winnerNames.join(' y ')} empataron con $topScore puntos';

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    GlassIconButton(
                      icon: Icon(
                        Icons.arrow_back,
                        size: 18,
                        color: p.foreground,
                      ),
                      tooltip: 'Volver',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 10),
                    Text('Podio final', style: titleStyle(p, size: 26)),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  '¡Ganadores!',
                  textAlign: TextAlign.center,
                  style: titleStyle(p, size: 34),
                ),
                const SizedBox(height: 4),
                Text(
                  winnerSentence,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: p.soft,
                  ),
                ),
                const SizedBox(height: 18),
                _Podium(
                  players: players,
                  scores: _game.scores,
                  winners: const {},
                ),
                const SizedBox(height: 18),
                for (var rank = 0; rank < entries.length; rank++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 24,
                          child: Text(
                            '${1 + entries.where((e) => e.score > entries[rank].score).length}',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: p.soft,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        SuspectAvatar(
                          suspect: players[entries[rank].index].suspect,
                          expression: Expression.happy,
                          size: 32,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            players[entries[rank].index].name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: p.foreground,
                            ),
                          ),
                        ),
                        Text(
                          '${entries[rank].score}',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: p.accent,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PillButton(
                label: 'Jugar de nuevo',
                expand: true,
                onPressed: _playAgain,
              ),
              const SizedBox(height: 10),
              PillButton(
                label: 'Volver al inicio',
                ghost: true,
                expand: true,
                height: 52,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

String _impostorSentence(List<Player> players, List<int> impostors) {
  final names = [for (final i in impostors) players[i].name];
  if (names.length == 1) return '${names.first} era el impostor';
  final joined = names.length == 2
      ? '${names[0]} y ${names[1]}'
      : '${names.sublist(0, names.length - 1).join(', ')} y ${names.last}';
  return '$joined eran los impostores';
}

class _FaceDownCard extends StatelessWidget {
  const _FaceDownCard({required this.player});

  final Player player;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: p.cardInk,
        boxShadow: [hardShadow(p, dy: 8)],
      ),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(21),
          color: p.aurora[0],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Stack(
            children: [
              Positioned(
                right: -46,
                top: -30,
                child: Transform.rotate(
                  angle: -0.6,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < 3; i++)
                        Container(
                          width: 14,
                          height: 190,
                          margin: const EdgeInsets.only(right: 16),
                          color: p.card.withValues(alpha: 0.16),
                        ),
                    ],
                  ),
                ),
              ),
              Center(
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    color: p.card,
                    shape: BoxShape.circle,
                    border: Border.all(color: p.cardInk, width: 3),
                    boxShadow: [hardShadow(p, dy: 4)],
                  ),
                  child: Center(
                    child: SuspectAvatar(
                      suspect: player.suspect,
                      expression: Expression.closed,
                      size: 94,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RevealedCard extends StatelessWidget {
  const _RevealedCard({
    required this.card,
    required this.player,
    required this.category,
    required this.mode,
    this.gridWords,
  });

  final RoleCard card;
  final Player player;
  final Category? category;
  final GameMode mode;
  final List<String>? gridWords;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final isDrawing = mode == GameMode.drawing;
    final isQuestions = mode == GameMode.questions;
    if (mode == GameMode.camaleon) {
      final grid = gridWords ?? const <String>[];
      if (card.isMrWhite) {
        return HoloFrame(
          borderRadius: 24,
          borderWidth: 3,
          faceColor: p.cardInk,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: _FitCardContent(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Sos MR. WHITE',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 26,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.8,
                    color: p.accent,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'No tenés palabra. Escuchá a los demás y disimulá.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                    color: p.card,
                  ),
                ),
                const SizedBox(height: 10),
                WordGrid(
                  key: const ValueKey('word-grid'),
                  words: grid,
                  cellHeight: 28,
                ),
              ],
            ),
          ),
        );
      }
      if (card.isImpostor) {
        return HoloFrame(
          borderRadius: 24,
          borderWidth: 3,
          faceColor: p.cardInk,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: _FitCardContent(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Sos el CAMALEÓN',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 28,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.8,
                    color: p.accent,
                  ),
                ),
                const SizedBox(height: 10),
                WordGrid(
                  key: const ValueKey('word-grid'),
                  words: grid,
                  cellHeight: 28,
                ),
                const SizedBox(height: 10),
                Text(
                  'Una de estas es la secreta. Disimulá.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.25,
                    fontWeight: FontWeight.w800,
                    color: p.card,
                  ),
                ),
              ],
            ),
          ),
        );
      }
      return HoloFrame(
        borderRadius: 24,
        borderWidth: 3,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: _FitCardContent(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (card.isBufon) ...[
                Text(
                  'Sos el BUFÓN',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.6,
                    color: p.cardInk,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Tenés la palabra, pero ganás si te votan para afuera.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    color: p.cardInk.withValues(alpha: 0.78),
                  ),
                ),
                const SizedBox(height: 6),
              ],
              SizedBox(
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    card.text ?? '',
                    style: TextStyle(
                      fontSize: 46,
                      height: 0.95,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -1.8,
                      color: p.cardInk,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              WordGrid(
                key: const ValueKey('word-grid'),
                words: grid,
                highlighted: card.text,
                cellHeight: 28,
                darkCells: true,
              ),
            ],
          ),
        ),
      );
    }
    if (mode == GameMode.infiltrado) {
      if (card.isMaestro) {
        return HoloFrame(
          borderRadius: 24,
          borderWidth: 3,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: _FitCardContent(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SuspectAvatar(
                  suspect: player.suspect,
                  expression: Expression.normal,
                  size: 78,
                ),
                const SizedBox(height: 4),
                Text(
                  'Sos el MAESTRO',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 28,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.8,
                    color: p.cardInk,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      card.text ?? '',
                      style: TextStyle(
                        fontSize: 48,
                        height: 0.95,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -2,
                        color: p.cardInk,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }
      if (card.isInfiltrado) {
        return HoloFrame(
          borderRadius: 24,
          borderWidth: 3,
          faceColor: p.cardInk,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: _FitCardContent(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SuspectAvatar(
                  suspect: player.suspect,
                  expression: Expression.impostor,
                  size: 74,
                ),
                const SizedBox(height: 4),
                Text(
                  'Sos el INFILTRADO',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 25,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.8,
                    color: p.accent,
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      card.text ?? '',
                      style: TextStyle(
                        fontSize: 44,
                        height: 0.95,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -2,
                        color: p.card,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Ayudá a adivinarla sin que se note.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.3,
                    fontWeight: FontWeight.w800,
                    color: p.card.withValues(alpha: 0.86),
                  ),
                ),
              ],
            ),
          ),
        );
      }
      return HoloFrame(
        borderRadius: 24,
        borderWidth: 3,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: _FitCardContent(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SuspectAvatar(
                suspect: player.suspect,
                expression: Expression.closed,
                size: 66,
              ),
              const SizedBox(height: 6),
              Text(
                'No sabés la palabra',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 26,
                  height: 1,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.8,
                  color: p.cardInk,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Preguntale al Maestro cosas de sí o no.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.3,
                  fontWeight: FontWeight.w800,
                  color: p.cardInk.withValues(alpha: 0.78),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (mode == GameMode.dosPalabras && !card.isMrWhite) {
      final words = [
        card.text ?? '',
        if (card.secondWord != null) card.secondWord!,
      ];
      if (card.isImpostor) {
        return HoloFrame(
          borderRadius: 24,
          borderWidth: 3,
          faceColor: p.cardInk,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: _FitCardContent(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SuspectAvatar(
                  suspect: player.suspect,
                  expression: Expression.impostor,
                  size: 74,
                ),
                const SizedBox(height: 2),
                Text(
                  'Sos el IMPOSTOR',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 26,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.8,
                    color: p.accent,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: p.accent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CATEGORÍA',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1,
                          color: p.onAccent,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        (card.categoryName ?? '').toUpperCase(),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          color: p.onAccent,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        card.text ?? '',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: p.onAccent,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Te falta una. Tu pista tiene que servir también para la que no ves.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.3,
                    fontWeight: FontWeight.w800,
                    color: p.card,
                  ),
                ),
              ],
            ),
          ),
        );
      }
      return HoloFrame(
        borderRadius: 24,
        borderWidth: 3,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: _FitCardContent(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (card.isBufon) ...[
                Text(
                  'Sos el BUFÓN',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.6,
                    color: p.cardInk,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'Tenés la palabra, pero ganás si te votan para afuera.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    height: 1.2,
                    fontWeight: FontWeight.w700,
                    color: p.cardInk.withValues(alpha: 0.78),
                  ),
                ),
                const SizedBox(height: 6),
              ],
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: p.cardInk,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  (card.categoryName ?? '').toUpperCase(),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.4,
                    color: p.card,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              for (final word in words)
                Padding(
                  padding: const EdgeInsets.only(bottom: 2),
                  child: SizedBox(
                    width: double.infinity,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        word,
                        style: TextStyle(
                          fontSize: 44,
                          height: 0.95,
                          fontWeight: FontWeight.w900,
                          letterSpacing: -1.8,
                          color: p.cardInk,
                        ),
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 8),
              Text(
                'Tu pista tiene que servir para las dos palabras.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.3,
                  fontWeight: FontWeight.w800,
                  color: p.cardInk.withValues(alpha: 0.78),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (card.isMrWhite) {
      return HoloFrame(
        borderRadius: 24,
        borderWidth: 3,
        faceColor: p.cardInk,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: _FitCardContent(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SuspectAvatar(
                suspect: player.suspect,
                expression: Expression.impostor,
                size: 86,
              ),
              const SizedBox(height: 6),
              Text(
                'Sos MR. WHITE',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 32,
                  height: 1,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1,
                  color: p.accent,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                'No tenés palabra. Escuchá a los demás y disimulá.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  height: 1.3,
                  fontWeight: FontWeight.w800,
                  color: p.card,
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (card.isBufon) {
      if (isQuestions) {
        return HoloFrame(
          borderRadius: 24,
          borderWidth: 3,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: _FitCardContent(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'TU PREGUNTA',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.4,
                    color: p.cardInk.withValues(alpha: 0.72),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  card.text ?? '',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 24,
                    height: 1.15,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.6,
                    color: p.cardInk,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Sos el BUFÓN',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 24,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.6,
                    color: p.cardInk,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tenés la palabra, pero ganás si te votan para afuera.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.25,
                    fontWeight: FontWeight.w700,
                    color: p.cardInk.withValues(alpha: 0.78),
                  ),
                ),
              ],
            ),
          ),
        );
      }
      return HoloFrame(
        borderRadius: 24,
        borderWidth: 3,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: _FitCardContent(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: p.cardInk,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  (card.categoryName ?? '').toUpperCase(),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.4,
                    color: p.card,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    card.text ?? '',
                    style: TextStyle(
                      fontSize: 48,
                      height: 0.95,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -2,
                      color: p.cardInk,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Sos el BUFÓN',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  height: 1,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.6,
                  color: p.cardInk,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Tenés la palabra, pero ganás si te votan para afuera.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.25,
                  fontWeight: FontWeight.w700,
                  color: p.cardInk.withValues(alpha: 0.78),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (isQuestions) {
      return HoloFrame(
        borderRadius: 24,
        borderWidth: 3,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: _FitCardContent(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'TU PREGUNTA',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.4,
                  color: p.cardInk.withValues(alpha: 0.72),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                card.text ?? '',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 26,
                  height: 1.15,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.6,
                  color: p.cardInk,
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (!card.showsImpostorLabel) {
      return HoloFrame(
        borderRadius: 24,
        borderWidth: 3,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: _FitCardContent(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                categoryEmoji(category!.icon),
                style: const TextStyle(fontSize: 44),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: p.cardInk,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  (card.categoryName ?? '').toUpperCase(),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.4,
                    color: p.card,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    card.text ?? '',
                    style: TextStyle(
                      fontSize: 56,
                      height: 0.95,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -2,
                      color: p.cardInk,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isDrawing
                    ? 'Dibujala sin decirla. ¡Que el impostor no la adivine!'
                    : 'Describila con una palabra, sin decirla. ¡Que el impostor no la adivine!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: p.cardInk.withValues(alpha: 0.78),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return HoloFrame(
      borderRadius: 24,
      borderWidth: 3,
      faceColor: p.cardInk,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: _FitCardContent(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SuspectAvatar(
              suspect: player.suspect,
              expression: Expression.impostor,
              size: 96,
            ),
            const SizedBox(height: 2),
            Text(
              'Sos el',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: p.card.withValues(alpha: 0.86),
              ),
            ),
            Text(
              'IMPOSTOR',
              style: TextStyle(
                fontSize: 38,
                height: 1,
                fontWeight: FontWeight.w900,
                letterSpacing: -1,
                color: p.accent,
              ),
            ),
            const SizedBox(height: 8),
            if (card.text != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: p.accent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TU PISTA · ${(card.categoryName ?? '').toUpperCase()}',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                        color: p.onAccent,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      card.text!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        color: p.onAccent,
                      ),
                    ),
                  ],
                ),
              )
            else if (isDrawing)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: p.accent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CATEGORÍA',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                        color: p.onAccent,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      (card.categoryName ?? '').toUpperCase(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        color: p.onAccent,
                      ),
                    ),
                  ],
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: Text(
                  'Sin pista: escuchá y mezclate.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: p.card.withValues(alpha: 0.86),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _CountdownRing extends StatelessWidget {
  const _CountdownRing({required this.secondsLeft});

  final int secondsLeft;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final label = '0:${secondsLeft.toString().padLeft(2, '0')}';
    return Center(
      child: Semantics(
        label: 'Quedan $secondsLeft segundos',
        child: SizedBox(
          width: 176,
          height: 176,
          child: CustomPaint(
            painter: _RingPainter(
              fraction: secondsLeft.clamp(0, 30) / 30,
              color: p.accent,
              track: p.foreground.withValues(alpha: 0.16),
              fill: p.background.withValues(alpha: 0.75),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.w900,
                      color: p.foreground,
                    ),
                  ),
                  Text(
                    'de 30 s',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: p.soft,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.fraction,
    required this.color,
    required this.track,
    required this.fill,
  });

  final double fraction;
  final Color color;
  final Color track;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 6;
    canvas.drawCircle(center, radius, Paint()..color = fill);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, stroke..color = track);
    if (fraction > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * fraction,
        false,
        stroke..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.fraction != fraction || oldDelegate.color != color;
}

class _QueueItem extends StatelessWidget {
  const _QueueItem({
    required this.number,
    required this.player,
    required this.isCurrent,
    required this.isDone,
  });

  final int number;
  final Player player;
  final bool isCurrent;
  final bool isDone;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final indexLabel = number.toString().padLeft(2, '0');
    final row = Row(
      children: [
        SizedBox(
          width: 26,
          child: Text(
            indexLabel,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: isCurrent ? p.cardInk.withValues(alpha: 0.7) : p.soft,
            ),
          ),
        ),
        SuspectAvatar(
          suspect: player.suspect,
          expression: Expression.normal,
          size: 30,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            player.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: isCurrent ? p.cardInk : p.foreground,
            ),
          ),
        ),
        if (isCurrent)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: p.accent,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              'HABLANDO',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.8,
                color: p.onAccent,
              ),
            ),
          )
        else if (isDone)
          Icon(Icons.check, size: 16, color: p.soft),
      ],
    );

    if (isCurrent) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: p.accent, width: 2),
        ),
        child: row,
      );
    }
    return Opacity(
      opacity: isDone ? 0.55 : 1,
      child: GlassPanel(
        borderRadius: 18,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: row,
      ),
    );
  }
}

class _ImpostorBadge extends StatelessWidget {
  const _ImpostorBadge({
    required this.player,
    required this.size,
    this.expression = Expression.impostor,
  });

  final Player player;
  final double size;
  final Expression expression;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: p.card,
        shape: BoxShape.circle,
        border: Border.all(color: p.cardInk, width: 3),
        boxShadow: [hardShadow(p, dy: 5)],
      ),
      child: Center(
        child: SuspectAvatar(
          suspect: player.suspect,
          expression: expression,
          size: size * 0.78,
        ),
      ),
    );
  }
}

class _ChoiceButton extends StatelessWidget {
  const _ChoiceButton({
    required this.label,
    required this.primary,
    required this.onTap,
  });

  final String label;
  final bool primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 60,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: primary ? p.accent : p.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.cardInk, width: 2),
            boxShadow: primary ? [hardShadow(p, dy: 3)] : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Archivo',
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: primary ? p.onAccent : p.cardInk,
            ),
          ),
        ),
      ),
    );
  }
}

class _Podium extends StatelessWidget {
  const _Podium({
    required this.players,
    required this.scores,
    required this.winners,
    this.gains = const {},
  });

  final List<Player> players;
  final Map<int, int> scores;
  final Set<int> winners;
  final Map<int, int> gains;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final entries =
        [
          for (var i = 0; i < players.length; i++)
            (index: i, score: scores[i] ?? 0),
        ]..sort((a, b) {
          final byScore = b.score.compareTo(a.score);
          return byScore != 0 ? byScore : a.index.compareTo(b.index);
        });
    // Only players who scored go on the podium; tied scores share a rank
    // (competition ranking), so every leader gets the crown.
    final top = entries.where((e) => e.score > 0).take(3).toList();
    int rankOf(int score) => 1 + entries.where((e) => e.score > score).length;
    const displayOrder = [1, 0, 2];

    final shown = [
      for (final slot in displayOrder)
        if (slot < top.length) top[slot],
    ];
    Widget tileFor(int slot) {
      final index = top[slot].index;
      final gain = gains[index] ?? (winners.contains(index) ? 1 : 0);
      return _PodiumTile(
        rank: rankOf(top[slot].score),
        player: players[index],
        score: top[slot].score,
        gain: gain,
        palette: p,
      );
    }

    if (shown.length == 1) {
      final only = displayOrder.firstWhere((slot) => slot < top.length);
      return Center(child: SizedBox(width: 150, child: tileFor(only)));
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final slot in displayOrder)
          if (slot < top.length) Expanded(child: tileFor(slot)),
      ],
    );
  }
}

class _PodiumTile extends StatelessWidget {
  const _PodiumTile({
    required this.rank,
    required this.player,
    required this.score,
    required this.gain,
    required this.palette,
  });

  final int rank;
  final Player player;
  final int score;
  final int gain;
  final ImpostorPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final stepHeight = rank == 1 ? 92.0 : (rank == 2 ? 70.0 : 54.0);
    final avatarSize = rank == 1 ? 68.0 : 54.0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (rank == 1)
            const Text('👑', style: TextStyle(fontSize: 24))
          else
            const SizedBox(height: 30),
          SuspectAvatar(
            suspect: player.suspect,
            expression: Expression.happy,
            size: avatarSize,
          ),
          const SizedBox(height: 2),
          Text(
            player.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: p.foreground,
            ),
          ),
          SizedBox(
            height: 18,
            child: gain > 0
                ? Text(
                    '+$gain',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: p.accent,
                    ),
                  )
                : null,
          ),
          Container(
            height: stepHeight,
            width: double.infinity,
            decoration: BoxDecoration(
              color: rank == 1 ? p.card : p.glass,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
                bottom: Radius.circular(6),
              ),
              border: Border.all(color: rank == 1 ? p.card : p.edge),
            ),
            child: Center(
              child: Text(
                '$score',
                style: TextStyle(
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  color: rank == 1 ? p.cardInk : p.foreground,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfettiOverlay extends StatefulWidget {
  const _ConfettiOverlay({required this.palette});

  final ImpostorPalette palette;

  @override
  State<_ConfettiOverlay> createState() => _ConfettiOverlayState();
}

class _ConfettiOverlayState extends State<_ConfettiOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => CustomPaint(
        painter: _ConfettiPainter(widget.palette, _controller.value),
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.palette, this.progress);

  final ImpostorPalette palette;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final colors = [...palette.aurora, palette.accent, palette.card];
    for (var i = 0; i < 14; i++) {
      final x = ((i * 0.073 + (i % 3) * 0.031) % 1.0) * size.width;
      final phase = (i * 0.137) % 1.0;
      final t = (progress + phase) % 1.0;
      final y = -20 + t * 360;
      final alpha = (1 - t).clamp(0.0, 1.0);
      final paint = Paint()
        ..color = colors[i % colors.length].withValues(alpha: alpha * 0.9);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * 8 + i);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-4, -7, 8, 14),
          const Radius.circular(3),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.palette.id != palette.id;
}

/// Scrollable column that stretches to at least the viewport height, so
/// Spacers can spread the content on tall phones and it still scrolls on
/// short ones.
class _FillScroll extends StatelessWidget {
  const _FillScroll({required this.children, required this.padding});

  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, viewport) => SingleChildScrollView(
        padding: padding,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: viewport.maxHeight - padding.vertical,
          ),
          child: IntrinsicHeight(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}

/// Lays the card content out at a fixed design width and scales it to fill
/// the card, larger on big phones and smaller on short screens.
class _FitCardContent extends StatelessWidget {
  const _FitCardContent({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(width: 250, child: child),
      ),
    );
  }
}
