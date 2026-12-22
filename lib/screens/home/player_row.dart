import 'package:material_ui/material_ui.dart';

import '../../characters/suspects.dart';
import '../../game/game.dart';
import '../../ui/scope.dart';
import '../../ui/widgets.dart';

/// The saved table as a row of characters; tapping one edits it.
class PlayerRow extends StatelessWidget {
  const PlayerRow({super.key, required this.players, required this.onTap});

  final List<Player> players;
  final ValueChanged<int> onTap;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return LayoutBuilder(
      builder: (context, box) {
        // Up to four fill the row; more scroll, with the next one peeking.
        final perRow = players.length.clamp(1, 4);
        final width = players.length > 4
            ? box.maxWidth / 4.4
            : box.maxWidth / perRow;
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < players.length; i++)
                Semantics(
                  button: true,
                  label: 'Editar ${players[i].name}',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => onTap(i),
                    child: SizedBox(
                      width: width,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 3),
                        child: Column(
                          children: [
                            SuspectAvatar(
                              suspect: players[i].suspect,
                              size: 56,
                            ),
                            const SizedBox(height: 4),
                            // Names wrap between words and are never cut.
                            WholeWords(
                              players[i].name,
                              style: TextStyle(
                                fontSize: 13,
                                height: 1.1,
                                fontWeight: FontWeight.w800,
                                color: p.foreground,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

/// Title of the players block.
class PlayersTitle extends StatelessWidget {
  const PlayersTitle({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.end,
      spacing: 8,
      runSpacing: 4,
      children: [
        Text('¿Quiénes juegan?', style: titleStyle(p, size: 26)),
        Text('JUGADORES · $count', style: kickerStyle(p)),
      ],
    );
  }
}
