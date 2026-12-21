import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../ui/aurora_background.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import 'online_card_screen.dart';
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
import 'online_voice_panel.dart';

class OnlineRoomShell extends StatefulWidget {
  const OnlineRoomShell({super.key, required this.controller});

  final OnlineController controller;

  @override
  State<OnlineRoomShell> createState() => _OnlineRoomShellState();
}

class _OnlineRoomShellState extends State<OnlineRoomShell> {
  String? _dismissedRevealKey;

  OnlineController get _controller => widget.controller;

  Future<void> _confirmLeave() async {
    final inGame = _controller.phase != OnlineRoomPhase.lobby;
    final isHost = _controller.isHost;
    final leaveMessage = isHost
        ? 'Si salís, se cierra la sala para todos.'
        : inGame
        ? 'Se pierde la ronda actual.'
        : 'Podés volver a entrar con el código de la sala.';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Dialog(
        backgroundColor: Colors.transparent,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Builder(
            builder: (context) {
              final p = ImpostorScope.of(context).palette;
              return GlassPanel(
                borderRadius: 24,
                padding: const EdgeInsets.all(18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      inGame ? '¿Salir de la partida?' : '¿Salir de la sala?',
                      style: titleStyle(p, size: 24),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      leaveMessage,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.3,
                        fontWeight: FontWeight.w700,
                        color: p.soft,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: PillButton(
                            label: 'Cancelar',
                            ghost: true,
                            height: 46,
                            expand: true,
                            onPressed: () =>
                                Navigator.of(dialogContext).pop(false),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: PillButton(
                            label: 'Salir',
                            height: 46,
                            expand: true,
                            onPressed: () =>
                                Navigator.of(dialogContext).pop(true),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
    if (confirmed == true && mounted) {
      await _controller.leave();
    }
  }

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

  Widget _buildBody() {
    final controller = _controller;
    final phase = controller.phase;
    final rejectionKey = _eliminationKey();
    final showReveal =
        rejectionKey != null &&
        _dismissedRevealKey != rejectionKey &&
        (phase == OnlineRoomPhase.lastChance ||
            phase == OnlineRoomPhase.clue ||
            phase == OnlineRoomPhase.ready ||
            phase == OnlineRoomPhase.draw);
    if (phase == OnlineRoomPhase.finalPhase) {
      return OnlineFinalScreen(controller: controller);
    }
    if (phase == OnlineRoomPhase.result) {
      return OnlineResultScreen(controller: controller);
    }
    if (phase == OnlineRoomPhase.lastChance) {
      return OnlineLastChanceScreen(controller: controller);
    }
    if (showReveal &&
        (phase == OnlineRoomPhase.clue ||
            phase == OnlineRoomPhase.ready ||
            phase == OnlineRoomPhase.draw)) {
      return OnlineEliminationScreen(
        controller: controller,
        onContinue: () =>
            setState(() => _dismissedRevealKey = _eliminationKey()),
      );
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

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final controller = _controller;
    final inGame = controller.phase != OnlineRoomPhase.lobby;
    final chatUnread = controller.unreadChat;
    final chatLabel = chatUnread > 0 ? 'Chat ($chatUnread sin leer)' : 'Chat';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) unawaited(_confirmLeave());
      },
      child: Scaffold(
        backgroundColor: p.background,
        body: AuroraBackground(
          child: SafeArea(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 8, 14, 4),
                  child: Row(
                    children: [
                      GlassIconButton(
                        icon: Icon(Icons.logout, size: 18, color: p.foreground),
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
                          if (chatUnread > 0)
                            Positioned(
                              right: -4,
                              top: -4,
                              child: ExcludeSemantics(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: p.danger,
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: p.cardInk,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Text(
                                    '$chatUnread',
                                    style: TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w900,
                                      color: p.onAccent,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (controller.connection ==
                    OnlineConnectionStatus.reconnecting)
                  Container(
                    key: const ValueKey('online-reconnect-banner'),
                    margin: const EdgeInsets.fromLTRB(14, 4, 14, 2),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: p.accent.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: p.accent, width: 1.5),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.wifi_off, size: 16, color: p.accent),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Se perdió la conexión; reconectando '
                            '(intento ${controller.reconnectAttempt})…',
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.25,
                              fontWeight: FontWeight.w800,
                              color: p.foreground,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 2),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: OnlineVoicePanel(controller: controller),
                    ),
                  ),
                ),
                if (controller.error != null)
                  Container(
                    margin: const EdgeInsets.fromLTRB(14, 4, 14, 2),
                    padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
                    decoration: BoxDecoration(
                      color: p.danger.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: p.danger, width: 1.5),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            controller.error!.message,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.25,
                              fontWeight: FontWeight.w800,
                              color: p.foreground,
                            ),
                          ),
                        ),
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
                Expanded(
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: _buildBody(),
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
