import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import 'online/stage.dart';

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

  /// What the listener reads under the speaker's name.
  String _turnHint(List<String> orderIds, int speakerIndex) {
    final controller = widget.controller;
    final mine = orderIds.indexOf(controller.playerId ?? '');
    if (mine < 0) return 'Estás afuera de esta ronda';
    if (speakerIndex < 0) return 'Una palabra o frase corta';
    if (mine < speakerIndex) return 'Ya diste tu pista';
    return 'Vos venís después de ${controller.playerName(orderIds[mine - 1])}';
  }

  void _send() {
    final text = _clueController.text.trim();
    if (text.isEmpty) return;
    widget.controller.sendClue(text);
    _clueController.clear();
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final controller = widget.controller;
    final orderIds = controller.order.isNotEmpty
        ? controller.order
        : [for (final player in controller.players) player.id];
    final speakerId = controller.speakerId;
    final speakerIndex = speakerId == null ? -1 : orderIds.indexOf(speakerId);
    final speakerName =
        controller.speakerName ??
        (speakerId == null ? '' : controller.playerName(speakerId));
    final roundClues = controller.clues
        .where((clue) => clue.round == controller.round)
        .toList();
    // A player who left the order keeps the clues already given.
    final rows = [
      ...orderIds,
      ...{
        for (final clue in roundClues)
          if (!orderIds.contains(clue.playerId)) clue.playerId,
      },
    ];
    final myTurn = controller.isMyTurn;
    final draft = _clueController.text;

    return OnlineStage(
      body: [
        Text(
          onlineRoundLabel(controller.round, controller.totalRounds),
          textAlign: TextAlign.center,
          style: kickerStyle(p),
        ),
        const SizedBox(height: 6),
        if (myTurn)
          Row(
            children: [
              OnlineSuspect(
                roster: controller.players,
                playerId: speakerId ?? '',
                size: 56,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Te toca, $speakerName',
                      style: titleStyle(p, size: 22),
                    ),
                    Text(
                      'Una palabra o frase corta',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: p.soft,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          )
        else ...[
          Center(
            child: OnlineSuspect(
              roster: controller.players,
              playerId: speakerId ?? '',
              size: (MediaQuery.sizeOf(context).height * 0.17).clamp(80, 150),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Habla $speakerName',
            textAlign: TextAlign.center,
            style: titleStyle(p, size: 28),
          ),
          OnlineNote(_turnHint(orderIds, speakerIndex)),
        ],
        const SizedBox(height: 10),
        Text('Pistas', style: kickerStyle(p)),
        const SizedBox(height: 6),
        for (var i = 0; i < rows.length; i++)
          _ClueRow(
            key: ValueKey('clue-row-${rows[i]}'),
            roster: controller.players,
            playerId: rows[i],
            name: rows[i] == controller.playerId
                ? 'Vos'
                : controller.playerName(rows[i]),
            clues: [
              for (final clue in roundClues)
                if (clue.playerId == rows[i]) clue.text,
            ],
            isCurrent: rows[i] == speakerId,
            isDone: speakerIndex >= 0 && i < speakerIndex,
          ),
      ],
      actions: [
        if (myTurn) ...[
          TextField(
            key: const ValueKey('online-clue'),
            controller: _clueController,
            maxLength: maxClueLength,
            maxLengthEnforcement: MaxLengthEnforcement.enforced,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => _send(),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: p.cardInk,
            ),
            cursorColor: p.accent,
            decoration: InputDecoration(
              counterText: '',
              hintText: 'Tu pista',
              hintStyle: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: p.cardInk.withValues(alpha: 0.5),
              ),
              filled: true,
              fillColor: p.card,
              isDense: true,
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
          Text(
            '${draft.length} de $maxClueLength caracteres',
            textAlign: TextAlign.end,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: p.dim,
            ),
          ),
          const SizedBox(height: 4),
          PillButton(
            label: 'Enviar pista',
            expand: true,
            height: 48,
            onPressed: draft.trim().isEmpty ? null : _send,
          ),
        ],
        if (myTurn || controller.isHost)
          OnlineSkipButton(onPressed: controller.skipTurn),
      ],
    );
  }
}

class _ClueRow extends StatelessWidget {
  const _ClueRow({
    super.key,
    required this.roster,
    required this.playerId,
    required this.name,
    required this.clues,
    required this.isCurrent,
    required this.isDone,
  });

  final List<PublicPlayer> roster;
  final String playerId;
  final String name;
  final List<String> clues;
  final bool isCurrent;
  final bool isDone;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: isCurrent ? p.accent.withValues(alpha: 0.16) : p.glass,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isCurrent ? p.accent : p.edge,
          width: isCurrent ? 1.8 : 1,
        ),
      ),
      child: Row(
        children: [
          OnlineSuspect(roster: roster, playerId: playerId, size: 30),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: p.soft,
                  ),
                ),
                for (final clue in clues)
                  Text(
                    clue,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w900,
                      color: p.foreground,
                    ),
                  ),
              ],
            ),
          ),
          if (isCurrent)
            Text(
              'HABLANDO',
              style: TextStyle(
                fontSize: 9.5,
                fontWeight: FontWeight.w900,
                letterSpacing: 0.5,
                color: p.accent,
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
