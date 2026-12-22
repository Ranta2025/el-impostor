import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../online/online_api.dart';
import '../theme/palettes.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';

String onlineRoleLabel(OnlineRole role) => switch (role) {
  OnlineRole.impostor => 'IMPOSTOR',
  OnlineRole.citizen => 'INOCENTE',
  OnlineRole.mrWhite => 'MR. WHITE',
  OnlineRole.bufon => 'BUFÓN',
  OnlineRole.maestro => 'MAESTRO',
  OnlineRole.infiltrado => 'INFILTRADO',
  OnlineRole.bystander => 'INOCENTE',
};

String joinNames(List<String> names) {
  if (names.isEmpty) return '';
  if (names.length == 1) return names.first;
  if (names.length == 2) return '${names[0]} y ${names[1]}';
  return '${names.sublist(0, names.length - 1).join(', ')} y ${names.last}';
}

int sharedRank(int score, Iterable<int> scores) =>
    1 + scores.where((other) => other > score).length;

String pointsLabel(int points) => points == 1 ? '1 punto' : '$points puntos';

/// Deterministic drawing colour from the online roster order and palette (S52).
Color onlinePlayerColor(
  ImpostorPalette p,
  List<PublicPlayer> roster,
  String playerId,
) {
  final index = roster.indexWhere((player) => player.id == playerId);
  if (index >= 0) return p.aurora[index % p.aurora.length];
  var hash = 0;
  for (final code in playerId.codeUnits) {
    hash = (hash * 31 + code) & 0x7fffffff;
  }
  return p.aurora[hash % p.aurora.length];
}

class OnlineAvatar extends StatelessWidget {
  const OnlineAvatar({super.key, required this.name, this.size = 42});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final trimmed = name.trim();
    final initial = trimmed.isEmpty
        ? '?'
        : trimmed.characters.first.toUpperCase();
    var hash = 0;
    for (final code in trimmed.codeUnits) {
      hash = (hash * 31 + code) & 0x7fffffff;
    }
    final tone = p.aurora[hash % p.aurora.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tone,
        shape: BoxShape.circle,
        border: Border.all(color: p.cardInk, width: 2),
      ),
      child: Text(
        initial,
        style: TextStyle(
          fontFamily: 'Archivo Black',
          fontSize: size * 0.42,
          color: p.cardInk,
        ),
      ),
    );
  }
}

class OnlineConnectionDot extends StatelessWidget {
  const OnlineConnectionDot({super.key, required this.connected});

  final bool connected;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Semantics(
      container: true,
      label: connected ? 'Conectado' : 'Desconectado',
      child: Container(
        width: 12,
        height: 12,
        decoration: BoxDecoration(
          color: connected ? p.accent : p.foreground.withValues(alpha: 0.30),
          shape: BoxShape.circle,
          border: Border.all(color: p.cardInk, width: 1.5),
        ),
      ),
    );
  }
}

class OnlineHostCrown extends StatelessWidget {
  const OnlineHostCrown({super.key});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      container: true,
      label: 'Anfitrión',
      child: const ExcludeSemantics(
        child: Text('👑', style: TextStyle(fontSize: 17)),
      ),
    );
  }
}

class OnlineTag extends StatelessWidget {
  const OnlineTag(this.text, {super.key, this.highlight = false});

  final String text;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: highlight ? p.accent : p.glass,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: highlight ? p.cardInk : p.edge, width: 1.2),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontFamily: 'Archivo',
          fontSize: 10.5,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.4,
          color: highlight ? p.onAccent : p.soft,
        ),
      ),
    );
  }
}

class OnlineSectionHead extends StatelessWidget {
  const OnlineSectionHead({super.key, required this.kicker, this.trailing});

  final String kicker;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Row(
      children: [
        Expanded(child: Text(kicker, style: kickerStyle(p))),
        trailing ?? const SizedBox.shrink(),
      ],
    );
  }
}

class OnlinePosterCard extends StatelessWidget {
  const OnlinePosterCard({super.key, required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) => GlassPanel(
    borderRadius: 22,
    padding: padding ?? const EdgeInsets.all(14),
    child: child,
  );
}

/// Small reusable row used by the results and final scoreboards.
class OnlineScoreBar extends StatelessWidget {
  const OnlineScoreBar({
    super.key,
    required this.score,
    required this.maxScore,
  });

  final int score;
  final int maxScore;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final ratio = maxScore > 0 ? (score / maxScore).clamp(0.0, 1.0) : 0.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 8,
        color: p.foreground.withValues(alpha: 0.16),
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: ratio,
          child: Container(color: p.accent),
        ),
      ),
    );
  }
}

// Keeps the palette import referenced in case a screen only needs helpers.
typedef OnlinePalette = ImpostorPalette;

/// Server-authoritative Contrarreloj countdown for the online vote screen
/// (S47). Remaining seconds are always `voteDeadline - now`.
class OnlineVoteCountdown extends StatefulWidget {
  const OnlineVoteCountdown({
    super.key,
    required this.deadlineMs,
    required this.onExpired,
    this.nowMs,
    this.containerKey = const ValueKey('online-vote-countdown'),
    this.labelKey = const ValueKey('online-countdown-label'),
  });

  final int deadlineMs;
  final VoidCallback onExpired;
  final int Function()? nowMs;
  final Key containerKey;
  final Key labelKey;

  @override
  State<OnlineVoteCountdown> createState() => _OnlineVoteCountdownState();
}

class _OnlineVoteCountdownState extends State<OnlineVoteCountdown> {
  late int _secondsLeft = _remaining();
  Timer? _timer;
  bool _expiredNotified = false;

  int _now() => widget.nowMs?.call() ?? DateTime.now().millisecondsSinceEpoch;

  int _remaining() {
    final diff = widget.deadlineMs - _now();
    if (diff <= 0) return 0;
    return (diff / 1000).ceil();
  }

  @override
  void initState() {
    super.initState();
    if (_secondsLeft <= 0) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _notifyExpired());
    } else {
      _timer = Timer.periodic(const Duration(seconds: 1), _onTick);
    }
  }

  @override
  void didUpdateWidget(covariant OnlineVoteCountdown oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.deadlineMs != widget.deadlineMs) {
      _timer?.cancel();
      _timer = null;
      _expiredNotified = false;
      _secondsLeft = _remaining();
      if (_secondsLeft <= 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) => _notifyExpired());
      } else {
        _timer = Timer.periodic(const Duration(seconds: 1), _onTick);
      }
    }
  }

  void _onTick(Timer timer) {
    if (!mounted) {
      timer.cancel();
      return;
    }
    final remaining = _remaining();
    if (remaining <= 0) {
      timer.cancel();
      _timer = null;
      setState(() => _secondsLeft = 0);
      _notifyExpired();
      return;
    }
    setState(() => _secondsLeft = remaining);
  }

  void _notifyExpired() {
    if (_expiredNotified || !mounted) return;
    _expiredNotified = true;
    widget.onExpired();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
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
    return Semantics(
      label: 'Quedan $_secondsLeft segundos',
      child: Container(
        key: widget.containerKey,
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
        decoration: BoxDecoration(
          color: p.glass,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: lastTen ? p.accent : p.edge, width: 2),
          boxShadow: [hardShadow(p)],
        ),
        child: Text(
          _label,
          key: widget.labelKey,
          style: TextStyle(
            fontFamily: 'Archivo Black',
            fontSize: 44,
            height: 1,
            fontWeight: FontWeight.w400,
            color: color,
          ),
        ),
      ),
    );
  }
}

/// Yes/no dialog for actions that cannot be undone; true when confirmed.
Future<bool> showOnlineConfirm(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => Dialog(
      backgroundColor: Colors.transparent,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Builder(
          builder: (context) {
            final p = ImpostorScope.of(context).palette;
            return GlassPanel(
              borderRadius: 24,
              padding: const EdgeInsets.all(18),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(title, style: titleStyle(p, size: 24)),
                  const SizedBox(height: 8),
                  Text(
                    message,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                      color: p.soft,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: PillButton(
                          label: 'Cancelar',
                          ghost: true,
                          height: 46,
                          expand: true,
                          onPressed: () =>
                              Navigator.of(dialogContext).pop(false),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: PillButton(
                          label: confirmLabel,
                          height: 46,
                          expand: true,
                          onPressed: () =>
                              Navigator.of(dialogContext).pop(true),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ),
    ),
  );
  return confirmed ?? false;
}
