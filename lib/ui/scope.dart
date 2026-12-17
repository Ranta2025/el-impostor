import 'package:material_ui/material_ui.dart';

import '../game/game.dart';
import '../game/prefs.dart';
import '../theme/palettes.dart';

typedef GameFactory = Game Function(
  GameSettings settings,
  List<String> recentWords,
);

/// App-wide palette, animations toggle and preferences (S4, S9).
class ImpostorScope extends InheritedWidget {
  const ImpostorScope({
    super.key,
    required this.palette,
    required this.animations,
    required this.prefs,
    required this.setThemeId,
    required this.setAnimations,
    required super.child,
  });

  final ImpostorPalette palette;
  final bool animations;
  final AppPrefs prefs;
  final ValueChanged<String> setThemeId;
  final ValueChanged<bool> setAnimations;

  static ImpostorScope of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<ImpostorScope>();
    assert(scope != null, 'ImpostorScope missing above this context');
    return scope!;
  }

  @override
  bool updateShouldNotify(ImpostorScope oldWidget) =>
      oldWidget.palette.id != palette.id ||
      oldWidget.animations != animations ||
      oldWidget.prefs != prefs;
}
