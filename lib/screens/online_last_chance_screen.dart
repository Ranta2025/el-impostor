import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../characters/suspects.dart';
import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import '../ui/word_grid.dart';
import 'online/stage.dart';
import 'online_common.dart';

class OnlineLastChanceScreen extends StatefulWidget {
  const OnlineLastChanceScreen({super.key, required this.controller});

  final OnlineController controller;

  @override
  State<OnlineLastChanceScreen> createState() => _OnlineLastChanceScreenState();
}

class _OnlineLastChanceScreenState extends State<OnlineLastChanceScreen> {
  final TextEditingController _guessController = TextEditingController();

  @override
  void dispose() {
    _guessController.dispose();
    super.dispose();
  }

  /// Skipping counts as a wrong guess, so it asks first (F14).
  Future<void> _confirmSkip() async {
    final controller = widget.controller;
    final round = controller.round;
    final confirmed = await showOnlineConfirm(
      context,
      title: '¿Saltar la última chance?',
      message: 'Cuenta como si no hubiera adivinado la palabra.',
      confirmLabel: 'Saltar',
    );
    // The guess may have arrived while the dialog was open.
    if (!confirmed ||
        controller.phase != OnlineRoomPhase.lastChance ||
        controller.round != round) {
      return;
    }
    controller.skipTurn();
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final controller = widget.controller;
    final lastChance = controller.lastChance;
    if (lastChance == null) {
      return Center(
        child: Text(
          'No hay una última chance en este momento.',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: p.soft,
          ),
        ),
      );
    }
    final elimination = controller.elimination;
    final trimmed = _guessController.text.trim();
    final candidateNames = elimination == null
        ? const <String>[]
        : [
            for (final id in elimination.tieBreakCandidates)
              controller.playerName(id),
          ];
    final mode =
        controller.card?.mode ??
        controller.settings?.mode ??
        OnlineGameMode.classic;
    final isDosPalabras = mode == OnlineGameMode.dosPalabras;
    final isCamaleon = mode == OnlineGameMode.camaleon;
    final isMrWhite = lastChance.role == OnlineRole.mrWhite;
    final prompt = isDosPalabras
        ? (isMrWhite
              ? '¿Adivinó alguna de las dos palabras?'
              : '¿Adivinó la palabra que le faltaba?')
        : null;
    final grid = controller.grid ?? controller.card?.grid;

    final guessResult = lastChance.guessResult;
    final note = TextStyle(
      fontSize: 13,
      height: 1.3,
      fontWeight: FontWeight.w800,
      color: p.soft,
    );

    return OnlineStage(
      center: true,
      body: [
        Text(
          onlineRoundLabel(controller.round, controller.totalRounds),
          textAlign: TextAlign.center,
          style: kickerStyle(p),
        ),
        const SizedBox(height: 8),
        Center(
          child: OnlineSuspect(
            roster: controller.players,
            playerId: lastChance.playerId,
            expression: Expression.impostor,
            size: (MediaQuery.sizeOf(context).height * 0.17).clamp(80, 150),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          'ÚLTIMA CHANCE',
          textAlign: TextAlign.center,
          style: kickerStyle(p, color: p.accent),
        ),
        Text(
          lastChance.name,
          textAlign: TextAlign.center,
          style: titleStyle(p, size: 30),
        ),
        Text(
          isMrWhite ? '¡ERA MR. WHITE!' : '¡ERA IMPOSTOR!',
          textAlign: TextAlign.center,
          style: titleStyle(p, size: 20, color: p.danger),
        ),
        const SizedBox(height: 6),
        Text(
          isMrWhite
              ? 'Si adivina la palabra, gana solo.'
              : '¡Era impostor! Si adivina la palabra, ganan los impostores.',
          textAlign: TextAlign.center,
          style: note,
        ),
        if (prompt != null) OnlineNote(prompt, color: p.accent),
        if (elimination?.tieBreak ?? false)
          OnlineNote(
            'Empate entre ${joinNames(candidateNames)}; se eligió al azar.',
          ),
        if (guessResult != null)
          OnlineNote(
            guessResult.correct
                ? '¡Acertó la palabra!'
                : 'No acertó la palabra.',
            color: guessResult.correct ? p.accent : p.danger,
          ),
        const SizedBox(height: 10),
        if (!lastChance.isMyGuess)
          Text(
            'Esperando a que ${lastChance.name} escriba su palabra…',
            textAlign: TextAlign.center,
            style: note.copyWith(color: p.foreground),
          )
        else if (isCamaleon) ...[
          Text(
            'Tocá la palabra que creés que era la secreta.',
            textAlign: TextAlign.center,
            style: note.copyWith(color: p.foreground),
          ),
          const SizedBox(height: 8),
          if (grid != null && grid.length == onlineCamaleonGridSize)
            WordGrid(
              key: const ValueKey('online-last-chance-grid'),
              words: grid,
              columns: 2,
              cellHeight: 40,
              onWordTap: controller.sendGuess,
            ),
        ],
      ],
      actions: [
        if (lastChance.isMyGuess && !isCamaleon) ...[
          TextField(
            key: const ValueKey('online-guess'),
            controller: _guessController,
            maxLength: 60,
            maxLengthEnforcement: MaxLengthEnforcement.enforced,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.none,
            onChanged: (_) => setState(() {}),
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: p.cardInk,
            ),
            cursorColor: p.accent,
            decoration: InputDecoration(
              counterText: '',
              hintText: 'Escribí la palabra que creés que era',
              hintMaxLines: 2,
              hintStyle: TextStyle(
                fontSize: 13,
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
          const SizedBox(height: 8),
          PillButton(
            label: 'Adivinar',
            expand: true,
            height: 48,
            onPressed: trimmed.isEmpty
                ? null
                : () {
                    controller.sendGuess(trimmed);
                    _guessController.clear();
                    setState(() {});
                  },
          ),
        ],
        if (controller.isHost)
          OnlineSkipButton(onPressed: () => unawaited(_confirmSkip())),
      ],
    );
  }
}
