import 'package:material_ui/material_ui.dart';

import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import '../ui/word_grid.dart';
import 'online_common.dart';
import 'online_draw_screen.dart';

class OnlineResultScreen extends StatelessWidget {
  const OnlineResultScreen({super.key, required this.controller});

  final OnlineController controller;

  String _headline(ResultMessage result) {
    if (result.mode == OnlineGameMode.infiltrado) {
      if (result.outcome == 'caught') return '¡ATRAPARON AL INFILTRADO!';
      if (result.outcome == 'escaped') return '¡GANÓ EL INFILTRADO!';
      if (result.outcome == 'timeout') return '¡NADIE LA ADIVINÓ!';
    }
    if (result.timedOut) return '¡SE ACABÓ EL TIEMPO!';
    if (result.mrWhiteWon) return '¡MR. WHITE LA ADIVINÓ!';
    if (result.bufonWon) return '¡ERA EL BUFÓN!';
    if (result.citizensWin) return '¡LO ATRAPARON!';
    if (result.escapeGuessed) return '¡ADIVINÓ LA PALABRA!';
    if (result.impostorIds.length > 1) return '¡SE ESCAPARON!';
    return '¡SE ESCAPÓ!';
  }

  OnlineRole _roleFor(ResultMessage result, String id) {
    final known = result.roles[id];
    if (known != null) return known;
    for (final entry in result.eliminated) {
      if (entry.id == id) return entry.role;
    }
    if (id == result.accusedId && result.accusedRole != null) {
      return result.accusedRole!;
    }
    if (result.impostorIds.contains(id)) return OnlineRole.impostor;
    return OnlineRole.citizen;
  }

  String? _playerWithRole(ResultMessage result, OnlineRole role) {
    for (final entry in result.roles.entries) {
      if (entry.value == role) return entry.key;
    }
    if (result.accusedRole == role && result.accusedId.isNotEmpty) {
      return result.accusedId;
    }
    for (final entry in result.eliminated) {
      if (entry.role == role) return entry.id;
    }
    return null;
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
            role: _roleFor(result, player.id),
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
            role: _roleFor(result, id),
            eliminated: result.eliminated.any((entry) => entry.id == id),
          ),
        );
      }
    }
    final mrWhiteId = _playerWithRole(result, OnlineRole.mrWhite);
    final bufonId = _playerWithRole(result, OnlineRole.bufon);
    final isInfiltrado = result.mode == OnlineGameMode.infiltrado;
    final isPreguntas = result.mode == OnlineGameMode.preguntas;
    var infiltradoId = result.infiltradoId;
    if (infiltradoId == null || infiltradoId.isEmpty) {
      for (final entry in result.roles.entries) {
        if (entry.value == OnlineRole.infiltrado) {
          infiltradoId = entry.key;
          break;
        }
      }
    }
    final infiltradoSentence =
        isInfiltrado && infiltradoId != null && infiltradoId.isNotEmpty
        ? 'El infiltrado era ${controller.playerName(infiltradoId)}'
        : '';
    final soloWinnerId = result.mrWhiteWon
        ? mrWhiteId
        : result.bufonWon
        ? bufonId
        : null;
    String? soloSentence;
    if (soloWinnerId != null) {
      final soloName = controller.playerName(soloWinnerId);
      final soloGain = result.gains[soloWinnerId] ?? 0;
      soloSentence = result.mrWhiteWon
          ? '$soloName adivinó la palabra y ganó solo con $soloGain puntos.'
          : '$soloName era el Bufón y ganó solo con $soloGain puntos.';
    }
    final primarySentence = isInfiltrado
        ? infiltradoSentence
        : (soloSentence ??
              (result.mrWhiteWon || result.bufonWon
                  ? ''
                  : impostorSentence));
    final isDosPalabras = result.mode == OnlineGameMode.dosPalabras;
    final isDibujo = result.mode == OnlineGameMode.dibujo;
    final showAccused =
        !result.timedOut &&
        result.accusedId.isNotEmpty &&
        result.accusedRole != null;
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
          if (primarySentence.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              primarySentence,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: p.accent,
              ),
            ),
          ],
          if (showAccused) ...[
            const SizedBox(height: 4),
            Text(
              'Acusaron a $accusedName (${onlineRoleLabel(result.accusedRole!)})',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: p.soft,
              ),
            ),
          ],
          const SizedBox(height: 12),
          GlassPanel(
            borderRadius: 22,
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Text(
                  isPreguntas
                      ? 'LA PREGUNTA ERA'
                      : isDosPalabras
                      ? 'LAS PALABRAS ERAN'
                      : 'LA PALABRA ERA',
                  style: kickerStyle(p, color: p.accent),
                ),
                const SizedBox(height: 4),
                if (isDosPalabras)
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Text(
                        result.word,
                        textAlign: TextAlign.center,
                        style: titleStyle(p, size: 28),
                      ),
                      if (result.secondWord != null)
                        Text(
                          result.secondWord!,
                          textAlign: TextAlign.center,
                          style: titleStyle(p, size: 28),
                        ),
                    ],
                  )
                else
                  Text(
                    isPreguntas
                        ? (result.citizenQuestion ?? result.word)
                        : result.word,
                    textAlign: TextAlign.center,
                    style: titleStyle(p, size: isPreguntas ? 24 : 30),
                  ),
                if (result.mode == OnlineGameMode.camaleon &&
                    result.grid != null &&
                    result.grid!.length == onlineCamaleonGridSize) ...[
                  const SizedBox(height: 10),
                  WordGrid(
                    key: const ValueKey('online-result-grid'),
                    words: result.grid!,
                    highlighted: result.word,
                    cellHeight: 34,
                  ),
                ],
                if (isDibujo) ...[
                  const SizedBox(height: 10),
                  OnlineDrawingPreview(
                    controller: controller,
                    strokes: result.strokes ?? controller.strokes,
                    height: 200,
                    canvasKey: const ValueKey('online-result-drawing'),
                  ),
                ],
                if (result.category.trim().isNotEmpty) ...[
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
                          onlineRoleLabel(row.role),
                          highlight: row.role != OnlineRole.citizen,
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
    required this.role,
    required this.eliminated,
  });

  final String id;
  final String name;
  final int score;
  final int gain;
  final OnlineRole role;
  final bool eliminated;
}
