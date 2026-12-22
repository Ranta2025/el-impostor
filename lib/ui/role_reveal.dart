import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../characters/suspects.dart';
import '../theme/palettes.dart';
import 'scope.dart';
import 'widgets.dart';

/// Which side of the table the revealed player was on.
enum RevealTone { danger, accent }

/// Full-screen reveal of a voted player (S2): a moment of suspense with the
/// silhouette and the name, then the whole screen changes colour, the
/// character jumps and the phone vibrates.
///
/// Nothing about the role is built before the reveal, semantics included.
/// With animations off or reduced motion the final state shows at once,
/// without vibration. A tap skips the suspense. It knows nothing about game
/// state, so offline and online screens share it.
class RoleReveal extends StatefulWidget {
  const RoleReveal({
    super.key,
    required this.suspect,
    required this.name,
    required this.headline,
    required this.tone,
    required this.actionLabel,
    required this.onAction,
    this.expression,
    this.details = const [],
    this.header,
    this.suspense = true,
  });

  static const suspenseDuration = Duration(milliseconds: 1200);

  final Suspect suspect;
  final String name;
  final String headline;
  final RevealTone tone;
  final String actionLabel;
  final VoidCallback? onAction;

  /// Face after the reveal; defaults to the mask for [RevealTone.danger] and
  /// a happy face for [RevealTone.accent].
  final Expression? expression;

  /// Lines under the headline, the first one emphasised.
  final List<String> details;

  /// Optional widget pinned at the top, such as a round counter. It must not
  /// depend on the role.
  final Widget? header;

  /// False shows the final state directly, for a result already revealed.
  final bool suspense;

  @override
  State<RoleReveal> createState() => _RoleRevealState();
}

class _RoleRevealState extends State<RoleReveal> with TickerProviderStateMixin {
  late final AnimationController _suspense = AnimationController(
    vsync: this,
    duration: RoleReveal.suspenseDuration,
  );
  late final AnimationController _jump = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );
  bool _started = false;
  bool _revealed = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    final still =
        !ImpostorScope.of(context).animations ||
        MediaQuery.disableAnimationsOf(context);
    if (still || !widget.suspense) {
      _revealed = true;
      return;
    }
    _suspense.forward().then((_) => _reveal());
  }

  void _reveal() {
    if (!mounted || _revealed) return;
    _suspense.stop();
    setState(() => _revealed = true);
    HapticFeedback.vibrate();
    _jump.forward();
  }

  @override
  void dispose() {
    _suspense.dispose();
    _jump.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final danger = widget.tone == RevealTone.danger;
    final background = _revealed
        ? (danger ? p.danger : p.accent)
        : p.background;
    final foreground = !_revealed
        ? p.foreground
        : danger
        ? _onDanger(p)
        : p.onAccent;
    final size = math.min(220.0, MediaQuery.sizeOf(context).height * 0.27);
    Widget character = SuspectAvatar(
      suspect: widget.suspect,
      expression: _revealed
          ? widget.expression ??
                (danger ? Expression.impostor : Expression.happy)
          : Expression.normal,
      size: size,
    );
    if (!_revealed) {
      character = ColorFiltered(
        colorFilter: ColorFilter.mode(
          p.foreground.withValues(alpha: 0.3),
          BlendMode.srcIn,
        ),
        child: character,
      );
    }

    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        AnimatedBuilder(
          animation: _jump,
          builder: (context, child) {
            final t = _jump.value;
            final hop = math.sin(t * 2 * math.pi).abs() * (1 - t) * 44;
            return Transform.translate(offset: Offset(0, -hop), child: child);
          },
          child: character,
        ),
        const SizedBox(height: 18),
        Text(
          _revealed ? widget.name : '${widget.name}…',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: _revealed ? 20 : 30,
            fontWeight: FontWeight.w900,
            color: foreground,
          ),
        ),
        if (_revealed) ...[
          const SizedBox(height: 10),
          Semantics(
            liveRegion: true,
            child: Text(
              widget.headline,
              textAlign: TextAlign.center,
              style: titleStyle(p, size: 44, color: foreground),
            ),
          ),
          for (var i = 0; i < widget.details.length; i++) ...[
            const SizedBox(height: 10),
            Text(
              widget.details[i],
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: i == 0 ? 19 : 14,
                height: 1.3,
                fontWeight: FontWeight.w800,
                color: foreground,
              ),
            ),
          ],
        ],
      ],
    );

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _revealed ? null : _reveal,
      excludeFromSemantics: true,
      child: ColoredBox(
        key: const ValueKey('role-reveal'),
        color: background,
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ?widget.header,
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: content,
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 56,
                      child: _revealed
                          ? PillButton(
                              label: widget.actionLabel,
                              expand: true,
                              fitLabel: true,
                              color: foreground,
                              onColor: background,
                              onPressed: widget.onAction,
                            )
                          : null,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// White on the danger colour while it reads as large text, else the ink.
  static Color _onDanger(ImpostorPalette p) {
    const white = Color(0xFFFFFFFF);
    return contrastRatio(white, p.danger) >= 3 ? white : p.cardInk;
  }
}
