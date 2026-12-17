import 'package:material_ui/material_ui.dart';

import '../theme/palettes.dart';
import 'scope.dart';

/// Aurora glow backdrop painted from the active palette's tokens (S3, S4).
/// Drifting only runs when the animations preference is on (S9).
class AuroraBackground extends StatefulWidget {
  const AuroraBackground({super.key, required this.child});

  final Widget child;

  @override
  State<AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<AuroraBackground>
    with SingleTickerProviderStateMixin {
  AnimationController? _controller;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final animations = ImpostorScope.of(context).animations;
    if (animations) {
      _controller ??= AnimationController(
        vsync: this,
        duration: const Duration(seconds: 14),
      );
      if (!_controller!.isAnimating) _controller!.repeat(reverse: true);
    } else {
      _controller?.stop();
      _controller?.value = 0;
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = ImpostorScope.of(context).palette;
    final controller = _controller;
    if (controller == null) {
      return _AuroraStack(palette: palette, progress: 0, child: widget.child);
    }
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => _AuroraStack(
        palette: palette,
        progress: controller.value,
        child: widget.child,
      ),
    );
  }
}

class _AuroraStack extends StatelessWidget {
  const _AuroraStack({
    required this.palette,
    required this.progress,
    required this.child,
  });

  final ImpostorPalette palette;
  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(painter: _AuroraPainter(palette, progress)),
          ),
        ),
        child,
      ],
    );
  }
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter(this.palette, this.progress);

  final ImpostorPalette palette;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = palette.background);

    final maxSide = size.width > size.height ? size.width : size.height;
    final lightScale = palette.isLight ? 0.45 : 1.0;
    final glows = <(Offset, double, Color, double, double)>[
      (const Offset(0.06, 0.04), 0.62, palette.aurora[1], 0.55, 0.03),
      (const Offset(0.96, 0.22), 0.72, palette.aurora[3], 0.42, -0.04),
      (const Offset(0.20, 0.55), 0.80, palette.aurora[0], 0.60, 0.05),
      (const Offset(0.92, 0.78), 0.70, palette.aurora[2], 0.38, -0.03),
      (const Offset(0.10, 0.98), 0.70, palette.aurora[1], 0.40, 0.04),
    ];

    for (final (anchor, extent, color, alpha, drift) in glows) {
      final center = Offset(
        (anchor.dx + drift * progress) * size.width,
        (anchor.dy + drift * 0.5 * progress) * size.height,
      );
      final radius = maxSide * extent;
      final effectiveAlpha = (alpha * lightScale).clamp(0.0, 1.0);
      final shader = RadialGradient(
        colors: [
          color.withValues(alpha: effectiveAlpha),
          color.withValues(alpha: 0),
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius));
      canvas.drawCircle(center, radius, Paint()..shader = shader);
    }
  }

  @override
  bool shouldRepaint(_AuroraPainter oldDelegate) =>
      oldDelegate.palette.id != palette.id || oldDelegate.progress != progress;
}
