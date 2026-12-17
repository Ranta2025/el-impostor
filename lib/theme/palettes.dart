import 'dart:math' as math;
import 'dart:ui' show Color;

/// One complete colour theme. Every screen reads only these tokens, so a
/// theme swap repaints the whole app (S4).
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
    this.card = const Color(0xFFFFFFFF),
    required this.cardInk,
    required this.danger,
  });

  final String id;
  final String name;
  final String tagline;

  /// Four aurora glow colours painted behind every screen.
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

  Color get soft => foreground.withValues(alpha: 0.86);
  Color get dim => foreground.withValues(alpha: 0.72);
  Color get glass => foreground.withValues(alpha: isLight ? 0.08 : 0.14);
  Color get edge => foreground.withValues(alpha: isLight ? 0.22 : 0.32);

  static const aurora_ = ImpostorPalette(
    id: 'aurora',
    name: 'Aurora',
    tagline: 'Violeta y rosa',
    aurora: [
      Color(0xFF7B2FF7),
      Color(0xFFFF3D8B),
      Color(0xFFFFB23F),
      Color(0xFF2BD9FE),
    ],
    background: Color(0xFF1A0938),
    foreground: Color(0xFFFFFFFF),
    accent: Color(0xFFFFE14D),
    onAccent: Color(0xFF2A0B4A),
    cardInk: Color(0xFF2A0B4A),
    danger: Color(0xFFFF3D8B),
  );

  static const chicle = ImpostorPalette(
    id: 'chicle',
    name: 'Chicle',
    tagline: 'Pastel suave',
    aurora: [
      Color(0xFFFF7AC6),
      Color(0xFFB57BFF),
      Color(0xFF7FE7FF),
      Color(0xFFFFD36E),
    ],
    background: Color(0xFF3A1250),
    foreground: Color(0xFFFFFFFF),
    accent: Color(0xFFFFFFFF),
    onAccent: Color(0xFF3A1250),
    cardInk: Color(0xFF3A1250),
    danger: Color(0xFFFF7AC6),
  );

  static const lima = ImpostorPalette(
    id: 'lima',
    name: 'Lima',
    tagline: 'Fresco y verde',
    aurora: [
      Color(0xFF00A38A),
      Color(0xFF2FE0A8),
      Color(0xFFC6FF4D),
      Color(0xFF2F80FF),
    ],
    background: Color(0xFF05233A),
    foreground: Color(0xFFFFFFFF),
    accent: Color(0xFFC6FF4D),
    onAccent: Color(0xFF05233A),
    cardInk: Color(0xFF05233A),
    danger: Color(0xFFFF5CB8),
  );

  static const sunset = ImpostorPalette(
    id: 'sunset',
    name: 'Sunset',
    tagline: 'Naranja y fucsia',
    aurora: [
      Color(0xFFFF5E3A),
      Color(0xFFFF2A68),
      Color(0xFFFFB347),
      Color(0xFF8E44FF),
    ],
    background: Color(0xFF360A1D),
    foreground: Color(0xFFFFFFFF),
    accent: Color(0xFFFFF0A6),
    onAccent: Color(0xFF3A0A1E),
    cardInk: Color(0xFF3A0A1E),
    danger: Color(0xFFFF2A68),
  );

  static const noche = ImpostorPalette(
    id: 'noche',
    name: 'Noche',
    tagline: 'Oscuro y neón',
    aurora: [
      Color(0xFF2B1B7A),
      Color(0xFF5B2EE5),
      Color(0xFF00C2FF),
      Color(0xFFFF4FD8),
    ],
    background: Color(0xFF090624),
    foreground: Color(0xFFFFFFFF),
    accent: Color(0xFFB6FF3B),
    onAccent: Color(0xFF0A0726),
    cardInk: Color(0xFF0A0726),
    danger: Color(0xFFFF4FD8),
  );

  /// Direction A: Medianoche arcade.
  static const medianoche = ImpostorPalette(
    id: 'medianoche',
    name: 'Medianoche',
    tagline: 'Neón arcade',
    aurora: [
      Color(0xFF5B2BFF),
      Color(0xFFFF3D9A),
      Color(0xFFD4FF3A),
      Color(0xFF4FE3FF),
    ],
    background: Color(0xFF07040E),
    foreground: Color(0xFFF6F2FF),
    accent: Color(0xFFD4FF3A),
    onAccent: Color(0xFF0A0614),
    card: Color(0xFFF7F1FF),
    cardInk: Color(0xFF1A1426),
    danger: Color(0xFFFF3D9A),
  );

  /// Direction B: Confeti diurno (the only light theme).
  static const confeti = ImpostorPalette(
    id: 'confeti',
    name: 'Confeti',
    tagline: 'Claro y alegre',
    aurora: [
      Color(0xFFFFC800),
      Color(0xFFFF5A36),
      Color(0xFF3DD9A0),
      Color(0xFF2F5BFF),
    ],
    background: Color(0xFFFFF4E4),
    foreground: Color(0xFF16120E),
    accent: Color(0xFFD9381A),
    onAccent: Color(0xFFFFFFFF),
    card: Color(0xFFFFFFFF),
    cardInk: Color(0xFF16120E),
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
    background: Color(0xFF072521),
    foreground: Color(0xFFF1F7F3),
    accent: Color(0xFFF2B84B),
    onAccent: Color(0xFF2A1A00),
    card: Color(0xFFFFF6E3),
    cardInk: Color(0xFF1C1712),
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
