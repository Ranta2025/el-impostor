import 'package:material_ui/material_ui.dart';

import '../theme/palettes.dart';
import 'scope.dart';

/// Nocturne poster backdrop (S17): flat ink ground, a halftone dot grid and
/// two printed corner marks. The dot grid drifts only when the animations
/// preference is on (S9). The class name is kept from the aurora version.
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
      return _PosterStack(palette: palette, progress: 0, child: widget.child);
    }
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => _PosterStack(
        palette: palette,
        progress: controller.value,
        child: widget.child,
      ),
    );
  }
}

class _PosterStack extends StatelessWidget {
  const _PosterStack({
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
            child: CustomPaint(painter: _PosterPainter(palette, progress)),
          ),
        ),
        child,
      ],
    );
  }
}

class _PosterPainter extends CustomPainter {
  _PosterPainter(this.palette, this.progress);

  final ImpostorPalette palette;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = palette.background);

    // Halftone dot grid, drifting one cell across the loop.
    const spacing = 26.0;
    final offset = progress * spacing;
    final dotPaint = Paint()
      ..color = palette.foreground.withValues(
        alpha: palette.isLight ? 0.10 : 0.07,
      );
    for (var y = -spacing + offset; y < size.height + spacing; y += spacing) {
      for (var x = -spacing + offset; x < size.width + spacing; x += spacing) {
        canvas.drawCircle(Offset(x, y), 1.6, dotPaint);
      }
    }

    // Printed hazard stripes in the top-right corner.
    canvas.save();
    canvas.translate(size.width - 8, -14);
    canvas.rotate(-0.62);
    final stripePaint = Paint()
      ..color = palette.aurora[0].withValues(
        alpha: palette.isLight ? 0.30 : 0.22,
      );
    for (var i = 0; i < 5; i++) {
      canvas.drawRect(Rect.fromLTWH(i * 46.0, 0, 22, 170), stripePaint);
    }
    canvas.restore();

    // Outlined ring bottom-left, like a sticker half off the poster.
    final ringCenter = Offset(26, size.height - 30);
    canvas.drawCircle(
      ringCenter,
      86,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = palette.aurora[2].withValues(
          alpha: palette.isLight ? 0.35 : 0.22,
        ),
    );
    canvas.drawCircle(
      ringCenter,
      5,
      Paint()..color = palette.accent.withValues(alpha: 0.55),
    );
  }

  @override
  bool shouldRepaint(_PosterPainter oldDelegate) =>
      oldDelegate.palette.id != palette.id || oldDelegate.progress != progress;
}
