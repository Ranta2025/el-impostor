import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import '../ui/word_grid.dart';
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
    final roundLabel = controller.totalRounds > 0
        ? 'RONDA ${controller.round} DE ${controller.totalRounds}'
        : 'RONDA ${controller.round}';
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

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(roundLabel, style: kickerStyle(p)),
          const SizedBox(height: 12),
          Text(
            'ÚLTIMA CHANCE',
            textAlign: TextAlign.center,
            style: kickerStyle(p, color: p.accent),
          ),
          const SizedBox(height: 4),
          Text(
            lastChance.name,
            textAlign: TextAlign.center,
            style: titleStyle(p, size: 34),
          ),
          const SizedBox(height: 4),
          Text(
            isMrWhite ? '¡ERA MR. WHITE!' : '¡ERA IMPOSTOR!',
            textAlign: TextAlign.center,
            style: titleStyle(p, size: 22, color: p.danger),
          ),
          const SizedBox(height: 8),
          Text(
            isMrWhite
                ? 'Si adivina la palabra, gana solo.'
                : '¡Era impostor! Si adivina la palabra, ganan los impostores.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13,
              height: 1.3,
              fontWeight: FontWeight.w800,
              color: p.soft,
            ),
          ),
          if (prompt != null) ...[
            const SizedBox(height: 10),
            Text(
              prompt,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.25,
                fontWeight: FontWeight.w900,
                color: p.accent,
              ),
            ),
          ],
          if (elimination?.tieBreak ?? false) ...[
            const SizedBox(height: 12),
            GlassPanel(
              borderRadius: 20,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('EMPATE', style: kickerStyle(p, color: p.accent)),
                  const SizedBox(height: 4),
                  Text(
                    'Empate entre ${joinNames(candidateNames)}; se eligió al azar.',
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.3,
                      fontWeight: FontWeight.w700,
                      color: p.foreground,
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (lastChance.guessResult != null) ...[
            const SizedBox(height: 12),
            Text(
              lastChance.guessResult!.correct
                  ? '¡Acertó la palabra!'
                  : 'No acertó la palabra.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: lastChance.guessResult!.correct ? p.accent : p.danger,
              ),
            ),
          ],
          const SizedBox(height: 16),
          if (lastChance.isMyGuess)
            GlassPanel(
              borderRadius: 22,
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (isCamaleon)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'Tocá la palabra que creés que era la secreta.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            height: 1.25,
                            fontWeight: FontWeight.w800,
                            color: p.foreground,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (grid != null &&
                            grid.length == onlineCamaleonGridSize)
                          WordGrid(
                            key: const ValueKey('online-last-chance-grid'),
                            words: grid,
                            cellHeight: 40,
                            onWordTap: controller.sendGuess,
                          ),
                      ],
                    )
                  else ...[
                    Text(
                      'Tu palabra',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: p.foreground,
                      ),
                    ),
                    const SizedBox(height: 6),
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
                ],
              ),
            )
          else
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: p.glass,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: p.edge, width: 1.5),
                boxShadow: [hardShadow(p, dy: 4)],
              ),
              child: Row(
                children: [
                  Icon(Icons.schedule, size: 22, color: p.accent),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Esperando a que ${lastChance.name} escriba su palabra…',
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.3,
                        fontWeight: FontWeight.w800,
                        color: p.foreground,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (controller.isHost) ...[
            const SizedBox(height: 8),
            PillButton(
              label: 'Saltar',
              ghost: true,
              height: 44,
              expand: true,
              onPressed: () => unawaited(_confirmSkip()),
            ),
          ],
        ],
      ),
    );
  }
}
