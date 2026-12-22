import 'package:material_ui/material_ui.dart';

import '../characters/suspects.dart';
import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import '../ui/word_grid.dart';
import 'online/stage.dart';
import 'online_common.dart';
import 'online_draw_screen.dart';

class OnlineVoteScreen extends StatefulWidget {
  const OnlineVoteScreen({super.key, required this.controller});

  final OnlineController controller;

  @override
  State<OnlineVoteScreen> createState() => _OnlineVoteScreenState();
}

class _OnlineVoteScreenState extends State<OnlineVoteScreen> {
  String? _selectedId;
  int _lastRound = -1;
  int? _expiredDeadline;

  @override
  void initState() {
    super.initState();
    _lastRound = widget.controller.round;
  }

  @override
  void didUpdateWidget(covariant OnlineVoteScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_lastRound != widget.controller.round) {
      _lastRound = widget.controller.round;
      _selectedId = null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final controller = widget.controller;
    final activeIds = controller.order.isNotEmpty
        ? controller.order
        : [for (final player in controller.players) player.id];
    final mode =
        controller.card?.mode ??
        controller.settings?.mode ??
        OnlineGameMode.classic;
    final isInfiltrado = mode == OnlineGameMode.infiltrado;
    final isDibujo = mode == OnlineGameMode.dibujo;
    final maestroId = controller.maestroId;
    final targets = <PublicPlayer>[];
    for (final id in activeIds) {
      if (id == controller.playerId) continue;
      if (isInfiltrado && id == maestroId) continue;
      for (final player in controller.players) {
        if (player.id == id) {
          targets.add(player);
          break;
        }
      }
    }
    if (_selectedId != null &&
        !targets.any((player) => player.id == _selectedId)) {
      _selectedId = null;
    }
    final selected = _selectedId;
    PublicPlayer? selectedPlayer;
    for (final player in targets) {
      if (player.id == selected) {
        selectedPlayer = player;
        break;
      }
    }
    final hasVoted = controller.hasVoted;
    final votes = controller.votes;
    final confirmLabel = selectedPlayer == null
        ? 'Confirmar voto'
        : hasVoted
        ? 'Cambiar voto a ${selectedPlayer.name}'
        : 'Confirmar voto a ${selectedPlayer.name}';
    final isActive =
        controller.order.isEmpty ||
        (controller.playerId != null &&
            controller.order.contains(controller.playerId));
    final deadline = controller.voteDeadline;
    final nowMs = controller.serverNowMs();
    final timeExpired =
        deadline != null && (_expiredDeadline == deadline || deadline <= nowMs);
    final grid = controller.grid;
    final columns = targets.length > 4 ? 3 : 2;
    // Up to 8 players fit a short phone without scrolling.
    final short = MediaQuery.sizeOf(context).height < 700;
    final cell = columns == 3 ? (short ? 82.0 : 100.0) : (short ? 96.0 : 116.0);
    final extraText = MediaQuery.textScalerOf(context).scale(13) - 13;

    return OnlineStage(
      body: [
        Text(
          onlineRoundLabel(controller.round, controller.totalRounds),
          textAlign: TextAlign.center,
          style: kickerStyle(p),
        ),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            isInfiltrado
                ? '¿Quién es el infiltrado?'
                : '¿Quién es el impostor?',
            style: titleStyle(p, size: 22),
          ),
        ),
        if (deadline != null) ...[
          const SizedBox(height: 6),
          Center(
            child: OnlineVoteCountdown(
              key: ValueKey(
                'online-vote-countdown-${controller.round}-$deadline',
              ),
              deadlineMs: deadline,
              compact: true,
              nowMs: controller.serverNowMs,
              onExpired: () {
                if (!mounted) return;
                setState(() => _expiredDeadline = deadline);
              },
            ),
          ),
        ],
        if (timeExpired)
          OnlineNote(
            key: const ValueKey('online-vote-timeout-waiting'),
            'Se acabó el tiempo. Esperando el resultado del servidor…',
            color: p.foreground,
          ),
        if (grid != null && grid.length == onlineCamaleonGridSize) ...[
          const SizedBox(height: 8),
          WordGrid(
            key: const ValueKey('online-vote-grid'),
            words: grid,
            cellHeight: 32,
          ),
        ],
        if (isDibujo) ...[
          const SizedBox(height: 8),
          OnlineDrawingPreview(
            controller: controller,
            strokes: controller.strokes,
            height: 170,
            canvasKey: const ValueKey('online-vote-drawing'),
          ),
        ],
        const SizedBox(height: 10),
        if (!isActive)
          OnlineNote(
            'Estás afuera de esta ronda. Mirá cómo votan los demás.',
            color: p.accent,
          )
        else
          GridView.builder(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: 4),
            physics: const NeverScrollableScrollPhysics(),
            itemCount: targets.length,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              mainAxisExtent: cell + extraText * 2,
              crossAxisSpacing: 8,
              mainAxisSpacing: 8,
            ),
            itemBuilder: (context, index) {
              final player = targets[index];
              final isSelected = player.id == selected;
              return Semantics(
                button: true,
                selected: isSelected,
                label: 'Votar a ${player.name}',
                child: GestureDetector(
                  key: ValueKey('online-vote-${player.id}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: timeExpired
                      ? null
                      : () => setState(() => _selectedId = player.id),
                  child: ExcludeSemantics(
                    child: Container(
                      padding: const EdgeInsets.all(5),
                      decoration: BoxDecoration(
                        color: isSelected ? p.accent : p.card,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: p.cardInk,
                          width: isSelected ? 2.5 : 2,
                        ),
                        boxShadow: [hardShadow(p, dy: 3)],
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: FittedBox(
                              child: OnlineSuspect(
                                roster: controller.players,
                                playerId: player.id,
                                expression: Expression.suspicion,
                                size: 56,
                              ),
                            ),
                          ),
                          WholeWords(
                            player.name,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.1,
                              fontWeight: FontWeight.w900,
                              color: isSelected ? p.onAccent : p.cardInk,
                            ),
                          ),
                          if (isSelected)
                            Text(
                              'ELEGIDO',
                              style: TextStyle(
                                fontSize: 8.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.8,
                                color: p.onAccent,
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
      actions: [
        Row(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.45,
              ),
              child: Text(
                'Votaron ${votes.votedCount} de ${votes.total}',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w900,
                  color: p.foreground,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Row(
                  children: [
                    for (final player in controller.players)
                      _VoterMark(
                        roster: controller.players,
                        player: player,
                        voted: controller.votedIds.contains(player.id),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (isActive) ...[
          if (hasVoted)
            const OnlineNote(
              'Voto enviado. Podés cambiarlo hasta que cierren la votación.',
            ),
          const SizedBox(height: 6),
          PillButton(
            label: confirmLabel,
            expand: true,
            fitLabel: true,
            onPressed: timeExpired || selected == null
                ? null
                : () => controller.sendVote(selected),
          ),
        ],
        if (controller.isHost && !timeExpired && controller.canCloseVote) ...[
          const SizedBox(height: 6),
          PillButton(
            label: 'Cerrar votación',
            ghost: true,
            height: 40,
            expand: true,
            onPressed: controller.closeVote,
          ),
        ],
      ],
    );
  }
}

/// One small character per player, ticked once their vote is in.
class _VoterMark extends StatelessWidget {
  const _VoterMark({
    required this.roster,
    required this.player,
    required this.voted,
  });

  final List<PublicPlayer> roster;
  final PublicPlayer player;
  final bool voted;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Semantics(
      container: true,
      label: '${player.name}: ${voted ? 'ya votó' : 'falta votar'}',
      child: SizedBox(
        width: 24,
        height: 26,
        child: Stack(
          children: [
            Opacity(
              opacity: voted ? 1 : 0.35,
              child: OnlineSuspect(
                roster: roster,
                playerId: player.id,
                size: 22,
              ),
            ),
            if (voted)
              Positioned(
                right: 0,
                bottom: 0,
                child: Icon(Icons.check_circle, size: 12, color: p.accent),
              ),
          ],
        ),
      ),
    );
  }
}
