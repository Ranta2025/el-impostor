import 'package:material_ui/material_ui.dart';

import '../characters/suspects.dart';
import '../online/online_controller.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import 'online/stage.dart';

class OnlineQuestionRevealScreen extends StatelessWidget {
  const OnlineQuestionRevealScreen({super.key, required this.controller});

  final OnlineController controller;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final question = controller.citizenQuestion ?? '';
    return OnlineStage(
      center: true,
      body: [
        Text(
          onlineRoundLabel(controller.round, controller.totalRounds),
          textAlign: TextAlign.center,
          style: kickerStyle(p),
        ),
        const SizedBox(height: 16),
        Text(
          'LA PREGUNTA ERA',
          textAlign: TextAlign.center,
          style: kickerStyle(p, color: p.accent),
        ),
        const SizedBox(height: 10),
        HoloFrame(
          borderRadius: 24,
          borderWidth: 3,
          padding: const EdgeInsets.all(18),
          child: Text(
            question,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Archivo Black',
              fontSize: 24,
              height: 1.15,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.6,
              color: p.cardInk,
            ),
          ),
        ),
        const SizedBox(height: 14),
        const OnlineNote('¿Quién respondió raro?'),
        const SizedBox(height: 6),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final player in controller.players)
              OnlineSuspect(
                roster: controller.players,
                playerId: player.id,
                expression: Expression.suspicion,
                size: 44,
              ),
          ],
        ),
      ],
      actions: [
        if (controller.isHost)
          PillButton(
            label: 'Ir a votar',
            expand: true,
            onPressed: controller.nextAnswer,
          )
        else
          const OnlineNote('Esperando que el anfitrión abra la votación…'),
      ],
    );
  }
}
