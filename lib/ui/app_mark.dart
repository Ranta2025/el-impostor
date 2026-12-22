import 'package:flutter/widgets.dart';

/// Which part of the brand mark to paint. The launcher needs its layers
/// apart; everything inside the app uses [full].
enum AppMarkLayer { full, background, foreground, monochrome }

/// The brand mark: a masked suspect hiding behind a card. Coordinates use the
/// 108x108 grid of Android adaptive icons, where launchers show the central
/// 72x72 and may crop it to a circle.
class AppMarkPainter extends CustomPainter {
  const AppMarkPainter({
    this.layer = AppMarkLayer.full,
    this.viewport = visibleArea,
  });

  static const canvasArea = Rect.fromLTWH(0, 0, 108, 108);
  static const visibleArea = Rect.fromLTWH(18, 18, 72, 72);

  static const violet = Color(0xFF7C5CFF);
  static const lime = Color(0xFFC6FF3E);
  static const _body = Color(0xFFFFD84D);
  static const _bodyShade = Color(0xFFCCAD3E);
  static const _ink = Color(0xFF22113D);
  static const _white = Color(0xFFFFFFFF);

  final AppMarkLayer layer;

  /// Region of the 108 grid that fills the painted size.
  final Rect viewport;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.scale(size.width / viewport.width, size.height / viewport.height);
    canvas.translate(-viewport.left, -viewport.top);
    if (layer == AppMarkLayer.full || layer == AppMarkLayer.background) {
      canvas.drawRect(canvasArea, Paint()..color = violet);
    }
    if (layer == AppMarkLayer.monochrome) {
      _paintMonochrome(canvas);
    } else if (layer != AppMarkLayer.background) {
      _paintColour(canvas);
    }
    canvas.restore();
  }

  static const _bodyCenter = Offset(54, 59);
  static const _bodyRadius = 29.6;

  void _paintColour(Canvas canvas) {
    final body = Rect.fromCircle(center: _bodyCenter, radius: _bodyRadius);
    canvas.drawOval(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [_body, _body, _bodyShade],
          stops: [0, .55, 1],
        ).createShader(body),
    );
    canvas.save();
    canvas.translate(40, 39);
    canvas.rotate(-.49);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 13.4, height: 6.6),
      Paint()..color = _white.withValues(alpha: .6),
    );
    canvas.restore();
    _paintMask(canvas, Paint()..color = _ink);
    for (final x in _eyes) {
      _paintEye(canvas, x, Paint()..color = _white, Paint()..color = _ink);
      canvas.drawCircle(
        Offset(x + .4, _eyeY - 1.6),
        1.5,
        Paint()..color = _white,
      );
    }
    _onCard(canvas, () {
      canvas.drawRRect(
        _card.shift(const Offset(0, -2)),
        Paint()..color = _ink.withValues(alpha: .35),
      );
      canvas.drawRRect(_card, Paint()..color = lime);
    });
  }

  /// Themed icons only use alpha, so the mask is a hole in the body and a gap
  /// separates the card.
  void _paintMonochrome(Canvas canvas) {
    final fill = Paint()..color = _white;
    final hole = Paint()..blendMode = BlendMode.clear;
    canvas.saveLayer(canvasArea, Paint());
    canvas.drawCircle(_bodyCenter, _bodyRadius, fill);
    _paintMask(canvas, hole);
    for (final x in _eyes) {
      _paintEye(canvas, x, fill, hole);
    }
    _onCard(canvas, () {
      canvas.drawRRect(_card.shift(const Offset(0, -2.6)), hole);
      canvas.drawRRect(_card, fill);
    });
    canvas.restore();
  }

  static const _eyeY = 56.0;
  static const _eyes = [43.6, 64.4];
  static final _card = RRect.fromLTRBR(
    4,
    74,
    104,
    136,
    const Radius.circular(9),
  );

  static void _onCard(Canvas canvas, VoidCallback paint) {
    canvas.save();
    canvas.translate(54, 80);
    canvas.rotate(-.14);
    canvas.translate(-54, -80);
    paint();
    canvas.restore();
  }

  static void _paintMask(Canvas canvas, Paint paint) {
    canvas.drawRRect(
      RRect.fromLTRBR(28.8, 45.6, 79.2, 66.4, const Radius.circular(10.4)),
      paint,
    );
    canvas.drawPath(
      Path()
        ..addPolygon(const [
          Offset(31, 56),
          Offset(21.4, 49.4),
          Offset(22.9, 62.6),
        ], true)
        ..addPolygon(const [
          Offset(77, 56),
          Offset(86.6, 49.4),
          Offset(85.1, 62.6),
        ], true),
      paint,
    );
  }

  static void _paintEye(Canvas canvas, double x, Paint white, Paint pupil) {
    canvas.drawOval(
      Rect.fromCenter(center: Offset(x, _eyeY), width: 15, height: 13.8),
      white,
    );
    canvas.drawCircle(Offset(x - 1.9, _eyeY + .7), 4.2, pupil);
  }

  @override
  bool shouldRepaint(AppMarkPainter old) =>
      old.layer != layer || old.viewport != viewport;
}

/// The mark as a rounded tile, for headers inside the app.
class AppMark extends StatelessWidget {
  const AppMark({super.key, this.size = 34});

  final double size;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(size * .24),
      child: CustomPaint(
        size: Size.square(size),
        painter: const AppMarkPainter(),
      ),
    ),
  );
}
