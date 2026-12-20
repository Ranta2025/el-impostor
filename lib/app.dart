import 'dart:async';
import 'dart:math';

import 'package:material_ui/material_ui.dart';

import 'feedback/feedback.dart';
import 'game/game.dart';
import 'game/prefs.dart';
import 'online/online_controller.dart';
import 'screens/home_screen.dart';
import 'theme/app_theme.dart';
import 'theme/palettes.dart';
import 'ui/scope.dart';
import 'update/update_controller.dart';
import 'update/updater.dart';

export 'ui/scope.dart' show GameFactory, ImpostorScope;

class ImpostorApp extends StatefulWidget {
  const ImpostorApp({
    super.key,
    required this.prefs,
    this.random,
    this.createGame,
    this.updater,
    this.feedback,
    this.onlineController,
  });

  final AppPrefs prefs;
  final Random? random;
  final GameFactory? createGame;
  final Updater? updater;
  final FeedbackLauncher? feedback;
  final OnlineController? onlineController;

  @override
  State<ImpostorApp> createState() => _ImpostorAppState();
}

class _ImpostorAppState extends State<ImpostorApp> {
  late ImpostorPalette _palette;
  late bool _animations;
  late final Random _fallbackRandom;
  late final Updater _updater = widget.updater ?? PlatformUpdater();
  late final UpdateController _updateController = UpdateController(_updater);
  late final FeedbackLauncher _feedback = widget.feedback ?? PlatformFeedback();
  late final OnlineController _onlineController =
      widget.onlineController ?? OnlineController();
  late final bool _ownsOnlineController = widget.onlineController == null;

  @override
  void initState() {
    super.initState();
    _palette = ImpostorPalette.byId(widget.prefs.themeId);
    _animations = widget.prefs.animations;
    _fallbackRandom = widget.random ?? Random();
    unawaited(_updateController.loadInstalled());
    unawaited(_onlineController.initialize());
  }

  @override
  void dispose() {
    _updateController.dispose();
    if (_ownsOnlineController) _onlineController.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant ImpostorApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.prefs != widget.prefs) {
      _palette = ImpostorPalette.byId(widget.prefs.themeId);
      _animations = widget.prefs.animations;
    }
  }

  void _setThemeId(String id) {
    final palette = ImpostorPalette.byId(id);
    setState(() => _palette = palette);
    unawaited(widget.prefs.setThemeId(palette.id));
  }

  void _setAnimations(bool on) {
    setState(() => _animations = on);
    unawaited(widget.prefs.setAnimations(on));
  }

  Game _defaultCreateGame(GameSettings settings, List<String> recentWords) =>
      Game(
        settings,
        random: widget.random ?? _fallbackRandom,
        recentWords: recentWords,
      );

  @override
  Widget build(BuildContext context) {
    return ImpostorScope(
      palette: _palette,
      animations: _animations,
      prefs: widget.prefs,
      setThemeId: _setThemeId,
      setAnimations: _setAnimations,
      updater: _updater,
      updateController: _updateController,
      feedback: _feedback,
      onlineController: _onlineController,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: buildImpostorTheme(_palette),
        home: HomeScreen(
          prefs: widget.prefs,
          createGame: widget.createGame ?? _defaultCreateGame,
        ),
      ),
    );
  }
}
