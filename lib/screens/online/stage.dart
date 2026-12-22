import 'package:material_ui/material_ui.dart';

import '../../characters/online_suspects.dart';
import '../../characters/suspects.dart';
import '../../online/online_api.dart';
import '../../ui/scope.dart';
import '../../ui/widgets.dart';

Suspect onlineSuspect(List<PublicPlayer> roster, String playerId) =>
    suspectFor(playerId, roster.indexWhere((player) => player.id == playerId));

/// The character of an online player, the same on every phone (S1).
class OnlineSuspect extends StatelessWidget {
  const OnlineSuspect({
    super.key,
    required this.roster,
    required this.playerId,
    this.size = 40,
    this.expression = Expression.normal,
  });

  final List<PublicPlayer> roster;
  final String playerId;
  final double size;
  final Expression expression;

  @override
  Widget build(BuildContext context) => SuspectAvatar(
    suspect: onlineSuspect(roster, playerId),
    expression: expression,
    size: size,
  );
}

/// A game phase: [body] scrolls while [actions] stay pinned at the bottom,
/// above the keyboard (S3).
class OnlineStage extends StatelessWidget {
  const OnlineStage({
    super.key,
    required this.body,
    this.actions = const [],
    this.center = false,
  });

  final List<Widget> body;
  final List<Widget> actions;

  /// Centres a short body in the free space.
  final bool center;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, stage) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, view) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: (view.maxHeight - 14).clamp(0, double.infinity),
                ),
                child: Column(
                  mainAxisAlignment: center
                      ? MainAxisAlignment.center
                      : MainAxisAlignment.start,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: body,
                ),
              ),
            ),
          ),
        ),
        if (actions.isNotEmpty)
          ConstrainedBox(
            constraints: BoxConstraints(maxHeight: stage.maxHeight * 0.8),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: actions,
              ),
            ),
          ),
      ],
    ),
  );
}

/// The quiet secondary action under the main one.
class OnlineSkipButton extends StatelessWidget {
  const OnlineSkipButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: PillButton(
      label: 'Saltar',
      ghost: true,
      height: 40,
      expand: true,
      onPressed: onPressed,
    ),
  );
}

/// A short centred line: waiting messages and hints.
class OnlineNote extends StatelessWidget {
  const OnlineNote(this.text, {super.key, this.color});

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 12.5,
          height: 1.3,
          fontWeight: FontWeight.w800,
          color: color ?? p.soft,
        ),
      ),
    );
  }
}

String onlineRoundLabel(int round, int total) =>
    total > 0 ? 'RONDA $round DE $total' : 'RONDA $round';
