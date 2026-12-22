import 'package:material_ui/material_ui.dart';

import '../characters/suspects.dart';
import '../content/help_steps.dart';
import '../game/game.dart';
import '../theme/palettes.dart';
import '../ui/scope.dart';
import '../ui/widgets.dart';

/// One item of the "Cómo se juega" help sheet (S30).
class HelpEntry {
  const HelpEntry(this.title, this.text);

  final String title;
  final String text;
}

const List<HelpEntry> helpEntries = [
  HelpEntry(
    'Clásico',
    'Todos reciben la misma palabra menos el impostor, que sabe que lo es. Cada uno dice una palabra relacionada y después votan a quién sacar.',
  ),
  HelpEntry(
    'Incógnito',
    'El impostor recibe otra palabra parecida y no sabe que es el impostor. Va a hablar convencido, así que escuchen bien.',
  ),
  HelpEntry(
    'Caos',
    'Cada ronda la cantidad de impostores es sorpresa: puede haber uno solo o varios.',
  ),
  HelpEntry(
    'Dibujo',
    'Cada uno hace un solo trazo por turno, en dos vueltas, y entre todos dibujan la palabra. El impostor solo ve la categoría. Necesita 4 jugadores o más.',
  ),
  HelpEntry(
    'Preguntas',
    'Todos responden en voz alta la misma pregunta, menos el impostor, que recibe otra parecida sin saberlo. Después se revela la pregunta y votan.',
  ),
  HelpEntry(
    'Camaleón',
    'Todos ven 16 palabras de un tema, pero solo los inocentes saben cuál es la secreta. El camaleón tiene que deducirla. Si lo atrapan, toca la que cree y la app le dice si acertó.',
  ),
  HelpEntry(
    'Dos palabras',
    'Los inocentes ven dos palabras y su pista tiene que servir para las dos a la vez. El impostor ve solo una y tiene que disimular.',
  ),
  HelpEntry(
    'Infiltrado',
    'Un Maestro sabe la palabra y responde Sí, No o No sé. Los demás tienen 4 minutos para adivinarla. Un infiltrado secreto también la sabe y ayuda sin que se note: si la adivinan, voten quién es.',
  ),
  HelpEntry(
    'Mr. White (opcional)',
    'No recibe palabra y juega del lado de los impostores. Si lo votan para afuera y adivina la palabra, gana solo. Necesita 5 jugadores o más.',
  ),
  HelpEntry(
    'Bufón (opcional)',
    'Tiene la palabra como los inocentes, pero quiere que lo voten. Si lo sacan, gana solo. Necesita 5 jugadores o más.',
  ),
  HelpEntry(
    'Contrarreloj (opcional)',
    'Al abrir la votación hay 90 segundos para decidir. Si se acaba el tiempo sin sacar a nadie, ganan los impostores.',
  ),
  HelpEntry(
    'Pista al impostor',
    'El impostor recibe una palabra que lo orienta sin delatar la secreta.',
  ),
  HelpEntry(
    'Cómo se gana',
    'Los inocentes ganan si sacan a todos los impostores (y a Mr. White si está). Los impostores ganan si llegan a ser tantos como los inocentes. Un impostor atrapado tiene una última chance: si adivina la palabra, ganan los impostores.',
  ),
];

Future<void> showHelpSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const HelpSheet(),
  );
}

/// Three illustrated steps for the chosen mode, with every mode and option
/// one tap away.
class HelpSheet extends StatefulWidget {
  const HelpSheet({super.key});

  @override
  State<HelpSheet> createState() => _HelpSheetState();
}

class _HelpSheetState extends State<HelpSheet> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final scope = ImpostorScope.of(context);
    final p = scope.palette;
    final mode = scope.prefs.mode;
    return Container(
      key: const ValueKey('help-sheet'),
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
            maxHeight: MediaQuery.sizeOf(context).height * 0.85,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Cómo se juega',
                      style: titleStyle(p, size: 24),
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
              Flexible(
                child: SingleChildScrollView(
                  key: const ValueKey('help-scroll'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_all)
                        for (final entry in helpEntries) _entry(p, entry)
                      else
                        ..._steps(p, mode),
                      PillButton(
                        label: _all
                            ? 'Ver los tres pasos'
                            : 'Ver los otros modos',
                        ghost: true,
                        expand: true,
                        fitLabel: true,
                        height: 48,
                        onPressed: () => setState(() => _all = !_all),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              PillButton(
                label: 'Entendido',
                expand: true,
                fitLabel: true,
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _steps(ImpostorPalette p, GameMode mode) => [
    Text(mode.label, style: titleStyle(p, size: 30, color: p.accent)),
    const SizedBox(height: 12),
    for (final step in helpStepsFor(mode))
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: GlassPanel(
          borderRadius: 18,
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              SuspectAvatar(
                suspect: step.suspect,
                expression: step.expression,
                size: 62,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  step.text,
                  style: TextStyle(
                    fontSize: 15,
                    height: 1.3,
                    fontWeight: FontWeight.w800,
                    color: p.foreground,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
  ];

  Widget _entry(ImpostorPalette p, HelpEntry entry) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: GlassPanel(
      borderRadius: 18,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            entry.title,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w900,
              color: p.foreground,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            entry.text,
            style: TextStyle(
              fontSize: 13,
              height: 1.35,
              fontWeight: FontWeight.w600,
              color: p.soft,
            ),
          ),
        ],
      ),
    ),
  );
}
