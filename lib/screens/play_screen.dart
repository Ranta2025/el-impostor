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

part 'play/outcome_views.dart';
part 'play/podium.dart';
part 'play/role_cards.dart';
part 'play/round_views.dart';
part 'play/round_widgets.dart';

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

  void _selectAccused(int player) => setState(() => _selectedAccused = player);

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
}
