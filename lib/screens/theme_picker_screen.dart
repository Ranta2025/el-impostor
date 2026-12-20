import 'package:material_ui/material_ui.dart';

import '../theme/palettes.dart';
import '../ui/aurora_background.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';

/// The 8-theme picker opened from Ajustes → Apariencia → Tema (S4, S35).
class ThemePickerScreen extends StatelessWidget {
  const ThemePickerScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scope = ImpostorScope.of(context);
    final p = scope.palette;

    return Scaffold(
      backgroundColor: p.background,
      body: AuroraBackground(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        GlassIconButton(
                          icon: Icon(
                            Icons.arrow_back,
                            size: 18,
                            color: p.foreground,
                          ),
                          tooltip: 'Volver',
                          onTap: () => Navigator.of(context).pop(),
                        ),
                        const SizedBox(width: 10),
                        Text('Tema', style: titleStyle(p, size: 26)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _ThemePreview(palette: p),
                    const SizedBox(height: 14),
                    Text('TEMAS', style: kickerStyle(p)),
                    const SizedBox(height: 8),
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: ImpostorPalette.all.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisExtent: 116,
                            crossAxisSpacing: 8,
                            mainAxisSpacing: 8,
                          ),
                      itemBuilder: (context, index) {
                        final tile = ImpostorPalette.all[index];
                        return _ThemeTile(
                          palette: tile,
                          selected: tile.id == p.id,
                          onTap: () => scope.setThemeId(tile.id),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ThemePreview extends StatelessWidget {
  const _ThemePreview({required this.palette});

  final ImpostorPalette palette;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    return GlassPanel(
      borderRadius: 26,
      padding: const EdgeInsets.all(12),
      semanticLabel: 'Vista previa del tema ${p.name}',
      child: Row(
        children: [
          SizedBox(
            width: 78,
            height: 64,
            child: Stack(
              alignment: Alignment.center,
              children: [
                Transform.rotate(
                  angle: -0.22,
                  child: Container(
                    width: 38,
                    height: 52,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(11),
                      color: p.aurora[0],
                      border: Border.all(color: p.cardInk, width: 2),
                    ),
                  ),
                ),
                Transform.rotate(
                  angle: -0.06,
                  child: HoloFrame(
                    borderRadius: 11,
                    borderWidth: 2,
                    child: SizedBox(
                      width: 38,
                      height: 52,
                      child: Center(
                        child: Text(
                          '?',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                            color: p.cardInk,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Transform.rotate(
                  angle: 0.18,
                  child: HoloFrame(
                    borderRadius: 11,
                    borderWidth: 2,
                    child: SizedBox(
                      width: 38,
                      height: 52,
                      child: Center(
                        child: Text(
                          '!',
                          style: TextStyle(
                            fontFamily: 'Archivo Black',
                            fontSize: 22,
                            color: p.cardInk,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  p.name,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.3,
                    color: ImpostorScope.of(context).palette.foreground,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Así se ven las cartas y los botones.',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: ImpostorScope.of(context).palette.soft,
                  ),
                ),
                const SizedBox(height: 7),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: ImpostorScope.of(context).palette.accent,
                    borderRadius: BorderRadius.circular(99),
                  ),
                  child: Text(
                    '¡A jugar!',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w900,
                      color: ImpostorScope.of(context).palette.onAccent,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ThemeTile extends StatelessWidget {
  const _ThemeTile({
    required this.palette,
    required this.selected,
    required this.onTap,
  });

  final ImpostorPalette palette;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = palette;
    final radius = BorderRadius.circular(20);
    return Semantics(
      button: true,
      selected: selected,
      label: '${p.name} · ${p.tagline}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(
              color: selected ? p.accent : p.edge,
              width: selected ? 3 : 1.5,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: p.accent.withValues(alpha: 0.3),
                      blurRadius: 0,
                      spreadRadius: 4,
                    ),
                  ]
                : null,
          ),
          child: ClipRRect(
            borderRadius: radius,
            child: Stack(
              children: [
                Positioned.fill(child: ColoredBox(color: p.background)),
                Positioned(
                  right: -30,
                  top: -40,
                  width: 130,
                  height: 130,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.aurora[0].withValues(alpha: 0.5),
                    ),
                  ),
                ),
                Positioned(
                  left: -30,
                  bottom: -50,
                  width: 130,
                  height: 130,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: p.aurora[2].withValues(alpha: 0.4),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: p.foreground,
                        ),
                      ),
                      Text(
                        p.tagline,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: p.soft,
                        ),
                      ),
                      const Spacer(),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Container(
                            width: 30,
                            height: 40,
                            padding: const EdgeInsets.all(2),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              color: p.aurora[1],
                              border: Border.all(color: p.cardInk, width: 2),
                            ),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: p.card,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Center(
                                child: Text(
                                  '?',
                                  style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w900,
                                    color: p.cardInk,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Container(
                              height: 26,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: p.accent,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: p.cardInk,
                                  width: 1.5,
                                ),
                              ),
                              child: Text(
                                'Jugar',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w900,
                                  color: p.onAccent,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (selected)
                  Positioned(
                    right: 9,
                    top: 9,
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: p.accent,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(Icons.check, size: 15, color: p.onAccent),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
