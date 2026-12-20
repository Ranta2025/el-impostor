import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';

class OnlineCluesScreen extends StatefulWidget {
  const OnlineCluesScreen({super.key, required this.controller});

  final OnlineController controller;

  @override
  State<OnlineCluesScreen> createState() => _OnlineCluesScreenState();
}

class _OnlineCluesScreenState extends State<OnlineCluesScreen> {
  final TextEditingController _clueController = TextEditingController();
  int _lastRound = -1;

  @override
  void initState() {
    super.initState();
    _lastRound = widget.controller.round;
  }

  @override
  void didUpdateWidget(covariant OnlineCluesScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_lastRound != widget.controller.round) {
      _lastRound = widget.controller.round;
      _clueController.clear();
    }
  }

  @override
  void dispose() {
    _clueController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final controller = widget.controller;
    final orderIds = controller.order.isNotEmpty
        ? controller.order
        : [for (final player in controller.players) player.id];
    final orderPlayers = <PublicPlayer>[];
    for (final id in orderIds) {
      for (final player in controller.players) {
        if (player.id == id) {
          orderPlayers.add(player);
          break;
        }
      }
    }
    final speakerId = controller.speakerId;
    final speakerIndex = speakerId == null ? -1 : orderIds.indexOf(speakerId);
    final speakerName =
        controller.speakerName ??
        orderPlayers
            .where((player) => player.id == speakerId)
            .map((player) => player.name)
            .firstOrNull ??
        '';
    final canSkip = controller.isMyTurn || controller.isHost;
    final draft = _clueController.text;
    final trimmed = draft.trim();
    final roundClues = controller.clues
        .where((clue) => clue.round == controller.round)
        .toList();
    final roundLabel = controller.totalRounds > 0
        ? 'RONDA ${controller.round} DE ${controller.totalRounds}'
        : 'RONDA ${controller.round}';

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(roundLabel, style: kickerStyle(p))),
              Text(
                'Pistas en orden',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: p.soft,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          GlassPanel(
            borderRadius: 22,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('AHORA HABLA', style: kickerStyle(p, color: p.accent)),
                const SizedBox(height: 4),
                Text(
                  speakerName.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: titleStyle(p, size: 30),
                ),
                const SizedBox(height: 4),
                Text(
                  controller.isMyTurn
                      ? 'Te toca a vos: una palabra o una frase corta.'
                      : 'Una palabra o una frase corta. Esperá tu turno.',
                  style: TextStyle(
                    fontSize: 12.5,
                    height: 1.3,
                    fontWeight: FontWeight.w700,
                    color: p.soft,
                  ),
                ),
              ],
            ),
          ),
          if (controller.isMyTurn) ...[
            const SizedBox(height: 10),
            GlassPanel(
              borderRadius: 22,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Tu pista',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: p.foreground,
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextField(
                    key: const ValueKey('online-clue'),
                    controller: _clueController,
                    maxLength: maxClueLength,
                    maxLengthEnforcement: MaxLengthEnforcement.enforced,
                    onChanged: (_) => setState(() {}),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: p.cardInk,
                    ),
                    cursorColor: p.accent,
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: 'Una palabra o frase corta',
                      hintStyle: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: p.cardInk.withValues(alpha: 0.5),
                      ),
                      filled: true,
                      fillColor: p.card,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(14),
                        borderSide: BorderSide(color: p.accent, width: 2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${draft.length} de $maxClueLength caracteres',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: p.dim,
                    ),
                  ),
                  const SizedBox(height: 8),
                  PillButton(
                    label: 'Enviar pista',
                    expand: true,
                    height: 48,
                    onPressed: trimmed.isEmpty
                        ? null
                        : () {
                            controller.sendClue(trimmed);
                            _clueController.clear();
                            setState(() {});
                          },
                  ),
                ],
              ),
            ),
          ],
          if (canSkip) ...[
            const SizedBox(height: 8),
            PillButton(
              label: 'Saltar',
              ghost: true,
              height: 44,
              expand: true,
              onPressed: controller.skipTurn,
            ),
          ],
          const SizedBox(height: 12),
          Text('ORDEN DE PALABRAS', style: kickerStyle(p)),
          const SizedBox(height: 6),
          for (var i = 0; i < orderPlayers.length; i++)
            _OrderRow(
              index: i,
              player: orderPlayers[i],
              isCurrent: orderPlayers[i].id == speakerId,
              isDone: speakerIndex >= 0 && i < speakerIndex,
            ),
          const SizedBox(height: 12),
          GlassPanel(
            borderRadius: 22,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Pistas', style: titleStyle(p, size: 20)),
                const SizedBox(height: 8),
                if (roundClues.isEmpty)
                  Text(
                    'Todavía no hay pistas.',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: p.soft,
                    ),
                  )
                else
                  for (final clue in roundClues)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: clue.playerId == controller.playerId
                              ? p.accent.withValues(alpha: 0.14)
                              : p.glass,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: clue.playerId == controller.playerId
                                ? p.accent
                                : p.edge,
                            width: 1.2,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              clue.playerId == controller.playerId
                                  ? 'Vos'
                                  : clue.name,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w900,
                                letterSpacing: 0.6,
                                color: p.soft,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              clue.text,
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: p.foreground,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderRow extends StatelessWidget {
  const _OrderRow({
    required this.index,
    required this.player,
    required this.isCurrent,
    required this.isDone,
  });

  final int index;
  final PublicPlayer player;
  final bool isCurrent;
  final bool isDone;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final number = '${index + 1}'.padLeft(2, '0');
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: isCurrent ? p.accent : p.glass,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isCurrent ? p.cardInk : p.edge,
          width: isCurrent ? 1.8 : 1,
        ),
      ),
      child: Row(
        children: [
          Text(
            number,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w900,
              color: isCurrent ? p.onAccent : p.dim,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              player.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
                color: isCurrent ? p.onAccent : p.foreground,
              ),
            ),
          ),
          if (isCurrent)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: p.cardInk,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'HABLANDO',
                style: TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 0.5,
                  color: p.accent,
                ),
              ),
            )
          else if (isDone)
            Semantics(
              label: 'Ya habló',
              child: Icon(Icons.check, size: 17, color: p.accent),
            ),
        ],
      ),
    );
  }
}
