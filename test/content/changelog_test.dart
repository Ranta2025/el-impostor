import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/content/changelog.dart';

List<int> _versionParts(String version) =>
    version.split('.').map(int.parse).toList();

int _compareVersions(String a, String b) {
  final pa = _versionParts(a);
  final pb = _versionParts(b);
  for (var i = 0; i < 3; i++) {
    final diff = pa[i].compareTo(pb[i]);
    if (diff != 0) return diff;
  }
  return 0;
}

void main() {
  group('changelog (S26)', () {
    test('ships the newest entries first with their copy', () {
      expect(releaseNotes, hasLength(14));
      expect(releaseNotes.map((n) => (n.version, n.title, n.date)).toList(), [
        ('0.4.0', 'Diseño nuevo y online más estable', null),
        ('0.3.0', 'Todos los modos en online', null),
        ('0.2.2', 'Voz en las salas online', null),
        ('0.2.1', 'Salir de la sala y web sin VPN', null),
        ('0.2.0', 'Jugar online', null),
        ('0.1.9', 'Dos palabras e Infiltrado', null),
        ('0.1.8', 'Contrarreloj y Camaleón', null),
        ('0.1.7', 'Modo Preguntas', null),
        ('0.1.6', 'Mr. White y Bufón', null),
        ('0.1.5', 'Modo Dibujo', '2026-12-19'),
        ('0.1.4', 'Conexiones lentas y ayuda', '2026-12-19'),
        ('0.1.3', 'Descargas por tramos', '2026-12-18'),
        ('0.1.2', 'Nuevo diseño', '2026-12-18'),
        ('0.1.1', 'Primera versión', '2026-12-18'),
      ]);
      expect(releaseNotes.first.bullets, [
        'Diseño nuevo: Los Sospechosos ahora también juegan online, con caras que cambian según el momento, y la app estrena ícono.',
        'La revelación ocupa toda la pantalla, con suspenso y vibración, y al final podés compartir el resultado como imagen.',
        'El inicio abre directo en la partida en persona, con tus jugadores guardados; Jugar online queda a un toque.',
        'Online más estable: Dibujo ya no te desconecta, volver a la sala después de un corte funciona mejor y se puede jugar de nuevo sin crear otra sala.',
        'La descarga es mucho más liviana: de 89 MB a unos 54 MB.',
      ]);
      expect(releaseNotes[1].bullets, [
        'La sala online ahora tiene todos los modos: además de Clásico, Incógnito y Caos, están Dibujo, Preguntas, Camaleón, Dos palabras e Infiltrado.',
        'Roles opcionales Mr. White y Bufón, y Contrarreloj de 90 segundos para votar; en la app y en la web.',
        'Dibujo con canvas compartido y dos vueltas; Preguntas con 80 pares y respuestas en voz alta; Infiltrado con Maestro y reloj de 4 minutos.',
      ]);
      expect(releaseNotes[2].bullets, [
        'Nuevo: hablá con tus amigos en la sala online. Tocá Activar voz; podés silenciarte o salir de la voz cuando quieras.',
        'Hasta 8 personas con voz por sala. Al lado de cada jugador ves si tiene voz, si está silenciado o si no conectó el audio.',
        'La voz usa tus datos: abajo ves cuántos megas lleva. Si están en el mismo cuarto, usen audífonos para que no pite.',
      ]);
      expect(releaseNotes[3].bullets, [
        'Si alguien sale de la sala se va de la lista y los demás se enteran; si se va el anfitrión, se cierra la sala para todos.',
        'La app ahora usa importor.vercel.app para jugar online y muestra la dirección de la web para compartir.',
      ]);
      expect(releaseNotes[4].bullets, [
        'Nuevo botón Jugar online en la app: creá una sala o unite con un código desde el teléfono.',
        'Jugá con amigos desde la app o la web: cartas privadas, pistas, votación secreta, última chance, resultado, podio y chat.',
      ]);
      expect(releaseNotes[5].bullets, [
        'Nuevo modo Dos palabras: tu pista tiene que servir para dos palabras a la vez, y el impostor ve solo una.',
        'Nuevo modo Infiltrado: adivinen la palabra preguntando al Maestro y descubran quién ya la sabía.',
        'Ajustes más ordenado: temas en su propia pantalla y ayuda en un solo lugar.',
      ]);
      expect(releaseNotes[6].bullets, [
        'Nuevo modo Camaleón: todos ven 16 palabras y el camaleón tiene que adivinar cuál es la secreta.',
        'Contrarreloj opcional: 90 segundos para votar o ganan los impostores.',
      ]);
      expect(releaseNotes[7].bullets, [
        'Nuevo modo Preguntas: todos responden una pregunta y el impostor recibe otra parecida sin saberlo.',
        'Más de 70 pares de preguntas para responder corto y en voz alta.',
      ]);
      expect(releaseNotes[8].bullets, [
        'Nuevos roles opcionales en PARTIDA: Mr. White (no tiene palabra y puede ganar solo si adivina) y Bufón (gana solo si lo votan).',
        'Nueva sección Novedades en Ajustes con lo que trae cada versión.',
        'Si salís de Ajustes durante una descarga, al volver la ves seguir y no se empieza otra.',
      ]);
      expect(releaseNotes[9].bullets, [
        'Nuevo modo Dibujo: cada uno hace un trazo por turno, en dos vueltas, y el impostor solo ve la categoría.',
        'El dibujo se ve en la votación y en el resultado.',
      ]);
      expect(releaseNotes[10].bullets, [
        'Buscar actualizaciones muestra que está cargando y reintenta sola si la conexión falla.',
        'Reportá errores o sugerí mejoras desde Ajustes → Ayuda, sin cuenta.',
      ]);
      expect(releaseNotes[11].bullets, [
        'Si se corta la descarga de una actualización, sigue desde donde quedó.',
      ]);
      expect(releaseNotes[12].bullets, [
        'Diseño nuevo con 8 temas: 6 oscuros con neón y 2 claros.',
        'Pistas más sutiles que guían sin delatar la palabra.',
      ]);
      expect(releaseNotes[13].bullets, [
        '16 categorías, modos Clásico, Incógnito y Caos.',
        'Eliminación por votos, última chance del impostor y marcador.',
        'Jugadores guardados y actualizaciones desde la app.',
      ]);
    });

    test('versions are unique and strictly decreasing', () {
      final versions = releaseNotes.map((n) => n.version).toList();
      expect(versions.toSet(), hasLength(versions.length));
      for (var i = 1; i < versions.length; i++) {
        expect(
          _compareVersions(versions[i - 1], versions[i]),
          greaterThan(0),
          reason: '${versions[i - 1]} must be newer than ${versions[i]}',
        );
      }
    });

    test('every entry has non-empty bullets', () {
      for (final note in releaseNotes) {
        expect(note.bullets, isNotEmpty, reason: note.version);
        for (final bullet in note.bullets) {
          expect(bullet.trim(), isNotEmpty, reason: note.version);
        }
      }
    });

    test('lookup by version returns the entry or null', () {
      expect(releaseNoteFor('0.2.1')?.title, 'Salir de la sala y web sin VPN');
      expect(releaseNoteFor('0.2.1')?.date, isNull);
      expect(releaseNoteFor('0.2.0')?.title, 'Jugar online');
      expect(releaseNoteFor('0.2.0')?.date, isNull);
      expect(releaseNoteFor('0.1.9')?.title, 'Dos palabras e Infiltrado');
      expect(releaseNoteFor('0.1.9')?.date, isNull);
      expect(releaseNoteFor('0.1.8')?.title, 'Contrarreloj y Camaleón');
      expect(releaseNoteFor('0.1.8')?.date, isNull);
      expect(releaseNoteFor('0.1.7')?.title, 'Modo Preguntas');
      expect(releaseNoteFor('0.1.7')?.date, isNull);
      expect(releaseNoteFor('0.1.5')?.title, 'Modo Dibujo');
      expect(releaseNoteFor('0.1.6')?.date, isNull);
      expect(releaseNoteFor('9.9.9'), isNull);
    });

    // Release guard: pubspec's version name must be in the changelog, and the
    // newest entry may be ahead of pubspec by at most one release (the next
    // version can be prepared before the bump). It may never be behind.
    test('pubspec version matches the changelog within one release', () {
      final pubspec = File('pubspec.yaml').readAsStringSync();
      final match = RegExp(
        r'^version:\s*([0-9]+\.[0-9]+\.[0-9]+)\+',
        multiLine: true,
      ).firstMatch(pubspec);
      expect(match, isNotNull, reason: 'pubspec.yaml must declare version');
      final version = match!.group(1)!;
      final index = releaseNotes.indexWhere((n) => n.version == version);
      expect(
        index,
        isNot(-1),
        reason: 'pubspec version $version is missing from the changelog',
      );
      expect(
        index,
        lessThanOrEqualTo(1),
        reason: 'changelog is more than one release ahead of $version',
      );
    });
  });
}
