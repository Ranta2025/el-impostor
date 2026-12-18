import 'package:material_ui/material_ui.dart';

import 'palettes.dart';

/// Builds the Material theme for one palette so a theme swap repaints every
/// default Material surface along with the custom-painted UI (S4).
ThemeData buildImpostorTheme(ImpostorPalette p) {
  final brightness = p.isLight ? Brightness.light : Brightness.dark;
  final scheme =
      ColorScheme.fromSeed(
        seedColor: p.accent,
        brightness: brightness,
      ).copyWith(
        primary: p.accent,
        onPrimary: p.onAccent,
        secondary: p.danger,
        onSecondary: p.cardInk,
        surface: p.card,
        onSurface: p.cardInk,
      );
  return ThemeData(
    useMaterial3: true,
    fontFamily: 'Archivo',
    brightness: brightness,
    colorScheme: scheme,
    scaffoldBackgroundColor: p.background,
    canvasColor: p.background,
    dividerColor: p.edge,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: p.accent,
      selectionColor: p.accent.withValues(alpha: 0.32),
    ),
  );
}
