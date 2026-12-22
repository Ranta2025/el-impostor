import 'package:material_ui/material_ui.dart';

import '../characters/suspects.dart';
import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../share/result_image.dart';
import '../share/share_channel.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import 'online/stage.dart';
import 'online_common.dart';

class OnlineFinalScreen extends StatefulWidget {
  const OnlineFinalScreen({super.key, required this.controller});

  final OnlineController controller;

  @override
  State<OnlineFinalScreen> createState() => _OnlineFinalScreenState();
}

class _OnlineFinalScreenState extends State<OnlineFinalScreen> {
  bool _sharing = false;

  OnlineController get controller => widget.controller;

  /// The winners, the last word and who lied; nothing leaves the phone until
  /// the person picks an app.
  ResultImageData _imageData(String headline, List<FinalStanding> winners) {
    final result = controller.result;
    var word = '';
    var wordLabel = 'La palabra era';
    var liars = '';
    if (result != null) {
      if (result.mode == OnlineGameMode.preguntas) {
        wordLabel = 'La pregunta era';
        word = result.citizenQuestion ?? result.word;
      } else if (result.secondWord != null) {
        wordLabel = 'Las palabras eran';
        word = '${result.word} y ${result.secondWord}';
      } else {
        word = result.word;
      }
      final infiltrado = result.infiltradoId;
      final ids = {
        if (infiltrado != null && infiltrado.isNotEmpty)
          infiltrado
        else
          ...result.impostorIds,
        for (final entry in result.roles.entries)
          if (entry.value == OnlineRole.mrWhite) entry.key,
      };
      if (ids.isNotEmpty) {
        final names = [for (final id in ids) controller.playerName(id)];
        liars =
            '${names.length == 1 ? 'Mintió' : 'Mintieron'}: '
            '${joinNames(names)}';
      }
    }
    return ResultImageData(
      headline: headline,
      winners: [
        for (final row in winners)
          (name: row.name, suspect: onlineSuspect(controller.players, row.id)),
      ],
      wordLabel: wordLabel,
      word: word,
      liars: liars,
    );
  }

  Future<void> _share(ResultImageData data) async {
    if (_sharing) return;
    _sharing = true;
    final messenger = ScaffoldMessenger.of(context);
    final shared = await shareResult(data, ImpostorScope.of(context).palette);
    _sharing = false;
    if (!shared && mounted) {
      messenger.showSnackBar(
        const SnackBar(content: Text('No se pudo compartir el resultado.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final finalMessage = controller.finalMessage;
    if (finalMessage == null) {
      return const Center(child: OnlineNote('Cerrando el podio…'));
    }
    final standings = finalMessage.standings;
    final allScores = [for (final row in standings) row.score];
    final maxScore = allScores.isEmpty
        ? 0
        : allScores.reduce((a, b) => a > b ? a : b);
    final winners = [
      for (final row in standings)
        if (row.score == maxScore) row,
    ];
    final winnerNames = [for (final row in winners) row.name];
    final headline = winnerNames.length == 1
        ? '¡Ganó ${winnerNames.single}!'
        : '¡Empate!';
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

    return OnlineStage(
      body: [
        Text(
          'Podio final',
          textAlign: TextAlign.center,
          style: kickerStyle(p, color: p.accent),
        ),
        const SizedBox(height: 4),
        WholeWords(headline, style: titleStyle(p, size: 32)),
        const SizedBox(height: 4),
        OnlineNote(winnerSentence, color: p.foreground),
        const SizedBox(height: 10),
        Semantics(
          label: 'Podio',
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final slot in slots)
                if (slot < top.length)
                  Expanded(
                    child: _PodiumTile(
                      roster: controller.players,
                      row: top[slot],
                      rank: sharedRank(top[slot].score, allScores),
                    ),
                  ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        GlassPanel(
          borderRadius: 22,
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Marcador', style: titleStyle(p, size: 18)),
              const SizedBox(height: 6),
              for (final row in standings)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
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
                      OnlineSuspect(
                        roster: controller.players,
                        playerId: row.id,
                        expression: row.score == maxScore
                            ? Expression.happy
                            : Expression.normal,
                        size: 28,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Wrap(
                          spacing: 5,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              row.name,
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: p.foreground,
                              ),
                            ),
                            if (row.id == controller.playerId)
                              const OnlineTag('vos', highlight: true),
                          ],
                        ),
                      ),
                      Text(
                        '${row.score}',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: p.foreground,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
      actions: [
        PillButton(
          label: 'Compartir resultado',
          ghost: true,
          height: 46,
          expand: true,
          fitLabel: true,
          onPressed: () => _share(_imageData(headline, winners)),
        ),
        const SizedBox(height: 8),
        if (controller.isHost)
          PillButton(
            label: 'Jugar de nuevo',
            expand: true,
            onPressed: controller.playAgain,
          )
        else
          const OnlineNote('Esperando que el anfitrión arranque otra partida…'),
      ],
    );
  }
}

class _PodiumTile extends StatelessWidget {
  const _PodiumTile({
    required this.roster,
    required this.row,
    required this.rank,
  });

  final List<PublicPlayer> roster;
  final FinalStanding row;
  final int rank;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final stepHeight = rank == 1 ? 76.0 : (rank == 2 ? 56.0 : 42.0);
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
                child: Text('👑', style: TextStyle(fontSize: 22)),
              ),
            ),
          OnlineSuspect(
            roster: roster,
            playerId: row.id,
            expression: Expression.happy,
            size: rank == 1 ? 80 : 56,
          ),
          const SizedBox(height: 4),
          WholeWords(
            row.name,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
              color: p.foreground,
            ),
          ),
          const SizedBox(height: 4),
          Container(
            constraints: BoxConstraints(minHeight: stepHeight),
            height: stepHeight,
            width: double.infinity,
            decoration: BoxDecoration(
              color: rank == 1 ? p.accent : p.card,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
                bottom: Radius.circular(6),
              ),
            ),
            child: Center(
              child: Text(
                '${row.score}',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w900,
                  color: rank == 1 ? p.onAccent : p.cardInk,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
