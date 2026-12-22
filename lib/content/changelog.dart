/// One release's notes shown in Ajustes and the Novedades screen (S26).
class ReleaseNote {
  const ReleaseNote({
    required this.version,
    required this.title,
    required this.bullets,
    this.date,
  });

  final String version;
  final String title;

  /// ISO date (`YYYY-MM-DD`), when the release has one.
  final String? date;
  final List<String> bullets;
}

/// Bundled release notes, newest first (S26). Every release adds its entry.
const List<ReleaseNote> releaseNotes = [
  ReleaseNote(
    version: '0.4.0',
    title: 'Diseño nuevo y online más estable',
    bullets: [
      'Diseño nuevo: Los Sospechosos ahora también juegan online, con caras que cambian según el momento, y la app estrena ícono.',
      'La revelación ocupa toda la pantalla, con suspenso y vibración, y al final podés compartir el resultado como imagen.',
      'El inicio abre directo en la partida en persona, con tus jugadores guardados; Jugar online queda a un toque.',
      'Online más estable: Dibujo ya no te desconecta, volver a la sala después de un corte funciona mejor y se puede jugar de nuevo sin crear otra sala.',
      'La descarga es mucho más liviana: de 89 MB a unos 54 MB.',
    ],
  ),
  ReleaseNote(
    version: '0.3.0',
    title: 'Todos los modos en online',
    bullets: [
      'La sala online ahora tiene todos los modos: además de Clásico, Incógnito y Caos, están Dibujo, Preguntas, Camaleón, Dos palabras e Infiltrado.',
      'Roles opcionales Mr. White y Bufón, y Contrarreloj de 90 segundos para votar; en la app y en la web.',
      'Dibujo con canvas compartido y dos vueltas; Preguntas con 80 pares y respuestas en voz alta; Infiltrado con Maestro y reloj de 4 minutos.',
    ],
  ),
  ReleaseNote(
    version: '0.2.2',
    title: 'Voz en las salas online',
    bullets: [
      'Nuevo: hablá con tus amigos en la sala online. Tocá Activar voz; podés silenciarte o salir de la voz cuando quieras.',
      'Hasta 8 personas con voz por sala. Al lado de cada jugador ves si tiene voz, si está silenciado o si no conectó el audio.',
      'La voz usa tus datos: abajo ves cuántos megas lleva. Si están en el mismo cuarto, usen audífonos para que no pite.',
    ],
  ),
  ReleaseNote(
    version: '0.2.1',
    title: 'Salir de la sala y web sin VPN',
    bullets: [
      'Si alguien sale de la sala se va de la lista y los demás se enteran; si se va el anfitrión, se cierra la sala para todos.',
      'La app ahora usa importor.vercel.app para jugar online y muestra la dirección de la web para compartir.',
    ],
  ),
  ReleaseNote(
    version: '0.2.0',
    title: 'Jugar online',
    bullets: [
      'Nuevo botón Jugar online en la app: creá una sala o unite con un código desde el teléfono.',
      'Jugá con amigos desde la app o la web: cartas privadas, pistas, votación secreta, última chance, resultado, podio y chat.',
    ],
  ),
  ReleaseNote(
    version: '0.1.9',
    title: 'Dos palabras e Infiltrado',
    bullets: [
      'Nuevo modo Dos palabras: tu pista tiene que servir para dos palabras a la vez, y el impostor ve solo una.',
      'Nuevo modo Infiltrado: adivinen la palabra preguntando al Maestro y descubran quién ya la sabía.',
      'Ajustes más ordenado: temas en su propia pantalla y ayuda en un solo lugar.',
    ],
  ),
  ReleaseNote(
    version: '0.1.8',
    title: 'Contrarreloj y Camaleón',
    bullets: [
      'Nuevo modo Camaleón: todos ven 16 palabras y el camaleón tiene que adivinar cuál es la secreta.',
      'Contrarreloj opcional: 90 segundos para votar o ganan los impostores.',
    ],
  ),
  ReleaseNote(
    version: '0.1.7',
    title: 'Modo Preguntas',
    bullets: [
      'Nuevo modo Preguntas: todos responden una pregunta y el impostor recibe otra parecida sin saberlo.',
      'Más de 70 pares de preguntas para responder corto y en voz alta.',
    ],
  ),
  ReleaseNote(
    version: '0.1.6',
    title: 'Mr. White y Bufón',
    bullets: [
      'Nuevos roles opcionales en PARTIDA: Mr. White (no tiene palabra y puede ganar solo si adivina) y Bufón (gana solo si lo votan).',
      'Nueva sección Novedades en Ajustes con lo que trae cada versión.',
      'Si salís de Ajustes durante una descarga, al volver la ves seguir y no se empieza otra.',
    ],
  ),
  ReleaseNote(
    version: '0.1.5',
    title: 'Modo Dibujo',
    date: '2026-12-19',
    bullets: [
      'Nuevo modo Dibujo: cada uno hace un trazo por turno, en dos vueltas, y el impostor solo ve la categoría.',
      'El dibujo se ve en la votación y en el resultado.',
    ],
  ),
  ReleaseNote(
    version: '0.1.4',
    title: 'Conexiones lentas y ayuda',
    date: '2026-12-19',
    bullets: [
      'Buscar actualizaciones muestra que está cargando y reintenta sola si la conexión falla.',
      'Reportá errores o sugerí mejoras desde Ajustes → Ayuda, sin cuenta.',
    ],
  ),
  ReleaseNote(
    version: '0.1.3',
    title: 'Descargas por tramos',
    date: '2026-12-18',
    bullets: [
      'Si se corta la descarga de una actualización, sigue desde donde quedó.',
    ],
  ),
  ReleaseNote(
    version: '0.1.2',
    title: 'Nuevo diseño',
    date: '2026-12-18',
    bullets: [
      'Diseño nuevo con 8 temas: 6 oscuros con neón y 2 claros.',
      'Pistas más sutiles que guían sin delatar la palabra.',
    ],
  ),
  ReleaseNote(
    version: '0.1.1',
    title: 'Primera versión',
    date: '2026-12-18',
    bullets: [
      '16 categorías, modos Clásico, Incógnito y Caos.',
      'Eliminación por votos, última chance del impostor y marcador.',
      'Jugadores guardados y actualizaciones desde la app.',
    ],
  ),
];

/// Entry for [version], or null when that version has no notes.
ReleaseNote? releaseNoteFor(String version) {
  for (final note in releaseNotes) {
    if (note.version == version) return note;
  }
  return null;
}
