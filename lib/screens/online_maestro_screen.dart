import 'package:material_ui/material_ui.dart';

import '../online/online_controller.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';

class OnlineMaestroScreen extends StatelessWidget {
  const OnlineMaestroScreen({super.key, required this.controller});

  final OnlineController controller;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final id = controller.maestroId;
    final name = id == null ? '' : controller.playerName(id);
    final roundLabel = controller.totalRounds > 0
        ? 'RONDA ${controller.round} DE ${controller.totalRounds}'
        : 'RONDA ${controller.round}';
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(roundLabel, style: kickerStyle(p)),
          const SizedBox(height: 16),
          Text(
            'ESTE ES EL MAESTRO',
            textAlign: TextAlign.center,
            style: kickerStyle(p, color: p.accent),
          ),
          const SizedBox(height: 8),
          Text(
            '$name es el MAESTRO',
            textAlign: TextAlign.center,
            style: titleStyle(p, size: 32),
          ),
          const SizedBox(height: 12),
          GlassPanel(
            borderRadius: 22,
            padding: const EdgeInsets.all(14),
            child: Text(
              'El Maestro sabe la palabra y solo responde Sí, No o No sé.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.3,
                fontWeight: FontWeight.w700,
                color: p.soft,
              ),
            ),
          ),
          const SizedBox(height: 18),
          if (controller.isHost)
            PillButton(
              label: 'Repartir cartas',
              expand: true,
              onPressed: controller.dealCards,
            )
          else
            Text(
              'Esperando que el anfitrión reparta las cartas…',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.3,
                fontWeight: FontWeight.w800,
                color: p.accent,
              ),
            ),
        ],
      ),
    );
  }
}
