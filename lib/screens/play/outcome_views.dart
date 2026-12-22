part of '../play_screen.dart';

/// The vote and every screen that follows from it.
extension _OutcomeViews on _PlayScreenState {
  Widget _buildVote(BuildContext context, ImpostorPalette p) {
    final players = _game.settings.players;
    final selected = _selectedAccused;
    final isInfiltrado = _game.settings.mode == GameMode.infiltrado;
    final alive = [
      for (var i = 0; i < players.length; i++)
        if (!_round.eliminated.contains(i) &&
            !(isInfiltrado && i == _round.maestro))
          i,
    ];
    final twoColumns = alive.length <= 4;
    final avatarSize = twoColumns ? 96.0 : 66.0;

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _roundChip(p),
                const SizedBox(height: 12),
                Text(
                  isInfiltrado
                      ? '¿Quién es el infiltrado?'
                      : '¿Quién es el impostor?',
                  style: titleStyle(p, size: 36),
                ),
                const SizedBox(height: 6),
                Text(
                  'Decidan en voz alta y marquen al más votado.',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: p.soft,
                  ),
                ),
                if (_game.settings.contrarreloj) ...[
                  const SizedBox(height: 12),
                  VoteCountdown(
                    key: ValueKey('vote-countdown-$_voteSerial'),
                    onTimeout: _timeOutVote,
                  ),
                ],
                if (_game.settings.mode == GameMode.camaleon) ...[
                  const SizedBox(height: 14),
                  WordGrid(
                    key: const ValueKey('word-grid'),
                    words: _round.camaleonGrid!,
                    cellHeight: 40,
                  ),
                ],
                if (_game.settings.mode == GameMode.drawing) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    height: 160,
                    child: DrawingCanvas(
                      key: const ValueKey('drawing-canvas'),
                      strokes: _strokes,
                    ),
                  ),
                ],
                const SizedBox(height: 18),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  clipBehavior: Clip.none,
                  itemCount: alive.length,
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: twoColumns ? 2 : 3,
                    mainAxisExtent: twoColumns ? 200 : 158,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 14,
                  ),
                  itemBuilder: (context, slot) {
                    final index = alive[slot];
                    final isSelected = selected == index;
                    return Padding(
                      padding: EdgeInsets.only(top: isSelected ? 0 : 6),
                      child: Transform.translate(
                        offset: isSelected ? const Offset(0, -8) : Offset.zero,
                        child: Transform.rotate(
                          angle: isSelected ? -0.03 : 0,
                          child: HoloFrame(
                            borderRadius: 20,
                            borderWidth: 2.5,
                            padding: const EdgeInsets.all(8),
                            onTap: () => _selectAccused(index),
                            semanticLabel: 'Votar a ${players[index].name}',
                            child: Stack(
                              children: [
                                Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SuspectAvatar(
                                        suspect: players[index].suspect,
                                        expression: Expression.suspicion,
                                        size: avatarSize,
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        players[index].name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w900,
                                          color: p.cardInk,
                                        ),
                                      ),
                                      if (isSelected) ...[
                                        const SizedBox(height: 4),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 3,
                                          ),
                                          decoration: BoxDecoration(
                                            color: p.accent,
                                            borderRadius: BorderRadius.circular(
                                              99,
                                            ),
                                          ),
                                          child: Text(
                                            'ELEGIDO',
                                            style: TextStyle(
                                              fontSize: 10.5,
                                              fontWeight: FontWeight.w900,
                                              letterSpacing: 0.7,
                                              color: p.onAccent,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: PillButton(
            label: selected == null
                ? 'Revelar a…'
                : 'Revelar a ${players[selected].name}',
            expand: true,
            onPressed: selected == null ? null : _revealAccused,
          ),
        ),
      ],
    );
  }

  Widget _buildEliminated(BuildContext context, ImpostorPalette p) {
    final players = _game.settings.players;
    final out = players[_accused!];
    final wasImpostor = _round.impostors.contains(_accused);
    final wasMrWhite = _round.mrWhite == _accused;
    final wasBufon = _round.bufon == _accused;
    final special = wasImpostor || wasMrWhite || wasBufon;
    final left = _round.impostorsLeft;
    final leftText = left == 1
        ? 'Todavía queda 1 impostor.'
        : 'Todavía quedan $left impostores.';

    return Column(
      children: [
        Expanded(
          child: _FillScroll(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            children: [
              _roundChip(p),
              const Spacer(),
              const SizedBox(height: 16),
              Center(
                child: Container(
                  width: 150,
                  height: 150,
                  decoration: BoxDecoration(
                    color: p.card,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: (special ? p.accent : p.foreground).withValues(
                          alpha: 0.35,
                        ),
                        spreadRadius: 5,
                      ),
                    ],
                  ),
                  child: Center(
                    child: SuspectAvatar(
                      suspect: out.suspect,
                      expression: wasBufon
                          ? Expression.happy
                          : special
                          ? Expression.impostor
                          : Expression.closed,
                      size: 116,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text(
                wasImpostor
                    ? '¡ERA IMPOSTOR!'
                    : wasBufon
                    ? '¡ERA EL BUFÓN!'
                    : wasMrWhite
                    ? '¡ERA MR. WHITE!'
                    : '¡ERA INOCENTE!',
                textAlign: TextAlign.center,
                style: titleStyle(
                  p,
                  size: 40,
                  color: special ? p.accent : p.foreground,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '${out.name} queda afuera. $leftText',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  height: 1.3,
                  fontWeight: FontWeight.w800,
                  color: p.soft,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                _game.settings.mode == GameMode.drawing
                    ? 'Misma palabra: den otra vuelta de dibujo.'
                    : _game.settings.mode == GameMode.questions
                    ? 'Nueva pregunta para los que quedan.'
                    : 'Misma palabra: den otra vuelta de pistas.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: p.dim,
                ),
              ),
              const Spacer(flex: 2),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: PillButton(
            label: _game.settings.mode == GameMode.drawing
                ? 'Otra vuelta de dibujo'
                : _game.settings.mode == GameMode.questions
                ? 'Otra ronda de preguntas'
                : 'Otra ronda de pistas',
            expand: true,
            onPressed: _enterClue,
          ),
        ),
      ],
    );
  }

  Widget _buildResult(BuildContext context, ImpostorPalette p) {
    final result = _round.result;
    if (result == null) return _buildEscapeGuess(context, p);
    final players = _game.settings.players;
    final accused = _accused == null ? null : players[_accused!];
    final mrWhiteWon = result.mrWhiteWon;
    final bufonWon = result.bufonWon;
    final isInfiltrado = _game.settings.mode == GameMode.infiltrado;
    final isDosPalabras = _game.settings.mode == GameMode.dosPalabras;
    final infiltradoSeat = _round.infiltrado;
    final soloWinner = mrWhiteWon
        ? _round.mrWhite
        : bufonWon
        ? _round.bufon
        : null;
    final headline = isInfiltrado
        ? (result.infiltradoTimedOut
              ? '¡NADIE LA ADIVINÓ!'
              : result.infiltradoCaught
              ? '¡ATRAPARON AL INFILTRADO!'
              : '¡GANÓ EL INFILTRADO!')
        : result.timedOut
        ? '¡SE ACABÓ EL TIEMPO!'
        : mrWhiteWon
        ? '¡GANÓ MR. WHITE!'
        : bufonWon
        ? '¡GANÓ EL BUFÓN!'
        : result.citizensWin
        ? '¡LO ATRAPARON!'
        : result.escapeGuessed
        ? '¡ADIVINÓ LA PALABRA!'
        : _round.impostors.length > 1
        ? '¡SE ESCAPARON!'
        : '¡SE ESCAPÓ!';
    final impostors = _round.impostors.toList()..sort();
    final badgePlayers = isInfiltrado
        ? [infiltradoSeat!]
        : soloWinner != null
        ? [soloWinner]
        : impostors;
    final badgeExpression = isInfiltrado
        ? (result.infiltradoWon ? Expression.happy : Expression.impostor)
        : bufonWon
        ? Expression.happy
        : Expression.impostor;
    final winners = result.gains.keys.toSet();
    final badgeSize = badgePlayers.length > 1 ? 96.0 : 132.0;

    final content = Column(
      children: [
        Expanded(
          child: _FillScroll(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
            children: [
              _roundChip(p),
              const Spacer(),
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  for (final index in badgePlayers)
                    _ImpostorBadge(
                      player: players[index],
                      size: badgeSize,
                      expression: badgeExpression,
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                headline,
                textAlign: TextAlign.center,
                style: titleStyle(p, size: 40, color: p.accent),
              ),
              const SizedBox(height: 6),
              if (isInfiltrado)
                Text(
                  'El infiltrado era ${players[infiltradoSeat!].name}',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: p.foreground,
                  ),
                )
              else if (mrWhiteWon)
                Text(
                  '${players[soloWinner!].name} adivinó la palabra y ganó solo con ${result.gains[soloWinner]} puntos.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: p.foreground,
                  ),
                )
              else if (bufonWon)
                Text(
                  '¡ERA EL BUFÓN!',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: p.foreground,
                  ),
                )
              else
                Text(
                  _impostorSentence(players, impostors),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: p.foreground,
                  ),
                ),
              if (!result.citizensWin &&
                  !result.escapeGuessed &&
                  soloWinner == null &&
                  accused != null)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    'Acusaron a ${accused.name}',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: p.soft,
                    ),
                  ),
                ),
              const Spacer(),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: p.foreground.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(
                    (_game.settings.mode == GameMode.questions || isDosPalabras)
                        ? 24
                        : 99,
                  ),
                  border: Border.all(color: p.edge),
                ),
                child: _game.settings.mode == GameMode.questions
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('LA PREGUNTA ERA', style: kickerStyle(p)),
                          const SizedBox(height: 6),
                          Text(
                            _round.questionPair!.citizens,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 20,
                              height: 1.2,
                              fontWeight: FontWeight.w900,
                              color: p.accent,
                            ),
                          ),
                        ],
                      )
                    : isDosPalabras
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text('LAS PALABRAS ERAN', style: kickerStyle(p)),
                          const SizedBox(height: 6),
                          Wrap(
                            alignment: WrapAlignment.center,
                            spacing: 12,
                            runSpacing: 4,
                            children: [
                              for (final word in _round.dosPalabras!)
                                Text(
                                  word,
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 24,
                                    fontWeight: FontWeight.w900,
                                    color: p.accent,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      )
                    : Row(
                        children: [
                          Expanded(
                            child: Text(
                              'LA PALABRA ERA',
                              style: kickerStyle(p),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Flexible(
                            flex: 2,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerRight,
                              child: Text(
                                _round.word!.word,
                                style: TextStyle(
                                  fontSize: 26,
                                  fontWeight: FontWeight.w900,
                                  color: p.accent,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
              ),
              if (_game.settings.mode == GameMode.camaleon) ...[
                const SizedBox(height: 14),
                WordGrid(
                  key: const ValueKey('word-grid'),
                  words: _round.camaleonGrid!,
                  highlighted: _round.word!.word,
                  cellHeight: 38,
                ),
              ],
              if (_game.settings.mode == GameMode.drawing) ...[
                const SizedBox(height: 14),
                SizedBox(
                  height: 170,
                  child: DrawingCanvas(
                    key: const ValueKey('drawing-canvas'),
                    strokes: _strokes,
                  ),
                ),
              ],
              const Spacer(),
              const SizedBox(height: 14),
              _Podium(
                players: players,
                scores: _game.scores,
                winners: winners,
                gains: result.gains,
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: Row(
            children: [
              Expanded(
                child: PillButton(
                  label: 'Marcador',
                  ghost: true,
                  height: 54,
                  onPressed: _showScoreSheet,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: PillButton(
                  label: _game.isOver ? 'Ver ganadores' : 'Otra ronda',
                  height: 54,
                  onPressed: _game.isOver ? _showFinalPodium : _nextRound,
                ),
              ),
            ],
          ),
        ),
      ],
    );

    if (!ImpostorScope.of(context).animations) return content;
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(child: _ConfettiOverlay(palette: p)),
        ),
        content,
      ],
    );
  }

  Widget _buildEscapeGuess(BuildContext context, ImpostorPalette p) {
    final players = _game.settings.players;
    final accused = players[_accused!];
    final isMrWhite = _round.mrWhite == _accused;
    final isDosPalabras = _game.settings.mode == GameMode.dosPalabras;
    final escapePrompt = isDosPalabras
        ? (isMrWhite
              ? '¿Adivinó alguna de las dos palabras?'
              : '¿Adivinó la palabra que le faltaba?')
        : _game.settings.mode == GameMode.camaleon
        ? '${accused.name} toca en la grilla cuál cree que era la palabra.'
        : '${accused.name} dice en voz alta cuál cree que era la palabra. ¿Acertó?';

    return _FillScroll(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
      children: [
        _roundChip(p),
        const Spacer(),
        const SizedBox(height: 16),
        Center(child: _ImpostorBadge(player: accused, size: 150)),
        const SizedBox(height: 14),
        if (isMrWhite) ...[
          Text(
            '¡ERA MR. WHITE!',
            textAlign: TextAlign.center,
            style: titleStyle(p, size: 36, color: p.accent),
          ),
          const SizedBox(height: 6),
          Center(child: Text(accused.name, style: titleStyle(p, size: 26))),
          const SizedBox(height: 6),
          Text(
            'Si adivina la palabra, gana solo.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: p.soft,
            ),
          ),
        ] else ...[
          Center(child: Text(accused.name, style: titleStyle(p, size: 42))),
          const SizedBox(height: 6),
          Text(
            '¡Era impostor! Si adivina la palabra, ganan los impostores.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: p.soft,
            ),
          ),
        ],
        const Spacer(),
        const SizedBox(height: 16),
        GlassPanel(
          borderRadius: 28,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'ÚLTIMA CHANCE',
                style: kickerStyle(p, color: p.accent).copyWith(fontSize: 12),
              ),
              const SizedBox(height: 8),
              Text(
                escapePrompt,
                style: TextStyle(
                  fontSize: 18,
                  height: 1.3,
                  fontWeight: FontWeight.w800,
                  color: p.foreground,
                ),
              ),
              const SizedBox(height: 16),
              if (_game.settings.mode == GameMode.camaleon)
                WordGrid(
                  key: const ValueKey('word-grid'),
                  words: _round.camaleonGrid!,
                  cellHeight: 44,
                  onWordTap: (word) => _finishEscape(
                    normalizeWord(word) == normalizeWord(_round.word!.word),
                  ),
                )
              else
                Row(
                  children: [
                    Expanded(
                      child: _ChoiceButton(
                        label: 'Sí, acertó',
                        primary: false,
                        onTap: () => _finishEscape(true),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _ChoiceButton(
                        label: 'No acertó',
                        primary: true,
                        onTap: () => _finishEscape(false),
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFinalPodium(BuildContext context, ImpostorPalette p) {
    final players = _game.settings.players;
    final entries =
        [
          for (var i = 0; i < players.length; i++)
            (index: i, score: _game.scores[i]!),
        ]..sort((a, b) {
          final byScore = b.score.compareTo(a.score);
          return byScore != 0 ? byScore : a.index.compareTo(b.index);
        });
    final topScore = entries.first.score;
    final winnerNames = [
      for (final e in entries)
        if (e.score == topScore) players[e.index].name,
    ];
    final winnerSentence = winnerNames.length == 1
        ? '${winnerNames.first} ganó con $topScore puntos'
        : '${winnerNames.join(' y ')} empataron con $topScore puntos';

    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    GlassIconButton(
                      icon: Icon(
                        Icons.arrow_back,
                        size: 18,
                        color: p.foreground,
                      ),
                      tooltip: 'Volver',
                      onTap: () => Navigator.of(context).pop(),
                    ),
                    const SizedBox(width: 10),
                    Text('Podio final', style: titleStyle(p, size: 26)),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  '¡Ganadores!',
                  textAlign: TextAlign.center,
                  style: titleStyle(p, size: 34),
                ),
                const SizedBox(height: 4),
                Text(
                  winnerSentence,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: p.soft,
                  ),
                ),
                const SizedBox(height: 18),
                _Podium(
                  players: players,
                  scores: _game.scores,
                  winners: const {},
                ),
                const SizedBox(height: 18),
                for (var rank = 0; rank < entries.length; rank++)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 24,
                          child: Text(
                            '${1 + entries.where((e) => e.score > entries[rank].score).length}',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: p.soft,
                              fontSize: 12,
                            ),
                          ),
                        ),
                        SuspectAvatar(
                          suspect: players[entries[rank].index].suspect,
                          expression: Expression.happy,
                          size: 32,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            players[entries[rank].index].name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: p.foreground,
                            ),
                          ),
                        ),
                        Text(
                          '${entries[rank].score}',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: p.accent,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              PillButton(
                label: 'Jugar de nuevo',
                expand: true,
                onPressed: _playAgain,
              ),
              const SizedBox(height: 10),
              PillButton(
                label: 'Volver al inicio',
                ghost: true,
                expand: true,
                height: 52,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

String _impostorSentence(List<Player> players, List<int> impostors) {
  final names = [for (final i in impostors) players[i].name];
  if (names.length == 1) return '${names.first} era el impostor';
  final joined = names.length == 2
      ? '${names[0]} y ${names[1]}'
      : '${names.sublist(0, names.length - 1).join(', ')} y ${names.last}';
  return '$joined eran los impostores';
}
