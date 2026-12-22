import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'scope.dart';
import 'widgets.dart';

/// Countdown shown on every vote screen when Contrarreloj is on (S31).
/// Starts at 1:30, highlights the last 10 seconds in the accent colour and
/// ticks a light haptic each second only when animations are allowed.
class VoteCountdown extends StatefulWidget {
  const VoteCountdown({
    super.key,
    this.seconds = 90,
    this.tick = const Duration(seconds: 1),
    required this.onTimeout,
    this.ring = false,
  });

  /// Draws the clock as a large circle that empties as time runs out.
  final bool ring;

  final int seconds;
  final Duration tick;
  final VoidCallback onTimeout;

  @override
  State<VoteCountdown> createState() => _VoteCountdownState();
}

class _VoteCountdownState extends State<VoteCountdown> {
  late int _secondsLeft = widget.seconds;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(widget.tick, _onTick);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _onTick(Timer timer) {
    if (!mounted) {
      timer.cancel();
      return;
    }
    if (_secondsLeft <= 1) {
      timer.cancel();
      _timer = null;
      setState(() => _secondsLeft = 0);
      widget.onTimeout();
      return;
    }
    setState(() => _secondsLeft -= 1);
    if (_secondsLeft <= 10 && ImpostorScope.of(context).animations) {
      unawaited(HapticFeedback.selectionClick());
    }
  }

  String get _label {
    final minutes = _secondsLeft ~/ 60;
    final seconds = _secondsLeft % 60;
    return '$minutes:${seconds.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final lastTen = _secondsLeft <= 10;
    final color = lastTen ? p.accent : p.foreground;
    final digits = Text(
      _label,
      key: const ValueKey('countdown-label'),
      style: TextStyle(
        fontFamily: 'Archivo Black',
        fontSize: 44,
        height: 1,
        fontWeight: FontWeight.w400,
        color: color,
      ),
    );
    if (widget.ring) {
      return Semantics(
        label: 'Quedan $_secondsLeft segundos',
        child: SizedBox.square(
          key: const ValueKey('vote-countdown'),
          dimension: 196,
          child: Stack(
            fit: StackFit.expand,
            children: [
              CircularProgressIndicator(
                value: _secondsLeft / widget.seconds,
                strokeWidth: 12,
                color: p.accent,
                backgroundColor: p.foreground.withValues(alpha: 0.16),
              ),
              Padding(
                padding: const EdgeInsets.all(28),
                child: FittedBox(fit: BoxFit.scaleDown, child: digits),
              ),
            ],
          ),
        ),
      );
    }
    return Semantics(
      label: 'Quedan $_secondsLeft segundos',
      child: Container(
        key: const ValueKey('vote-countdown'),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
          color: p.glass,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: lastTen ? p.accent : p.edge, width: 2),
          boxShadow: [hardShadow(p)],
        ),
        child: digits,
      ),
    );
  }
}
