import 'package:material_ui/material_ui.dart';

import '../characters/suspects.dart';
import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../ui/role_reveal.dart';
import 'online/stage.dart';
import 'online_common.dart';

/// The same full-screen reveal as in person, on every phone at once (S2).
class OnlineEliminationScreen extends StatelessWidget {
  const OnlineEliminationScreen({
    super.key,
    required this.controller,
    required this.onContinue,
    this.header,
  });

  final OnlineController controller;
  final VoidCallback onContinue;
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final elimination = controller.elimination;
    if (elimination == null) return const SizedBox.shrink();
    final name = elimination.name;
    final role = elimination.role;
    final mode = controller.card?.mode ?? controller.settings?.mode;
    final headline = switch (role) {
      OnlineRole.impostor =>
        (controller.settings?.impostors ?? 1) > 1
            ? '¡Era impostor!'
            : '¡Era el impostor!',
      OnlineRole.infiltrado => '¡Era el infiltrado!',
      OnlineRole.mrWhite => '¡ERA MR. WHITE!',
      OnlineRole.bufon => '¡ERA EL BUFÓN!',
      OnlineRole.maestro => '¡ERA EL MAESTRO!',
      OnlineRole.citizen || OnlineRole.bystander => '¡Era inocente!',
    };
    final innocent = role == OnlineRole.citizen || role == OnlineRole.bystander;
    final guess = controller.guessResult;
    final guessing =
        controller.phase == OnlineRoomPhase.lastChance &&
        (role == OnlineRole.impostor || role == OnlineRole.mrWhite);
    final candidates = [
      for (final id in elimination.tieBreakCandidates)
        controller.playerName(id),
    ];
    return RoleReveal(
      suspect: onlineSuspect(controller.players, elimination.playerId),
      name: name,
      headline: headline,
      tone: innocent ? RevealTone.accent : RevealTone.danger,
      expression: role == OnlineRole.bufon ? Expression.happy : null,
      header: header,
      details: [
        if (guess != null)
          guess.correct ? '¡Acertó la palabra!' : 'No acertó la palabra.'
        else if (guessing)
          'Le queda una última chance'
        else ...[
          '$name queda afuera.',
          switch (mode) {
            OnlineGameMode.dibujo =>
              'Misma palabra: den otra vuelta de dibujo.',
            OnlineGameMode.preguntas => 'Nueva pregunta para los que quedan.',
            _ => 'Misma palabra: den otra vuelta de pistas.',
          },
        ],
        if (elimination.tieBreak)
          'Empate entre ${joinNames(candidates)}; se eligió al azar.',
      ],
      actionLabel: 'Continuar',
      onAction: onContinue,
    );
  }
}
