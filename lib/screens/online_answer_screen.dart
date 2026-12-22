import 'package:material_ui/material_ui.dart';

import '../characters/suspects.dart';
import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import 'online/stage.dart';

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
    final hasNext = speakerIndex >= 0 && speakerIndex + 1 < orderIds.length;
    final nextName = hasNext
        ? controller.playerName(orderIds[speakerIndex + 1])
        : null;
    final turnLabel = orderIds.isEmpty
        ? ''
        : 'Turno ${speakerIndex + 1} de ${orderIds.length}';

    return OnlineStage(
      center: true,
      body: [
        Text(
          onlineRoundLabel(controller.round, controller.totalRounds),
          textAlign: TextAlign.center,
          style: kickerStyle(p),
        ),
        if (turnLabel.isNotEmpty) OnlineNote(turnLabel),
        const SizedBox(height: 10),
        Center(
          child: OnlineSuspect(
            roster: controller.players,
            playerId: speakerId ?? '',
            expression: Expression.happy,
            size: (MediaQuery.sizeOf(context).height * 0.2).clamp(90, 170),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'Responde $speakerName',
          textAlign: TextAlign.center,
          style: titleStyle(p, size: 30),
        ),
        const OnlineNote('Respondé en voz alta, corto.'),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          runSpacing: 8,
          children: [
            for (var i = 0; i < orderIds.length; i++)
              _AnswerTurn(
                roster: controller.players,
                playerId: orderIds[i],
                name: controller.playerName(orderIds[i]),
                isCurrent: i == speakerIndex,
                isDone: speakerIndex >= 0 && i < speakerIndex,
              ),
          ],
        ),
      ],
      actions: [
        if (!hasNext) const OnlineNote('Siguiente: último'),
        if (controller.isHost)
          PillButton(
            label: hasNext ? 'Siguiente: $nextName' : 'Siguiente',
            expand: true,
            fitLabel: true,
            onPressed: controller.nextAnswer,
          )
        else ...[
          if (hasNext) OnlineNote('Siguiente: $nextName', color: p.accent),
          const OnlineNote('Esperando que el anfitrión siga…'),
        ],
      ],
    );
  }
}

/// One step of the answer order, read at a glance.
class _AnswerTurn extends StatelessWidget {
  const _AnswerTurn({
    required this.roster,
    required this.playerId,
    required this.name,
    required this.isCurrent,
    required this.isDone,
  });

  final List<PublicPlayer> roster;
  final String playerId;
  final String name;
  final bool isCurrent;
  final bool isDone;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Semantics(
      container: true,
      label: isCurrent
          ? '$name, respondiendo'
          : isDone
          ? '$name, ya respondió'
          : name,
      child: ExcludeSemantics(
        child: Container(
          width: 72,
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: isCurrent ? p.accent.withValues(alpha: 0.18) : null,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isCurrent ? p.accent : Colors.transparent,
              width: 2,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Opacity(
                opacity: isDone ? 0.45 : 1,
                child: OnlineSuspect(
                  roster: roster,
                  playerId: playerId,
                  size: 40,
                ),
              ),
              WholeWords(
                name,
                style: TextStyle(
                  fontSize: 11.5,
                  height: 1.15,
                  fontWeight: FontWeight.w800,
                  color: p.foreground,
                ),
              ),
              if (isDone) Icon(Icons.check, size: 14, color: p.accent),
            ],
          ),
        ),
      ),
    );
  }
}
