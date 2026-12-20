import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../characters/suspects.dart';
import '../content/catalog.dart';
import '../game/game.dart';
import '../game/prefs.dart';
import '../theme/palettes.dart';
import '../ui/aurora_background.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import 'categories_screen.dart';
import 'help_sheet.dart';
import 'online_home_screen.dart';
import 'play_screen.dart';
import 'theme_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.prefs, required this.createGame});

  final AppPrefs prefs;
  final GameFactory createGame;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final List<Player> _players = [...widget.prefs.players];
  Set<String> _categoryIds = {'comida', 'cine', 'futbol'};
  late GameMode _mode;
  int _impostorCount = 1;
  bool _hintsOn = true;
  bool _mrWhite = false;
  bool _bufon = false;
  bool _contrarreloj = false;

  @override
  void initState() {
    super.initState();
    _mode = widget.prefs.mode;
    _mrWhite = widget.prefs.mrWhite;
    _bufon = widget.prefs.bufon;
    _contrarreloj = widget.prefs.contrarreloj;
    _clampImpostors();
  }

  int get _impostorLimit => maxImpostorsFor(_players.length, mrWhite: _mrWhite);
  int get _impostorFloor => _impostorLimit == 0 ? 0 : 1;

  void _clampImpostors() {
    _impostorCount = _impostorCount.clamp(_impostorFloor, _impostorLimit);
  }

  String? get _blockReason {
    final modeMinimum = minPlayersFor(_mode);
    if (_players.length < modeMinimum) {
      if (_mode == GameMode.drawing) {
        return 'Dibujo necesita al menos $modeMinimum jugadores';
      }
      if (_mode == GameMode.infiltrado) {
        return 'Infiltrado necesita al menos $modeMinimum jugadores';
      }
    }
    if (_mode != GameMode.infiltrado) {
      if (_mrWhite && _players.length < minPlayersMrWhite) {
        return 'Mr. White necesita al menos $minPlayersMrWhite jugadores';
      }
      if (_bufon && _players.length < minPlayersBufon) {
        return 'Bufón necesita al menos $minPlayersBufon jugadores';
      }
    }
    if (_players.length < minPlayers) {
      return 'Sumá al menos $minPlayers jugadores';
    }
    if (_mode != GameMode.questions && _categoryIds.isEmpty) {
      return 'Elegí al menos una categoría';
    }
    return null;
  }

  void _setMrWhite(bool on) {
    setState(() {
      _mrWhite = on;
      _clampImpostors();
    });
    widget.prefs.setMrWhite(on);
  }

  void _setBufon(bool on) {
    setState(() {
      _bufon = on;
      _clampImpostors();
    });
    widget.prefs.setBufon(on);
  }

  void _setContrarreloj(bool on) {
    setState(() => _contrarreloj = on);
    widget.prefs.setContrarreloj(on);
  }

  Suspect _suggestSuspect() {
    final used = _players.map((p) => p.suspect).toSet();
    for (final suspect in Suspect.values) {
      if (!used.contains(suspect)) return suspect;
    }
    return Suspect.values[_players.length % Suspect.values.length];
  }

  void _openPlayerSheet({int? index}) {
    final current = index == null ? null : _players[index];
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _PlayerSheet(
        initial: current,
        suggested: _suggestSuspect(),
        taken: {
          for (var i = 0; i < _players.length; i++)
            if (i != index) _players[i].suspect,
        },
        otherNames: {
          for (var i = 0; i < _players.length; i++)
            if (i != index) _players[i].name.trim().toLowerCase(),
        },
        onSave: (name, suspect) {
          setState(() {
            if (index == null) {
              _players.add(Player(name: name, suspect: suspect));
            } else {
              _players[index] = Player(name: name, suspect: suspect);
            }
            widget.prefs.setPlayers(_players);
            _clampImpostors();
          });
        },
        onRemove: index == null
            ? null
            : () {
                setState(() {
                  _players.removeAt(index);
                  widget.prefs.setPlayers(_players);
                  _clampImpostors();
                });
              },
      ),
    );
  }

  Future<void> _openCategories() async {
    final result = await Navigator.of(context).push<Set<String>>(
      MaterialPageRoute(
        builder: (_) => CategoriesScreen(initialSelection: _categoryIds),
      ),
    );
    if (result != null && mounted) {
      setState(() => _categoryIds = result);
    }
  }

  void _openTheme() {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const ThemeScreen()));
  }

  void _openOnline() {
    Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => const OnlineHomeScreen()));
  }

  void _cycleMode() {
    final next = switch (_mode) {
      GameMode.classic => GameMode.incognito,
      GameMode.incognito => GameMode.chaos,
      GameMode.chaos => GameMode.drawing,
      GameMode.drawing => GameMode.questions,
      GameMode.questions => GameMode.camaleon,
      GameMode.camaleon => GameMode.dosPalabras,
      GameMode.dosPalabras => GameMode.infiltrado,
      GameMode.infiltrado => GameMode.classic,
    };
    setState(() => _mode = next);
    widget.prefs.setMode(next);
  }

  void _startGame() {
    if (_blockReason != null) return;
    final settings = GameSettings(
      players: _players,
      categoryIds: _categoryIds.toList(),
      mode: _mode,
      impostorCount: _impostorCount,
      hintsOn: _hintsOn,
      mrWhite: _mrWhite,
      bufon: _bufon,
      contrarreloj: _contrarreloj,
    );
    final game = widget.createGame(settings, widget.prefs.recentWords);
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PlayScreen(
          game: game,
          prefs: widget.prefs,
          createGame: widget.createGame,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final reason = _blockReason;
    final maxImpostors = _impostorLimit;
    final minImpostors = _impostorFloor;
    final chaos = _mode == GameMode.chaos;
    final incognito = _mode == GameMode.incognito;
    final camaleon = _mode == GameMode.camaleon;
    final dosPalabras = _mode == GameMode.dosPalabras;
    final infiltrado = _mode == GameMode.infiltrado;

    return Scaffold(
      backgroundColor: p.background,
      body: AuroraBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Column(
                children: [
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, viewport) => SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
                        child: ConstrainedBox(
                          constraints: BoxConstraints(
                            minHeight: viewport.maxHeight - 18,
                          ),
                          child: IntrinsicHeight(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(
                                  children: [
                                    Transform.rotate(
                                      angle: -0.1,
                                      child: Container(
                                        width: 34,
                                        height: 34,
                                        decoration: BoxDecoration(
                                          color: p.accent,
                                          borderRadius: BorderRadius.circular(
                                            11,
                                          ),
                                          border: Border.all(
                                            color: p.cardInk,
                                            width: 2,
                                          ),
                                          boxShadow: [hardShadow(p, dy: 3)],
                                        ),
                                        child: Icon(
                                          Icons.theater_comedy,
                                          size: 19,
                                          color: p.onAccent,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'El Impostor',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: 'Archivo Black',
                                          fontSize: 17,
                                          fontWeight: FontWeight.w900,
                                          letterSpacing: -0.2,
                                          color: p.foreground,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    _OnlineEntryButton(onTap: _openOnline),
                                    const SizedBox(width: 8),
                                    GlassIconButton(
                                      icon: Icon(
                                        Icons.tune,
                                        size: 18,
                                        color: p.foreground,
                                      ),
                                      tooltip: 'Ajustes y tema',
                                      onTap: _openTheme,
                                    ),
                                  ],
                                ),
                                const Spacer(),
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text.rich(
                                        TextSpan(
                                          style: titleStyle(p, size: 40),
                                          children: [
                                            const TextSpan(
                                              text: '¿Quién está ',
                                            ),
                                            TextSpan(
                                              text: 'mintiendo?',
                                              style: TextStyle(color: p.accent),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    _HeroStack(palette: p),
                                  ],
                                ),
                                const Spacer(),
                                Row(
                                  children: [
                                    Text(
                                      'JUGADORES · ${_players.length}',
                                      style: kickerStyle(p),
                                    ),
                                    const SizedBox(width: 8),
                                    if (_players.isNotEmpty)
                                      Expanded(
                                        child: Text(
                                          'Tocá una carta para editar',
                                          textAlign: TextAlign.end,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w700,
                                            color: p.dim,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                _PlayerFan(
                                  players: _players,
                                  canAdd: _players.length < maxPlayers,
                                  onAdd: () => _openPlayerSheet(),
                                  onPlayerTap: (index) =>
                                      _openPlayerSheet(index: index),
                                ),
                                const Spacer(),
                                Row(
                                  children: [
                                    Text('PARTIDA', style: kickerStyle(p)),
                                    const SizedBox(width: 8),
                                    GlassIconButton(
                                      icon: Icon(
                                        Icons.help_outline,
                                        size: 18,
                                        color: p.foreground,
                                      ),
                                      tooltip: 'Cómo se juega',
                                      onTap: () => showHelpSheet(context),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                SizedBox(
                                  height: 112,
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        child: _ModeTile(
                                          mode: _mode,
                                          onTap: _cycleMode,
                                        ),
                                      ),
                                      const SizedBox(width: 9),
                                      Expanded(
                                        child: _CategoriesTile(
                                          count: _categoryIds.length,
                                          names: Catalog.byIds(_categoryIds)
                                              .map((c) => c.name)
                                              .join(', '),
                                          disabled: _mode == GameMode.questions,
                                          onTap: _openCategories,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 10),
                                SizedBox(
                                  height: 112,
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        child: _ImpostorsTile(
                                          count: _impostorCount,
                                          chaos: chaos,
                                          maxImpostors: maxImpostors,
                                          disabledLabel: infiltrado
                                              ? 'No aplica en Infiltrado'
                                              : null,
                                          onDecrement:
                                              _impostorCount > minImpostors
                                              ? () => setState(
                                                  () => _impostorCount--,
                                                )
                                              : null,
                                          onIncrement:
                                              !chaos &&
                                                  _impostorCount < maxImpostors
                                              ? () => setState(
                                                  () => _impostorCount++,
                                                )
                                              : null,
                                        ),
                                      ),
                                      const SizedBox(width: 9),
                                      Expanded(
                                        child: _HintTile(
                                          hintsOn: _hintsOn,
                                          incognito: incognito,
                                          camaleon: camaleon,
                                          dosPalabras: dosPalabras,
                                          infiltrado: infiltrado,
                                          onChanged: (on) =>
                                              setState(() => _hintsOn = on),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 10),
                                SizedBox(
                                  height: 118,
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Expanded(
                                        child: _RoleTile(
                                          label: 'Mr. White',
                                          subtitle: 'Sin palabra: gana solo si adivina',
                                          value: _mrWhite,
                                          disabled: infiltrado,
                                          onChanged: _setMrWhite,
                                        ),
                                      ),
                                      const SizedBox(width: 9),
                                      Expanded(
                                        child: _RoleTile(
                                          label: 'Bufón',
                                          subtitle: 'Gana si lo votan',
                                          value: _bufon,
                                          disabled: infiltrado,
                                          onChanged: _setBufon,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 10),
                                SizedBox(
                                  height: 118,
                                  child: _RoleTile(
                                    label: 'Contrarreloj',
                                    subtitle: '90 s para debatir y votar',
                                    value: _contrarreloj,
                                    disabled: infiltrado,
                                    onChanged: _setContrarreloj,
                                  ),
                                ),
                                const Spacer(flex: 2),
                                Text(
                                  'Sin internet · Sin cuentas · Sin pagos',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: p.soft,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (reason != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              reason,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: p.accent,
                              ),
                            ),
                          ),
                        PillButton(
                          label: 'Repartir cartas',
                          expand: true,
                          onPressed: reason == null ? _startGame : null,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OnlineEntryButton extends StatelessWidget {
  const _OnlineEntryButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Semantics(
      button: true,
      label: 'Jugar online',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: p.glass,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: p.edge, width: 1.5),
            boxShadow: [hardShadow(p, dy: 3)],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.public, size: 15, color: p.accent),
              const SizedBox(width: 4),
              ExcludeSemantics(
                child: Text(
                  'Jugar online',
                  style: TextStyle(
                    fontFamily: 'Archivo',
                    fontSize: 10.5,
                    fontWeight: FontWeight.w900,
                    color: p.foreground,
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

class _HeroStack extends StatelessWidget {
  const _HeroStack({required this.palette});

  final ImpostorPalette palette;

  @override
  Widget build(BuildContext context) {
    Widget miniCard(String text, double angle, {Color? face}) =>
        Transform.rotate(
          angle: angle,
          child: HoloFrame(
            borderRadius: 12,
            borderWidth: 2,
            faceColor: face,
            child: SizedBox(
              width: 44,
              height: 60,
              child: Center(
                child: Text(
                  text,
                  style: TextStyle(
                    fontFamily: 'Archivo Black',
                    fontSize: 22,
                    fontWeight: FontWeight.w400,
                    color: palette.cardInk,
                  ),
                ),
              ),
            ),
          ),
        );

    return SizedBox(
      width: 100,
      height: 82,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            left: 0,
            top: 12,
            child: Transform.rotate(
              angle: -0.28,
              child: Container(
                width: 44,
                height: 60,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: palette.aurora[0],
                  border: Border.all(color: palette.cardInk, width: 2),
                ),
              ),
            ),
          ),
          Positioned(left: 24, top: 6, child: miniCard('?', -0.07)),
          Positioned(
            left: 50,
            top: 10,
            child: miniCard('!', 0.2, face: palette.aurora[2]),
          ),
        ],
      ),
    );
  }
}

class _PlayerFan extends StatelessWidget {
  const _PlayerFan({
    required this.players,
    required this.canAdd,
    required this.onAdd,
    required this.onPlayerTap,
  });

  final List<Player> players;
  final bool canAdd;
  final VoidCallback onAdd;
  final ValueChanged<int> onPlayerTap;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return SizedBox(
      height: 140,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        clipBehavior: Clip.none,
        child: Row(
          children: [
            for (var i = 0; i < players.length; i++)
              Padding(
                padding: const EdgeInsets.only(right: 8, top: 10, bottom: 10),
                child: Transform.rotate(
                  angle: (i.isEven ? -1 : 1) * (0.04 + (i % 3) * 0.015),
                  child: SizedBox(
                    width: 84,
                    height: 118,
                    child: HoloFrame(
                      borderRadius: 18,
                      borderWidth: 3,
                      padding: const EdgeInsets.fromLTRB(5, 8, 5, 6),
                      onTap: () => onPlayerTap(i),
                      semanticLabel: 'Editar ${players[i].name}',
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SuspectAvatar(
                            suspect: players[i].suspect,
                            expression: Expression.normal,
                            size: 56,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            players[i].name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.05,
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
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 10),
              child: Transform.rotate(
                angle: 0.12,
                child: Semantics(
                  button: true,
                  label: 'Sumar jugador',
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: canAdd ? onAdd : null,
                    child: Opacity(
                      opacity: canAdd ? 1 : 0.4,
                      child: SizedBox(
                        width: 84,
                        height: 118,
                        child: CustomPaint(
                          painter: DashedRoundedBorderPainter(
                            color: p.foreground.withValues(alpha: 0.75),
                            radius: 18,
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                '+',
                                style: TextStyle(
                                  fontSize: 34,
                                  height: 1,
                                  fontWeight: FontWeight.w700,
                                  color: p.foreground,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Sumar',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: p.soft,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _modeDescription(GameMode mode) {
  switch (mode) {
    case GameMode.classic:
      return 'Palabra para todos; pista para el impostor.';
    case GameMode.incognito:
      return 'El impostor ve una palabra falsa.';
    case GameMode.chaos:
      return 'Los impostores se sortean cada ronda.';
    case GameMode.drawing:
      return 'Dibujan la palabra entre todos.';
    case GameMode.questions:
      return 'Todos responden; el impostor, otra parecida.';
    case GameMode.camaleon:
      return '16 palabras; el camaleón adivina la secreta.';
    case GameMode.dosPalabras:
      return 'Dos palabras; el impostor ve solo una.';
    case GameMode.infiltrado:
      return 'Un maestro y un infiltrado secreto.';
  }
}

class _ModeTile extends StatelessWidget {
  const _ModeTile({required this.mode, required this.onTap});

  final GameMode mode;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return GlassPanel(
      borderRadius: 22,
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 8),
      onTap: onTap,
      semanticLabel: 'Modo ${mode.label}',
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('MODO', style: kickerStyle(p)),
              const SizedBox(height: 4),
              Text(
                mode.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                  color: p.foreground,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                _modeDescription(mode),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  height: 1.2,
                  fontWeight: FontWeight.w600,
                  color: p.soft,
                ),
              ),
            ],
          ),
          Positioned(
            right: 0,
            top: 0,
            child: Transform.rotate(
              angle: -0.14,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: p.accent,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: p.cardInk, width: 1.5),
                  boxShadow: [hardShadow(p, dy: 2)],
                ),
                child: Text('🎭', style: const TextStyle(fontSize: 17)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoriesTile extends StatelessWidget {
  const _CategoriesTile({
    required this.count,
    required this.names,
    required this.onTap,
    this.disabled = false,
  });

  final int count;
  final String names;
  final VoidCallback onTap;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return GlassPanel(
      borderRadius: 22,
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 8),
      onTap: disabled ? null : onTap,
      semanticLabel: disabled
          ? 'Categorías: No aplica en Preguntas'
          : 'Elegir categorías',
      child: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('CATEGORÍAS', style: kickerStyle(p)),
              const SizedBox(height: 4),
              Text(
                '$count ${count == 1 ? 'mezclada' : 'mezcladas'}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.4,
                  color: disabled ? p.dim : p.foreground,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                disabled
                    ? 'No aplica en Preguntas'
                    : (names.isEmpty ? 'Elegí al menos una' : names),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: disabled ? p.dim : p.soft,
                ),
              ),
            ],
          ),
          Positioned(
            right: 0,
            top: 0,
            child: Transform.rotate(
              angle: -0.14,
              child: Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: p.accent,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: p.cardInk, width: 1.5),
                  boxShadow: [hardShadow(p, dy: 2)],
                ),
                child: Text('🃏', style: const TextStyle(fontSize: 17)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ImpostorsTile extends StatelessWidget {
  const _ImpostorsTile({
    required this.count,
    required this.chaos,
    required this.maxImpostors,
    required this.onDecrement,
    required this.onIncrement,
    this.disabledLabel,
  });

  final int count;
  final bool chaos;
  final int maxImpostors;
  final VoidCallback? onDecrement;
  final VoidCallback? onIncrement;
  final String? disabledLabel;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return GlassPanel(
      borderRadius: 22,
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('IMPOSTORES', style: kickerStyle(p)),
          const SizedBox(height: 4),
          if (disabledLabel != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  disabledLabel!,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: p.dim,
                  ),
                ),
              ),
            )
          else if (chaos)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Al azar',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w900,
                  color: p.foreground,
                ),
              ),
            )
          else
            Row(
              children: [
                GlassIconButton(
                  icon: Icon(Icons.remove, size: 18, color: p.foreground),
                  tooltip: 'Menos impostores',
                  onTap: onDecrement,
                ),
                const SizedBox(width: 4),
                Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.w900,
                    color: p.foreground,
                  ),
                ),
                const SizedBox(width: 4),
                GlassIconButton(
                  icon: Icon(Icons.add, size: 18, color: p.foreground),
                  tooltip: 'Más impostores',
                  onTap: onIncrement,
                ),
              ],
            ),
        ],
      ),
    );
  }
}

class _HintTile extends StatelessWidget {
  const _HintTile({
    required this.hintsOn,
    required this.incognito,
    required this.camaleon,
    required this.dosPalabras,
    required this.infiltrado,
    required this.onChanged,
  });

  final bool hintsOn;
  final bool incognito;
  final bool camaleon;
  final bool dosPalabras;
  final bool infiltrado;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final disabled = incognito || camaleon || dosPalabras || infiltrado;
    final status = infiltrado
        ? 'No aplica en Infiltrado'
        : dosPalabras
        ? 'No aplica en Dos palabras'
        : incognito
        ? 'No aplica'
        : camaleon
        ? 'No aplica en Camaleón'
        : (hintsOn ? 'Sí' : 'No');
    return GlassPanel(
      borderRadius: 22,
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('PISTA AL IMPOSTOR', style: kickerStyle(p)),
          const SizedBox(height: 2),
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      status,
                      maxLines: 1,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: (camaleon || dosPalabras || infiltrado)
                            ? p.dim
                            : p.foreground,
                      ),
                    ),
                  ),
                ),
              ),
              ToggleSwitch(
                value: disabled ? false : hintsOn,
                onChanged: disabled ? null : onChanged,
                semanticLabel: 'Pista al impostor',
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RoleTile extends StatelessWidget {
  const _RoleTile({
    required this.label,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.disabled = false,
  });

  final String label;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return GlassPanel(
      borderRadius: 22,
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      onTap: disabled ? null : () => onChanged(!value),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ExcludeSemantics(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.2,
                color: disabled ? p.dim : p.foreground,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Expanded(
            child: Text(
              disabled ? 'No aplica en Infiltrado' : subtitle,
              style: TextStyle(
                fontSize: 11,
                height: 1.2,
                fontWeight: FontWeight.w600,
                color: p.dim,
              ),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: ToggleSwitch(
              value: disabled ? false : value,
              onChanged: disabled ? null : onChanged,
              semanticLabel: label,
            ),
          ),
        ],
      ),
    );
  }
}

class _PlayerSheet extends StatefulWidget {
  const _PlayerSheet({
    required this.initial,
    required this.suggested,
    required this.taken,
    required this.otherNames,
    required this.onSave,
    this.onRemove,
  });

  final Player? initial;
  final Suspect suggested;
  final Set<Suspect> taken;

  /// Lower-cased names of the other players; duplicates are rejected.
  final Set<String> otherNames;
  static const maxNameLength = 16;
  final void Function(String name, Suspect suspect) onSave;
  final VoidCallback? onRemove;

  @override
  State<_PlayerSheet> createState() => _PlayerSheetState();
}

class _PlayerSheetState extends State<_PlayerSheet> {
  late final TextEditingController _controller;
  late Suspect _suspect;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial?.name ?? '');
    _controller.addListener(_onTextChanged);
    _suspect = widget.initial?.suspect ?? widget.suggested;
  }

  bool get _duplicate =>
      widget.otherNames.contains(_controller.text.trim().toLowerCase());

  void _onTextChanged() => setState(() {});

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final canSave = _controller.text.trim().isNotEmpty && !_duplicate;
    final editing = widget.initial != null;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: BoxDecoration(
          color: p.background,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: p.edge),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    editing ? 'Editar jugador' : 'Nuevo jugador',
                    style: titleStyle(p, size: 22),
                  ),
                  const Spacer(),
                  GlassIconButton(
                    icon: Icon(Icons.close, size: 18, color: p.foreground),
                    tooltip: 'Cerrar',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _controller,
                autofocus: false,
                maxLength: _PlayerSheet.maxNameLength,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: p.cardInk,
                ),
                cursorColor: p.accent,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  counterText: _duplicate
                      ? 'Ya hay alguien con ese nombre'
                      : null,
                  counterStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: p.accent,
                  ),
                  hintText: 'Nombre',
                  hintStyle: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: p.cardInk.withValues(alpha: 0.5),
                  ),
                  filled: true,
                  fillColor: p.card,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: p.accent, width: 2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text('PERSONAJE', style: kickerStyle(p)),
              const SizedBox(height: 8),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: Suspect.values.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  mainAxisExtent: 92,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemBuilder: (context, index) {
                  final suspect = Suspect.values[index];
                  final selected = suspect == _suspect;
                  final taken = widget.taken.contains(suspect) && !selected;
                  return Semantics(
                    button: true,
                    selected: selected,
                    label: suspect.displayName,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _suspect = suspect),
                      child: Opacity(
                        opacity: taken ? 0.45 : 1,
                        child: Container(
                          decoration: BoxDecoration(
                            color: selected ? p.card : p.glass,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: selected ? p.accent : p.edge,
                              width: selected ? 2 : 1,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SuspectAvatar(suspect: suspect, size: 44),
                              const SizedBox(height: 2),
                              Text(
                                taken
                                    ? '${suspect.displayName} · en uso'
                                    : suspect.displayName,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: selected ? p.cardInk : p.foreground,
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
              const SizedBox(height: 16),
              Row(
                children: [
                  if (widget.onRemove != null) ...[
                    Expanded(
                      child: PillButton(
                        label: 'Quitar',
                        ghost: true,
                        height: 52,
                        onPressed: () {
                          widget.onRemove!();
                          Navigator.of(context).pop();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 2,
                    child: PillButton(
                      label: editing ? 'Guardar' : 'Agregar',
                      height: 52,
                      onPressed: canSave
                          ? () {
                              widget.onSave(_controller.text.trim(), _suspect);
                              Navigator.of(context).pop();
                            }
                          : null,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
