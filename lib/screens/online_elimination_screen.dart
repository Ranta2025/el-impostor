import 'package:material_ui/material_ui.dart';

import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import 'online_common.dart';

class OnlineEliminationScreen extends StatelessWidget {
  const OnlineEliminationScreen({
    super.key,
    required this.controller,
    required this.onContinue,
  });

  final OnlineController controller;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final elimination = controller.elimination;
    if (elimination == null) {
      return Center(
        child: Text(
          'Nadie quedó afuera.',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: p.soft,
          ),
        ),
      );
    }
    final impostor = elimination.role == OnlineRole.impostor;
    final infiltrado = elimination.role == OnlineRole.infiltrado;
    final maestro = elimination.role == OnlineRole.maestro;
    final mrWhite = elimination.role == OnlineRole.mrWhite;
    final bufon = elimination.role == OnlineRole.bufon;
    final dangerRole = impostor || infiltrado;
    final special = impostor || mrWhite || bufon || infiltrado || maestro;
    final roleLabel = impostor
        ? '¡ERA IMPOSTOR!'
        : mrWhite
        ? '¡ERA MR. WHITE!'
        : bufon
        ? '¡ERA EL BUFÓN!'
        : infiltrado
        ? '¡ERA EL INFILTRADO!'
        : maestro
        ? '¡ERA EL MAESTRO!'
        : '¡ERA INOCENTE!';
    final guessResult = controller.guessResult;
    final roundLabel = controller.totalRounds > 0
        ? 'RONDA ${elimination.round} DE ${controller.totalRounds}'
        : 'RONDA ${elimination.round}';
    final candidateNames = [
      for (final id in elimination.tieBreakCandidates)
        controller.playerName(id),
    ];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(roundLabel, style: kickerStyle(p)),
          const SizedBox(height: 16),
          Center(
            child: Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                color: dangerRole ? p.danger : p.accent,
                shape: BoxShape.circle,
                border: Border.all(color: p.cardInk, width: 3),
                boxShadow: [hardShadow(p, dy: 5)],
              ),
              child: Icon(
                special ? Icons.theater_comedy : Icons.sentiment_satisfied,
                size: 38,
                color: dangerRole ? p.onAccent : p.cardInk,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'QUEDÓ AFUERA',
            textAlign: TextAlign.center,
            style: kickerStyle(p, color: p.accent),
          ),
          const SizedBox(height: 4),
          Text(
            elimination.name,
            textAlign: TextAlign.center,
            style: titleStyle(p, size: 36),
          ),
          const SizedBox(height: 4),
          Text(
            roleLabel,
            textAlign: TextAlign.center,
            style: titleStyle(
              p,
              size: 24,
              color: dangerRole
                  ? p.danger
                  : (mrWhite || bufon || maestro ? p.accent : p.foreground),
            ),
          ),
          const SizedBox(height: 8),
          if (guessResult != null)
            Text(
              guessResult.correct
                  ? '¡Acertó la palabra!'
                  : 'No acertó la palabra.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: guessResult.correct ? p.accent : p.danger,
              ),
            )
          else
            Text(
              'Misma palabra: den otra vuelta de pistas.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                height: 1.3,
                fontWeight: FontWeight.w700,
                color: p.soft,
              ),
            ),
          if (elimination.tieBreak) ...[
            const SizedBox(height: 14),
            GlassPanel(
              borderRadius: 20,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('EMPATE', style: kickerStyle(p, color: p.accent)),
                  const SizedBox(height: 4),
                  Text(
                    'Empate entre ${joinNames(candidateNames)}; se eligió al azar.',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                      color: p.foreground,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          PillButton(label: 'Continuar', expand: true, onPressed: onContinue),
        ],
      ),
    );
  }
}
