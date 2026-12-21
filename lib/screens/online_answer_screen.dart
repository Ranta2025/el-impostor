import 'package:material_ui/material_ui.dart';

import '../online/online_controller.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';

class OnlineAnswerScreen extends StatelessWidget {
  const OnlineAnswerScreen({super.key, required this.controller});

  final OnlineController controller;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final orderIds = controller.order.isNotEmpty
        ? controller.order
        : [for (final player in controller.players) player.id];
    final speakerId = controller.speakerId;
    final speakerIndex = speakerId == null ? -1 : orderIds.indexOf(speakerId);
    final speakerName = speakerId == null
        ? ''
        : controller.playerName(speakerId);
    final hasNext =
        speakerIndex >= 0 && speakerIndex + 1 < orderIds.length;
    final nextName = hasNext
        ? controller.playerName(orderIds[speakerIndex + 1])
        : null;
    final roundLabel = controller.totalRounds > 0
        ? 'RONDA ${controller.round} DE ${controller.totalRounds}'
        : 'RONDA ${controller.round}';
    final turnLabel = orderIds.isEmpty
        ? ''
        : 'Turno ${speakerIndex + 1} de ${orderIds.length}';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(roundLabel, style: kickerStyle(p))),
              if (turnLabel.isNotEmpty)
                Text(
                  turnLabel,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: p.soft,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          GlassPanel(
            borderRadius: 24,
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('AHORA RESPONDE', style: kickerStyle(p, color: p.accent)),
                const SizedBox(height: 4),
                Text(
                  speakerName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: titleStyle(p, size: 32),
                ),
                const SizedBox(height: 4),
                Text(
                  'Respondé en voz alta, corto.',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                    color: p.soft,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(
            hasNext ? 'Siguiente: $nextName' : 'Siguiente: último',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w900,
              color: p.accent,
            ),
          ),
          const SizedBox(height: 12),
          Text('ORDEN DE RESPUESTAS', style: kickerStyle(p)),
          const SizedBox(height: 6),
          for (var i = 0; i < orderIds.length; i++)
            _AnswerOrderRow(
              index: i,
              name: controller.playerName(orderIds[i]),
              isCurrent: i == speakerIndex,
              isDone: speakerIndex >= 0 && i < speakerIndex,
            ),
          const SizedBox(height: 14),
          if (controller.isHost)
            PillButton(
              label: 'Siguiente',
              expand: true,
              onPressed: controller.nextAnswer,
            )
          else
            Text(
              'Esperando que el anfitrión siga…',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: p.soft,
              ),
            ),
        ],
      ),
    );
  }
}

class _AnswerOrderRow extends StatelessWidget {
  const _AnswerOrderRow({
    required this.index,
    required this.name,
    required this.isCurrent,
    required this.isDone,
  });

  final int index;
  final String name;
  final bool isCurrent;
  final bool isDone;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isCurrent ? p.accent : p.glass,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isCurrent ? p.cardInk : p.edge,
          width: isCurrent ? 1.8 : 1,
        ),
      ),
      child: Row(
        children: [
          Text(
            '${index + 1}'.padLeft(2, '0'),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: isCurrent ? p.onAccent : p.dim,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: isCurrent ? p.onAccent : p.foreground,
              ),
            ),
          ),
          if (isCurrent)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: p.cardInk,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'RESPONDIENDO',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                  color: p.accent,
                ),
              ),
            )
          else if (isDone)
            Semantics(
              label: 'Ya respondió',
              child: Icon(Icons.check, size: 17, color: p.accent),
            ),
        ],
      ),
    );
  }
}
