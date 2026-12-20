import 'package:material_ui/material_ui.dart';

import '../online/online_api.dart';
import '../online/online_controller.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';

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
    final word = card.word ?? card.fakeWord ?? '';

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
                faceColor: showImpostor ? p.cardInk : p.card,
                padding: const EdgeInsets.all(18),
                child: SizedBox(
                  height: 260,
                  child: Center(
                    child: _pressed
                        ? _RevealedCardContent(
                            card: card,
                            showImpostor: showImpostor,
                            word: word,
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
        ],
      ),
    );
  }
}

class _RevealedCardContent extends StatelessWidget {
  const _RevealedCardContent({
    required this.card,
    required this.showImpostor,
    required this.word,
  });

  final CardMessage card;
  final bool showImpostor;
  final String word;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    if (showImpostor) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.theater_comedy, size: 42, color: p.accent),
          const SizedBox(height: 6),
          Text(
            card.category.toUpperCase(),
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
              'TU PISTA · ${card.category.toUpperCase()}',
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
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          card.category.toUpperCase(),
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
          'Describila con una palabra, sin decirla. ¡Que el impostor no la adivine!',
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
