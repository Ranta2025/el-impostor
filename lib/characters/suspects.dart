import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// "Los Sospechosos": six characters built from one recipe (geometric body,
/// vertical gradient, one highlight, little feet, shared face kit). Ported
/// from design/impostor-app/07-personajes.html. Coordinates use a 100x100 box.
enum Suspect {
  bolo('Bolo', Color(0xFFFFD84D), 52, Offset(31, 29)),
  cubi('Cubi', Color(0xFFFF8FB8), 52, Offset(30, 30)),
  gota('Gota', Color(0xFF6FD6FF), 62, Offset(37, 42)),
  tubi('Tubi', Color(0xFF9BE36B), 44, Offset(36, 23)),
  fanti('Fanti', Color(0xFFE2D8FF), 48, Offset(31, 29)),
  michi('Michi', Color(0xFFFFA96B), 58, Offset(31, 40));

  const Suspect(this.displayName, this.color, this.eyeY, this.highlight);

  final String displayName;
  final Color color;
  final double eyeY;
  final Offset highlight;

  bool get hasFeet => this != fanti;
  bool get isNarrow => this == tubi;
}

/// Each expression belongs to one moment of the game (S5).
enum Expression { normal, closed, suspicion, impostor, happy }

class SuspectAvatar extends StatelessWidget {
  const SuspectAvatar({
    super.key,
    required this.suspect,
    this.expression = Expression.normal,
    this.size = 40,
  });

  final Suspect suspect;
  final Expression expression;
  final double size;

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: SuspectPainter(suspect, expression)),
    );
  }
}

const _ink = Color(0xFF22113D);
const _blush = Color(0x80FF5E92);

Color _shade(Color c, double f) {
  int ch(double v) => (v * 255 * f).round().clamp(0, 255);
  return Color.fromARGB(255, ch(c.r), ch(c.g), ch(c.b));
}

class SuspectPainter extends CustomPainter {
  SuspectPainter(this.suspect, this.expression);

  final Suspect suspect;
  final Expression expression;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 100, size.height / 100);
    final c = suspect.color;

    if (suspect.hasFeet) {
      final feet = Paint()..color = _shade(c, .66);
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(37, 94), width: 18, height: 10),
        feet,
      );
      canvas.drawOval(
        Rect.fromCenter(center: const Offset(63, 94), width: 18, height: 10),
        feet,
      );
    }

    final body = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [_shade(c, 1.06), c, _shade(c, .8)],
        stops: const [0, .6, 1],
      ).createShader(const Rect.fromLTRB(0, 8, 100, 98));
    canvas.drawPath(_bodyPath(suspect), body);

    canvas.save();
    canvas.translate(suspect.highlight.dx, suspect.highlight.dy);
    canvas.rotate(-28 * math.pi / 180);
    canvas.drawOval(
      Rect.fromCenter(center: Offset.zero, width: 18, height: 9),
      Paint()..color = const Color(0x80FFFFFF),
    );
    canvas.restore();

    _paintFace(canvas);
    canvas.restore();
  }

  static Path _bodyPath(Suspect s) {
    switch (s) {
      case Suspect.bolo:
        return Path()
          ..addOval(Rect.fromCircle(center: const Offset(50, 54), radius: 40));
      case Suspect.cubi:
        return Path()..addRRect(
          RRect.fromLTRBR(12, 16, 88, 92, const Radius.circular(24)),
        );
      case Suspect.gota:
        return Path()
          ..moveTo(50, 8)
          ..cubicTo(50, 8, 84, 42, 84, 62)
          ..arcToPoint(const Offset(16, 62), radius: const Radius.circular(34))
          ..cubicTo(16, 42, 50, 8, 50, 8)
          ..close();
      case Suspect.tubi:
        return Path()
          ..addRRect(RRect.fromLTRBR(22, 8, 78, 96, const Radius.circular(28)));
      case Suspect.fanti:
        final p = Path()
          ..moveTo(14, 56)
          ..cubicTo(14, 30, 30, 12, 50, 12)
          ..cubicTo(70, 12, 86, 30, 86, 56)
          ..lineTo(86, 90);
        var x = 86.0;
        for (var i = 0; i < 6; i++) {
          x -= 12;
          p.lineTo(x, i.isEven ? 82 : 90);
        }
        return p..close();
      case Suspect.michi:
        return Path()
          ..addPolygon(const [
            Offset(20, 42),
            Offset(23, 8),
            Offset(46, 27),
          ], true)
          ..addPolygon(const [
            Offset(80, 42),
            Offset(54, 27),
            Offset(77, 8),
          ], true)
          ..addOval(Rect.fromCircle(center: const Offset(50, 58), radius: 36));
    }
  }

  void _paintFace(Canvas canvas) {
    final y = suspect.eyeY;
    final narrow = suspect.isNarrow;
    final l = narrow ? 40.0 : 37.0;
    final r = narrow ? 60.0 : 63.0;
    final rx = narrow ? 8.0 : 9.0;
    final ink = Paint()..color = _ink;
    final white = Paint()..color = const Color(0xFFFFFFFF);
    Paint stroke(double w) => Paint()
      ..color = _ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;

    void eye(double x, double px, double py, [double? sx, double? sy]) {
      final w = sx ?? rx;
      final h = sy ?? rx + 1.5;
      canvas.drawOval(
        Rect.fromCenter(center: Offset(x, y), width: w * 2, height: h * 2),
        white,
      );
      canvas.drawCircle(Offset(x + px, y + py), math.min(w, h) * .6, ink);
      canvas.drawCircle(Offset(x + px + 2.2, y + py - 2.2), 1.7, white);
    }

    void blush() {
      final p = Paint()..color = _blush;
      canvas.drawOval(
        Rect.fromCenter(center: Offset(l - 8, y + 13), width: 12, height: 6.8),
        p,
      );
      canvas.drawOval(
        Rect.fromCenter(center: Offset(r + 8, y + 13), width: 12, height: 6.8),
        p,
      );
    }

    void arc(double x, double dy) {
      final sy = y + (dy > 0 ? -1 : 2);
      canvas.drawPath(
        Path()
          ..moveTo(x - 7, sy)
          ..quadraticBezierTo(x, sy + dy, x + 7, sy),
        stroke(3.6),
      );
    }

    switch (expression) {
      case Expression.suspicion:
        eye(l, 3.6, 1.5);
        eye(r, 3.6, 1.5);
        final lid = Paint()..color = suspect.color;
        for (final x in [l, r]) {
          canvas.drawRect(
            Rect.fromLTWH(x - rx - 1.5, y - rx - 4, 2 * rx + 3, rx + 4),
            lid,
          );
          canvas.drawLine(Offset(x - rx, y), Offset(x + rx, y), stroke(3));
        }
        canvas.drawLine(Offset(45, y + 17), Offset(55, y + 15), stroke(3.2));
      case Expression.impostor:
        final w = (r - l) + 2 * rx + 14;
        final x0 = l - rx - 7;
        canvas.drawPath(
          Path()
            ..moveTo(x0 + 2, y - 3)
            ..relativeLineTo(-11, -6)
            ..relativeLineTo(2, 11)
            ..close(),
          ink,
        );
        canvas.drawPath(
          Path()
            ..moveTo(x0 + w - 2, y - 3)
            ..relativeLineTo(11, -6)
            ..relativeLineTo(-2, 11)
            ..close(),
          ink,
        );
        canvas.drawRRect(
          RRect.fromLTRBR(
            x0,
            y - rx - 2,
            x0 + w,
            y + rx + 2,
            Radius.circular(rx + 2),
          ),
          ink,
        );
        eye(l, -2, 1, rx * .78, rx * .66);
        eye(r, -2, 1, rx * .78, rx * .66);
        canvas.drawPath(
          Path()
            ..moveTo(44, y + 17)
            ..quadraticBezierTo(51, y + 21, 56, y + 15),
          stroke(3.2),
        );
      case Expression.happy:
        arc(l, -9);
        arc(r, -9);
        blush();
        canvas.drawPath(
          Path()
            ..moveTo(43, y + 11)
            ..quadraticBezierTo(50, y + 22, 57, y + 11)
            ..close(),
          ink,
        );
        canvas.drawOval(
          Rect.fromCenter(
            center: Offset(50, y + 16.5),
            width: 6.8,
            height: 3.6,
          ),
          Paint()..color = const Color(0xFFFF6F9C),
        );
      case Expression.closed:
        arc(l, 7);
        arc(r, 7);
        blush();
        canvas.drawCircle(Offset(50, y + 15), 2.6, ink);
      case Expression.normal:
        eye(l, 1, 1.5);
        eye(r, 1, 1.5);
        blush();
        canvas.drawPath(
          Path()
            ..moveTo(45, y + 15)
            ..quadraticBezierTo(50, y + 20, 55, y + 15),
          stroke(3.2),
        );
    }
  }

  @override
  bool shouldRepaint(SuspectPainter old) =>
      old.suspect != suspect || old.expression != expression;
}
