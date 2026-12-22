part of '../play_screen.dart';

class _FaceDownCard extends StatelessWidget {
  const _FaceDownCard({required this.player});

  final Player player;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        color: p.cardInk,
        boxShadow: [hardShadow(p, dy: 8)],
      ),
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(21),
          color: p.aurora[0],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(15),
          child: Stack(
            children: [
              Positioned(
                right: -46,
                top: -30,
                child: Transform.rotate(
                  angle: -0.6,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < 3; i++)
                        Container(
                          width: 14,
                          height: 190,
                          margin: const EdgeInsets.only(right: 16),
                          color: p.card.withValues(alpha: 0.16),
                        ),
                    ],
                  ),
                ),
              ),
              Center(
                child: Container(
                  width: 120,
                  height: 120,
                  decoration: BoxDecoration(
                    color: p.card,
                    shape: BoxShape.circle,
                    border: Border.all(color: p.cardInk, width: 3),
                    boxShadow: [hardShadow(p, dy: 4)],
                  ),
                  child: Center(
                    child: SuspectAvatar(
                      suspect: player.suspect,
                      expression: Expression.closed,
                      size: 94,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RevealedCard extends StatelessWidget {
  const _RevealedCard({
    required this.card,
    required this.player,
    required this.category,
    required this.mode,
    this.gridWords,
  });

  final RoleCard card;
  final Player player;
  final Category? category;
  final GameMode mode;
  final List<String>? gridWords;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final isDrawing = mode == GameMode.drawing;
    final isQuestions = mode == GameMode.questions;
    if (mode == GameMode.camaleon) {
      final grid = gridWords ?? const <String>[];
      if (card.isMrWhite) {
        return HoloFrame(
          borderRadius: 24,
          borderWidth: 3,
          faceColor: p.cardInk,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: _FitCardContent(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Sos MR. WHITE',
                  textAlign: TextAlign.center,
                  style: TextStyle(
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
                  key: const ValueKey('word-grid'),
                  words: grid,
                  columns: 2,
                  cellHeight: 28,
                ),
              ],
            ),
          ),
        );
      }
      if (card.isImpostor) {
        return HoloFrame(
          borderRadius: 24,
          borderWidth: 3,
          faceColor: p.cardInk,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: _FitCardContent(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Sos el CAMALEÓN',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 28,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.8,
                    color: p.accent,
                  ),
                ),
                const SizedBox(height: 10),
                WordGrid(
                  key: const ValueKey('word-grid'),
                  words: grid,
                  columns: 2,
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
            ),
          ),
        );
      }
      return HoloFrame(
        borderRadius: 24,
        borderWidth: 3,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: _FitCardContent(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (card.isBufon) ...[
                Text(
                  'Sos el BUFÓN',
                  textAlign: TextAlign.center,
                  style: TextStyle(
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
                    card.text ?? '',
                    style: TextStyle(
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
                key: const ValueKey('word-grid'),
                words: grid,
                highlighted: card.text,
                columns: 2,
                cellHeight: 28,
                darkCells: true,
              ),
            ],
          ),
        ),
      );
    }
    if (mode == GameMode.infiltrado) {
      if (card.isMaestro) {
        return HoloFrame(
          borderRadius: 24,
          borderWidth: 3,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: _FitCardContent(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SuspectAvatar(
                  suspect: player.suspect,
                  expression: Expression.normal,
                  size: 78,
                ),
                const SizedBox(height: 4),
                Text(
                  'Sos el MAESTRO',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 28,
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
                      card.text ?? '',
                      style: TextStyle(
                        fontSize: 48,
                        height: 0.95,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -2,
                        color: p.cardInk,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }
      if (card.isInfiltrado) {
        return HoloFrame(
          borderRadius: 24,
          borderWidth: 3,
          faceColor: p.cardInk,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: _FitCardContent(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SuspectAvatar(
                  suspect: player.suspect,
                  expression: Expression.impostor,
                  size: 74,
                ),
                const SizedBox(height: 4),
                Text(
                  'Sos el INFILTRADO',
                  textAlign: TextAlign.center,
                  style: TextStyle(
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
                      card.text ?? '',
                      style: TextStyle(
                        fontSize: 44,
                        height: 0.95,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -2,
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
            ),
          ),
        );
      }
      return HoloFrame(
        borderRadius: 24,
        borderWidth: 3,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: _FitCardContent(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SuspectAvatar(
                suspect: player.suspect,
                expression: Expression.closed,
                size: 66,
              ),
              const SizedBox(height: 6),
              Text(
                'No sabés la palabra',
                textAlign: TextAlign.center,
                style: TextStyle(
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
          ),
        ),
      );
    }
    if (mode == GameMode.dosPalabras && !card.isMrWhite) {
      final words = [
        card.text ?? '',
        if (card.secondWord != null) card.secondWord!,
      ];
      if (card.isImpostor) {
        return HoloFrame(
          borderRadius: 24,
          borderWidth: 3,
          faceColor: p.cardInk,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: _FitCardContent(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                SuspectAvatar(
                  suspect: player.suspect,
                  expression: Expression.impostor,
                  size: 74,
                ),
                const SizedBox(height: 2),
                Text(
                  'Sos el IMPOSTOR',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 26,
                    height: 1,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.8,
                    color: p.accent,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: p.accent,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'CATEGORÍA',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1,
                          color: p.onAccent,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        (card.categoryName ?? '').toUpperCase(),
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w900,
                          color: p.onAccent,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        card.text ?? '',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w900,
                          color: p.onAccent,
                        ),
                      ),
                    ],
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
            ),
          ),
        );
      }
      return HoloFrame(
        borderRadius: 24,
        borderWidth: 3,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: _FitCardContent(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (card.isBufon) ...[
                Text(
                  'Sos el BUFÓN',
                  textAlign: TextAlign.center,
                  style: TextStyle(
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
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: p.cardInk,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  (card.categoryName ?? '').toUpperCase(),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.4,
                    color: p.card,
                  ),
                ),
              ),
              const SizedBox(height: 8),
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
                          fontSize: 44,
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
                  fontSize: 13,
                  height: 1.3,
                  fontWeight: FontWeight.w800,
                  color: p.cardInk.withValues(alpha: 0.78),
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (card.isMrWhite) {
      return HoloFrame(
        borderRadius: 24,
        borderWidth: 3,
        faceColor: p.cardInk,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: _FitCardContent(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              SuspectAvatar(
                suspect: player.suspect,
                expression: Expression.impostor,
                size: 86,
              ),
              const SizedBox(height: 6),
              Text(
                'Sos MR. WHITE',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 32,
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
                  fontSize: 16,
                  height: 1.3,
                  fontWeight: FontWeight.w800,
                  color: p.card,
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (card.isBufon) {
      if (isQuestions) {
        return HoloFrame(
          borderRadius: 24,
          borderWidth: 3,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: _FitCardContent(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'TU PREGUNTA',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.4,
                    color: p.cardInk.withValues(alpha: 0.72),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  card.text ?? '',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 24,
                    height: 1.15,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.6,
                    color: p.cardInk,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Sos el BUFÓN',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 24,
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
            ),
          ),
        );
      }
      return HoloFrame(
        borderRadius: 24,
        borderWidth: 3,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: _FitCardContent(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: p.cardInk,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  (card.categoryName ?? '').toUpperCase(),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.4,
                    color: p.card,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              SizedBox(
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    card.text ?? '',
                    style: TextStyle(
                      fontSize: 48,
                      height: 0.95,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -2,
                      color: p.cardInk,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Sos el BUFÓN',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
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
          ),
        ),
      );
    }
    if (isQuestions) {
      return HoloFrame(
        borderRadius: 24,
        borderWidth: 3,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: _FitCardContent(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                'TU PREGUNTA',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w900,
                  letterSpacing: 1.4,
                  color: p.cardInk.withValues(alpha: 0.72),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                card.text ?? '',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 26,
                  height: 1.15,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -0.6,
                  color: p.cardInk,
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (!card.showsImpostorLabel) {
      return HoloFrame(
        borderRadius: 24,
        borderWidth: 3,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: _FitCardContent(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                categoryEmoji(category!.icon),
                style: const TextStyle(fontSize: 44),
              ),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: p.cardInk,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: Text(
                  (card.categoryName ?? '').toUpperCase(),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.4,
                    color: p.card,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    card.text ?? '',
                    style: TextStyle(
                      fontSize: 56,
                      height: 0.95,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -2,
                      color: p.cardInk,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isDrawing
                    ? 'Dibujala sin decirla. ¡Que el impostor no la adivine!'
                    : 'Describila con una palabra, sin decirla. ¡Que el impostor no la adivine!',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: p.cardInk.withValues(alpha: 0.78),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return HoloFrame(
      borderRadius: 24,
      borderWidth: 3,
      faceColor: p.cardInk,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: _FitCardContent(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            SuspectAvatar(
              suspect: player.suspect,
              expression: Expression.impostor,
              size: 96,
            ),
            const SizedBox(height: 2),
            Text(
              'Sos el',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: p.card.withValues(alpha: 0.86),
              ),
            ),
            Text(
              'IMPOSTOR',
              style: TextStyle(
                fontSize: 38,
                height: 1,
                fontWeight: FontWeight.w900,
                letterSpacing: -1,
                color: p.accent,
              ),
            ),
            const SizedBox(height: 8),
            if (card.text != null)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: p.accent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TU PISTA · ${(card.categoryName ?? '').toUpperCase()}',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                        color: p.onAccent,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      card.text!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        color: p.onAccent,
                      ),
                    ),
                  ],
                ),
              )
            else if (isDrawing)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: p.accent,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'CATEGORÍA',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 1,
                        color: p.onAccent,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      (card.categoryName ?? '').toUpperCase(),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w900,
                        color: p.onAccent,
                      ),
                    ),
                  ],
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                child: Text(
                  'Sin pista: escuchá y mezclate.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: p.card.withValues(alpha: 0.86),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Lays the card content out at a fixed design width and scales it to fill
/// the card, larger on big phones and smaller on short screens.
class _FitCardContent extends StatelessWidget {
  const _FitCardContent({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(width: 250, child: child),
      ),
    );
  }
}
