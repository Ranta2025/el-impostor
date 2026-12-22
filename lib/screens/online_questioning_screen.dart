import 'package:material_ui/material_ui.dart';

import '../online/online_controller.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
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
    final roundLabel = controller.totalRounds > 0
        ? 'RONDA ${controller.round} DE ${controller.totalRounds}'
        : 'RONDA ${controller.round}';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(roundLabel, style: kickerStyle(p))),
              Text(
                'Infiltrado',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: p.soft,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'CATEGORÍA',
            textAlign: TextAlign.center,
            style: kickerStyle(p, color: p.accent),
          ),
          const SizedBox(height: 4),
          Text(
            category,
            textAlign: TextAlign.center,
            style: titleStyle(p, size: 32),
          ),
          if (deadline != null) ...[
            const SizedBox(height: 14),
            Center(
              child: OnlineVoteCountdown(
                key: ValueKey(
                  'online-question-countdown-${controller.round}-$deadline',
                ),
                containerKey: const ValueKey('online-question-countdown'),
                labelKey: const ValueKey('online-question-countdown-label'),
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
            const SizedBox(height: 10),
            Container(
              key: const ValueKey('online-question-timeout-waiting'),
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
          const SizedBox(height: 14),
          GlassPanel(
            borderRadius: 22,
            padding: const EdgeInsets.all(14),
            child: Text(
              'Pregunten al Maestro cosas de sí o no. '
              'Si adivinan la palabra, voten quién era el infiltrado.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.35,
                fontWeight: FontWeight.w700,
                color: p.soft,
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (controller.isHost)
            PillButton(
              label: '¡La adivinaron!',
              expand: true,
              onPressed: timeExpired ? null : controller.infiltradoGuessed,
            )
          else
            Text(
              timeExpired
                  ? 'Esperando el resultado del servidor…'
                  : 'Esperando que el anfitrión diga si la adivinaron…',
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
