import 'package:material_ui/material_ui.dart';

import '../characters/suspects.dart';
import '../game/game.dart';
import '../game/prefs.dart';
import '../theme/palettes.dart';
import '../ui/app_mark.dart';
import '../ui/aurora_background.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';
import 'categories_screen.dart';
import 'help_sheet.dart';
import 'home/player_row.dart';
import 'home/player_sheet.dart';
import 'home/setup_controller.dart';
import 'home/setup_sheets.dart';
import 'home/setup_summary.dart';
import 'online_home_screen.dart';
import 'play_screen.dart';
import 'theme_screen.dart';

/// Opens straight on the in-person table (S10): the saved players, the match
/// summary and "Repartir cartas" one tap away.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.prefs, required this.createGame});

  final AppPrefs prefs;
  final GameFactory createGame;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  late final SetupController _setup = SetupController(widget.prefs);

  @override
  void dispose() {
    _setup.dispose();
    super.dispose();
  }

  void _openPlayerSheet({int? index}) {
    final players = _setup.players;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PlayerSheet(
        initial: index == null ? null : players[index],
        suggested: _setup.suggestSuspect(),
        taken: {
          for (var i = 0; i < players.length; i++)
            if (i != index) players[i].suspect,
        },
        otherNames: {
          for (var i = 0; i < players.length; i++)
            if (i != index) players[i].name.trim().toLowerCase(),
        },
        onSave: (name, suspect) => _setup.savePlayer(
          Player(name: name, suspect: suspect),
          index: index,
        ),
        onRemove: index == null ? null : () => _setup.removePlayer(index),
      ),
    );
  }

  Future<void> _openCategories() async {
    final result = await Navigator.of(context).push<Set<String>>(
      MaterialPageRoute(
        builder: (_) => CategoriesScreen(initialSelection: _setup.categoryIds),
      ),
    );
    if (result != null && mounted) _setup.setCategories(result);
  }

  void _open(Widget screen) {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  }

  void _startGame() {
    if (_setup.blockReason != null) return;
    final game = widget.createGame(
      _setup.toSettings(),
      widget.prefs.recentWords,
    );
    _open(
      PlayScreen(
        game: game,
        prefs: widget.prefs,
        createGame: widget.createGame,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return Scaffold(
      backgroundColor: p.background,
      body: AuroraBackground(
        child: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: ListenableBuilder(
                listenable: _setup,
                builder: (context, _) => _buildContent(context, p),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildContent(BuildContext context, ImpostorPalette p) {
    final reason = _setup.blockReason;
    return Column(
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _header(context, p),
                const SizedBox(height: 12),
                _OnlineButton(onTap: () => _open(const OnlineHomeScreen())),
                const SizedBox(height: 16),
                PlayersTitle(count: _setup.players.length),
                const SizedBox(height: 10),
                if (_setup.players.isNotEmpty) ...[
                  PlayerRow(
                    players: _setup.players,
                    onTap: (index) => _openPlayerSheet(index: index),
                  ),
                  const SizedBox(height: 10),
                ],
                PillButton(
                  label: 'Sumar jugador',
                  ghost: true,
                  expand: true,
                  fitLabel: true,
                  height: 46,
                  onPressed: _setup.players.length < maxPlayers
                      ? _openPlayerSheet
                      : null,
                ),
                const SizedBox(height: 14),
                SetupSummary(
                  setup: _setup,
                  onMode: () => showModeSheet(context, _setup),
                  onCategories: _openCategories,
                  onImpostors: () => showImpostorsSheet(context, _setup),
                  onRoles: () => showRolesSheet(context, _setup),
                ),
                const SizedBox(height: 14),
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
                fitLabel: true,
                onPressed: reason == null ? _startGame : null,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _header(BuildContext context, ImpostorPalette p) {
    return Row(
      children: [
        const AppMark(),
        const SizedBox(width: 8),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                'El Impostor',
                style: TextStyle(
                  fontFamily: 'Archivo Black',
                  fontSize: 17,
                  letterSpacing: -0.2,
                  color: p.foreground,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        GlassIconButton(
          icon: Icon(Icons.help_outline, size: 18, color: p.foreground),
          tooltip: 'Cómo se juega',
          onTap: () => showHelpSheet(context),
        ),
        const SizedBox(width: 8),
        GlassIconButton(
          icon: Icon(Icons.tune, size: 18, color: p.foreground),
          tooltip: 'Ajustes y tema',
          onTap: () => _open(const ThemeScreen()),
        ),
      ],
    );
  }
}

/// Full-width door to online play, in the theme's first poster colour.
class _OnlineButton extends StatelessWidget {
  const _OnlineButton({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final fill = p.aurora[0];
    const white = Color(0xFFFFFFFF);
    final ink = contrastRatio(white, fill) >= contrastRatio(p.cardInk, fill)
        ? white
        : p.cardInk;
    return Semantics(
      button: true,
      label: 'Jugar online',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
          decoration: BoxDecoration(
            color: fill,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: p.cardInk, width: 2),
            boxShadow: [hardShadow(p)],
          ),
          child: Row(
            children: [
              Expanded(
                child: ExcludeSemantics(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Jugar online',
                        style: titleStyle(p, size: 21, color: ink),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Cada uno en su teléfono',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: ink,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              const SuspectAvatar(
                suspect: Suspect.gota,
                expression: Expression.happy,
                size: 52,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
