import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../content/catalog.dart';
import '../theme/palettes.dart';
import 'scope.dart';

String categoryEmoji(CategoryIcon icon) {
  switch (icon) {
    case CategoryIcon.food:
      return '🍕';
    case CategoryIcon.movie:
      return '🎬';
    case CategoryIcon.football:
      return '⚽';
    case CategoryIcon.place:
      return '📍';
    case CategoryIcon.animal:
      return '🐶';
    case CategoryIcon.game:
      return '🎮';
    case CategoryIcon.star:
      return '⭐';
    case CategoryIcon.party:
      return '🎉';
    case CategoryIcon.job:
      return '💼';
    case CategoryIcon.home:
      return '🏠';
    case CategoryIcon.sport:
      return '🏀';
    case CategoryIcon.music:
      return '🎵';
    case CategoryIcon.vehicle:
      return '🚀';
    case CategoryIcon.school:
      return '🎒';
    case CategoryIcon.hero:
      return '🦸';
    case CategoryIcon.flag:
      return '🌎';
    case CategoryIcon.random:
      return '🎲';
  }
}

TextStyle kickerStyle(ImpostorPalette p, {Color? color}) => TextStyle(
  fontFamily: 'Archivo',
  fontSize: 11,
  fontWeight: FontWeight.w800,
  letterSpacing: 2.0,
  color: color ?? p.soft,
);

TextStyle titleStyle(ImpostorPalette p, {double size = 32, Color? color}) =>
    TextStyle(
      fontFamily: 'Archivo Black',
      fontSize: size,
      fontWeight: FontWeight.w400,
      letterSpacing: size * -0.01,
      height: 0.98,
      color: color ?? p.foreground,
    );

/// Hard offset shadow shared by solid panels and buttons (S17): printed,
/// not blurred glass.
BoxShadow hardShadow(ImpostorPalette p, {double dy = 4}) => BoxShadow(
  color: const Color(0xFF000000).withValues(alpha: p.isLight ? 0.16 : 0.5),
  blurRadius: 0,
  offset: Offset(0, dy),
);

class GlassPanel extends StatelessWidget {
  const GlassPanel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.borderRadius = 24,
    this.onTap,
    this.semanticLabel,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double borderRadius;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final radius = BorderRadius.circular(borderRadius);
    Widget panel = ClipRRect(
      borderRadius: radius,
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: p.glass,
          borderRadius: radius,
          border: Border.all(color: p.edge, width: 1.5),
          boxShadow: [hardShadow(p)],
        ),
        child: child,
      ),
    );
    if (onTap != null) {
      panel = Semantics(
        button: true,
        label: semanticLabel,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: panel,
        ),
      );
    } else if (semanticLabel != null) {
      panel = Semantics(label: semanticLabel, child: panel);
    }
    return panel;
  }
}

/// Playing-card frame (S17): a thick printed border around a flat face.
/// Light faces get an ink border; dark faces (the impostor card) get the
/// theme accent so the edge still reads on the dark ground.
class HoloFrame extends StatelessWidget {
  const HoloFrame({
    super.key,
    required this.child,
    this.borderRadius = 24,
    this.borderWidth = 3,
    this.padding = EdgeInsets.zero,
    this.faceColor,
    this.onTap,
    this.semanticLabel,
  });

  final Widget child;
  final double borderRadius;
  final double borderWidth;
  final EdgeInsetsGeometry padding;
  final Color? faceColor;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final borderColor = faceColor != null ? p.accent : p.cardInk;
    final outerRadius = BorderRadius.circular(borderRadius);
    final innerRadius = BorderRadius.circular(
      math.max(0, borderRadius - borderWidth),
    );
    Widget card = Container(
      padding: EdgeInsets.all(borderWidth),
      decoration: BoxDecoration(
        borderRadius: outerRadius,
        color: borderColor,
        boxShadow: [hardShadow(p, dy: 6)],
      ),
      child: Container(
        padding: padding,
        decoration: BoxDecoration(
          color: faceColor ?? p.card,
          borderRadius: innerRadius,
          border: Border.all(color: borderColor.withValues(alpha: 0.20)),
        ),
        child: child,
      ),
    );
    if (onTap != null) {
      card = Semantics(
        button: true,
        label: semanticLabel,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: card,
        ),
      );
    } else if (semanticLabel != null) {
      card = Semantics(label: semanticLabel, child: card);
    }
    return card;
  }
}

class PillButton extends StatelessWidget {
  const PillButton({
    super.key,
    required this.label,
    this.onPressed,
    this.ghost = false,
    this.expand = false,
    this.height = 56,
    this.semanticLabel,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool ghost;
  final bool expand;
  final double height;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final enabled = onPressed != null;
    final background = ghost ? p.glass : p.accent;
    final foreground = ghost ? p.foreground : p.onAccent;

    final content = Container(
      height: height,
      width: expand ? double.infinity : null,
      padding: const EdgeInsets.symmetric(horizontal: 22),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(18),
        border: ghost
            ? Border.all(color: p.edge, width: 1.5)
            : Border.all(color: p.cardInk, width: 2),
        boxShadow: ghost || !enabled ? null : [hardShadow(p)],
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Flexible(
            child: Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Archivo',
                fontSize: 15,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
                color: foreground,
              ),
            ),
          ),
          if (!ghost) ...[
            const SizedBox(width: 10),
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: foreground,
                shape: BoxShape.circle,
                border: Border.all(color: p.cardInk, width: 1.5),
              ),
              child: Icon(Icons.arrow_forward, size: 17, color: background),
            ),
          ],
        ],
      ),
    );

    return Semantics(
      button: true,
      enabled: enabled,
      label: semanticLabel ?? label,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? onPressed : null,
        child: Opacity(opacity: enabled ? 1 : 0.65, child: content),
      ),
    );
  }
}

class GlassIconButton extends StatelessWidget {
  const GlassIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    this.onTap,
  });

  final Widget icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: p.glass,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: p.edge, width: 1.5),
              boxShadow: [hardShadow(p, dy: 3)],
            ),
            child: Center(child: icon),
          ),
        ),
      ),
    );
  }
}

class ToggleSwitch extends StatelessWidget {
  const ToggleSwitch({
    super.key,
    required this.value,
    this.onChanged,
    this.semanticLabel,
  });

  final bool value;
  final ValueChanged<bool>? onChanged;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final enabled = onChanged != null;
    final track = value ? p.accent : p.foreground.withValues(alpha: 0.22);
    final knob = value ? p.onAccent : p.card;
    final control = SizedBox(
      width: 56,
      height: 44,
      child: Center(
        child: Container(
          width: 50,
          height: 30,
          decoration: BoxDecoration(
            color: track,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: p.cardInk, width: 2),
          ),
          child: Align(
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 3),
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                color: knob,
                borderRadius: BorderRadius.circular(7),
                border: Border.all(color: p.cardInk, width: 1.5),
              ),
            ),
          ),
        ),
      ),
    );
    return Semantics(
      button: true,
      toggled: value,
      enabled: enabled,
      label: semanticLabel,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: enabled ? () => onChanged!(!value) : null,
        child: Opacity(opacity: enabled ? 1 : 0.45, child: control),
      ),
    );
  }
}

/// One tappable row of the settings list (S35): title, optional subtitle and
/// icon, with a trailing chevron or a custom trailing widget. Semantics label
/// is exactly [title].
class SettingsRow extends StatelessWidget {
  const SettingsRow({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.onTap,
    this.trailing,
    this.chevron = true,
    this.toggled,
  });

  final String title;
  final String? subtitle;
  final Widget? icon;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool chevron;
  final bool? toggled;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final content = Container(
      constraints: const BoxConstraints(minHeight: 56),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          if (icon != null) ...[icon!, const SizedBox(width: 10)],
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: p.foreground,
                  ),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: p.dim,
                    ),
                  ),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 8), trailing!],
          if (chevron && onTap != null) ...[
            const SizedBox(width: 6),
            Text(
              '›',
              style: TextStyle(
                fontSize: 22,
                height: 1,
                fontWeight: FontWeight.w700,
                color: p.dim,
              ),
            ),
          ],
        ],
      ),
    );
    return Semantics(
      button: onTap != null,
      toggled: toggled,
      label: title,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ExcludeSemantics(child: content),
      ),
    );
  }
}

class DashedRoundedBorderPainter extends CustomPainter {
  DashedRoundedBorderPainter({
    required this.color,
    this.radius = 16,
    this.strokeWidth = 2,
    this.dash = 6,
    this.gap = 4,
  });

  final Color color;
  final double radius;
  final double strokeWidth;
  final double dash;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)),
      );
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + gap;
      }
    }
  }

  @override
  bool shouldRepaint(DashedRoundedBorderPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.radius != radius ||
      oldDelegate.dash != dash ||
      oldDelegate.gap != gap;
}

class Kicker extends StatelessWidget {
  const Kicker(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Text(text, style: kickerStyle(p, color: color));
  }
}
