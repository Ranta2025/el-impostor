import '../characters/suspects.dart';
import '../game/game.dart';

/// One illustrated step of the help for a mode (S11).
typedef HelpStep = ({Suspect suspect, Expression expression, String text});

/// Exactly three steps: the deal, the turn and the vote.
List<HelpStep> helpStepsFor(GameMode mode) {
  final texts = switch (mode) {
    GameMode.classic => const [
      'Todos ven la misma palabra, menos el impostor.',
      'Cada uno dice una pista sin nombrarla.',
      'Voten a quien les suene raro.',
    ],
    GameMode.incognito => const [
      'El impostor ve otra palabra parecida y no lo sabe.',
      'Cada uno dice una pista sin nombrar su palabra.',
      'Voten a quien les suene raro.',
    ],
    GameMode.chaos => const [
      'Cada ronda, la cantidad de impostores es sorpresa.',
      'Cada uno dice una pista sin nombrar la palabra.',
      'Voten a quien les suene raro.',
    ],
    GameMode.drawing => const [
      'Todos ven la palabra; el impostor, solo la categoría.',
      'Cada uno hace un trazo por turno, en dos vueltas.',
      'Miren el dibujo y voten al impostor.',
    ],
    GameMode.questions => const [
      'Todos reciben una pregunta; el impostor, otra parecida.',
      'Cada uno responde en voz alta, corto.',
      'Se revela la pregunta y votan.',
    ],
    GameMode.camaleon => const [
      'Todos ven 16 palabras; el camaleón no sabe cuál es la secreta.',
      'Cada uno dice una pista sin nombrarla.',
      'Voten. Si lo atrapan, todavía puede adivinar la palabra.',
    ],
    GameMode.dosPalabras => const [
      'Los inocentes ven dos palabras; el impostor, solo una.',
      'Cada pista tiene que servir para las dos.',
      'Voten a quien les suene raro.',
    ],
    GameMode.infiltrado => const [
      'El Maestro sabe la palabra, y un infiltrado secreto también.',
      'Pregunten cosas de sí o no: tienen 4 minutos.',
      'Si la adivinan, voten quién era el infiltrado.',
    ],
  };
  const faces = [
    (Suspect.bolo, Expression.normal),
    (Suspect.gota, Expression.happy),
    (Suspect.cubi, Expression.suspicion),
  ];
  return [
    for (var i = 0; i < texts.length; i++)
      (suspect: faces[i].$1, expression: faces[i].$2, text: texts[i]),
  ];
}
