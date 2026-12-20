import 'package:material_ui/material_ui.dart';

import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import 'online_common.dart';

class OnlineResultScreen extends StatelessWidget {
  const OnlineResultScreen({super.key, required this.controller});

  final OnlineController controller;

  String _headline(ResultMessage result) {
    if (result.citizensWin) return '¡LO ATRAPARON!';
    if (result.escapeGuessed) return '¡ADIVINÓ LA PALABRA!';
    if (result.impostorIds.length > 1) return '¡SE ESCAPARON!';
    return '¡SE ESCAPÓ!';
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final result = controller.result;
    if (result == null) {
      return Center(
        child: Text(
          'Cerrando la ronda…',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: p.soft,
          ),
        ),
      );
    }
    final impostorNames = [
      for (final id in result.impostorIds) controller.playerName(id),
    ];
    final impostorSentence = impostorNames.isEmpty
        ? ''
        : impostorNames.length == 1
        ? '${impostorNames.first} era el impostor'
        : '${joinNames(impostorNames)} eran los impostores';
    final accusedName = controller.playerName(result.accusedId);
    final tieNames = [
      for (final id in result.tieBreakCandidates) controller.playerName(id),
    ];
    final rows = <_ResultRow>[];
    if (controller.players.isNotEmpty) {
      for (final player in controller.players) {
        rows.add(
          _ResultRow(
            id: player.id,
            name: player.name,
            score: result.scores[player.id] ?? 0,
            gain: result.gains[player.id] ?? 0,
            isImpostor: result.impostorIds.contains(player.id),
            eliminated: result.eliminated.any((entry) => entry.id == player.id),
          ),
        );
      }
    } else {
      for (final id in result.scores.keys) {
        rows.add(
          _ResultRow(
            id: id,
            name: id,
            score: result.scores[id] ?? 0,
            gain: result.gains[id] ?? 0,
            isImpostor: result.impostorIds.contains(id),
            eliminated: result.eliminated.any((entry) => entry.id == id),
          ),
        );
      }
    }
    final scoreboard = [...rows]
      ..sort((a, b) {
        final byScore = b.score.compareTo(a.score);
        return byScore != 0 ? byScore : a.name.compareTo(b.name);
      });
    final maxScore = scoreboard.isEmpty
        ? 0
        : scoreboard.map((row) => row.score).reduce((a, b) => a > b ? a : b);
    final allScores = [for (final row in scoreboard) row.score];

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'RONDA ${result.round} DE ${result.totalRounds}',
            style: kickerStyle(p),
          ),
          const SizedBox(height: 10),
          Text(_headline(result), style: titleStyle(p, size: 32)),
          if (impostorSentence.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              impostorSentence,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: p.accent,
              ),
            ),
          ],
          const SizedBox(height: 4),
          Text(
            'Acusaron a $accusedName (${onlineRoleLabel(result.accusedRole)})',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: p.soft,
            ),
          ),
          const SizedBox(height: 12),
          GlassPanel(
            borderRadius: 22,
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Text('LA PALABRA ERA', style: kickerStyle(p, color: p.accent)),
                const SizedBox(height: 4),
                Text(
                  result.word,
                  textAlign: TextAlign.center,
                  style: titleStyle(p, size: 30),
                ),
                const SizedBox(height: 2),
                Text(
                  result.category,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: p.soft,
                  ),
                ),
              ],
            ),
          ),
          if (result.tieBreak) ...[
            const SizedBox(height: 10),
            GlassPanel(
              borderRadius: 20,
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('EMPATE', style: kickerStyle(p, color: p.accent)),
                  const SizedBox(height: 4),
                  Text(
                    'Empate entre ${joinNames(tieNames)}; se eligió al azar.',
                    style: TextStyle(
                      fontSize: 12.5,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                      color: p.foreground,
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 10),
          GlassPanel(
            borderRadius: 22,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Roles y puntos', style: titleStyle(p, size: 20)),
                const SizedBox(height: 8),
                for (final row in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Row(
                      children: [
                        Expanded(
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
                        OnlineTag(
                          onlineRoleLabel(
                            row.isImpostor
                                ? OnlineRole.impostor
                                : OnlineRole.citizen,
                          ),
                          highlight: row.isImpostor,
                        ),
                        if (row.eliminated) ...[
                          const SizedBox(width: 5),
                          const OnlineTag('AFUERA'),
                        ],
                        if (row.gain > 0) ...[
                          const SizedBox(width: 6),
                          Text(
                            '+${row.gain}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              color: p.accent,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          GlassPanel(
            borderRadius: 22,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Marcador', style: titleStyle(p, size: 20)),
                const SizedBox(height: 8),
                for (final row in scoreboard)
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
                        SizedBox(
                          width: 84,
                          child: Text(
                            row.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: p.foreground,
                            ),
                          ),
                        ),
                        Expanded(
                          child: OnlineScoreBar(
                            score: row.score,
                            maxScore: maxScore,
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 26,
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
          const SizedBox(height: 14),
          if (controller.canNextRound) ...[
            if (result.finalRound)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Es la última ronda: al seguir se ve el podio.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: p.soft,
                  ),
                ),
              ),
            PillButton(
              label: 'Siguiente ronda',
              expand: true,
              onPressed: controller.nextRound,
            ),
          ] else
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

class _ResultRow {
  const _ResultRow({
    required this.id,
    required this.name,
    required this.score,
    required this.gain,
    required this.isImpostor,
    required this.eliminated,
  });

  final String id;
  final String name;
  final int score;
  final int gain;
  final bool isImpostor;
  final bool eliminated;
}
