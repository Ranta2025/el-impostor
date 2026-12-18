import 'dart:math' as math;
import 'dart:ui' show Color;

/// One complete colour theme. Every screen reads only these tokens, so a
/// theme swap repaints the whole app (S4).
/// The S17 redesign gives each theme its own poster identity: mostly
/// black grounds with one neon accent, plus two light paper themes.
class ImpostorPalette {
  const ImpostorPalette({
    required this.id,
    required this.name,
    required this.tagline,
    required this.aurora,
    required this.background,
    required this.foreground,
    required this.accent,
    required this.onAccent,
    this.card = const Color(0xFFF4EFE4),
    required this.cardInk,
    required this.danger,
  });

  final String id;
  final String name;
  final String tagline;

  /// Four poster colours used for stickers, stripes and the icon.
  final List<Color> aurora;
  final Color background;
  final Color foreground;
  final Color accent;
  final Color onAccent;
  final Color card;
  final Color cardInk;

  /// Impostor highlight (votes, impostor card edge).
  final Color danger;

  bool get isLight => background.computeLuminance() > 0.5;

  Color get soft => foreground.withValues(alpha: 0.88);
  Color get dim => foreground.withValues(alpha: 0.70);

  /// Solid panel surface (no longer glass): the ground lifted toward the
  /// foreground so panels read as printed sheets on the dark ground.
  Color get glass => Color.lerp(background, foreground, isLight ? 0.06 : 0.11)!;

  Color get edge => foreground.withValues(alpha: isLight ? 0.45 : 0.38);

  static const aurora_ = ImpostorPalette(
    id: 'aurora',
    name: 'Aurora',
    tagline: 'Negro + lima neón',
    aurora: [
      Color(0xFF7C5CFF),
      Color(0xFFFF2E63),
      Color(0xFFC6FF3E),
      Color(0xFF00E5FF),
    ],
    background: Color(0xFF0A0A10),
    foreground: Color(0xFFF5F1E8),
    accent: Color(0xFFC6FF3E),
    onAccent: Color(0xFF101204),
    card: Color(0xFFF4EFE4),
    cardInk: Color(0xFF121016),
    danger: Color(0xFFFF2E63),
  );

  static const chicle = ImpostorPalette(
    id: 'chicle',
    name: 'Chicle',
    tagline: 'Rojo oscuro + rosa neón',
    aurora: [
      Color(0xFFFF2E63),
      Color(0xFFFF6EC7),
      Color(0xFFB57BFF),
      Color(0xFFFF8FAB),
    ],
    background: Color(0xFF12040A),
    foreground: Color(0xFFFFEFF3),
    accent: Color(0xFFFF4D8D),
    onAccent: Color(0xFF2A0A18),
    card: Color(0xFFFFE9F0),
    cardInk: Color(0xFF260A18),
    danger: Color(0xFFFF2E63),
  );

  static const lima = ImpostorPalette(
    id: 'lima',
    name: 'Lima',
    tagline: 'Lima fresca',
    aurora: [
      Color(0xFF00C853),
      Color(0xFF69F0AE),
      Color(0xFFB8FF3C),
      Color(0xFF00B0FF),
    ],
    background: Color(0xFFEAF7DC),
    foreground: Color(0xFF0C1F10),
    accent: Color(0xFF3F7D0A),
    onAccent: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    cardInk: Color(0xFF12240C),
    danger: Color(0xFFE53935),
  );

  static const sunset = ImpostorPalette(
    id: 'sunset',
    name: 'Sunset',
    tagline: 'Rojo sangre + naranja neón',
    aurora: [
      Color(0xFFFF1744),
      Color(0xFFFF5A2A),
      Color(0xFFFFB347),
      Color(0xFFFF2E63),
    ],
    background: Color(0xFF120308),
    foreground: Color(0xFFFFF0E6),
    accent: Color(0xFFFF6B2A),
    onAccent: Color(0xFF261005),
    card: Color(0xFFFFE8D2),
    cardInk: Color(0xFF200A0C),
    danger: Color(0xFFFF1744),
  );

  static const noche = ImpostorPalette(
    id: 'noche',
    name: 'Noche',
    tagline: 'Negro azul + cian neón',
    aurora: [
      Color(0xFF2979FF),
      Color(0xFF7C5CFF),
      Color(0xFF00E5FF),
      Color(0xFFFF4FD8),
    ],
    background: Color(0xFF030712),
    foreground: Color(0xFFEAF2FF),
    accent: Color(0xFF00E5FF),
    onAccent: Color(0xFF03202B),
    card: Color(0xFFE6EEFF),
    cardInk: Color(0xFF050A1E),
    danger: Color(0xFFFF4FD8),
  );

  /// Direction A: Medianoche arcade.
  static const medianoche = ImpostorPalette(
    id: 'medianoche',
    name: 'Medianoche',
    tagline: 'Negro + violeta neón',
    aurora: [
      Color(0xFF651FFF),
      Color(0xFFD500F9),
      Color(0xFF00E5FF),
      Color(0xFFC6FF3E),
    ],
    background: Color(0xFF070510),
    foreground: Color(0xFFF3EFFF),
    accent: Color(0xFFB57BFF),
    onAccent: Color(0xFF1A0A2E),
    card: Color(0xFFF0E8FF),
    cardInk: Color(0xFF120A24),
    danger: Color(0xFFFF2E63),
  );

  /// Direction B: Confeti crema, the light paper theme (L17).
  static const confeti = ImpostorPalette(
    id: 'confeti',
    name: 'Confeti',
    tagline: 'Crema confeti',
    aurora: [
      Color(0xFFFFC800),
      Color(0xFFFF5A36),
      Color(0xFF00C853),
      Color(0xFF2F5BFF),
    ],
    background: Color(0xFFFFF3D6),
    foreground: Color(0xFF171106),
    accent: Color(0xFFD92E12),
    onAccent: Color(0xFFFFFFFF),
    card: Color(0xFFFFFDF6),
    cardInk: Color(0xFF171106),
    danger: Color(0xFF2F5BFF),
  );

  /// Direction C: Mazo de cartas.
  static const mazo = ImpostorPalette(
    id: 'mazo',
    name: 'Mazo',
    tagline: 'Negro casino + dorado',
    aurora: [
      Color(0xFF00A676),
      Color(0xFFFF1744),
      Color(0xFFF2B84B),
      Color(0xFF69F0AE),
    ],
    background: Color(0xFF050B09),
    foreground: Color(0xFFF1F7F3),
    accent: Color(0xFFF2B84B),
    onAccent: Color(0xFF241A00),
    card: Color(0xFFF6EDDA),
    cardInk: Color(0xFF131009),
    danger: Color(0xFFFF3B30),
  );

  static const all = [
    aurora_,
    chicle,
    lima,
    sunset,
    noche,
    medianoche,
    confeti,
    mazo,
  ];
  static const defaultPalette = aurora_;

  static ImpostorPalette byId(String? id) =>
      all.firstWhere((p) => p.id == id, orElse: () => defaultPalette);
}

/// WCAG 2.x contrast ratio between two opaque colours.
double contrastRatio(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}
