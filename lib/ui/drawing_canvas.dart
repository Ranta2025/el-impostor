import 'package:material_ui/material_ui.dart';

import 'scope.dart';
import 'widgets.dart';

/// One player's continuous stroke on the shared Dibujo canvas (S24).
/// [points] are relative to the square canvas side (0..1), so the same
/// drawing renders whole on the large drawing canvas and on the smaller
/// vote and result copies.
class DrawingStroke {
  DrawingStroke({
    required this.player,
    required this.color,
    required List<Offset> points,
  }) : points = List<Offset>.unmodifiable(points);

  final int player;
  final Color color;
  final List<Offset> points;
}

/// Shared drawing surface for Dibujo (S24). It accepts a single pointer
/// stroke while [onStrokeComplete] is set and no pending stroke is waiting;
/// with no callback it is a read-only display for the vote and result screens.
class DrawingCanvas extends StatefulWidget {
  const DrawingCanvas({
    super.key,
    required this.strokes,
    this.pendingStroke,
    this.activeColor,
    this.onStrokeComplete,
    this.aspectRatio = 1,
  });

  /// Width over height. Points are relative to the width on both axes, so a
  /// drawing made on a tall canvas keeps its shape on any copy that uses the
  /// same ratio.
  final double aspectRatio;

  final List<DrawingStroke> strokes;
  final DrawingStroke? pendingStroke;
  final Color? activeColor;
  final ValueChanged<List<Offset>>? onStrokeComplete;

  bool get interactive => onStrokeComplete != null;

  @override
  State<DrawingCanvas> createState() => _DrawingCanvasState();
}

class _DrawingCanvasState extends State<DrawingCanvas> {
  int? _pointer;
  List<Offset> _live = const [];
  double _side = 1;

  Offset _relative(Offset local) => Offset(
    (local.dx / _side).clamp(0.0, 1.0),
    (local.dy / _side).clamp(0.0, 1 / widget.aspectRatio),
  );

  bool get _canStart =>
      widget.interactive && widget.pendingStroke == null && _pointer == null;

  void _down(PointerDownEvent event) {
    if (!_canStart) return;
    setState(() {
      _pointer = event.pointer;
      _live = [_relative(event.localPosition)];
    });
  }

  void _move(PointerMoveEvent event) {
    if (_pointer != event.pointer) return;
    setState(() => _live = [..._live, _relative(event.localPosition)]);
  }

  void _end(PointerEvent event) {
    if (_pointer != event.pointer) return;
    final points = _live;
    setState(() {
      _pointer = null;
      _live = const [];
    });
    if (points.isNotEmpty) widget.onStrokeComplete?.call(points);
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final live = _live.isEmpty
        ? null
        : DrawingStroke(
            player: -1,
            color: widget.activeColor ?? p.accent,
            points: _live,
          );
    final strokes = [
      ...widget.strokes,
      if (widget.pendingStroke != null) widget.pendingStroke!,
      ?live,
    ];

    return Center(
      child: AspectRatio(
        aspectRatio: widget.aspectRatio,
        child: Semantics(
          label: 'Lienzo de dibujo',
          child: HoloFrame(
            borderRadius: 24,
            borderWidth: 3,
            faceColor: p.cardInk,
            padding: EdgeInsets.zero,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(21),
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _down,
                onPointerMove: _move,
                onPointerUp: _end,
                onPointerCancel: _end,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    _side = constraints.maxWidth <= 0
                        ? 1
                        : constraints.maxWidth;
                    return CustomPaint(
                      painter: _DrawingPainter(
                        strokes: strokes,
                        surface: p.cardInk,
                        grid: p.foreground,
                      ),
                      child: const SizedBox.expand(),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DrawingPainter extends CustomPainter {
  _DrawingPainter({
    required this.strokes,
    required this.surface,
    required this.grid,
  });

  final List<DrawingStroke> strokes;
  final Color surface;
  final Color grid;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = surface);
    final side = size.width;
    Offset at(Offset relative) => relative * side;
    final dot = Paint()..color = grid.withValues(alpha: 0.08);
    for (double y = 18; y < size.height; y += 24) {
      for (double x = 18; x < size.width; x += 24) {
        canvas.drawCircle(Offset(x, y), 1.4, dot);
      }
    }
    for (final stroke in strokes) {
      if (stroke.points.length == 1) {
        canvas.drawCircle(
          at(stroke.points.first),
          side * 0.012,
          Paint()..color = stroke.color,
        );
        continue;
      }
      final paint = Paint()
        ..color = stroke.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = (side * 0.02).clamp(2.0, 8.0)
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final start = at(stroke.points.first);
      final path = Path()..moveTo(start.dx, start.dy);
      for (final point in stroke.points.skip(1)) {
        final next = at(point);
        path.lineTo(next.dx, next.dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_DrawingPainter oldDelegate) =>
      oldDelegate.strokes != strokes ||
      oldDelegate.surface != surface ||
      oldDelegate.grid != grid;
}
