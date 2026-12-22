import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../theme/palettes.dart';
import '../ui/drawing_canvas.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import 'online_common.dart';

List<DrawingStroke> onlineDrawingStrokes(
  ImpostorPalette p,
  List<PublicPlayer> roster,
  List<DrawStroke> strokes,
) => [
  for (final stroke in strokes)
    DrawingStroke(
      player: roster.indexWhere((player) => player.id == stroke.playerId),
      color: onlinePlayerColor(p, roster, stroke.playerId),
      points: [for (final point in stroke.points) Offset(point[0], point[1])],
    ),
];

/// Read-only drawing used on the vote and result screens (S52).
class OnlineDrawingPreview extends StatelessWidget {
  const OnlineDrawingPreview({
    super.key,
    required this.controller,
    required this.strokes,
    this.height = 190,
    this.canvasKey,
  });

  final OnlineController controller;
  final List<DrawStroke> strokes;
  final double height;
  final Key? canvasKey;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return SizedBox(
      height: height,
      child: DrawingCanvas(
        key: canvasKey,
        strokes: onlineDrawingStrokes(p, controller.players, strokes),
      ),
    );
  }
}

class OnlineDrawScreen extends StatefulWidget {
  const OnlineDrawScreen({super.key, required this.controller});

  final OnlineController controller;

  @override
  State<OnlineDrawScreen> createState() => _OnlineDrawScreenState();
}

class _OnlineDrawScreenState extends State<OnlineDrawScreen> {
  List<Offset>? _pending;
  String? _turnKey;

  OnlineController get _controller => widget.controller;

  String _currentTurnKey() =>
      '${_controller.round}:${_controller.phase.wire}:'
      '${_controller.speakerId}:${_controller.lap}';

  @override
  void initState() {
    super.initState();
    _turnKey = _currentTurnKey();
    _controller.addListener(_onControllerChanged);
  }

  @override
  void didUpdateWidget(covariant OnlineDrawScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.controller, widget.controller)) {
      oldWidget.controller.removeListener(_onControllerChanged);
      widget.controller.addListener(_onControllerChanged);
      _turnKey = _currentTurnKey();
      _pending = null;
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    super.dispose();
  }

  void _onControllerChanged() {
    if (!mounted) return;
    final key = _currentTurnKey();
    setState(() {
      if (key != _turnKey) {
        _turnKey = key;
        _pending = null;
      }
    });
  }

  void _confirm() {
    final pending = _pending;
    if (pending == null || pending.isEmpty) return;
    final points = _normalizedPoints(pending);
    _controller.sendDrawStroke(points);
    setState(() => _pending = null);
  }

  List<List<double>> _normalizedPoints(List<Offset> offsets) {
    List<Offset> selected = offsets;
    if (offsets.length > maxOnlineStrokePoints) {
      selected = [];
      for (var i = 0; i < maxOnlineStrokePoints; i++) {
        final index = (i * (offsets.length - 1)) ~/ (maxOnlineStrokePoints - 1);
        selected.add(offsets[index]);
      }
    }
    return [
      for (final point in selected) [_wire(point.dx), _wire(point.dy)],
    ];
  }

  static double _wire(double value) {
    final scale = math.pow(10, onlineStrokeDecimals);
    return (value.clamp(0.0, 1.0) * scale).round() / scale;
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final controller = _controller;
    final orderIds = controller.order.isNotEmpty
        ? controller.order
        : [for (final player in controller.players) player.id];
    final speakerId = controller.speakerId;
    final speakerName = speakerId == null
        ? ''
        : controller.playerName(speakerId);
    final isDrawer = controller.isDrawer;
    final lap = controller.lap ?? 1;
    final lapTotal = controller.lapTotal ?? 2;
    final speakerIndex = speakerId == null ? -1 : orderIds.indexOf(speakerId);
    String? nextName;
    if (speakerIndex >= 0) {
      if (speakerIndex + 1 < orderIds.length) {
        nextName = controller.playerName(orderIds[speakerIndex + 1]);
      } else if (lap < lapTotal && orderIds.isNotEmpty) {
        nextName = controller.playerName(orderIds.first);
      }
    }
    final confirmLabel = nextName == null
        ? 'Ir a votar'
        : 'Listo, sigue $nextName';
    final roster = controller.players;
    final activeColor = onlinePlayerColor(
      p,
      roster,
      speakerId ?? controller.playerId ?? '',
    );
    final strokes = onlineDrawingStrokes(p, roster, controller.strokes);
    final pendingStroke = _pending == null
        ? null
        : DrawingStroke(
            player: roster.indexWhere((player) => player.id == speakerId),
            color: activeColor,
            points: _pending!,
          );
    final hasStroke = _pending != null && _pending!.isNotEmpty;
    final roundLabel = controller.totalRounds > 0
        ? 'RONDA ${controller.round} DE ${controller.totalRounds}'
        : 'RONDA ${controller.round}';

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(roundLabel, style: kickerStyle(p))),
              Text(
                'Dibujo',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: p.soft,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          GlassPanel(
            borderRadius: 22,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                OnlineAvatar(name: speakerName, size: 44),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Vuelta $lap de $lapTotal', style: kickerStyle(p)),
                      const SizedBox(height: 2),
                      Text(
                        'Dibuja: $speakerName',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: titleStyle(p, size: 24),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: DrawingCanvas(
              key: const ValueKey('online-draw-canvas'),
              strokes: strokes,
              pendingStroke: pendingStroke,
              activeColor: activeColor,
              onStrokeComplete: isDrawer
                  ? (points) => setState(() => _pending = points)
                  : null,
            ),
          ),
          const SizedBox(height: 8),
          if (isDrawer)
            Row(
              children: [
                Expanded(
                  child: PillButton(
                    label: 'Borrar trazo',
                    ghost: true,
                    height: 54,
                    onPressed: hasStroke
                        ? () => setState(() => _pending = null)
                        : null,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: PillButton(
                    label: confirmLabel,
                    height: 54,
                    onPressed: hasStroke ? _confirm : null,
                  ),
                ),
              ],
            )
          else
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'Esperando que dibuje $speakerName…',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: p.soft,
                ),
              ),
            ),
          if (controller.isHost) ...[
            const SizedBox(height: 8),
            PillButton(
              label: 'Saltar',
              ghost: true,
              height: 44,
              expand: true,
              onPressed: controller.skipTurn,
            ),
          ],
        ],
      ),
    );
  }
}
