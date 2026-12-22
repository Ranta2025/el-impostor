import 'package:material_ui/material_ui.dart';

import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../theme/palettes.dart';
import '../ui/lift_card.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import '../ui/word_grid.dart';
import 'online/stage.dart';

class OnlineCardScreen extends StatefulWidget {
  const OnlineCardScreen({super.key, required this.controller});

  final OnlineController controller;

  @override
  State<OnlineCardScreen> createState() => _OnlineCardScreenState();
}

class _OnlineCardScreenState extends State<OnlineCardScreen> {
  bool _pressed = false;
  bool _revealedOnce = false;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final controller = widget.controller;
    final card = controller.card;
    if (card == null) return const Center(child: OnlineNote('Cargando carta…'));
    final showImpostor = card.isImpostor && card.showsImpostorLabel;
    final darkFace = showImpostor || card.isMrWhite || card.isInfiltrado;
    final publicGrid = card.grid ?? controller.grid;
    final categoryName = card.category ?? controller.category;
    final camaleon =
        card.mode == OnlineGameMode.camaleon &&
        publicGrid != null &&
        publicGrid.length == onlineCamaleonGridSize;
    final hint = _pressed
        ? 'Soltá para ocultar'
        : 'Levantá la carta para espiar';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, view) => SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 6, 20, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    onlineRoundLabel(card.round, controller.totalRounds),
                    textAlign: TextAlign.center,
                    style: kickerStyle(p),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Tu carta',
                    textAlign: TextAlign.center,
                    style: titleStyle(p, size: 26),
                  ),
                  Text(
                    controller.ownName ?? '',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: p.accent,
                    ),
                  ),
                  if (camaleon) ...[
                    const SizedBox(height: 8),
                    Text(
                      'ESTAS SON LAS 16 PALABRAS',
                      textAlign: TextAlign.center,
                      style: kickerStyle(p, color: p.accent),
                    ),
                    if (categoryName != null && categoryName.isNotEmpty)
                      Text(
                        categoryName,
                        textAlign: TextAlign.center,
                        style: titleStyle(p, size: 20),
                      ),
                    const SizedBox(height: 6),
                    WordGrid(
                      key: const ValueKey('online-camaleon-public-grid'),
                      words: publicGrid,
                      cellHeight: 30,
                    ),
                  ],
                  const SizedBox(height: 10),
                  SizedBox(
                    // Leaves the hint under the card on screen.
                    height:
                        (view.maxHeight -
                                MediaQuery.textScalerOf(context).scale(150))
                            .clamp(200.0, 440.0),
                    child: Semantics(
                      label: 'Levantá la carta para espiar',
                      child: LiftCard(
                        key: const ValueKey('online-card'),
                        suspect: onlineSuspect(
                          controller.players,
                          controller.playerId ?? '',
                        ),
                        onPressingChanged: (pressing) =>
                            setState(() => _pressed = pressing),
                        onSeen: () => setState(() => _revealedOnce = true),
                        face: (context) => HoloFrame(
                          borderRadius: 24,
                          borderWidth: 3,
                          faceColor: darkFace ? p.cardInk : p.card,
                          padding: const EdgeInsets.all(14),
                          child: _RevealedCardContent(
                            card: card,
                            showImpostor: showImpostor,
                            grid: card.grid ?? controller.grid ?? const [],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    constraints: const BoxConstraints(minHeight: 44),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: _pressed ? p.accent : p.glass,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: _pressed ? p.cardInk : p.edge,
                        width: _pressed ? 2 : 1.2,
                      ),
                    ),
                    child: Text(
                      hint,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: _pressed ? p.onAccent : p.foreground,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              OnlineNote(
                'Listos ${controller.readyCount} de ${controller.readyTotal}',
              ),
              if (!_revealedOnce)
                const OnlineNote('Primero mirá tu carta para confirmar.')
              else if (controller.isReady)
                OnlineNote('Ya confirmaste tu carta.', color: p.accent),
              const SizedBox(height: 4),
              PillButton(
                label: 'Listo',
                expand: true,
                onPressed: _revealedOnce && !controller.isReady
                    ? controller.sendReady
                    : null,
              ),
              if (controller.isHost)
                OnlineSkipButton(onPressed: controller.skipTurn),
            ],
          ),
        ),
      ],
    );
  }
}

class _RevealedCardContent extends StatelessWidget {
  const _RevealedCardContent({
    required this.card,
    required this.showImpostor,
    required this.grid,
  });

  final CardMessage card;
  final bool showImpostor;
  final List<String> grid;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Center(
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(width: 250, child: _content(context, p)),
      ),
    );
  }

  Widget _content(BuildContext context, ImpostorPalette p) {
    final category = card.category;
    if (card.mode == OnlineGameMode.camaleon) {
      if (card.isMrWhite) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Sos MR. WHITE',
              key: const ValueKey('mr-white-title'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Archivo Black',
                fontSize: 26,
                height: 1,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.8,
                color: p.accent,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'No tenés palabra. Escuchá a los demás y disimulá.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                height: 1.25,
                fontWeight: FontWeight.w800,
                color: p.card,
              ),
            ),
            const SizedBox(height: 10),
            WordGrid(
              key: const ValueKey('online-camaleon-card-grid'),
              words: grid,
              cellHeight: 28,
            ),
          ],
        );
      }
      if (card.isImpostor) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Sos el CAMALEÓN',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Archivo Black',
                fontSize: 28,
                height: 1,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.8,
                color: p.accent,
              ),
            ),
            const SizedBox(height: 10),
            WordGrid(
              key: const ValueKey('online-camaleon-card-grid'),
              words: grid,
              cellHeight: 28,
            ),
            const SizedBox(height: 10),
            Text(
              'Una de estas es la secreta. Disimulá.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14,
                height: 1.25,
                fontWeight: FontWeight.w800,
                color: p.card,
              ),
            ),
          ],
        );
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (card.isBufon) ...[
            Text(
              'Sos el BUFÓN',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Archivo Black',
                fontSize: 22,
                height: 1,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.6,
                color: p.cardInk,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'Tenés la palabra, pero ganás si te votan para afuera.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                height: 1.2,
                fontWeight: FontWeight.w700,
                color: p.cardInk.withValues(alpha: 0.78),
              ),
            ),
            const SizedBox(height: 6),
          ],
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                card.word ?? '',
                style: TextStyle(
                  fontFamily: 'Archivo Black',
                  fontSize: 46,
                  height: 0.95,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -1.8,
                  color: p.cardInk,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          WordGrid(
            key: const ValueKey('online-camaleon-card-grid'),
            words: grid,
            highlighted: card.word,
            cellHeight: 28,
            darkCells: true,
          ),
        ],
      );
    }

    if (card.isMrWhite) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.theater_comedy, size: 46, color: p.accent),
          const SizedBox(height: 6),
          Text(
            'Sos MR. WHITE',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Archivo Black',
              fontSize: 31,
              height: 1,
              fontWeight: FontWeight.w900,
              letterSpacing: -1,
              color: p.accent,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'No tenés palabra. Escuchá a los demás y disimulá.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              height: 1.3,
              fontWeight: FontWeight.w800,
              color: p.card,
            ),
          ),
        ],
      );
    }

    if (card.mode == OnlineGameMode.infiltrado) {
      if (card.isMaestro) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Sos el MAESTRO',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Archivo Black',
                fontSize: 27,
                height: 1,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.8,
                color: p.cardInk,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  card.word ?? '',
                  style: TextStyle(
                    fontFamily: 'Archivo Black',
                    fontSize: 44,
                    height: 0.95,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1.8,
                    color: p.cardInk,
                  ),
                ),
              ),
            ),
          ],
        );
      }
      if (card.isInfiltrado) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Sos el INFILTRADO',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Archivo Black',
                fontSize: 25,
                height: 1,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.8,
                color: p.accent,
              ),
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  card.word ?? '',
                  style: TextStyle(
                    fontFamily: 'Archivo Black',
                    fontSize: 42,
                    height: 0.95,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -1.8,
                    color: p.card,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Ayudá a adivinarla sin que se note.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.3,
                fontWeight: FontWeight.w800,
                color: p.card.withValues(alpha: 0.86),
              ),
            ),
          ],
        );
      }
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'No sabés la palabra',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Archivo Black',
              fontSize: 26,
              height: 1,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.8,
              color: p.cardInk,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Preguntale al Maestro cosas de sí o no.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              height: 1.3,
              fontWeight: FontWeight.w800,
              color: p.cardInk.withValues(alpha: 0.78),
            ),
          ),
        ],
      );
    }

    if (card.mode == OnlineGameMode.preguntas) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'TU PREGUNTA',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Archivo',
              fontSize: 12,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.4,
              color: p.cardInk.withValues(alpha: 0.72),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            card.question ?? '',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Archivo Black',
              fontSize: 24,
              height: 1.15,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.6,
              color: p.cardInk,
            ),
          ),
          if (card.isBufon) ...[
            const SizedBox(height: 10),
            Text(
              'Sos el BUFÓN',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Archivo Black',
                fontSize: 22,
                height: 1,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.6,
                color: p.cardInk,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'Tenés la palabra, pero ganás si te votan para afuera.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                height: 1.2,
                fontWeight: FontWeight.w700,
                color: p.cardInk.withValues(alpha: 0.78),
              ),
            ),
          ],
        ],
      );
    }

    if (card.mode == OnlineGameMode.dosPalabras) {
      if (showImpostor) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.theater_comedy, size: 34, color: p.accent),
            const SizedBox(height: 4),
            Text(
              'Sos el IMPOSTOR',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Archivo Black',
                fontSize: 27,
                height: 1,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.8,
                color: p.accent,
              ),
            ),
            if (category != null) ...[
              const SizedBox(height: 5),
              Text(
                category.toUpperCase(),
                textAlign: TextAlign.center,
                style: kickerStyle(p, color: p.accent),
              ),
            ],
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: p.cardInk,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: p.accent, width: 1.5),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  card.word ?? '',
                  style: TextStyle(
                    fontFamily: 'Archivo Black',
                    fontSize: 34,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    color: p.card,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Te falta una. Tu pista tiene que servir también para la que no ves.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                height: 1.3,
                fontWeight: FontWeight.w800,
                color: p.card,
              ),
            ),
          ],
        );
      }
      final words = [
        if (card.word != null) card.word!,
        if (card.secondWord != null) card.secondWord!,
      ];
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (card.isBufon) ...[
            Text(
              'Sos el BUFÓN',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Archivo Black',
                fontSize: 22,
                height: 1,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.6,
                color: p.cardInk,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'Tenés la palabra, pero ganás si te votan para afuera.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11,
                height: 1.2,
                fontWeight: FontWeight.w700,
                color: p.cardInk.withValues(alpha: 0.78),
              ),
            ),
            const SizedBox(height: 6),
          ],
          if (category != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: p.cardInk,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                category.toUpperCase(),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1.4,
                  color: p.card,
                ),
              ),
            ),
            const SizedBox(height: 6),
          ],
          for (final word in words)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: SizedBox(
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    word,
                    style: TextStyle(
                      fontFamily: 'Archivo Black',
                      fontSize: 42,
                      height: 0.95,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -1.8,
                      color: p.cardInk,
                    ),
                  ),
                ),
              ),
            ),
          const SizedBox(height: 8),
          Text(
            'Tu pista tiene que servir para las dos palabras.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12.5,
              height: 1.3,
              fontWeight: FontWeight.w800,
              color: p.cardInk.withValues(alpha: 0.78),
            ),
          ),
        ],
      );
    }

    if (card.isBufon) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (category != null) ...[
            Text(
              category.toUpperCase(),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Archivo',
                fontSize: 11,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.8,
                color: p.cardInk.withValues(alpha: 0.75),
              ),
            ),
            const SizedBox(height: 8),
          ],
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              card.word ?? '',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Archivo Black',
                fontSize: 44,
                letterSpacing: -1.8,
                color: p.cardInk,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Sos el BUFÓN',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Archivo Black',
              fontSize: 23,
              height: 1,
              fontWeight: FontWeight.w900,
              letterSpacing: -0.6,
              color: p.cardInk,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Tenés la palabra, pero ganás si te votan para afuera.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              height: 1.25,
              fontWeight: FontWeight.w700,
              color: p.cardInk.withValues(alpha: 0.78),
            ),
          ),
        ],
      );
    }

    if (showImpostor) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.theater_comedy, size: 42, color: p.accent),
          const SizedBox(height: 6),
          if (category != null)
            Text(
              category.toUpperCase(),
              textAlign: TextAlign.center,
              style: kickerStyle(p, color: p.accent),
            ),
          const SizedBox(height: 4),
          Text(
            'Sos el',
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: p.card,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              'IMPOSTOR',
              textAlign: TextAlign.center,
              style: titleStyle(p, size: 34, color: p.accent),
            ),
          ),
          const SizedBox(height: 10),
          if (card.hint != null) ...[
            Text(
              'TU PISTA${category == null ? '' : ' · ${category.toUpperCase()}'}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Archivo',
                fontSize: 10,
                fontWeight: FontWeight.w900,
                letterSpacing: 1.2,
                color: p.card.withValues(alpha: 0.80),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              card.hint!,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 23,
                fontWeight: FontWeight.w900,
                color: p.card,
              ),
            ),
          ] else
            Text(
              'Sin pista: escuchá y mezclate.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: p.card.withValues(alpha: 0.85),
              ),
            ),
        ],
      );
    }

    final word = card.word ?? card.fakeWord ?? '';
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (category != null) ...[
          Text(
            category.toUpperCase(),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Archivo',
              fontSize: 11,
              fontWeight: FontWeight.w900,
              letterSpacing: 1.8,
              color: p.cardInk.withValues(alpha: 0.75),
            ),
          ),
          const SizedBox(height: 8),
        ],
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            word,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Archivo Black',
              fontSize: 42,
              letterSpacing: -1.6,
              color: p.cardInk,
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text(
          card.mode == OnlineGameMode.dibujo
              ? 'Dibujala sin decirla. ¡Que el impostor no la adivine!'
              : 'Describila con una palabra, sin decirla. ¡Que el impostor no la adivine!',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12.5,
            height: 1.3,
            fontWeight: FontWeight.w800,
            color: p.cardInk.withValues(alpha: 0.78),
          ),
        ),
      ],
    );
  }
}
