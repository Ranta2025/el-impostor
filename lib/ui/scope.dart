import 'package:material_ui/material_ui.dart';

import '../feedback/feedback.dart';
import '../game/game.dart';
import '../game/prefs.dart';
import '../online/online_controller.dart';
import '../theme/palettes.dart';
import '../update/update_controller.dart';
import '../update/updater.dart';

typedef GameFactory = Game Function(
  GameSettings settings,
  List<String> recentWords,
);

/// App-wide palette, animations toggle, preferences, updater and update state
/// (S4, S9, S14, S27).
class ImpostorScope extends InheritedWidget {
  const ImpostorScope({
    super.key,
    required this.palette,
    required this.animations,
    required this.prefs,
    required this.setThemeId,
    required this.setAnimations,
    required this.updater,
    required this.updateController,
    required this.feedback,
    this.onlineController,
    required super.child,
  });

  final ImpostorPalette palette;
  final bool animations;
  final AppPrefs prefs;
  final ValueChanged<String> setThemeId;
  final ValueChanged<bool> setAnimations;
  final Updater updater;
  final UpdateController updateController;
  final FeedbackLauncher feedback;
  final OnlineController? onlineController;

  static ImpostorScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ImpostorScope>();
    assert(scope != null, 'ImpostorScope missing above this context');
    return scope!;
  }

  @override
  bool updateShouldNotify(ImpostorScope oldWidget) =>
      oldWidget.palette.id != palette.id ||
      oldWidget.animations != animations ||
      oldWidget.prefs != prefs ||
      !identical(oldWidget.onlineController, onlineController);
}
