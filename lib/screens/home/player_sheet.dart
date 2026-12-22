import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../characters/suspects.dart';
import '../../game/game.dart';
import '../../ui/scope.dart';
import '../../ui/widgets.dart';

/// Adds a player, or edits and removes [initial].
class PlayerSheet extends StatefulWidget {
  const PlayerSheet({
    super.key,
    required this.initial,
    required this.suggested,
    required this.taken,
    required this.otherNames,
    required this.onSave,
    this.onRemove,
  });

  final Player? initial;
  final Suspect suggested;
  final Set<Suspect> taken;

  /// Lower-cased names of the other players; duplicates are rejected.
  final Set<String> otherNames;
  static const maxNameLength = 16;
  final void Function(String name, Suspect suspect) onSave;
  final VoidCallback? onRemove;

  @override
  State<PlayerSheet> createState() => _PlayerSheetState();
}

class _PlayerSheetState extends State<PlayerSheet> {
  late final TextEditingController _controller;
  late Suspect _suspect;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initial?.name ?? '');
    _controller.addListener(_onTextChanged);
    _suspect = widget.initial?.suspect ?? widget.suggested;
  }

  bool get _duplicate =>
      widget.otherNames.contains(_controller.text.trim().toLowerCase());

  void _onTextChanged() => setState(() {});

  @override
  void dispose() {
    _controller.removeListener(_onTextChanged);
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = ImpostorScope.of(context).palette;
    final canSave = _controller.text.trim().isNotEmpty && !_duplicate;
    final editing = widget.initial != null;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Container(
        decoration: BoxDecoration(
          color: p.background,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          border: Border.all(color: p.edge),
        ),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      editing ? 'Editar jugador' : 'Nuevo jugador',
                      style: titleStyle(p, size: 22),
                    ),
                  ),
                  GlassIconButton(
                    icon: Icon(Icons.close, size: 18, color: p.foreground),
                    tooltip: 'Cerrar',
                    onTap: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _controller,
                autofocus: false,
                maxLength: PlayerSheet.maxNameLength,
                maxLengthEnforcement: MaxLengthEnforcement.enforced,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: p.cardInk,
                ),
                cursorColor: p.accent,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  counterText: _duplicate
                      ? 'Ya hay alguien con ese nombre'
                      : null,
                  counterStyle: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: p.accent,
                  ),
                  hintText: 'Nombre',
                  hintStyle: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: p.cardInk.withValues(alpha: 0.5),
                  ),
                  filled: true,
                  fillColor: p.card,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 14,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide.none,
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: p.accent, width: 2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Text('PERSONAJE', style: kickerStyle(p)),
              const SizedBox(height: 8),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: Suspect.values.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 3,
                  // Grows with the text scale so both lines stay visible.
                  mainAxisExtent:
                      92 +
                      (MediaQuery.textScalerOf(context).scale(12) - 12) * 7,
                  crossAxisSpacing: 8,
                  mainAxisSpacing: 8,
                ),
                itemBuilder: (context, index) {
                  final suspect = Suspect.values[index];
                  final selected = suspect == _suspect;
                  final taken = widget.taken.contains(suspect) && !selected;
                  return Semantics(
                    button: true,
                    selected: selected,
                    label: suspect.displayName,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => setState(() => _suspect = suspect),
                      child: Opacity(
                        opacity: taken ? 0.45 : 1,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          decoration: BoxDecoration(
                            color: selected ? p.card : p.glass,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: selected ? p.accent : p.edge,
                              width: selected ? 2 : 1,
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              SuspectAvatar(suspect: suspect, size: 44),
                              const SizedBox(height: 2),
                              Text(
                                taken
                                    ? '${suspect.displayName} · en uso'
                                    : suspect.displayName,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                  color: selected ? p.cardInk : p.foreground,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  if (widget.onRemove != null) ...[
                    Expanded(
                      child: PillButton(
                        label: 'Quitar',
                        ghost: true,
                        height: 52,
                        fitLabel: true,
                        onPressed: () {
                          widget.onRemove!();
                          Navigator.of(context).pop();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 2,
                    child: PillButton(
                      label: editing ? 'Guardar' : 'Agregar',
                      height: 52,
                      fitLabel: true,
                      onPressed: canSave
                          ? () {
                              widget.onSave(_controller.text.trim(), _suspect);
                              Navigator.of(context).pop();
                            }
                          : null,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
