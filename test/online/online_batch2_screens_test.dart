import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/online/online_api.dart';
import 'package:impostor_app/theme/palettes.dart';
import 'package:impostor_app/ui/drawing_canvas.dart';
import 'package:impostor_app/ui/widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'test_helpers.dart';

PillButton _button(WidgetTester tester, String label) =>
    tester.widget<PillButton>(
      find.ancestor(of: find.text(label), matching: find.byType(PillButton)),
    );

Future<TestGesture> _revealCard(WidgetTester tester) async {
  final card = find.byKey(const ValueKey('online-card'));
  await tester.ensureVisible(card);
  await tester.pumpAndSettle();
  final gesture = await tester.startGesture(tester.getCenter(card));
  await tester.pump();
  return gesture;
}

Future<void> _drawOnCanvas(WidgetTester tester) async {
  final canvas = find.byKey(const ValueKey('online-draw-canvas'));
  await tester.ensureVisible(canvas);
  await tester.pumpAndSettle();
  final surface = find.descendant(
    of: canvas,
    matching: find.byType(CustomPaint),
  );
  final rect = tester.getRect(surface.first);
  final gesture = await tester.startGesture(
    rect.topLeft + Offset(rect.width * 0.2, rect.height * 0.2),
  );
  await tester.pump();
  await gesture.moveTo(
    rect.topLeft + Offset(rect.width * 0.5, rect.height * 0.5),
  );
  await tester.pump();
  await gesture.moveTo(
    rect.topLeft + Offset(rect.width * 0.8, rect.height * 0.7),
  );
  await tester.pump();
  await gesture.up();
  await tester.pumpAndSettle();
}

Map<String, dynamic> _resultJson({
  required String mode,
  int round = 1,
  String word = 'Pizza',
  String? citizenQuestion,
  String? outcome,
  String? maestroId,
  String? infiltradoId,
  String category = 'Comida',
  String accusedId = 'p2',
  String accusedRole = 'impostor',
  List<Map<String, dynamic>> eliminated = const [
    {'id': 'p2', 'name': 'Beto', 'role': 'impostor'},
  ],
  List<String> impostorIds = const ['p2'],
  bool citizensWin = true,
  bool escapeGuessed = false,
  bool timedOut = false,
  List<Map<String, dynamic>>? strokes,
  Map<String, String>? roles,
  Map<String, int> gains = const {'p1': 1, 'p3': 1},
  Map<String, int> scores = const {'p1': 1, 'p2': 0, 'p3': 1},
}) => {
  'type': 'result',
  'round': round,
  'totalRounds': 5,
  'mode': mode,
  'word': word,
  'citizenQuestion': ?citizenQuestion,
  'outcome': ?outcome,
  'maestroId': ?maestroId,
  'infiltradoId': ?infiltradoId,
  'strokes': ?strokes,
  'category': category,
  'accusedId': accusedId,
  'accusedRole': accusedRole,
  'eliminated': eliminated,
  'impostorIds': impostorIds,
  'citizensWin': citizensWin,
  'escapeGuessed': escapeGuessed,
  'timedOut': timedOut,
  'roles': ?roles,
  'tieBreak': false,
  'tieBreakCandidates': <String>[],
  'gains': gains,
  'scores': scores,
  'finalRound': false,
};

void main() {
  group('Infiltrado maestro and cards (S51)', () {
    testWidgets('host sees Maestro announcement and deals cards', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        started: true,
        players: const [ana, beto, carla, dani],
      );
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'maestro',
        'round': 1,
        'totalRounds': 5,
        'maestroId': 'p2',
        'order': ['p1', 'p2', 'p3', 'p4'],
      });
      await tester.pumpAndSettle();
      expect(find.text('ESTE ES EL MAESTRO'), findsOneWidget);
      expect(find.text('Beto es el MAESTRO'), findsOneWidget);
      expect(
        find.text(
          'El Maestro sabe la palabra y solo responde Sí, No o No sé.',
        ),
        findsOneWidget,
      );
      final button = _button(tester, 'Repartir cartas');
      expect(button.onPressed, isNotNull);
      await tester.ensureVisible(find.text('Repartir cartas'));
      await tester.tap(find.text('Repartir cartas'));
      await tester.pumpAndSettle();
      expect(harness.client.sent.whereType<DealCardsMessage>(), hasLength(1));
    });

    testWidgets('guest waits for host to deal cards', (tester) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        myId: 'p2',
        myName: 'Beto',
        hostId: 'p1',
        started: true,
        players: const [ana, beto, carla, dani],
      );
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'maestro',
        'round': 1,
        'totalRounds': 5,
        'maestroId': 'p2',
        'order': ['p1', 'p2', 'p3', 'p4'],
      });
      await tester.pumpAndSettle();
      expect(find.text('Beto es el MAESTRO'), findsOneWidget);
      expect(find.text('Repartir cartas'), findsNothing);
      expect(find.textContaining('Esperando que el anfitrión'), findsOneWidget);
    });

    testWidgets('Infiltrado cards keep Maestro, Infiltrado and bystander private', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        started: true,
        players: const [ana, beto, carla, dani],
      );

      emitRawServer(harness, {
        'type': 'card',
        'round': 1,
        'mode': 'infiltrado',
        'role': 'maestro',
        'showsImpostorLabel': false,
        'category': 'Comida',
        'categoryId': 'comida',
        'word': 'Pizza',
      });
      emitPhase(harness, phase: OnlineRoomPhase.ready, order: ['p1', 'p2', 'p3', 'p4']);
      await tester.pumpAndSettle();
      expect(find.text('Pizza'), findsNothing);
      var gesture = await _revealCard(tester);
      expect(find.text('Sos el MAESTRO'), findsOneWidget);
      expect(find.text('Pizza'), findsOneWidget);
      expect(find.text('Sos el INFILTRADO'), findsNothing);
      await gesture.up();
      await tester.pumpAndSettle();

      emitRawServer(harness, {
        'type': 'card',
        'round': 1,
        'mode': 'infiltrado',
        'role': 'infiltrado',
        'showsImpostorLabel': false,
        'category': 'Comida',
        'categoryId': 'comida',
        'word': 'Pizza',
      });
      emitPhase(harness, phase: OnlineRoomPhase.ready, order: ['p1', 'p2', 'p3', 'p4']);
      await tester.pumpAndSettle();
      gesture = await _revealCard(tester);
      expect(find.text('Sos el INFILTRADO'), findsOneWidget);
      expect(find.text('Pizza'), findsOneWidget);
      expect(
        find.text('Ayudá a adivinarla sin que se note.'),
        findsOneWidget,
      );
      await gesture.up();
      await tester.pumpAndSettle();

      emitRawServer(harness, {
        'type': 'card',
        'round': 1,
        'mode': 'infiltrado',
        'role': 'bystander',
        'showsImpostorLabel': false,
        'category': 'Comida',
        'categoryId': 'comida',
      });
      emitPhase(harness, phase: OnlineRoomPhase.ready, order: ['p1', 'p2', 'p3', 'p4']);
      await tester.pumpAndSettle();
      gesture = await _revealCard(tester);
      expect(find.text('No sabés la palabra'), findsOneWidget);
      expect(
        find.text('Preguntale al Maestro cosas de sí o no.'),
        findsOneWidget,
      );
      expect(find.text('Pizza'), findsNothing);
      expect(find.text('Sos el INFILTRADO'), findsNothing);
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets(
      'Preguntas card shows TU PREGUNTA for citizens and impostor without label',
      (tester) async {
        final harness = await pumpOnlineApp(tester);
        joinRoom(harness, started: true);
        emitRawServer(harness, {
          'type': 'card',
          'round': 1,
          'mode': 'preguntas',
          'role': 'citizen',
          'showsImpostorLabel': false,
          'question': '¿Cuántas horas dormís?',
        });
        emitPhase(harness, phase: OnlineRoomPhase.ready);
        await tester.pumpAndSettle();
        var gesture = await _revealCard(tester);
        expect(find.text('TU PREGUNTA'), findsOneWidget);
        expect(find.text('¿Cuántas horas dormís?'), findsOneWidget);
        expect(find.textContaining('IMPOSTOR'), findsNothing);
        await gesture.up();
        await tester.pumpAndSettle();

        emitRawServer(harness, {
          'type': 'card',
          'round': 2,
          'mode': 'preguntas',
          'role': 'impostor',
          'showsImpostorLabel': false,
          'question': '¿Cuántas horas usás el celular?',
        });
        emitPhase(harness, phase: OnlineRoomPhase.ready, round: 2);
        await tester.pumpAndSettle();
        gesture = await _revealCard(tester);
        expect(find.text('TU PREGUNTA'), findsOneWidget);
        expect(find.text('¿Cuántas horas usás el celular?'), findsOneWidget);
        expect(find.textContaining('IMPOSTOR'), findsNothing);
        await gesture.up();
        await tester.pumpAndSettle();

        emitRawServer(harness, {
          'type': 'card',
          'round': 3,
          'mode': 'preguntas',
          'role': 'mrWhite',
          'showsImpostorLabel': false,
        });
        emitPhase(harness, phase: OnlineRoomPhase.ready, round: 3);
        await tester.pumpAndSettle();
        gesture = await _revealCard(tester);
        expect(find.text('Sos MR. WHITE'), findsOneWidget);
        expect(
          find.text('No tenés palabra. Escuchá a los demás y disimulá.'),
          findsOneWidget,
        );
        expect(find.text('TU PREGUNTA'), findsNothing);
        await gesture.up();
        await tester.pumpAndSettle();
      },
    );
  });

  group('Preguntas answer and reveal screens (S50)', () {
    testWidgets('answer shows speaker, next and host advances with Siguiente', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'answer',
        'round': 1,
        'totalRounds': 5,
        'speakerId': 'p1',
        'order': ['p1', 'p2', 'p3'],
      });
      await tester.pumpAndSettle();
      expect(find.text('AHORA RESPONDE'), findsOneWidget);
      expect(find.text('Ana'), findsWidgets);
      expect(find.text('Respondé en voz alta, corto.'), findsOneWidget);
      expect(find.text('Siguiente: Beto'), findsOneWidget);
      expect(find.text('Turno 1 de 3'), findsOneWidget);
      final button = _button(tester, 'Siguiente');
      expect(button.onPressed, isNotNull);
      await tester.ensureVisible(find.text('Siguiente'));
      await tester.tap(find.text('Siguiente'));
      await tester.pumpAndSettle();
      expect(harness.client.sent.whereType<NextAnswerMessage>(), hasLength(1));

      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'answer',
        'round': 1,
        'totalRounds': 5,
        'speakerId': 'p3',
        'order': ['p1', 'p2', 'p3'],
      });
      await tester.pumpAndSettle();
      expect(find.text('Carla'), findsWidgets);
      expect(find.text('Siguiente: último'), findsOneWidget);
      expect(find.text('Turno 3 de 3'), findsOneWidget);
    });

    testWidgets('questionReveal shows public question and host goes to vote', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'questionReveal',
        'round': 1,
        'totalRounds': 5,
        'order': ['p1', 'p2', 'p3'],
        'citizenQuestion': '¿Qué comida pedirías hoy?',
      });
      await tester.pumpAndSettle();
      expect(find.text('LA PREGUNTA ERA'), findsOneWidget);
      expect(find.text('¿Qué comida pedirías hoy?'), findsOneWidget);
      expect(_button(tester, 'Ir a votar').onPressed, isNotNull);
      await tester.ensureVisible(find.text('Ir a votar'));
      await tester.tap(find.text('Ir a votar'));
      await tester.pumpAndSettle();
      expect(harness.client.sent.whereType<NextAnswerMessage>(), hasLength(1));
    });

    testWidgets('guest waits on questionReveal', (tester) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        myId: 'p2',
        myName: 'Beto',
        hostId: 'p1',
        started: true,
      );
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'questionReveal',
        'round': 1,
        'totalRounds': 5,
        'order': ['p1', 'p2', 'p3'],
        'citizenQuestion': '¿Qué comida pedirías hoy?',
      });
      await tester.pumpAndSettle();
      expect(find.text('¿Qué comida pedirías hoy?'), findsOneWidget);
      expect(find.text('Ir a votar'), findsNothing);
      expect(find.textContaining('Esperando que el anfitrión'), findsOneWidget);
    });
  });

  group('Infiltrado questioning screen (S51)', () {
    testWidgets(
      'shows category and countdown from deadline, host sends guessed',
      (tester) async {
        final harness = await pumpOnlineApp(tester);
        joinRoom(
          harness,
          started: true,
          players: const [ana, beto, carla, dani],
        );
        final deadline = DateTime.now().millisecondsSinceEpoch + 5000;
        emitRawServer(harness, {
          'type': 'phase',
          'phase': 'questioning',
          'round': 1,
          'totalRounds': 5,
          'order': ['p1', 'p2', 'p3', 'p4'],
          'category': 'Comida',
          'questionDeadline': deadline,
        });
        await tester.pumpAndSettle();
        expect(find.text('CATEGORÍA'), findsOneWidget);
        expect(find.text('Comida'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('online-question-countdown')),
          findsOneWidget,
        );
        final label = tester.widget<Text>(
          find.byKey(const ValueKey('online-question-countdown-label')),
        );
        expect(label.data, matches(RegExp(r'^0:0[45]$')));
        expect(label.style?.color, ImpostorPalette.aurora_.accent);
        expect(find.textContaining('Maestro'), findsWidgets);
        final button = _button(tester, '¡La adivinaron!');
        expect(button.onPressed, isNotNull);
        await tester.ensureVisible(find.text('¡La adivinaron!'));
        await tester.tap(find.text('¡La adivinaron!'));
        await tester.pumpAndSettle();
        expect(
          harness.client.sent.whereType<InfiltradoGuessedMessage>(),
          hasLength(1),
        );
      },
    );

    testWidgets('expired deadline waits for the server and disables actions', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        started: true,
        players: const [ana, beto, carla, dani],
      );
      final deadline = DateTime.now().millisecondsSinceEpoch - 1000;
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'questioning',
        'round': 1,
        'totalRounds': 5,
        'order': ['p1', 'p2', 'p3', 'p4'],
        'category': 'Comida',
        'questionDeadline': deadline,
      });
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Text>(
              find.byKey(const ValueKey('online-question-countdown-label')),
            )
            .data,
        '0:00',
      );
      expect(
        find.byKey(const ValueKey('online-question-timeout-waiting')),
        findsOneWidget,
      );
      expect(find.textContaining('Esperando el resultado'), findsOneWidget);
      final button = _button(tester, '¡La adivinaron!');
      expect(button.onPressed, isNull);
      await tester.ensureVisible(find.text('¡La adivinaron!'));
      await tester.tap(find.text('¡La adivinaron!'));
      await tester.pumpAndSettle();
      expect(harness.client.sent.whereType<InfiltradoGuessedMessage>(), isEmpty);
      expect(find.text('¡NADIE LA ADIVINÓ!'), findsNothing);
      expect(harness.controller.phase, OnlineRoomPhase.questioning);
    });
  });

  group('Dibujo draw screen (S52)', () {
    List<DrawStroke> sampleStrokes() => const [
      DrawStroke(
        playerId: 'p1',
        points: [
          [0.0, 0.0],
          [0.5, 0.5],
        ],
      ),
      DrawStroke(
        playerId: 'p2',
        points: [
          [0.2, 0.2],
          [0.8, 0.8],
        ],
      ),
    ];

    testWidgets('renders server strokes with roster colors and read-only UI', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        started: true,
        players: const [ana, beto, carla, dani],
      );
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'draw',
        'round': 1,
        'totalRounds': 5,
        'speakerId': 'p2',
        'order': ['p1', 'p2', 'p3', 'p4'],
        'lap': 1,
        'lapTotal': 2,
        'strokes': [
          for (final stroke in sampleStrokes()) stroke.toJson(),
        ],
      });
      await tester.pumpAndSettle();
      expect(find.text('Vuelta 1 de 2'), findsOneWidget);
      expect(find.text('Dibuja: Beto'), findsOneWidget);
      final canvas = tester.widget<DrawingCanvas>(
        find.byKey(const ValueKey('online-draw-canvas')),
      );
      expect(canvas.onStrokeComplete, isNull);
      expect(canvas.strokes, hasLength(2));
      expect(canvas.strokes[0].color, ImpostorPalette.aurora_.aurora[0]);
      expect(canvas.strokes[1].color, ImpostorPalette.aurora_.aurora[1]);
      expect(find.text('Borrar trazo'), findsNothing);

      final sentBefore = harness.client.sent.length;
      await _drawOnCanvas(tester);
      expect(harness.client.sent.length, sentBefore);
      expect(harness.client.sent.whereType<DrawStrokeMessage>(), isEmpty);
    });

    testWidgets('drawer clears and confirms one normalized drawStroke', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        started: true,
        players: const [ana, beto, carla, dani],
      );
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'draw',
        'round': 1,
        'totalRounds': 5,
        'speakerId': 'p1',
        'order': ['p1', 'p2', 'p3', 'p4'],
        'lap': 1,
        'lapTotal': 2,
        'strokes': <Map<String, dynamic>>[],
      });
      await tester.pumpAndSettle();
      expect(find.text('Vuelta 1 de 2'), findsOneWidget);
      expect(find.text('Dibuja: Ana'), findsOneWidget);
      expect(_button(tester, 'Borrar trazo').onPressed, isNull);
      expect(_button(tester, 'Listo, sigue Beto').onPressed, isNull);
      final canvas = tester.widget<DrawingCanvas>(
        find.byKey(const ValueKey('online-draw-canvas')),
      );
      expect(canvas.onStrokeComplete, isNotNull);

      await _drawOnCanvas(tester);
      expect(
        tester
            .widget<DrawingCanvas>(
              find.byKey(const ValueKey('online-draw-canvas')),
            )
            .pendingStroke,
        isNotNull,
      );
      expect(_button(tester, 'Listo, sigue Beto').onPressed, isNotNull);
      expect(_button(tester, 'Borrar trazo').onPressed, isNotNull);

      await tester.ensureVisible(find.text('Borrar trazo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Borrar trazo'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<DrawingCanvas>(
              find.byKey(const ValueKey('online-draw-canvas')),
            )
            .pendingStroke,
        isNull,
      );
      expect(_button(tester, 'Listo, sigue Beto').onPressed, isNull);

      await _drawOnCanvas(tester);
      await tester.ensureVisible(find.text('Listo, sigue Beto'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Listo, sigue Beto'));
      await tester.pumpAndSettle();
      final sent = harness.client.sent.whereType<DrawStrokeMessage>().toList();
      expect(sent, hasLength(1));
      expect(sent.single.points, isNotEmpty);
      for (final point in sent.single.points) {
        expect(point, hasLength(2));
        expect(point[0], inInclusiveRange(0.0, 1.0));
        expect(point[1], inInclusiveRange(0.0, 1.0));
      }
      expect(
        tester
            .widget<DrawingCanvas>(
              find.byKey(const ValueKey('online-draw-canvas')),
            )
            .pendingStroke,
        isNull,
      );
    });

    testWidgets('last drawer on last lap sees Ir a votar and sends stroke', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        started: true,
        players: const [ana, beto, carla, dani],
      );
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'draw',
        'round': 1,
        'totalRounds': 5,
        'speakerId': 'p1',
        'order': ['p1', 'p2', 'p3', 'p4'],
        'lap': 2,
        'lapTotal': 2,
        'strokes': <Map<String, dynamic>>[],
      });
      // Make Ana the last speaker too: only Ana remains in the order.
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'draw',
        'round': 1,
        'totalRounds': 5,
        'speakerId': 'p1',
        'order': ['p1'],
        'lap': 2,
        'lapTotal': 2,
        'strokes': <Map<String, dynamic>>[],
      });
      await tester.pumpAndSettle();
      expect(find.text('Vuelta 2 de 2'), findsOneWidget);
      expect(find.text('Ir a votar'), findsOneWidget);
      expect(find.textContaining('Listo, sigue'), findsNothing);
      await _drawOnCanvas(tester);
      await tester.ensureVisible(find.text('Ir a votar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ir a votar'));
      await tester.pumpAndSettle();
      expect(harness.client.sent.whereType<DrawStrokeMessage>(), hasLength(1));
    });
  });

  group('Vote with Infiltrado and Dibujo (S51, S52)', () {
    testWidgets('Infiltrado vote excludes Maestro as target', (tester) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        started: true,
        players: const [ana, beto, carla, dani],
        settings: defaultOnlineSettings(mode: OnlineGameMode.infiltrado),
      );
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'maestro',
        'round': 1,
        'totalRounds': 5,
        'maestroId': 'p2',
        'order': ['p1', 'p2', 'p3', 'p4'],
      });
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'vote',
        'round': 1,
        'totalRounds': 5,
        'order': ['p1', 'p2', 'p3', 'p4'],
        'votedIds': <String>[],
        'category': 'Comida',
      });
      await tester.pumpAndSettle();
      expect(find.text('¿Quién es el infiltrado?'), findsOneWidget);
      expect(find.bySemanticsLabel('Votar a Beto'), findsNothing);
      expect(find.bySemanticsLabel('Votar a Carla'), findsOneWidget);
      expect(find.bySemanticsLabel('Votar a Dani'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Votar a Carla'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Confirmar voto a Carla'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar voto a Carla'));
      await tester.pumpAndSettle();
      expect((harness.client.sent.last as VoteMessage).target, 'p3');
    });

    testWidgets('Maestro can vote for others', (tester) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        myId: 'p2',
        myName: 'Beto',
        hostId: 'p1',
        started: true,
        players: const [ana, beto, carla, dani],
        settings: defaultOnlineSettings(mode: OnlineGameMode.infiltrado),
      );
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'maestro',
        'round': 1,
        'totalRounds': 5,
        'maestroId': 'p2',
        'order': ['p1', 'p2', 'p3', 'p4'],
      });
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'vote',
        'round': 1,
        'totalRounds': 5,
        'order': ['p1', 'p2', 'p3', 'p4'],
        'votedIds': <String>[],
        'category': 'Comida',
      });
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Votar a Ana'), findsOneWidget);
      expect(find.bySemanticsLabel('Votar a Carla'), findsOneWidget);
      expect(find.bySemanticsLabel('Votar a Beto'), findsNothing);
      await tester.tap(find.bySemanticsLabel('Votar a Ana'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Confirmar voto a Ana'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirmar voto a Ana'));
      await tester.pumpAndSettle();
      expect((harness.client.sent.last as VoteMessage).target, 'p1');
    });

    testWidgets('Dibujo vote shows the read-only drawing above voting', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        started: true,
        players: const [ana, beto, carla, dani],
        settings: defaultOnlineSettings(mode: OnlineGameMode.dibujo),
      );
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'vote',
        'round': 1,
        'totalRounds': 5,
        'order': ['p1', 'p2', 'p3', 'p4'],
        'votedIds': <String>[],
        'strokes': [
          {
            'playerId': 'p1',
            'points': [
              [0.0, 0.0],
              [1.0, 1.0],
            ],
          },
        ],
      });
      await tester.pumpAndSettle();
      var canvas = tester.widget<DrawingCanvas>(find.byType(DrawingCanvas));
      expect(canvas.onStrokeComplete, isNull);
      expect(canvas.strokes, hasLength(1));
      await tester.ensureVisible(find.bySemanticsLabel('Votar a Beto'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Votar a Beto'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Confirmar voto a Beto'));
      await tester.pumpAndSettle();
      expect(_button(tester, 'Confirmar voto a Beto').onPressed, isNotNull);
      emitRawServer(harness, {
        'type': 'vote',
        'round': 1,
        'voterId': 'p1',
        'votedIds': ['p1'],
        'total': 4,
        'strokes': [
          {
            'playerId': 'p1',
            'points': [
              [0.0, 0.0],
              [1.0, 1.0],
            ],
          },
          {
            'playerId': 'p2',
            'points': [
              [0.2, 0.2],
              [0.6, 0.6],
            ],
          },
        ],
      });
      await tester.pumpAndSettle();
      canvas = tester.widget<DrawingCanvas>(find.byType(DrawingCanvas));
      expect(canvas.strokes, hasLength(2));
    });
  });

  group('Results, elimination and Dibujo final drawing (S50-S52)', () {
    testWidgets('Preguntas result shows LA PREGUNTA ERA and citizen question', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitRawServer(
        harness,
        _resultJson(
          mode: 'preguntas',
          word: '¿Qué comida pedirías hoy?',
          citizenQuestion: '¿Qué comida pedirías hoy?',
          category: '',
          roles: const {
            'p1': 'citizen',
            'p2': 'impostor',
            'p3': 'citizen',
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('LA PREGUNTA ERA'), findsOneWidget);
      expect(find.text('¿Qué comida pedirías hoy?'), findsOneWidget);
      expect(find.text('LA PALABRA ERA'), findsNothing);
      expect(find.text('¡LO ATRAPARON!'), findsOneWidget);
    });

    testWidgets(
      'Infiltrado result headlines caught, escaped and timeout without crashing',
      (tester) async {
        final harness = await pumpOnlineApp(tester);
        joinRoom(
          harness,
          started: true,
          players: const [ana, beto, carla, dani],
        );
        emitRawServer(
          harness,
          _resultJson(
            mode: 'infiltrado',
            round: 1,
            word: 'Pizza',
            outcome: 'timeout',
            maestroId: 'p1',
            infiltradoId: 'p2',
            accusedId: '',
            accusedRole: 'none',
            eliminated: const [],
            impostorIds: const [],
            citizensWin: false,
            timedOut: true,
            roles: const {
              'p1': 'maestro',
              'p2': 'infiltrado',
              'p3': 'bystander',
              'p4': 'bystander',
            },
            gains: const {},
            scores: const {'p1': 0, 'p2': 0, 'p3': 0, 'p4': 0},
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('¡NADIE LA ADIVINÓ!'), findsOneWidget);
        expect(find.text('El infiltrado era Beto'), findsOneWidget);
        expect(find.text('Pizza'), findsOneWidget);
        expect(find.text('Comida'), findsOneWidget);
        expect(find.textContaining('Acusaron a'), findsNothing);
        expect(find.text('MAESTRO'), findsOneWidget);
        expect(find.text('INFILTRADO'), findsOneWidget);

        emitRawServer(
          harness,
          _resultJson(
            mode: 'infiltrado',
            round: 2,
            outcome: 'caught',
            maestroId: 'p1',
            infiltradoId: 'p2',
            accusedId: 'p2',
            accusedRole: 'infiltrado',
            eliminated: const [
              {'id': 'p2', 'name': 'Beto', 'role': 'infiltrado'},
            ],
            impostorIds: const [],
            citizensWin: true,
            gains: const {'p1': 1, 'p3': 1, 'p4': 1},
            scores: const {'p1': 1, 'p2': 0, 'p3': 1, 'p4': 1},
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('¡ATRAPARON AL INFILTRADO!'), findsOneWidget);
        expect(find.text('El infiltrado era Beto'), findsOneWidget);

        emitRawServer(
          harness,
          _resultJson(
            mode: 'infiltrado',
            round: 3,
            outcome: 'escaped',
            maestroId: 'p1',
            infiltradoId: 'p2',
            accusedId: 'p3',
            accusedRole: 'bystander',
            eliminated: const [
              {'id': 'p3', 'name': 'Carla', 'role': 'bystander'},
            ],
            impostorIds: const [],
            citizensWin: false,
            gains: const {'p2': 2},
            scores: const {'p1': 1, 'p2': 2, 'p3': 1, 'p4': 1},
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('¡GANÓ EL INFILTRADO!'), findsOneWidget);
        expect(find.text('El infiltrado era Beto'), findsOneWidget);
      },
    );

    testWidgets('Dibujo result shows final drawing and word', (tester) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        started: true,
        players: const [ana, beto, carla, dani],
      );
      emitRawServer(
        harness,
        _resultJson(
          mode: 'dibujo',
          word: 'Pizza',
          strokes: [
            {
              'playerId': 'p1',
              'points': [
                [0.0, 0.0],
                [1.0, 1.0],
              ],
            },
          ],
          roles: const {
            'p1': 'citizen',
            'p2': 'impostor',
            'p3': 'citizen',
          },
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('LA PALABRA ERA'), findsOneWidget);
      expect(find.text('Pizza'), findsOneWidget);
      final canvas = tester.widget<DrawingCanvas>(find.byType(DrawingCanvas));
      expect(canvas.onStrokeComplete, isNull);
      expect(canvas.strokes, hasLength(1));
    });

    testWidgets('elimination reveal labels new Infiltrado roles', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        started: true,
        players: const [ana, beto, carla, dani],
      );
      emitPhase(harness, phase: OnlineRoomPhase.clue, speakerId: 'p1');
      emitRawServer(harness, {
        'type': 'eliminated',
        'round': 1,
        'playerId': 'p2',
        'name': 'Beto',
        'role': 'infiltrado',
        'tieBreak': false,
        'tieBreakCandidates': <String>[],
      });
      emitPhase(harness, phase: OnlineRoomPhase.clue, speakerId: 'p1');
      await tester.pumpAndSettle();
      expect(find.text('QUEDÓ AFUERA'), findsOneWidget);
      expect(find.text('¡ERA EL INFILTRADO!'), findsOneWidget);
    });
  });
}
