import 'package:material_ui/material_ui.dart';

import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import 'online_common.dart';

class OnlineFinalScreen extends StatelessWidget {
  const OnlineFinalScreen({super.key, required this.controller});

  final OnlineController controller;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final finalMessage = controller.finalMessage;
    if (finalMessage == null) {
      return Center(
        child: Text(
          'Cerrando el podio…',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: p.soft,
          ),
        ),
      );
    }
    final standings = finalMessage.standings;
    final allScores = [for (final row in standings) row.score];
    final maxScore = allScores.isEmpty
        ? 0
        : allScores.reduce((a, b) => a > b ? a : b);
    final winnerNames = [
      for (final row in standings)
        if (row.score == maxScore) row.name,
    ];
    final winnerSentence = winnerNames.isEmpty
        ? ''
        : '${joinNames(winnerNames)} '
              '${winnerNames.length == 1 ? 'ganó' : 'empataron'} '
              'con ${pointsLabel(maxScore)}';
    final source = finalMessage.podium.isNotEmpty
        ? finalMessage.podium
        : standings;
    final scored = source.where((row) => row.score > 0).toList();
    final top = (scored.isNotEmpty ? scored : source).take(3).toList();
    final slots = top.length <= 1
        ? const [0]
        : top.length == 2
        ? const [1, 0]
        : const [1, 0, 2];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'FIN DE LA PARTIDA',
            textAlign: TextAlign.center,
            style: kickerStyle(p, color: p.accent),
          ),
          const SizedBox(height: 6),
          Text(
            'Podio final',
            textAlign: TextAlign.center,
            style: titleStyle(p, size: 32),
          ),
          const SizedBox(height: 6),
          Text(
            '¡GANADORES!',
            textAlign: TextAlign.center,
            style: kickerStyle(p, color: p.accent),
          ),
          const SizedBox(height: 4),
          Text(
            winnerSentence,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: p.foreground,
            ),
          ),
          const SizedBox(height: 18),
          Semantics(
            label: 'Podio',
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final slot in slots)
                  if (slot < top.length)
                    Expanded(
                      child: _PodiumTile(
                        row: top[slot],
                        rank: sharedRank(top[slot].score, allScores),
                      ),
                    ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          GlassPanel(
            borderRadius: 22,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Marcador', style: titleStyle(p, size: 20)),
                const SizedBox(height: 8),
                for (final row in standings)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 28,
                          child: Text(
                            '${sharedRank(row.score, allScores)}°',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: p.soft,
                            ),
                          ),
                        ),
                        OnlineAvatar(name: row.name, size: 30),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  row.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w800,
                                    color: p.foreground,
                                  ),
                                ),
                              ),
                              if (row.id == controller.playerId) ...[
                                const SizedBox(width: 5),
                                const OnlineTag('vos', highlight: true),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        SizedBox(
                          width: 70,
                          child: OnlineScoreBar(
                            score: row.score,
                            maxScore: maxScore,
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 22,
                          child: Text(
                            '${row.score}',
                            textAlign: TextAlign.end,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              color: p.foreground,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (controller.isHost)
            PillButton(
              label: 'Jugar de nuevo',
              expand: true,
              onPressed: controller.playAgain,
            )
          else
            Text(
              'Esperando que el anfitrión arranque otra partida…',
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

class _PodiumTile extends StatelessWidget {
  const _PodiumTile({required this.row, required this.rank});

  final FinalStanding row;
  final int rank;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final stepHeight = rank == 1 ? 88.0 : (rank == 2 ? 68.0 : 52.0);
    final avatarSize = rank == 1 ? 58.0 : 46.0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (rank == 1)
            Semantics(
              container: true,
              label: 'Primer puesto',
              child: const ExcludeSemantics(
                child: Text('👑', style: TextStyle(fontSize: 24)),
              ),
            )
          else
            const SizedBox(height: 30),
          OnlineAvatar(name: row.name, size: avatarSize),
          const SizedBox(height: 4),
          Text(
            row.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
              color: p.foreground,
            ),
          ),
          const SizedBox(height: 4),
          Container(
            height: stepHeight,
            width: double.infinity,
            decoration: BoxDecoration(
              color: rank == 1 ? p.card : p.glass,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
                bottom: Radius.circular(6),
              ),
              border: Border.all(
                color: rank == 1 ? p.card : p.edge,
                width: 1.5,
              ),
            ),
            child: Center(
              child: Text(
                '${row.score}',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: rank == 1 ? p.cardInk : p.foreground,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
