import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../theme/palettes.dart';
import '../ui/aurora_background.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import 'online_card_screen.dart';
import 'online_common.dart';
import 'online_chat_sheet.dart';
import 'online_clues_screen.dart';
import 'online_answer_screen.dart';
import 'online_draw_screen.dart';
import 'online_elimination_screen.dart';
import 'online_final_screen.dart';
import 'online_last_chance_screen.dart';
import 'online_lobby_screen.dart';
import 'online_maestro_screen.dart';
import 'online_question_reveal_screen.dart';
import 'online_questioning_screen.dart';
import 'online_result_screen.dart';
import 'online_vote_screen.dart';

class OnlineRoomShell extends StatefulWidget {
  const OnlineRoomShell({super.key, required this.controller});

  final OnlineController controller;

  @override
  State<OnlineRoomShell> createState() => _OnlineRoomShellState();
}

class _OnlineRoomShellState extends State<OnlineRoomShell> {
  String? _dismissedRevealKey;

  /// Whether the dismissed reveal already showed the guess outcome.
  bool _dismissedWithGuess = false;

  OnlineController get _controller => widget.controller;

  Widget _buildReplaced() {
    final p = ImpostorScope.of(context).palette;
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Abriste la sala en otro lugar',
            textAlign: TextAlign.center,
            style: titleStyle(p, size: 24),
          ),
          const SizedBox(height: 16),
          PillButton(
            label: 'Usar acá',
            expand: true,
            onPressed: _controller.useHere,
          ),
        ],
      ),
    );
  }

  Future<void> _confirmLeave() async {
    // Another device holds the seat: leaving here affects nobody.
    if (_controller.connection == OnlineConnectionStatus.replaced) {
      await _controller.leave();
      return;
    }
    final inGame = _controller.phase != OnlineRoomPhase.lobby;
    final isHost = _controller.isHost;
    final leaveMessage = isHost
        ? 'Si salís, se cierra la sala para todos.'
        : inGame
        ? 'Se pierde la ronda actual.'
        : 'Podés volver a entrar con el código de la sala.';
    final confirmed = await showOnlineConfirm(
      context,
      title: inGame ? '¿Salir de la partida?' : '¿Salir de la sala?',
      message: leaveMessage,
      confirmLabel: 'Salir',
    );
    if (confirmed && mounted) {
      await _controller.leave();
    }
  }

  /// Chat and voice share one sheet; both header icons open it (S3).
  Future<void> _openChat() async {
    _controller.setChatOpen(true);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => OnlineChatSheet(controller: _controller),
    );
    _controller.setChatOpen(false);
  }

  String? _eliminationKey() {
    final elimination = _controller.elimination;
    if (elimination == null) return null;
    return '${elimination.round}:${elimination.playerId}';
  }

  /// The reveal of the voted player, until this phone dismisses it (S2).
  String? _revealKey() {
    final key = _eliminationKey();
    if (key == null || _dismissedRevealKey == key) return null;
    return switch (_controller.phase) {
      OnlineRoomPhase.lastChance ||
      OnlineRoomPhase.clue ||
      OnlineRoomPhase.ready ||
      OnlineRoomPhase.draw ||
      OnlineRoomPhase.answer ||
      OnlineRoomPhase.questionReveal ||
      OnlineRoomPhase.questioning ||
      OnlineRoomPhase.maestro => key,
      _ => null,
    };
  }

  Widget _buildBody() {
    final controller = _controller;
    final phase = controller.phase;
    if (phase == OnlineRoomPhase.finalPhase) {
      return OnlineFinalScreen(controller: controller);
    }
    if (phase == OnlineRoomPhase.result) {
      return OnlineResultScreen(controller: controller);
    }
    if (phase == OnlineRoomPhase.lastChance) {
      return OnlineLastChanceScreen(controller: controller);
    }
    if (phase == OnlineRoomPhase.maestro) {
      return OnlineMaestroScreen(controller: controller);
    }
    if (phase == OnlineRoomPhase.ready) {
      return OnlineCardScreen(
        key: ValueKey(
          'online-card-screen-${controller.round}-'
          '${controller.card?.mode.wire}-${controller.card?.role.wire}',
        ),
        controller: controller,
      );
    }
    if (phase == OnlineRoomPhase.answer) {
      return OnlineAnswerScreen(controller: controller);
    }
    if (phase == OnlineRoomPhase.questionReveal) {
      return OnlineQuestionRevealScreen(controller: controller);
    }
    if (phase == OnlineRoomPhase.questioning) {
      return OnlineQuestioningScreen(controller: controller);
    }
    if (phase == OnlineRoomPhase.draw) {
      return OnlineDrawScreen(controller: controller);
    }
    if (phase == OnlineRoomPhase.clue) {
      return OnlineCluesScreen(controller: controller);
    }
    if (phase == OnlineRoomPhase.vote) {
      return OnlineVoteScreen(controller: controller);
    }
    return OnlineLobbyScreen(controller: controller);
  }

  Widget _banner(ImpostorPalette p, Color tone, Widget child, {Key? key}) =>
      Container(
        key: key,
        margin: const EdgeInsets.fromLTRB(14, 4, 14, 2),
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        decoration: BoxDecoration(
          color: Color.alphaBlend(tone.withValues(alpha: 0.16), p.background),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: tone, width: 1.5),
        ),
        child: child,
      );

  /// Reconnection and server errors, shown on every screen.
  List<Widget> _notices(ImpostorPalette p) {
    final controller = _controller;
    final style = TextStyle(
      fontSize: 12,
      height: 1.25,
      fontWeight: FontWeight.w800,
      color: p.foreground,
    );
    final guess = controller.guessResult;
    final missedGuess =
        guess != null &&
        !_dismissedWithGuess &&
        _dismissedRevealKey != null &&
        _dismissedRevealKey == _eliminationKey() &&
        controller.phase != OnlineRoomPhase.lastChance &&
        controller.phase != OnlineRoomPhase.result &&
        controller.phase != OnlineRoomPhase.finalPhase;
    return [
      if (controller.connection == OnlineConnectionStatus.reconnecting)
        _banner(
          p,
          p.accent,
          key: const ValueKey('online-reconnect-banner'),
          Row(
            children: [
              Icon(Icons.wifi_off, size: 16, color: p.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Se perdió la conexión; reconectando '
                  '(intento ${controller.reconnectAttempt})…',
                  style: style,
                ),
              ),
            ],
          ),
        ),
      if (controller.error != null)
        _banner(
          p,
          p.danger,
          Row(
            children: [
              Expanded(child: Text(controller.error!.message, style: style)),
              TextButton(
                onPressed: controller.clearError,
                child: Text(
                  'Cerrar',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: p.accent,
                  ),
                ),
              ),
            ],
          ),
        ),
      if (missedGuess)
        _banner(
          p,
          p.accent,
          Text(
            guess.correct ? '¡Acertó la palabra!' : 'No acertó la palabra.',
            textAlign: TextAlign.center,
            style: style,
          ),
        ),
    ];
  }

  Widget _badge(ImpostorPalette p, String text) => Positioned(
    right: -4,
    top: -4,
    child: ExcludeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        decoration: BoxDecoration(
          color: p.danger,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: p.cardInk, width: 1.5),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.w900,
            color: p.onAccent,
          ),
        ),
      ),
    ),
  );

  Widget _voiceButton(ImpostorPalette p) {
    final voice = _controller.voice;
    final failed = voice.error != null;
    final (icon, label) = !voice.active
        ? (Icons.mic_none, 'Voz apagada')
        : voice.muted
        ? (Icons.mic_off, 'Voz silenciada')
        : (Icons.mic, 'Voz activada');
    return Stack(
      clipBehavior: Clip.none,
      children: [
        GlassIconButton(
          icon: Icon(
            icon,
            size: 20,
            color: voice.active && !voice.muted ? p.accent : p.foreground,
          ),
          tooltip: failed ? '$label (con error)' : label,
          onTap: _openChat,
        ),
        if (failed) _badge(p, '!'),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final controller = _controller;
    final inGame = controller.phase != OnlineRoomPhase.lobby;
    final chatUnread = controller.unreadChat;
    final replaced = controller.connection == OnlineConnectionStatus.replaced;
    final chatLabel = chatUnread > 0 ? 'Chat ($chatUnread sin leer)' : 'Chat';
    // A new game in the same room repeats round numbers (F24).
    if (!inGame) _dismissedRevealKey = null;
    final revealKey = replaced ? null : _revealKey();

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) unawaited(_confirmLeave());
      },
      child: Scaffold(
        backgroundColor: p.background,
        body: revealKey != null
            ? OnlineEliminationScreen(
                key: ValueKey('online-reveal-$revealKey'),
                controller: controller,
                header: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: _notices(p),
                ),
                onContinue: () => setState(() {
                  _dismissedRevealKey = _eliminationKey();
                  _dismissedWithGuess = controller.guessResult != null;
                }),
              )
            : AuroraBackground(
                child: SafeArea(
                  child: Column(
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
                        child: Row(
                          children: [
                            GlassIconButton(
                              icon: Icon(
                                Icons.logout,
                                size: 18,
                                color: p.foreground,
                              ),
                              tooltip: inGame
                                  ? 'Salir de la partida'
                                  : 'Salir de la sala',
                              onTap: _confirmLeave,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Sala ${controller.code ?? '…'}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Archivo',
                                  fontSize: 13,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.4,
                                  color: p.soft,
                                ),
                              ),
                            ),
                            if (!replaced) ...[
                              _voiceButton(p),
                              const SizedBox(width: 8),
                            ],
                            Stack(
                              clipBehavior: Clip.none,
                              children: [
                                GlassIconButton(
                                  icon: Icon(
                                    Icons.chat_bubble_outline,
                                    size: 18,
                                    color: p.foreground,
                                  ),
                                  tooltip: chatLabel,
                                  onTap: _openChat,
                                ),
                                if (chatUnread > 0) _badge(p, '$chatUnread'),
                              ],
                            ),
                          ],
                        ),
                      ),
                      ..._notices(p),
                      Expanded(
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 480),
                            child: replaced ? _buildReplaced() : _buildBody(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      ),
    );
  }
}
