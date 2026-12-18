import 'dart:math' as math;
import 'dart:ui' show Color;

/// One complete colour theme. Every screen reads only these tokens, so a
/// theme swap repaints the whole app (S4).
/// The nocturne redesign (S17) makes every theme a dark poster palette:
/// near-black tinted ground, bone cards, one hot accent.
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
    tagline: 'Violeta y rosa',
    aurora: [
      Color(0xFF7C5CFF),
      Color(0xFFFF4D7A),
      Color(0xFFC6FF3E),
      Color(0xFF35D6FF),
    ],
    background: Color(0xFF0D0A14),
    foreground: Color(0xFFF5F1E8),
    accent: Color(0xFFC6FF3E),
    onAccent: Color(0xFF141604),
    cardInk: Color(0xFF141018),
    danger: Color(0xFFFF4D7A),
  );

  static const chicle = ImpostorPalette(
    id: 'chicle',
    name: 'Chicle',
    tagline: 'Pastel suave',
    aurora: [
      Color(0xFFFF7AC6),
      Color(0xFF9B6BFF),
      Color(0xFF6FE3FF),
      Color(0xFFFFD36E),
    ],
    background: Color(0xFF160A24),
    foreground: Color(0xFFFBEFF6),
    accent: Color(0xFFFF7AC6),
    onAccent: Color(0xFF2B0A1E),
    cardInk: Color(0xFF24101E),
    danger: Color(0xFFFF4D7A),
  );

  static const lima = ImpostorPalette(
    id: 'lima',
    name: 'Lima',
    tagline: 'Fresco y verde',
    aurora: [
      Color(0xFF00A38A),
      Color(0xFF2FE0A8),
      Color(0xFFB8FF3C),
      Color(0xFF35D6FF),
    ],
    background: Color(0xFF07130E),
    foreground: Color(0xFFEEF7EA),
    accent: Color(0xFFB8FF3C),
    onAccent: Color(0xFF101E05),
    cardInk: Color(0xFF0B1A10),
    danger: Color(0xFFFF5C8A),
  );

  static const sunset = ImpostorPalette(
    id: 'sunset',
    name: 'Sunset',
    tagline: 'Naranja y fucsia',
    aurora: [
      Color(0xFFFF5E3A),
      Color(0xFFFF2A68),
      Color(0xFFFFB347),
      Color(0xFF9B6BFF),
    ],
    background: Color(0xFF170812),
    foreground: Color(0xFFFBEFE6),
    accent: Color(0xFFFF7A3D),
    onAccent: Color(0xFF26100A),
    cardInk: Color(0xFF1E0E14),
    danger: Color(0xFFFF2A68),
  );

  static const noche = ImpostorPalette(
    id: 'noche',
    name: 'Noche',
    tagline: 'Oscuro y neón',
    aurora: [
      Color(0xFF3D2B99),
      Color(0xFF7C5CFF),
      Color(0xFF3EE6FF),
      Color(0xFFFF4FD8),
    ],
    background: Color(0xFF05060F),
    foreground: Color(0xFFEDEFFF),
    accent: Color(0xFF3EE6FF),
    onAccent: Color(0xFF04222B),
    cardInk: Color(0xFF0A0C1E),
    danger: Color(0xFFFF4FD8),
  );

  /// Direction A: Medianoche arcade.
  static const medianoche = ImpostorPalette(
    id: 'medianoche',
    name: 'Medianoche',
    tagline: 'Neón arcade',
    aurora: [
      Color(0xFF7C5CFF),
      Color(0xFFFF3D9A),
      Color(0xFFD4FF3A),
      Color(0xFF4FE3FF),
    ],
    background: Color(0xFF07050D),
    foreground: Color(0xFFF6F2FF),
    accent: Color(0xFFD4FF3A),
    onAccent: Color(0xFF141A05),
    card: Color(0xFFF2EDFF),
    cardInk: Color(0xFF171221),
    danger: Color(0xFFFF3D9A),
  );

  /// Direction B: Confeti diurno (the only light theme, kept as paper zine).
  static const confeti = ImpostorPalette(
    id: 'confeti',
    name: 'Confeti',
    tagline: 'Claro y alegre',
    aurora: [
      Color(0xFFFFC800),
      Color(0xFFFF5A36),
      Color(0xFF2FBF71),
      Color(0xFF2F5BFF),
    ],
    background: Color(0xFFF3E9D2),
    foreground: Color(0xFF171310),
    accent: Color(0xFFD9381A),
    onAccent: Color(0xFFFFFFFF),
    card: Color(0xFFFFFDF6),
    cardInk: Color(0xFF171310),
    danger: Color(0xFF2F5BFF),
  );

  /// Direction C: Mazo de cartas.
  static const mazo = ImpostorPalette(
    id: 'mazo',
    name: 'Mazo',
    tagline: 'Paño verde y dorado',
    aurora: [
      Color(0xFF0F5A50),
      Color(0xFFFF6B57),
      Color(0xFFF2B84B),
      Color(0xFF9FD8C4),
    ],
    background: Color(0xFF071A16),
    foreground: Color(0xFFF1F7F3),
    accent: Color(0xFFF2B84B),
    onAccent: Color(0xFF2A1A00),
    card: Color(0xFFF6EDDA),
    cardInk: Color(0xFF171310),
    danger: Color(0xFFFF6B57),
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
