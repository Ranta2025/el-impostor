import 'package:material_ui/material_ui.dart';

import '../../characters/suspects.dart';
import '../../content/catalog.dart';
import '../../game/game.dart';
import '../../game/prefs.dart';

/// The table being set up on the home screen: players, mode and options,
/// with the rules that limit them. Sheets listen to it to stay current.
class SetupController extends ChangeNotifier {
  SetupController(this.prefs)
    : players = [...prefs.players],
      mode = prefs.mode,
      mrWhite = prefs.mrWhite,
      bufon = prefs.bufon,
      contrarreloj = prefs.contrarreloj {
    _clampImpostors();
  }

  final AppPrefs prefs;
  final List<Player> players;
  Set<String> categoryIds = {'comida', 'cine', 'futbol'};
  GameMode mode;
  int impostorCount = 1;
  bool hintsOn = true;
  bool mrWhite;
  bool bufon;
  bool contrarreloj;

  int get maxImpostors => maxImpostorsFor(players.length, mrWhite: mrWhite);
  int get minImpostors => maxImpostors == 0 ? 0 : 1;

  bool get chaos => mode == GameMode.chaos;
  bool get infiltrado => mode == GameMode.infiltrado;
  bool get categoriesApply => mode != GameMode.questions;

  /// Why the hint switch does nothing in this mode, or null when it works.
  String? get hintDisabledReason => switch (mode) {
    GameMode.infiltrado => 'No aplica en Infiltrado',
    GameMode.dosPalabras => 'No aplica en Dos palabras',
    GameMode.incognito => 'No aplica',
    GameMode.camaleon => 'No aplica en Camaleón',
    _ => null,
  };

  String get categoriesValue {
    if (!categoriesApply) return 'No aplica en Preguntas';
    if (categoryIds.isEmpty) return 'Elegí al menos una';
    final count = categoryIds.length;
    return '$count ${count == 1 ? 'mezclada' : 'mezcladas'}';
  }

  String get categoryNames =>
      Catalog.byIds(categoryIds).map((c) => c.name).join(', ');

  String get impostorsValue {
    if (infiltrado) return 'No aplica en Infiltrado';
    final count = chaos ? 'Al azar' : '$impostorCount';
    if (hintDisabledReason != null) return count;
    return '$count, ${hintsOn ? 'con pista' : 'sin pista'}';
  }

  String get rolesValue {
    if (infiltrado) return 'No aplica en Infiltrado';
    final on = [
      if (mrWhite) 'Mr. White',
      if (bufon) 'Bufón',
      if (contrarreloj) 'Contrarreloj',
    ];
    return on.isEmpty ? 'Ninguno' : on.join(', ');
  }

  String? get blockReason {
    final modeMinimum = minPlayersFor(mode);
    if (players.length < modeMinimum) {
      if (mode == GameMode.drawing) {
        return 'Dibujo necesita al menos $modeMinimum jugadores';
      }
      if (mode == GameMode.infiltrado) {
        return 'Infiltrado necesita al menos $modeMinimum jugadores';
      }
    }
    if (!infiltrado) {
      if (mrWhite && players.length < minPlayersMrWhite) {
        return 'Mr. White necesita al menos $minPlayersMrWhite jugadores';
      }
      if (bufon && players.length < minPlayersBufon) {
        return 'Bufón necesita al menos $minPlayersBufon jugadores';
      }
    }
    if (players.length < minPlayers) {
      return 'Sumá al menos $minPlayers jugadores';
    }
    if (categoriesApply && categoryIds.isEmpty) {
      return 'Elegí al menos una categoría';
    }
    return null;
  }

  GameSettings toSettings() => GameSettings(
    players: players,
    categoryIds: categoryIds.toList(),
    mode: mode,
    impostorCount: impostorCount,
    hintsOn: hintsOn,
    mrWhite: mrWhite,
    bufon: bufon,
    contrarreloj: contrarreloj,
  );

  Suspect suggestSuspect() {
    final used = players.map((p) => p.suspect).toSet();
    for (final suspect in Suspect.values) {
      if (!used.contains(suspect)) return suspect;
    }
    return Suspect.values[players.length % Suspect.values.length];
  }

  /// Adds [player], or replaces the one at [index].
  void savePlayer(Player player, {int? index}) {
    if (index == null) {
      players.add(player);
    } else {
      players[index] = player;
    }
    _playersChanged();
  }

  void removePlayer(int index) {
    players.removeAt(index);
    _playersChanged();
  }

  void setMode(GameMode value) {
    mode = value;
    prefs.setMode(value);
    notifyListeners();
  }

  void setCategories(Set<String> value) {
    categoryIds = value;
    notifyListeners();
  }

  void setImpostorCount(int value) {
    impostorCount = value;
    notifyListeners();
  }

  void setHints(bool on) {
    hintsOn = on;
    notifyListeners();
  }

  void setMrWhite(bool on) {
    mrWhite = on;
    _clampImpostors();
    prefs.setMrWhite(on);
    notifyListeners();
  }

  void setBufon(bool on) {
    bufon = on;
    _clampImpostors();
    prefs.setBufon(on);
    notifyListeners();
  }

  void setContrarreloj(bool on) {
    contrarreloj = on;
    prefs.setContrarreloj(on);
    notifyListeners();
  }

  void _playersChanged() {
    prefs.setPlayers(players);
    _clampImpostors();
    notifyListeners();
  }

  void _clampImpostors() {
    impostorCount = impostorCount.clamp(minImpostors, maxImpostors);
  }
}
