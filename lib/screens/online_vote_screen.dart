import 'package:material_ui/material_ui.dart';

import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import '../ui/word_grid.dart';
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
    final roundLabel = controller.totalRounds > 0
        ? 'RONDA ${controller.round} DE ${controller.totalRounds}'
        : 'RONDA ${controller.round}';
    final confirmLabel = selectedPlayer == null
        ? 'Confirmar voto'
        : hasVoted
        ? 'Cambiar voto a ${selectedPlayer.name}'
        : 'Confirmar voto a ${selectedPlayer.name}';
    final ratio = votes.total > 0
        ? (votes.votedCount / votes.total).clamp(0.0, 1.0)
        : 0.0;
    final isActive =
        controller.order.isEmpty ||
        (controller.playerId != null &&
            controller.order.contains(controller.playerId));
    final deadline = controller.voteDeadline;
    final nowMs = controller.serverNowMs();
    final timeExpired =
        deadline != null && (_expiredDeadline == deadline || deadline <= nowMs);
    final grid = controller.grid;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(roundLabel, style: kickerStyle(p))),
              Text(
                'Voto secreto',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: p.soft,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            isInfiltrado
                ? '¿Quién es el infiltrado?'
                : '¿Quién es el impostor?',
            style: titleStyle(p, size: 28),
          ),
          const SizedBox(height: 4),
          Text(
            'Decidan en voz alta y marquen al más votado.',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: p.soft,
            ),
          ),
          if (deadline != null) ...[
            const SizedBox(height: 10),
            Center(
              child: OnlineVoteCountdown(
                key: ValueKey(
                  'online-vote-countdown-${controller.round}-$deadline',
                ),
                deadlineMs: deadline,
                nowMs: controller.serverNowMs,
                onExpired: () {
                  if (!mounted) return;
                  setState(() => _expiredDeadline = deadline);
                },
              ),
            ),
          ],
          if (timeExpired) ...[
            const SizedBox(height: 8),
            Container(
              key: const ValueKey('online-vote-timeout-waiting'),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              decoration: BoxDecoration(
                color: p.accent.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: p.accent, width: 1.5),
              ),
              child: Text(
                'Se acabó el tiempo. Esperando el resultado del servidor…',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  height: 1.25,
                  fontWeight: FontWeight.w900,
                  color: p.foreground,
                ),
              ),
            ),
          ],
          if (grid != null && grid.length == onlineCamaleonGridSize) ...[
            const SizedBox(height: 10),
            WordGrid(
              key: const ValueKey('online-vote-grid'),
              words: grid,
              cellHeight: 36,
            ),
          ],
          if (isDibujo) ...[
            const SizedBox(height: 10),
            OnlineDrawingPreview(
              controller: controller,
              strokes: controller.strokes,
              height: 190,
              canvasKey: const ValueKey('online-vote-drawing'),
            ),
          ],
          const SizedBox(height: 12),
          GlassPanel(
            borderRadius: 20,
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Votaron ${votes.votedCount} de ${votes.total}',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w900,
                    color: p.foreground,
                  ),
                ),
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    height: 8,
                    color: p.foreground.withValues(alpha: 0.16),
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: ratio,
                      child: Container(color: p.accent),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (!isActive)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'Estás afuera de esta ronda. Mirá cómo votan los demás.',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: p.accent,
                ),
              ),
            )
          else ...[
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: targets.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisExtent: 100,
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
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: isSelected ? p.accent : p.card,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(
                            color: p.cardInk,
                            width: isSelected ? 2.5 : 2,
                          ),
                          boxShadow: [hardShadow(p, dy: 4)],
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            OnlineAvatar(name: player.name, size: 38),
                            const SizedBox(height: 4),
                            Text(
                              player.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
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
            if (hasVoted) ...[
              const SizedBox(height: 8),
              Text(
                'Voto enviado. Podés cambiarlo hasta que cierren la votación.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: p.soft,
                ),
              ),
            ],
            const SizedBox(height: 10),
            PillButton(
              label: confirmLabel,
              expand: true,
              onPressed: timeExpired || selected == null
                  ? null
                  : () => controller.sendVote(selected),
            ),
          ],
          if (controller.isHost) ...[
            const SizedBox(height: 8),
            PillButton(
              label: 'Cerrar votación',
              ghost: true,
              height: 44,
              expand: true,
              onPressed: timeExpired || !controller.canCloseVote
                  ? null
                  : controller.closeVote,
            ),
          ],
          const SizedBox(height: 12),
          GlassPanel(
            borderRadius: 20,
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                for (final player in controller.players)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Semantics(
                      label:
                          '${player.name}: ${controller.votedIds.contains(player.id) ? 'ya votó' : 'falta votar'}',
                      child: ExcludeSemantics(
                        child: Row(
                          children: [
                            OnlineAvatar(name: player.name, size: 28),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                player.name,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: p.foreground,
                                ),
                              ),
                            ),
                            Icon(
                              controller.votedIds.contains(player.id)
                                  ? Icons.check_circle
                                  : Icons.schedule,
                              size: 18,
                              color: controller.votedIds.contains(player.id)
                                  ? p.accent
                                  : p.dim,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
