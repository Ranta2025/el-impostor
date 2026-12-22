import 'package:material_ui/material_ui.dart';

import '../../ui/scope.dart';
import '../../ui/widgets.dart';
import 'setup_controller.dart';

/// The match settings in four rows; each opens its control.
class SetupSummary extends StatelessWidget {
  const SetupSummary({
    super.key,
    required this.setup,
    required this.onMode,
    required this.onCategories,
    required this.onImpostors,
    required this.onRoles,
  });

  final SetupController setup;
  final VoidCallback onMode;
  final VoidCallback onCategories;
  final VoidCallback onImpostors;
  final VoidCallback onRoles;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      borderRadius: 20,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        children: [
          _SummaryRow(label: 'Modo', value: setup.mode.label, onTap: onMode),
          _SummaryRow(
            label: 'Categorías',
            value: setup.categoriesValue,
            detail: setup.categoriesApply ? setup.categoryNames : null,
            dimmed: !setup.categoriesApply,
            onTap: setup.categoriesApply ? onCategories : null,
          ),
          _SummaryRow(
            label: 'Impostores',
            value: setup.impostorsValue,
            dimmed: setup.infiltrado,
            onTap: onImpostors,
          ),
          _SummaryRow(
            label: 'Roles extra',
            value: setup.rolesValue,
            dimmed: setup.infiltrado,
            onTap: onRoles,
          ),
        ],
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({
    required this.label,
    required this.value,
    required this.onTap,
    this.detail,
    this.dimmed = false,
  });

  final String label;
  final String value;
  final String? detail;
  final bool dimmed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    return MergeSemantics(
      child: Semantics(
        button: true,
        enabled: onTap != null,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            child: Row(
              children: [
                // Large system text wraps the label instead of pushing the value out.
                ConstrainedBox(
                  constraints: BoxConstraints(
                    maxWidth: MediaQuery.sizeOf(context).width * 0.4,
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: p.foreground,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        value,
                        textAlign: TextAlign.end,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                          color: dimmed ? p.dim : p.accent,
                        ),
                      ),
                      if (detail != null && detail!.isNotEmpty)
                        Text(
                          detail!,
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: p.dim,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  Icons.chevron_right,
                  size: 18,
                  color: onTap == null ? Colors.transparent : p.dim,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
