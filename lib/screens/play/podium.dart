part of '../play_screen.dart';

class _Podium extends StatelessWidget {
  const _Podium({
    required this.players,
    required this.scores,
    required this.winners,
    this.gains = const {},
  });

  final List<Player> players;
  final Map<int, int> scores;
  final Set<int> winners;
  final Map<int, int> gains;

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

    final shown = [
      for (final slot in displayOrder)
        if (slot < top.length) top[slot],
    ];
    Widget tileFor(int slot) {
      final index = top[slot].index;
      final gain = gains[index] ?? (winners.contains(index) ? 1 : 0);
      return _PodiumTile(
        rank: rankOf(top[slot].score),
        player: players[index],
        score: top[slot].score,
        gain: gain,
        palette: p,
      );
    }

    if (shown.length == 1) {
      final only = displayOrder.firstWhere((slot) => slot < top.length);
      return Center(child: SizedBox(width: 150, child: tileFor(only)));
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
    required this.gain,
    required this.palette,
  });

  final int rank;
  final Player player;
  final int score;
  final int gain;
  final ImpostorPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final stepHeight = rank == 1 ? 92.0 : (rank == 2 ? 70.0 : 54.0);
    final avatarSize = rank == 1 ? 68.0 : 54.0;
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
          Text(
            player.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: p.foreground,
            ),
          ),
          SizedBox(
            height: 18,
            child: gain > 0
                ? Text(
                    '+$gain',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: p.accent,
                    ),
                  )
                : null,
          ),
          Container(
            height: stepHeight,
            width: double.infinity,
            decoration: BoxDecoration(
              color: rank == 1 ? p.card : p.glass,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(14),
                bottom: Radius.circular(6),
              ),
              border: Border.all(color: rank == 1 ? p.card : p.edge),
            ),
            child: Center(
              child: Text(
                '$score',
                style: TextStyle(
                  fontSize: 26,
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
