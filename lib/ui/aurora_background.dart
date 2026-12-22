import 'dart:async';

import 'package:flutter/foundation.dart';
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
    with WidgetsBindingObserver {
  // The drift is about 2 px per second: a few repaints per second are enough,
  // and a timer lets the device idle between them.
  static const _tick = Duration(milliseconds: 100);
  static const _sweepTicks = 140; // 14 s one way.

  final ValueNotifier<double> _progress = ValueNotifier<double>(0);
  Timer? _timer;
  int _ticks = 0;
  bool _animations = false;
  bool _tickers = true;
  bool _visible = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _visible = _isVisible(WidgetsBinding.instance.lifecycleState);
  }

  static bool _isVisible(AppLifecycleState? state) =>
      state == null ||
      state == AppLifecycleState.resumed ||
      state == AppLifecycleState.inactive;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _visible = _isVisible(state);
    _sync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _animations = ImpostorScope.of(context).animations;
    _tickers = TickerMode.valuesOf(context).enabled;
    if (!_animations) {
      _ticks = 0;
      _progress.value = 0;
    }
    _sync();
  }

  void _sync() {
    if (_animations && _tickers && _visible) {
      _timer ??= Timer.periodic(_tick, _onTick);
    } else {
      _timer?.cancel();
      _timer = null;
    }
  }

  void _onTick(Timer _) {
    _ticks = (_ticks + 1) % (_sweepTicks * 2);
    final position = _ticks <= _sweepTicks ? _ticks : _sweepTicks * 2 - _ticks;
    _progress.value = position / _sweepTicks;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _progress.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = ImpostorScope.of(context).palette;
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: RepaintBoundary(
            child: CustomPaint(painter: _PosterPainter(palette, _progress)),
          ),
        ),
        widget.child,
      ],
    );
  }
}

class _PosterPainter extends CustomPainter {
  _PosterPainter(this.palette, this.progress) : super(repaint: progress);

  final ImpostorPalette palette;
  final ValueListenable<double> progress;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = palette.background);

    // Halftone dot grid, drifting one cell across the loop.
    const spacing = 26.0;
    final offset = progress.value * spacing;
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
      oldDelegate.palette.id != palette.id;
}
