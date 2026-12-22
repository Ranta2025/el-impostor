import 'package:material_ui/material_ui.dart';

import '../../game/game.dart';
import '../../ui/scope.dart';
import '../../ui/widgets.dart';
import 'setup_controller.dart';

/// Opens [child] in the app's bottom sheet, rebuilt as the setup changes.
Future<void> _showSetupSheet(
  BuildContext context, {
  required SetupController setup,
  required String title,
  required List<Widget> Function(BuildContext sheetContext) children,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      final p = ImpostorScope.of(sheetContext).palette;
      return Container(
        key: const ValueKey('setup-sheet'),
        decoration: BoxDecoration(
          color: p.background,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: p.edge),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.85,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(title, style: titleStyle(p, size: 22)),
                    ),
                    GlassIconButton(
                      icon: Icon(Icons.close, size: 18, color: p.foreground),
                      tooltip: 'Cerrar',
                      onTap: () => Navigator.of(sheetContext).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: SingleChildScrollView(
                    child: ListenableBuilder(
                      listenable: setup,
                      builder: (context, _) => Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: children(context),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

String modeDescription(GameMode mode) => switch (mode) {
  GameMode.classic => 'Palabra para todos; pista para el impostor.',
  GameMode.incognito => 'El impostor ve una palabra falsa.',
  GameMode.chaos => 'Los impostores se sortean cada ronda.',
  GameMode.drawing => 'Dibujan la palabra entre todos.',
  GameMode.questions => 'Todos responden; el impostor, otra parecida.',
  GameMode.camaleon => '16 palabras; el camaleón adivina la secreta.',
  GameMode.dosPalabras => 'Dos palabras; el impostor ve solo una.',
  GameMode.infiltrado => 'Un maestro y un infiltrado secreto.',
};

Future<void> showModeSheet(BuildContext context, SetupController setup) {
  return _showSetupSheet(
    context,
    setup: setup,
    title: 'Modo',
    children: (sheetContext) {
      final p = ImpostorScope.of(sheetContext).palette;
      return [
        for (final mode in GameMode.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: MergeSemantics(
              child: Semantics(
                button: true,
                selected: mode == setup.mode,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    setup.setMode(mode);
                    Navigator.of(sheetContext).pop();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: mode == setup.mode ? p.card : p.glass,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: mode == setup.mode ? p.accent : p.edge,
                        width: mode == setup.mode ? 2 : 1,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          mode.label,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w900,
                            color: mode == setup.mode
                                ? p.cardInk
                                : p.foreground,
                          ),
                        ),
                        Text(
                          modeDescription(mode),
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.25,
                            fontWeight: FontWeight.w600,
                            color: mode == setup.mode ? p.cardInk : p.soft,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
      ];
    },
  );
}

Future<void> showImpostorsSheet(BuildContext context, SetupController setup) {
  return _showSetupSheet(
    context,
    setup: setup,
    title: 'Impostores',
    children: (sheetContext) {
      final p = ImpostorScope.of(sheetContext).palette;
      final hintReason = setup.hintDisabledReason;
      final big = TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w900,
        color: p.foreground,
      );
      return [
        GlassPanel(
          borderRadius: 18,
          child: setup.infiltrado
              ? Text(
                  'No aplica en Infiltrado',
                  style: big.copyWith(color: p.dim),
                )
              : setup.chaos
              ? Text('Al azar', style: big)
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    GlassIconButton(
                      icon: Icon(Icons.remove, size: 18, color: p.foreground),
                      tooltip: 'Menos impostores',
                      onTap: setup.impostorCount > setup.minImpostors
                          ? () =>
                                setup.setImpostorCount(setup.impostorCount - 1)
                          : null,
                    ),
                    const SizedBox(width: 20),
                    Text(
                      '${setup.impostorCount}',
                      style: big.copyWith(fontSize: 34),
                    ),
                    const SizedBox(width: 20),
                    GlassIconButton(
                      icon: Icon(Icons.add, size: 18, color: p.foreground),
                      tooltip: 'Más impostores',
                      onTap: setup.impostorCount < setup.maxImpostors
                          ? () =>
                                setup.setImpostorCount(setup.impostorCount + 1)
                          : null,
                    ),
                  ],
                ),
        ),
        const SizedBox(height: 10),
        _ToggleCard(
          label: 'Pista al impostor',
          subtitle: hintReason ?? 'El impostor recibe una palabra que lo orienta sin delatar la secreta.',
          value: setup.hintsOn,
          disabled: hintReason != null,
          onChanged: setup.setHints,
        ),
      ];
    },
  );
}

Future<void> showRolesSheet(BuildContext context, SetupController setup) {
  return _showSetupSheet(
    context,
    setup: setup,
    title: 'Roles extra',
    children: (sheetContext) {
      final off = setup.infiltrado ? 'No aplica en Infiltrado' : null;
      return [
        _ToggleCard(
          label: 'Mr. White',
          subtitle: off ?? 'Sin palabra: gana solo si adivina',
          value: setup.mrWhite,
          disabled: off != null,
          onChanged: setup.setMrWhite,
        ),
        const SizedBox(height: 10),
        _ToggleCard(
          label: 'Bufón',
          subtitle: off ?? 'Gana si lo votan',
          value: setup.bufon,
          disabled: off != null,
          onChanged: setup.setBufon,
        ),
        const SizedBox(height: 10),
        _ToggleCard(
          label: 'Contrarreloj',
          subtitle: off ?? '90 s para debatir y votar',
          value: setup.contrarreloj,
          disabled: off != null,
          onChanged: setup.setContrarreloj,
        ),
      ];
    },
  );
}

class _ToggleCard extends StatelessWidget {
  const _ToggleCard({
    required this.label,
    required this.subtitle,
    required this.value,
    required this.disabled,
    required this.onChanged,
  });

  final String label;
  final String subtitle;
  final bool value;
  final bool disabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return GlassPanel(
      borderRadius: 18,
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      onTap: disabled ? null : () => onChanged(!value),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ExcludeSemantics(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: disabled ? p.dim : p.foreground,
                    ),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                    color: p.dim,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ToggleSwitch(
            value: disabled ? false : value,
            onChanged: disabled ? null : onChanged,
            semanticLabel: label,
          ),
        ],
      ),
    );
  }
}
