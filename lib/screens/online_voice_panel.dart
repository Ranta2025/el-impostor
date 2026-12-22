import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../online/online_controller.dart';
import '../theme/palettes.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';

/// Shared voice controls and per-player indicators (S45) shown by the room
/// shell in the lobby and in-game screens.
class OnlineVoicePanel extends StatelessWidget {
  const OnlineVoicePanel({super.key, required this.controller});

  final OnlineController controller;

  List<Widget> _roster(ImpostorPalette p) {
    final voice = controller.voice;
    final ids = <String>[];
    for (final member in voice.members) {
      if (!ids.contains(member.playerId)) ids.add(member.playerId);
    }
    final selfId = controller.playerId;
    if (voice.active && selfId != null && !ids.contains(selfId)) {
      ids.insert(0, selfId);
    }
    final chips = <Widget>[];
    for (final id in ids) {
      final label = controller.voiceStatusFor(id);
      if (label == null) continue;
      final name = controller.playerName(id);
      final color = label == 'sin audio'
          ? p.danger
          : label == 'silenciado'
          ? p.accent
          : p.soft;
      chips.add(
        Semantics(
          container: true,
          label: '$name: $label',
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: p.glass,
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: p.edge, width: 1),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: p.foreground,
                  ),
                ),
                const SizedBox(width: 4),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return chips;
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final voice = controller.voice;
    final error = voice.error;
    final roster = _roster(p);
    return GlassPanel(
      borderRadius: 20,
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (voice.active) ...[
            Row(
              children: [
                Expanded(child: Text('VOZ', style: kickerStyle(p))),
                Text(
                  voice.usageLabel,
                  key: const ValueKey('online-voice-usage'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w900,
                    color: p.foreground,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: PillButton(
                    label: voice.muted ? 'Activar micrófono' : 'Silenciar',
                    ghost: true,
                    height: 42,
                    fitLabel: true,
                    expand: true,
                    onPressed: () => unawaited(controller.toggleVoiceMute()),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: PillButton(
                    label: 'Salir de la voz',
                    ghost: true,
                    height: 42,
                    fitLabel: true,
                    expand: true,
                    onPressed: () => unawaited(controller.disableVoice()),
                  ),
                ),
              ],
            ),
          ] else
            Row(
              children: [
                Expanded(child: Text('VOZ', style: kickerStyle(p))),
                const SizedBox(width: 8),
                PillButton(
                  label: 'Activar voz',
                  height: 42,
                  onPressed: voice.busy
                      ? null
                      : () => unawaited(controller.enableVoice()),
                ),
              ],
            ),
          const SizedBox(height: 4),
          Text(
            'La voz usa datos móviles (≈ 85–110 MB por hora).',
            style: TextStyle(
              fontSize: 11,
              height: 1.25,
              fontWeight: FontWeight.w700,
              color: p.soft,
            ),
          ),
          if (error != null) ...[
            const SizedBox(height: 4),
            Text(
              error,
              key: const ValueKey('online-voice-error'),
              style: TextStyle(
                fontSize: 11.5,
                height: 1.25,
                fontWeight: FontWeight.w800,
                color: p.danger,
              ),
            ),
          ],
          if (roster.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 4, children: roster),
          ],
        ],
      ),
    );
  }
}
