part of '../play_screen.dart';

/// Screens from the deal until the vote.
extension _RoundViews on _PlayScreenState {
  Widget _buildGrid(BuildContext context, ImpostorPalette p) {
    final grid = _round.camaleonGrid!;
    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _roundChip(p),
                const SizedBox(height: 10),
                Text(
                  'ESTAS SON LAS 16 PALABRAS',
                  textAlign: TextAlign.center,
                  style: kickerStyle(p, color: p.accent).copyWith(fontSize: 13),
                ),
                const SizedBox(height: 6),
                Text(
                  _round.category!.name,
                  textAlign: TextAlign.center,
                  style: titleStyle(p, size: 30),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) => SingleChildScrollView(
                      child: WordGrid(
                        key: const ValueKey('word-grid'),
                        words: grid,
                        columns: 2,
                        // Eight rows and their gaps share the height.
                        cellHeight: ((box.maxHeight - 35) / 8).clamp(36, 68),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: PillButton(
            label: 'Repartir cartas',
            expand: true,
            fitLabel: true,
            onPressed: _startHandoff,
          ),
        ),
      ],
    );
  }

  Widget _buildMaestro(BuildContext context, ImpostorPalette p) {
    final maestro = _game.settings.players[_round.maestro!];
    return Column(
      children: [
        Expanded(
          child: _FillScroll(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
            children: [
              _roundChip(p),
              const Spacer(),
              const SizedBox(height: 14),
              Center(
                child: _ImpostorBadge(
                  player: maestro,
                  size: 132,
                  expression: Expression.normal,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                '${maestro.name} es el MAESTRO',
                textAlign: TextAlign.center,
                style: titleStyle(p, size: 36),
              ),
              const SizedBox(height: 10),
              Text(
                'El Maestro sabe la palabra y solo responde Sí, No o No sé.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 15,
                  height: 1.3,
                  fontWeight: FontWeight.w700,
                  color: p.soft,
                ),
              ),
              const Spacer(flex: 2),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: PillButton(
            label: 'Repartir cartas',
            expand: true,
            fitLabel: true,
            onPressed: _startHandoff,
          ),
        ),
      ],
    );
  }

  Widget _buildInfiltradoQuestions(BuildContext context, ImpostorPalette p) {
    final category = _round.category!;
    final maestro = _game.settings.players[_round.maestro!];
    return Column(
      children: [
        Expanded(
          child: _FillScroll(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
            children: [
              _roundChip(p),
              const Spacer(),
              const SizedBox(height: 14),
              Text(
                'CATEGORÍA',
                textAlign: TextAlign.center,
                style: kickerStyle(p, color: p.accent).copyWith(fontSize: 13),
              ),
              const SizedBox(height: 6),
              Text(
                category.name,
                textAlign: TextAlign.center,
                style: titleStyle(p, size: 38),
              ),
              const SizedBox(height: 20),
              Center(
                child: VoteCountdown(
                  key: ValueKey('infiltrado-countdown-$_voteSerial'),
                  seconds: 240,
                  ring: true,
                  onTimeout: _timeOutInfiltrado,
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  SuspectAvatar(suspect: maestro.suspect, size: 56),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(
                      '${maestro.name} es el Maestro.\nSolo dice sí, no o no sé.',
                      style: TextStyle(
                        fontSize: 14,
                        height: 1.3,
                        fontWeight: FontWeight.w800,
                        color: p.foreground,
                      ),
                    ),
                  ),
                ],
              ),
              const Spacer(flex: 2),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: PillButton(
            label: '¡La adivinaron!',
            expand: true,
            fitLabel: true,
            onPressed: _infiltradoGuessed,
          ),
        ),
      ],
    );
  }

  Widget _buildHandoff(BuildContext context, ImpostorPalette p) {
    final players = _game.settings.players;
    final alive = _handoffPlayers;
    final playerIndex = alive[_handoffIndex];
    final player = players[playerIndex];
    final card = _round.cardFor(playerIndex);
    final isLast = _handoffIndex == alive.length - 1;
    final nextName = isLast ? null : players[alive[_handoffIndex + 1]].name;
    final isDrawing = _game.settings.mode == GameMode.drawing;
    final isQuestions = _game.settings.mode == GameMode.questions;
    final isInfiltrado = _game.settings.mode == GameMode.infiltrado;
    const liftLabel = 'Levantá la carta para espiar';

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              GlassIconButton(
                icon: Icon(Icons.close, size: 18, color: p.foreground),
                tooltip: 'Salir de la partida',
                onTap: () => Navigator.of(context).maybePop(),
              ),
              const SizedBox(width: 10),
              Expanded(child: _roundChip(p)),
              Text(
                '${_handoffIndex + 1}/${alive.length}',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: p.soft,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < alive.length; i++)
                Expanded(
                  child: Container(
                    height: 6,
                    margin: EdgeInsets.only(
                      right: i == alive.length - 1 ? 0 : 5,
                    ),
                    decoration: BoxDecoration(
                      color: i <= _handoffIndex
                          ? p.accent
                          : p.foreground.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(9),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'ESTA CARTA ES PARA',
            textAlign: TextAlign.center,
            style: kickerStyle(p).copyWith(fontSize: 12),
          ),
          const SizedBox(height: 4),
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                player.name,
                style: TextStyle(
                  fontSize: 58,
                  height: 0.95,
                  fontWeight: FontWeight.w900,
                  letterSpacing: -2.4,
                  color: p.accent,
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: LayoutBuilder(
              builder: (context, box) {
                final height = box.maxHeight;
                final width = math.min(box.maxWidth * 0.86, height * 0.74);
                final cardHeight = math.min(height, width / 0.74);
                _maxLift = cardHeight * 0.92;
                final progress = (_lift / _maxLift).clamp(0.0, 1.0);
                return GestureDetector(
                  key: const ValueKey('handoff-card'),
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragStart: _liftStart,
                  onVerticalDragUpdate: _liftUpdate,
                  onVerticalDragEnd: _liftEnd,
                  onVerticalDragCancel: _liftEnd,
                  child: Center(
                    child: SizedBox(
                      width: width,
                      height: cardHeight,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          // The role sits under the card and only exists while
                          // the card is lifted, so nothing leaks at rest.
                          if (_lift > 0)
                            Positioned.fill(
                              child: _RevealedCard(
                                card: card,
                                player: player,
                                category: _round.category,
                                mode: _game.settings.mode,
                                gridWords: _round.camaleonGrid,
                              ),
                            ),
                          Positioned.fill(
                            child: Transform.translate(
                              offset: Offset(0, -_lift),
                              child: Transform.rotate(
                                angle: -0.12 * progress,
                                alignment: Alignment.bottomLeft,
                                child: _FaceDownCard(player: player),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 14),
          Semantics(
            label: liftLabel,
            child: Container(
              constraints: const BoxConstraints(minHeight: 56),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: _pressing ? p.card : p.glass,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: _pressing ? p.accent : p.edge,
                  width: _pressing ? 2 : 1,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: p.accent,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: p.cardInk, width: 1.5),
                    ),
                    child: Icon(
                      Icons.keyboard_double_arrow_up,
                      size: 24,
                      color: p.onAccent,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      liftLabel,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        letterSpacing: -0.2,
                        color: _pressing ? p.cardInk : p.foreground,
                      ),
                    ),
                  ),
                ],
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
          const SizedBox(height: 10),
          SizedBox(
            height: 56,
            child: _revealedOnce
                ? PillButton(
                    label: isLast
                        ? (isDrawing
                              ? 'Empezar a dibujar'
                              : isQuestions
                              ? 'Empezar ronda de preguntas'
                              : isInfiltrado
                              ? 'Empezar a preguntar'
                              : 'Empezar ronda de pistas')
                        : 'Listo, pasar a $nextName',
                    expand: true,
                    fitLabel: true,
                    onPressed: isLast ? _enterClue : _advanceHandoff,
                  )
                : null,
          ),
        ],
      ),
    );
  }

  Widget _buildClue(BuildContext context, ImpostorPalette p) {
    final players = _game.settings.players;
    final order = _round.activeOrder;
    final speaker = players[order[_speakerIndex]];
    final isLast = _speakerIndex == order.length - 1;

    return Column(
      children: [
        Expanded(
          child: _FillScroll(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
            children: [
              _roundChip(p),
              const SizedBox(height: 10),
              GlassPanel(
                borderRadius: 28,
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    SuspectAvatar(
                      suspect: speaker.suspect,
                      expression: Expression.normal,
                      size: 92,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('AHORA HABLA', style: kickerStyle(p)),
                          const SizedBox(height: 3),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              speaker.name,
                              maxLines: 1,
                              style: titleStyle(p, size: 34),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Una palabra o una frase corta',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: p.soft,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              const SizedBox(height: 14),
              _CountdownRing(secondsLeft: _secondsLeft),
              const SizedBox(height: 14),
              const Spacer(),
              for (var i = 0; i < order.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: _QueueItem(
                    number: i + 1,
                    player: players[order[i]],
                    isCurrent: i == _speakerIndex,
                    isDone: i < _speakerIndex,
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: PillButton(
            label: isLast
                ? 'Ir a votar'
                : 'Siguiente: ${players[order[_speakerIndex + 1]].name}',
            expand: true,
            fitLabel: true,
            onPressed: isLast ? _enterVote : _nextSpeaker,
          ),
        ),
      ],
    );
  }

  Widget _buildAnswer(BuildContext context, ImpostorPalette p) {
    final players = _game.settings.players;
    final order = _round.activeOrder;
    final speaker = players[order[_speakerIndex]];
    final isLast = _speakerIndex == order.length - 1;

    return Column(
      children: [
        Expanded(
          child: _FillScroll(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
            children: [
              _roundChip(p),
              const SizedBox(height: 10),
              GlassPanel(
                borderRadius: 28,
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    SuspectAvatar(
                      suspect: speaker.suspect,
                      expression: Expression.normal,
                      size: 92,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('AHORA RESPONDE', style: kickerStyle(p)),
                          const SizedBox(height: 3),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text(
                              speaker.name,
                              maxLines: 1,
                              style: titleStyle(p, size: 34),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Respondé en voz alta, corto.',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: p.soft,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              const SizedBox(height: 14),
              for (var i = 0; i < order.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: _QueueItem(
                    number: i + 1,
                    player: players[order[i]],
                    isCurrent: i == _speakerIndex,
                    isDone: i < _speakerIndex,
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: PillButton(
            label: isLast
                ? 'Revelar la pregunta'
                : 'Siguiente: ${players[order[_speakerIndex + 1]].name}',
            expand: true,
            fitLabel: true,
            onPressed: _nextAnswer,
          ),
        ),
      ],
    );
  }

  Widget _buildRevealQuestion(BuildContext context, ImpostorPalette p) {
    final question = _round.questionPair!.citizens;
    return Column(
      children: [
        Expanded(
          child: _FillScroll(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            children: [
              _roundChip(p),
              const Spacer(),
              const SizedBox(height: 16),
              Text(
                'LA PREGUNTA ERA',
                textAlign: TextAlign.center,
                style: kickerStyle(p, color: p.accent).copyWith(fontSize: 13),
              ),
              const SizedBox(height: 14),
              HoloFrame(
                borderRadius: 24,
                borderWidth: 3,
                padding: const EdgeInsets.all(18),
                child: Text(
                  question,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 26,
                    height: 1.15,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.8,
                    color: p.cardInk,
                  ),
                ),
              ),
              const Spacer(flex: 2),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: PillButton(
            label: 'Ir a votar',
            expand: true,
            fitLabel: true,
            onPressed: _enterVote,
          ),
        ),
      ],
    );
  }

  Widget _buildDrawing(BuildContext context, ImpostorPalette p) {
    final players = _game.settings.players;
    final order = _round.activeOrder;
    final playerIndex = order[_drawTurn];
    final player = players[playerIndex];
    final lastTurn = _drawTurn == order.length - 1;
    final lastLap = _lap == _lapTotal - 1;
    final nextIndex = !lastTurn
        ? order[_drawTurn + 1]
        : (!lastLap ? order.first : null);
    final confirmLabel = nextIndex == null
        ? 'Ir a votar'
        : 'Listo, sigue ${players[nextIndex].name}';
    final hasStroke = _pendingStroke != null;

    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    GlassIconButton(
                      icon: Icon(Icons.close, size: 18, color: p.foreground),
                      tooltip: 'Salir de la partida',
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: _roundChip(p)),
                    Opacity(
                      opacity: hasStroke ? 1 : 0.4,
                      child: GlassIconButton(
                        icon: Icon(Icons.undo, size: 20, color: p.foreground),
                        tooltip: 'Borrar trazo',
                        onTap: hasStroke ? _clearStroke : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(
                    children: [
                      SuspectAvatar(
                        suspect: player.suspect,
                        expression: Expression.normal,
                        size: 48,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Vuelta ${_lap + 1} de $_lapTotal',
                              style: kickerStyle(p),
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Dibuja: ${player.name}',
                                maxLines: 1,
                                style: titleStyle(p, size: 24),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) => DrawingCanvas(
                      key: const ValueKey('drawing-canvas'),
                      strokes: _strokes,
                      pendingStroke: _pendingStroke,
                      activeColor: player.suspect.color,
                      onStrokeComplete: _onStrokeComplete,
                      aspectRatio: _drawingAspect ??=
                          (box.maxWidth / box.maxHeight).clamp(0.5, 1.4),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: PillButton(
            label: confirmLabel,
            expand: true,
            height: 54,
            fitLabel: true,
            onPressed: hasStroke ? _confirmStroke : null,
          ),
        ),
      ],
    );
  }
}
