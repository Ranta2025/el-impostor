import 'package:material_ui/material_ui.dart';

import '../online/online_controller.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import 'online/stage.dart';
import 'online_common.dart';

class OnlineQuestioningScreen extends StatefulWidget {
  const OnlineQuestioningScreen({super.key, required this.controller});

  final OnlineController controller;

  @override
  State<OnlineQuestioningScreen> createState() =>
      _OnlineQuestioningScreenState();
}

class _OnlineQuestioningScreenState extends State<OnlineQuestioningScreen> {
  int? _expiredDeadline;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final controller = widget.controller;
    final deadline = controller.questionDeadline;
    final nowMs = controller.serverNowMs();
    final timeExpired =
        deadline != null && (_expiredDeadline == deadline || deadline <= nowMs);
    final category = controller.category ?? '';
    final maestroId = controller.maestroId;

    return OnlineStage(
      center: true,
      body: [
        Text(
          onlineRoundLabel(controller.round, controller.totalRounds),
          textAlign: TextAlign.center,
          style: kickerStyle(p),
        ),
        const SizedBox(height: 10),
        Text(
          'CATEGORÍA',
          textAlign: TextAlign.center,
          style: kickerStyle(p, color: p.accent),
        ),
        Text(
          category,
          textAlign: TextAlign.center,
          style: titleStyle(p, size: 30),
        ),
        if (deadline != null) ...[
          const SizedBox(height: 12),
          Center(
            child: OnlineVoteCountdown(
              key: ValueKey(
                'online-question-countdown-${controller.round}-$deadline',
              ),
              containerKey: const ValueKey('online-question-countdown'),
              labelKey: const ValueKey('online-question-countdown-label'),
              deadlineMs: deadline,
              ring: true,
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
            key: const ValueKey('online-question-timeout-waiting'),
            'Se acabó el tiempo. Esperando el resultado del servidor…',
            color: p.foreground,
          ),
        const SizedBox(height: 12),
        if (maestroId != null) ...[
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              OnlineSuspect(
                roster: controller.players,
                playerId: maestroId,
                size: 52,
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  'Pregúntenle a ${controller.playerName(maestroId)}\n'
                  'cosas de sí o no.',
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.3,
                    fontWeight: FontWeight.w800,
                    color: p.foreground,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
        ],
        const OnlineNote(
          'Pregunten al Maestro cosas de sí o no. '
          'Si adivinan la palabra, voten quién era el infiltrado.',
        ),
      ],
      actions: [
        if (controller.isHost)
          PillButton(
            label: '¡La adivinaron!',
            expand: true,
            onPressed: timeExpired ? null : controller.infiltradoGuessed,
          )
        else
          OnlineNote(
            timeExpired
                ? 'Esperando el resultado del servidor…'
                : 'Esperando que el anfitrión diga si la adivinaron…',
          ),
      ],
    );
  }
}
