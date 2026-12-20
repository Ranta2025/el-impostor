import 'package:material_ui/material_ui.dart';

import '../online/online_api.dart';
import '../theme/palettes.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';

String onlineRoleLabel(OnlineRole role) =>
    role == OnlineRole.impostor ? 'IMPOSTOR' : 'INOCENTE';

String joinNames(List<String> names) {
  if (names.isEmpty) return '';
  if (names.length == 1) return names.first;
  if (names.length == 2) return '${names[0]} y ${names[1]}';
  return '${names.sublist(0, names.length - 1).join(', ')} y ${names.last}';
}

int sharedRank(int score, Iterable<int> scores) =>
    1 + scores.where((other) => other > score).length;

String pointsLabel(int points) => points == 1 ? '1 punto' : '$points puntos';

class OnlineAvatar extends StatelessWidget {
  const OnlineAvatar({super.key, required this.name, this.size = 42});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final trimmed = name.trim();
    final initial = trimmed.isEmpty
        ? '?'
        : trimmed.characters.first.toUpperCase();
    var hash = 0;
    for (final code in trimmed.codeUnits) {
      hash = (hash * 31 + code) & 0x7fffffff;
    }
    final tone = p.aurora[hash % p.aurora.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tone,
        shape: BoxShape.circle,
        border: Border.all(color: p.cardInk, width: 2),
      ),
      child: Text(
        initial,
        style: TextStyle(
          fontFamily: 'Archivo Black',
          fontSize: size * 0.42,
          color: p.cardInk,
        ),
      ),
    );
  }
}

class OnlineConnectionDot extends StatelessWidget {
  const OnlineConnectionDot({super.key, required this.connected});

  final bool connected;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Semantics(
      container: true,
      label: connected ? 'Conectado' : 'Desconectado',
      child: Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: connected ? p.accent : p.foreground.withValues(alpha: 0.30),
          shape: BoxShape.circle,
          border: Border.all(color: p.cardInk, width: 1.5),
        ),
      ),
    );
  }
}

class OnlineHostCrown extends StatelessWidget {
  const OnlineHostCrown({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'Anfitrión',
      child: const ExcludeSemantics(
        child: Text('👑', style: TextStyle(fontSize: 17)),
      ),
    );
  }
}

class OnlineTag extends StatelessWidget {
  const OnlineTag(this.text, {super.key, this.highlight = false});

  final String text;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: highlight ? p.accent : p.glass,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: highlight ? p.cardInk : p.edge, width: 1.2),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'Archivo',
          fontSize: 10.5,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.4,
          color: highlight ? p.onAccent : p.soft,
        ),
      ),
    );
  }
}

class OnlineSectionHead extends StatelessWidget {
  const OnlineSectionHead({super.key, required this.kicker, this.trailing});

  final String kicker;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Row(
      children: [
        Expanded(child: Text(kicker, style: kickerStyle(p))),
        trailing ?? const SizedBox.shrink(),
      ],
    );
  }
}

class OnlinePosterCard extends StatelessWidget {
  const OnlinePosterCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => GlassPanel(
    borderRadius: 22,
    padding: padding ?? const EdgeInsets.all(14),
    child: child,
  );
}

/// Small reusable row used by the results and final scoreboards.
class OnlineScoreBar extends StatelessWidget {
  const OnlineScoreBar({
    super.key,
    required this.score,
    required this.maxScore,
  });

  final int score;
  final int maxScore;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final ratio = maxScore > 0 ? (score / maxScore).clamp(0.0, 1.0) : 0.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 8,
        color: p.foreground.withValues(alpha: 0.16),
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: ratio,
          child: Container(color: p.accent),
        ),
      ),
    );
  }
}

// Keeps the palette import referenced in case a screen only needs helpers.
typedef OnlinePalette = ImpostorPalette;
