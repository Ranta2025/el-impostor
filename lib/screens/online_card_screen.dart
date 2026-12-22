import 'package:material_ui/material_ui.dart';

import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../theme/palettes.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import '../ui/word_grid.dart';

class OnlineCardScreen extends StatefulWidget {
  const OnlineCardScreen({super.key, required this.controller});

  final OnlineController controller;

  @override
  State<OnlineCardScreen> createState() => _OnlineCardScreenState();
}

class _OnlineCardScreenState extends State<OnlineCardScreen> {
  bool _pressed = false;
  bool _revealedOnce = false;

  void _press() {
    setState(() {
      _pressed = true;
      _revealedOnce = true;
    });
  }

  void _release() {
    if (!_pressed) return;
    setState(() => _pressed = false);
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final controller = widget.controller;
    final card = controller.card;
    if (card == null) {
      return Center(
        child: Text(
          'Cargando carta…',
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w700,
            color: p.soft,
          ),
        ),
      );
    }
    final total = controller.totalRounds;
    final roundLabel = total > 0
        ? 'RONDA ${card.round} DE $total'
        : 'RONDA ${card.round}';
    final showImpostor = card.isImpostor && card.showsImpostorLabel;
    final darkFace = showImpostor || card.isMrWhite || card.isInfiltrado;
    final publicGrid = card.grid ?? controller.grid;
    final categoryName = card.category ?? controller.category;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(roundLabel, style: kickerStyle(p))),
              Text(
                'Listos ${controller.readyCount} de ${controller.readyTotal}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: p.soft,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'ESTA CARTA ES PARA',
            textAlign: TextAlign.center,
            style: kickerStyle(p, color: p.accent),
          ),
          const SizedBox(height: 4),
          Text(
            controller.ownName ?? '',
            textAlign: TextAlign.center,
            style: titleStyle(p, size: 34),
          ),
          if (card.mode == OnlineGameMode.camaleon &&
              publicGrid != null &&
              publicGrid.length == onlineCamaleonGridSize) ...[
            const SizedBox(height: 12),
            Text(
              'ESTAS SON LAS 16 PALABRAS',
              textAlign: TextAlign.center,
              style: kickerStyle(p, color: p.accent),
            ),
            if (categoryName != null && categoryName.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                categoryName,
                textAlign: TextAlign.center,
                style: titleStyle(p, size: 24),
              ),
            ],
            const SizedBox(height: 8),
            WordGrid(
              key: const ValueKey('online-camaleon-public-grid'),
              words: publicGrid,
              cellHeight: 30,
            ),
          ],
          const SizedBox(height: 14),
          Semantics(
            button: true,
            label: 'Mantener para ver tu carta',
            child: Listener(
              key: const ValueKey('online-card'),
              behavior: HitTestBehavior.opaque,
              onPointerDown: (_) => _press(),
              onPointerUp: (_) => _release(),
              onPointerCancel: (_) => _release(),
              child: HoloFrame(
                borderRadius: 24,
                borderWidth: 3,
                faceColor: darkFace ? p.cardInk : p.card,
                padding: const EdgeInsets.all(18),
                child: SizedBox(
                  height: 260,
                  child: Center(
                    child: _pressed
                        ? _RevealedCardContent(
                            card: card,
                            showImpostor: showImpostor,
                            grid: card.grid ?? controller.grid ?? const [],
                          )
                        : Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.theater_comedy,
                                size: 58,
                                color: p.cardInk,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'CARTA SECRETA',
                                style: TextStyle(
                                  fontFamily: 'Archivo',
                                  fontSize: 12,
                                  letterSpacing: 2,
                                  fontWeight: FontWeight.w900,
                                  color: p.cardInk,
                                ),
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 14),
          Semantics(
            label: _pressed
                ? 'Soltá para ocultar'
                : 'Tocá y mantené para ver tu carta',
            child: Container(
              height: 50,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: _pressed ? p.accent : p.glass,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: _pressed ? p.cardInk : p.edge,
                  width: _pressed ? 2 : 1.2,
                ),
              ),
              child: Text(
                _pressed
                    ? 'Soltá para ocultar'
                    : 'Tocá y mantené para ver tu carta',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: _pressed ? p.onAccent : p.foreground,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Los demás, ¡ojos afuera! Al soltar, la carta vuelve a su lugar.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: p.soft,
            ),
          ),
          const SizedBox(height: 12),
          if (!_revealedOnce)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Primero mirá tu carta para confirmar.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: p.soft,
                ),
              ),
            )
          else if (controller.isReady)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Ya confirmaste tu carta.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: p.accent,
                ),
              ),
            ),
          PillButton(
            label: 'Listo',
            expand: true,
            onPressed: _revealedOnce && !controller.isReady
                ? controller.sendReady
                : null,
          ),
          if (controller.isHost) ...[
            const SizedBox(height: 8),
            PillButton(
              label: 'Saltar',
              ghost: true,
              height: 44,
              expand: true,
              onPressed: controller.skipTurn,
            ),
          ],
        ],
      ),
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
          Text(
            'IMPOSTOR',
            textAlign: TextAlign.center,
            style: titleStyle(p, size: 34, color: p.accent),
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
