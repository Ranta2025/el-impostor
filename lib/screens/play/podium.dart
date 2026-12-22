part of '../play_screen.dart';

/// Every player's points on the round result, leaders crowned (S11).
class _ScoreList extends StatelessWidget {
  const _ScoreList({
    required this.players,
    required this.scores,
    required this.gains,
  });

  final List<Player> players;
  final Map<int, int> scores;
  final Map<int, int> gains;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final order = [for (var i = 0; i < players.length; i++) i]
      ..sort((a, b) {
        final byScore = scores[b]!.compareTo(scores[a]!);
        return byScore != 0 ? byScore : a.compareTo(b);
      });
    final top = scores[order.first]!;

    Widget column(Widget child) => ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 52),
      child: Align(
        alignment: Alignment.centerRight,
        widthFactor: 1,
        child: child,
      ),
    );
    final heading = kickerStyle(p).copyWith(fontSize: 9.5, letterSpacing: 1);

    return GlassPanel(
      borderRadius: 18,
      padding: const EdgeInsets.fromLTRB(12, 8, 14, 8),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(child: Text('PUNTOS', style: heading)),
              column(Text('RONDA', style: heading)),
              column(Text('TOTAL', style: heading)),
            ],
          ),
          for (final i in order)
            Padding(
              key: ValueKey('score-row-$i'),
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                children: [
                  SuspectAvatar(
                    suspect: players[i].suspect,
                    expression: (gains[i] ?? 0) > 0
                        ? Expression.happy
                        : Expression.normal,
                    size: 28,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      players[i].name,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: p.foreground,
                      ),
                    ),
                  ),
                  if (top > 0 && scores[i] == top)
                    const Text('👑', style: TextStyle(fontSize: 14)),
                  column(
                    Text(
                      (gains[i] ?? 0) > 0 ? '+${gains[i]}' : '0',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w900,
                        color: (gains[i] ?? 0) > 0 ? p.accent : p.dim,
                      ),
                    ),
                  ),
                  column(
                    Text(
                      '${scores[i]}',
                      style: TextStyle(
                        fontSize: 16,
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
    );
  }
}

/// Every winner side by side, for ties too wide for a podium.
class _WinnersWall extends StatelessWidget {
  const _WinnersWall({required this.winners});

  final List<Player> winners;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 10,
      runSpacing: 10,
      children: [
        for (final winner in winners)
          SizedBox(
            width: 76,
            child: Column(
              children: [
                SuspectAvatar(
                  suspect: winner.suspect,
                  expression: Expression.happy,
                  size: 54,
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    winner.name,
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
    );
  }
}

/// The top three of the match; the winner stands taller and in the accent.
class _Podium extends StatelessWidget {
  const _Podium({required this.players, required this.scores});

  final List<Player> players;
  final Map<int, int> scores;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final entries =
        [
          for (var i = 0; i < players.length; i++)
            (index: i, score: scores[i] ?? 0),
        ]..sort((a, b) {
          final byScore = b.score.compareTo(a.score);
          return byScore != 0 ? byScore : a.index.compareTo(b.index);
        });
    // Only players who scored go on the podium; tied scores share a rank
    // (competition ranking), so every leader gets the crown.
    final top = entries.where((e) => e.score > 0).take(3).toList();
    int rankOf(int score) => 1 + entries.where((e) => e.score > score).length;
    const displayOrder = [1, 0, 2];

    Widget tileFor(int slot) => _PodiumTile(
      rank: rankOf(top[slot].score),
      player: players[top[slot].index],
      score: top[slot].score,
      palette: p,
    );

    if (top.length == 1) {
      return Center(child: SizedBox(width: 160, child: tileFor(0)));
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        for (final slot in displayOrder)
          if (slot < top.length) Expanded(child: tileFor(slot)),
      ],
    );
  }
}

class _PodiumTile extends StatelessWidget {
  const _PodiumTile({
    required this.rank,
    required this.player,
    required this.score,
    required this.palette,
  });

  final int rank;
  final Player player;
  final int score;
  final ImpostorPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final stepHeight = rank == 1 ? 92.0 : (rank == 2 ? 70.0 : 54.0);
    final avatarSize = rank == 1 ? 86.0 : 54.0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 3),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (rank == 1)
            const Text('👑', style: TextStyle(fontSize: 24))
          else
            const SizedBox(height: 30),
          SuspectAvatar(
            suspect: player.suspect,
            expression: Expression.happy,
            size: avatarSize,
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              player.name,
              maxLines: 1,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w900,
                color: p.foreground,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Container(
            height: stepHeight,
            width: double.infinity,
            decoration: BoxDecoration(
              color: rank == 1 ? p.accent : p.card,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
                bottom: Radius.circular(6),
              ),
              border: Border.all(color: p.cardInk, width: 2),
            ),
            child: Center(
              child: Text(
                '$score',
                style: TextStyle(
                  fontSize: 26,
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

class _ConfettiOverlay extends StatefulWidget {
  const _ConfettiOverlay({required this.palette});

  final ImpostorPalette palette;

  @override
  State<_ConfettiOverlay> createState() => _ConfettiOverlayState();
}

class _ConfettiOverlayState extends State<_ConfettiOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) => CustomPaint(
        painter: _ConfettiPainter(widget.palette, _controller.value),
      ),
    );
  }
}

class _ConfettiPainter extends CustomPainter {
  _ConfettiPainter(this.palette, this.progress);

  final ImpostorPalette palette;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final colors = [...palette.aurora, palette.accent, palette.card];
    for (var i = 0; i < 14; i++) {
      final x = ((i * 0.073 + (i % 3) * 0.031) % 1.0) * size.width;
      final phase = (i * 0.137) % 1.0;
      final t = (progress + phase) % 1.0;
      final y = -20 + t * 360;
      final alpha = (1 - t).clamp(0.0, 1.0);
      final paint = Paint()
        ..color = colors[i % colors.length].withValues(alpha: alpha * 0.9);
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(t * 8 + i);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(-4, -7, 8, 14),
          const Radius.circular(3),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.palette.id != palette.id;
}
