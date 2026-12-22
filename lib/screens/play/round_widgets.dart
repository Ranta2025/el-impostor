part of '../play_screen.dart';

class _CountdownRing extends StatelessWidget {
  const _CountdownRing({required this.secondsLeft});

  final int secondsLeft;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final label = '0:${secondsLeft.toString().padLeft(2, '0')}';
    return Center(
      child: Semantics(
        label: 'Quedan $secondsLeft segundos',
        child: SizedBox(
          width: 176,
          height: 176,
          child: CustomPaint(
            painter: _RingPainter(
              fraction: secondsLeft.clamp(0, 30) / 30,
              color: p.accent,
              track: p.foreground.withValues(alpha: 0.16),
              fill: p.background.withValues(alpha: 0.75),
            ),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 40,
                      fontWeight: FontWeight.w900,
                      color: p.foreground,
                    ),
                  ),
                  Text(
                    'de 30 s',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: p.soft,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  _RingPainter({
    required this.fraction,
    required this.color,
    required this.track,
    required this.fill,
  });

  final double fraction;
  final Color color;
  final Color track;
  final Color fill;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2 - 6;
    canvas.drawCircle(center, radius, Paint()..color = fill);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12
      ..strokeCap = StrokeCap.round;
    canvas.drawCircle(center, radius, stroke..color = track);
    if (fraction > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        2 * math.pi * fraction,
        false,
        stroke..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.fraction != fraction || oldDelegate.color != color;
}

class _QueueItem extends StatelessWidget {
  const _QueueItem({
    required this.number,
    required this.player,
    required this.isCurrent,
    required this.isDone,
  });

  final int number;
  final Player player;
  final bool isCurrent;
  final bool isDone;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final indexLabel = number.toString().padLeft(2, '0');
    final row = Row(
      children: [
        SizedBox(
          width: 26,
          child: Text(
            indexLabel,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: isCurrent ? p.cardInk.withValues(alpha: 0.7) : p.soft,
            ),
          ),
        ),
        SuspectAvatar(
          suspect: player.suspect,
          expression: Expression.normal,
          size: 30,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            player.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: isCurrent ? p.cardInk : p.foreground,
            ),
          ),
        ),
        if (isCurrent)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: p.accent,
              borderRadius: BorderRadius.circular(99),
            ),
            child: Text(
              'HABLANDO',
              style: TextStyle(
                fontSize: 9,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.8,
                color: p.onAccent,
              ),
            ),
          )
        else if (isDone)
          Icon(Icons.check, size: 16, color: p.soft),
      ],
    );

    if (isCurrent) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: p.card,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: p.accent, width: 2),
        ),
        child: row,
      );
    }
    return Opacity(
      opacity: isDone ? 0.55 : 1,
      child: GlassPanel(
        borderRadius: 18,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: row,
      ),
    );
  }
}

class _ImpostorBadge extends StatelessWidget {
  const _ImpostorBadge({
    required this.player,
    required this.size,
    this.expression = Expression.impostor,
  });

  final Player player;
  final double size;
  final Expression expression;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: p.card,
        shape: BoxShape.circle,
        border: Border.all(color: p.cardInk, width: 3),
        boxShadow: [hardShadow(p, dy: 5)],
      ),
      child: Center(
        child: SuspectAvatar(
          suspect: player.suspect,
          expression: expression,
          size: size * 0.78,
        ),
      ),
    );
  }
}

class _ChoiceButton extends StatelessWidget {
  const _ChoiceButton({
    required this.label,
    required this.primary,
    required this.onTap,
  });

  final String label;
  final bool primary;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 60,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: primary ? p.accent : p.card,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: p.cardInk, width: 2),
            boxShadow: primary ? [hardShadow(p, dy: 3)] : null,
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Archivo',
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: primary ? p.onAccent : p.cardInk,
            ),
          ),
        ),
      ),
    );
  }
}

/// Scrollable column that stretches to at least the viewport height, so
/// Spacers can spread the content on tall phones and it still scrolls on
/// short ones.
class _FillScroll extends StatelessWidget {
  const _FillScroll({required this.children, required this.padding});

  final List<Widget> children;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, viewport) => SingleChildScrollView(
        padding: padding,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: viewport.maxHeight - padding.vertical,
          ),
          child: IntrinsicHeight(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ),
    );
  }
}
