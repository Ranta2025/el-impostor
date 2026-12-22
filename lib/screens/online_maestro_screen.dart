import 'package:material_ui/material_ui.dart';

import '../online/online_controller.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import 'online/stage.dart';
import 'online_common.dart';

class OnlineMaestroScreen extends StatelessWidget {
  const OnlineMaestroScreen({super.key, required this.controller});

  final OnlineController controller;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final id = controller.maestroId;
    final name = id == null ? '' : controller.playerName(id);
    return OnlineStage(
      center: true,
      body: [
        Text(
          onlineRoundLabel(controller.round, controller.totalRounds),
          textAlign: TextAlign.center,
          style: kickerStyle(p),
        ),
        const SizedBox(height: 8),
        Text(
          'ESTE ES EL MAESTRO',
          textAlign: TextAlign.center,
          style: kickerStyle(p, color: p.accent),
        ),
        const SizedBox(height: 12),
        Center(
          child: OnlineSuspect(
            roster: controller.players,
            playerId: id ?? '',
            size: (MediaQuery.sizeOf(context).height * 0.23).clamp(100, 190),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          '$name es el MAESTRO',
          textAlign: TextAlign.center,
          style: titleStyle(p, size: 30),
        ),
        const SizedBox(height: 8),
        const OnlineNote(
          'El Maestro sabe la palabra y solo responde Sí, No o No sé.',
        ),
        const SizedBox(height: 10),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            for (final answer in ['Sí', 'No', 'No sé'])
              OnlineTag(answer, highlight: true),
          ],
        ),
      ],
      actions: [
        if (controller.isHost)
          PillButton(
            label: 'Repartir cartas',
            expand: true,
            onPressed: controller.dealCards,
          )
        else
          OnlineNote(
            'Esperando que el anfitrión reparta las cartas…',
            color: p.accent,
          ),
      ],
    );
  }
}
