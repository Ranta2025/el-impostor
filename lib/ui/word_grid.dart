import 'package:material_ui/material_ui.dart';

import '../theme/palettes.dart';
import 'scope.dart';

/// A 4×4 grid of Camaleón words (S32). The secret word can be highlighted
/// and cells become tappable when [onWordTap] is provided.
class WordGrid extends StatelessWidget {
  const WordGrid({
    super.key,
    required this.words,
    this.highlighted,
    this.onWordTap,
    this.cellHeight = 44,
    this.darkCells = false,
  });

  final List<String> words;
  final String? highlighted;
  final ValueChanged<String>? onWordTap;
  final double cellHeight;

  /// Uses ink cells with bone text, for laying the grid over a bone card.
  final bool darkCells;

  @override
  Widget build(BuildContext context) {
    assert(words.length == 16, 'WordGrid needs 16 words');
    final p = ImpostorScope.of(context).palette;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var row = 0; row < 4; row++)
          Padding(
            padding: EdgeInsets.only(bottom: row == 3 ? 0 : 5),
            child: Row(
              children: [
                for (var col = 0; col < 4; col++) ...[
                  if (col > 0) const SizedBox(width: 5),
                  Expanded(child: _cell(p, words[row * 4 + col])),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _cell(ImpostorPalette p, String word) {
    final isHighlighted = highlighted == word;
    final background = isHighlighted
        ? p.accent
        : (darkCells ? p.cardInk : p.card);
    final foreground = isHighlighted
        ? p.onAccent
        : (darkCells ? p.card : p.cardInk);
    final borderColor = isHighlighted
        ? p.cardInk
        : (darkCells ? p.card : p.cardInk);
    final cell = Container(
      key: ValueKey('word-grid-cell-$word'),
      height: cellHeight,
      padding: const EdgeInsets.symmetric(horizontal: 3),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor, width: 1.5),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          word,
          maxLines: 1,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w900,
            letterSpacing: -0.1,
            color: foreground,
          ),
        ),
      ),
    );
    if (onWordTap == null) return cell;
    return Semantics(
      button: true,
      label: word,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onWordTap!(word),
        child: cell,
      ),
    );
  }
}
