import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../characters/suspects.dart';
import 'scope.dart';
import 'widgets.dart';

/// The violet back of a secret card, with its sleeping owner.
class CardCover extends StatelessWidget {
  const CardCover({super.key, required this.suspect});

  final Suspect suspect;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: p.cardInk,
        boxShadow: [hardShadow(p, dy: 8)],
      ),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(21),
          color: p.aurora[0],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Stack(
            children: [
              Positioned(
                right: -46,
                top: -30,
                child: Transform.rotate(
                  angle: -0.6,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < 3; i++)
                        Container(
                          width: 14,
                          height: 190,
                          margin: const EdgeInsets.only(right: 16),
                          color: p.card.withValues(alpha: 0.16),
                        ),
                    ],
                  ),
                ),
              ),
              Center(
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    color: p.card,
                    shape: BoxShape.circle,
                    border: Border.all(color: p.cardInk, width: 3),
                    boxShadow: [hardShadow(p, dy: 4)],
                  ),
                  child: Center(
                    child: SuspectAvatar(
                      suspect: suspect,
                      expression: Expression.closed,
                      size: 94,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A covered card lifted with the finger. [face] is built only while the
/// card is up, so nothing leaks at rest. [onSeen] fires when it was lifted far
/// enough to read it.
class LiftCard extends StatefulWidget {
  const LiftCard({
    super.key,
    required this.suspect,
    required this.face,
    required this.onSeen,
    this.onPressingChanged,
  });

  final Suspect suspect;
  final WidgetBuilder face;
  final VoidCallback onSeen;
  final ValueChanged<bool>? onPressingChanged;

  @override
  State<LiftCard> createState() => _LiftCardState();
}

class _LiftCardState extends State<LiftCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _fall = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 180),
  )..addListener(() => setState(() => _lift = _from * (1 - _fall.value)));
  double _lift = 0;
  double _from = 0;
  double _maxLift = 1;
  bool _pressing = false;
  bool _seen = false;

  void _start(DragStartDetails _) {
    _fall.stop();
    setState(() => _pressing = true);
    widget.onPressingChanged?.call(true);
  }

  void _update(DragUpdateDetails details) {
    if (!_pressing) return;
    setState(() => _lift = (_lift - details.delta.dy).clamp(0.0, _maxLift));
    if (!_seen && _lift >= _maxLift * 0.45) _seen = true;
  }

  void _end([DragEndDetails? _]) {
    if (!_pressing) return;
    setState(() => _pressing = false);
    widget.onPressingChanged?.call(false);
    if (_seen) {
      _seen = false;
      widget.onSeen();
    }
    if (!ImpostorScope.of(context).animations) {
      setState(() => _lift = 0);
      return;
    }
    _from = _lift;
    _fall.forward(from: 0);
  }

  @override
  void dispose() {
    _fall.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final width = math.min(box.maxWidth * 0.86, box.maxHeight * 0.74);
        final height = math.min(box.maxHeight, width / 0.74);
        _maxLift = height * 0.92;
        final progress = (_lift / _maxLift).clamp(0.0, 1.0);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragStart: _start,
          onVerticalDragUpdate: _update,
          onVerticalDragEnd: _end,
          onVerticalDragCancel: _end,
          child: Center(
            child: SizedBox(
              width: width,
              height: height,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  if (_lift > 0) Positioned.fill(child: widget.face(context)),
                  Positioned.fill(
                    child: Transform.translate(
                      offset: Offset(0, -_lift),
                      child: Transform.rotate(
                        angle: -0.12 * progress,
                        alignment: Alignment.bottomLeft,
                        child: CardCover(suspect: widget.suspect),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
