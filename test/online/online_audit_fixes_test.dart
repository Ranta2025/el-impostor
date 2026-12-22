import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/online/online_api.dart';
import 'package:impostor_app/ui/role_reveal.dart';
import 'package:impostor_app/screens/online_final_screen.dart';
import 'package:impostor_app/ui/drawing_canvas.dart';
import 'package:material_ui/material_ui.dart';

import 'test_helpers.dart';

const _stroke = DrawStroke(
  playerId: 'p1',
  points: [
    [0.1, 0.1],
  ],
);

Map<String, dynamic> _rawPhase(
  String phase, {
  int round = 1,
  Map<String, dynamic> extra = const {},
}) => {
  'type': 'phase',
  'phase': phase,
  'round': round,
  'totalRounds': 5,
  'order': ['p1', 'p2', 'p3'],
  ...extra,
};

Map<String, dynamic> _rawStroke(double x) => {
  'playerId': 'p2',
  'points': [
    [x, x],
  ],
};

void _emitElimination(OnlineHarness harness, {String playerId = 'p2'}) {
  harness.client.emitMessage(
    EliminatedMessage(
      round: 1,
      playerId: playerId,
      name: 'Beto',
      role: OnlineRole.impostor,
      tieBreak: false,
      tieBreakCandidates: const [],
    ),
  );
}

int _skips(OnlineHarness harness) =>
    harness.client.sent.whereType<SkipMessage>().length;

void main() {
  testWidgets('a drawn stroke is sent rounded to 4 decimals (F1)', (
    tester,
  ) async {
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness);
    emitPhase(harness, phase: OnlineRoomPhase.draw, speakerId: 'p1');
    await tester.pumpAndSettle();
    final canvas = find.byKey(const ValueKey('online-draw-canvas'));
    await tester.drag(canvas, const Offset(83.3, 41.7));
    await tester.pumpAndSettle();
    await tapText(tester, 'Listo, sigue Beto');
    final sent = harness.client.sent.whereType<DrawStrokeMessage>().single;
    expect(sent.points.length, inInclusiveRange(2, maxOnlineStrokePoints));
    for (final point in sent.points) {
      for (final value in point) {
        expect(value, (value * 10000).round() / 10000);
      }
    }
    expect(find.byType(DrawingCanvas), findsOneWidget);
  });

  testWidgets('replaced shows Usar acá, which reconnects (F4)', (tester) async {
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness);
    await tester.pumpAndSettle();
    harness.client.emit(
      const ConnectionEvent(status: OnlineConnectionStatus.replaced),
    );
    await tester.pumpAndSettle();
    expect(find.text('Abriste la sala en otro lugar'), findsOneWidget);
    expect(harness.controller.savedSession, isNotNull);
    await tapText(tester, 'Usar acá');
    expect(harness.client.connects.last, (
      code: 'ABC234',
      name: 'Ana',
      token: 'tok-p1',
    ));
    harness.client.simulateConnected();
    await tester.pumpAndSettle();
    expect(find.text('Abriste la sala en otro lugar'), findsNothing);
    expect(find.text('Sala ABC234'), findsOneWidget);
  });

  testWidgets('replaced before joining explains it on the home screen (F4)', (
    tester,
  ) async {
    final harness = await pumpOnlineApp(tester);
    harness.client.emit(
      const ConnectionEvent(status: OnlineConnectionStatus.replaced),
    );
    await tester.pumpAndSettle();
    expect(find.text('Abriste la sala en otro lugar'), findsOneWidget);
  });

  testWidgets('phase clues replace the clue list (F5)', (tester) async {
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness);
    emitPhase(harness, phase: OnlineRoomPhase.clue, speakerId: 'p3');
    harness.client.emitMessage(
      const ClueBroadcastMessage(
        round: 1,
        playerId: 'p1',
        name: 'Ana',
        text: 'vieja',
      ),
    );
    emitRawServer(
      harness,
      _rawPhase(
        'clue',
        extra: {
          'clues': [
            {'playerId': 'p1', 'name': 'Ana', 'text': 'queso'},
            {'playerId': 'p2', 'name': 'Beto', 'text': 'horno'},
          ],
        },
      ),
    );
    await tester.pumpAndSettle();
    expect(harness.controller.clues.map((c) => c.text), ['queso', 'horno']);
    emitRawServer(harness, _rawPhase('clue'));
    expect(harness.controller.clues.map((c) => c.text), ['queso', 'horno']);
  });

  testWidgets('vote deadline is counted on the server clock (F11)', (
    tester,
  ) async {
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness);
    // The server clock is one hour behind the phone.
    final serverNow = DateTime.now().millisecondsSinceEpoch - 3600000;
    emitRawServer(
      harness,
      _rawPhase(
        'vote',
        extra: {'voteDeadline': serverNow + 60000, 'serverNow': serverNow},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1:00'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('online-vote-timeout-waiting')),
      findsNothing,
    );
  });

  testWidgets('questioning deadline is counted on the server clock (F11)', (
    tester,
  ) async {
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness);
    final serverNow = DateTime.now().millisecondsSinceEpoch - 3600000;
    emitRawServer(
      harness,
      _rawPhase(
        'questioning',
        extra: {'questionDeadline': serverNow + 120000, 'serverNow': serverNow},
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('2:00'), findsOneWidget);
    await tapText(tester, '¡La adivinaron!');
    expect(
      harness.client.sent.whereType<InfiltradoGuessedMessage>(),
      hasLength(1),
    );
  });

  testWidgets('a deadline without serverNow uses the local clock (F11)', (
    tester,
  ) async {
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness);
    emitRawServer(
      harness,
      _rawPhase(
        'vote',
        extra: {'voteDeadline': DateTime.now().millisecondsSinceEpoch - 1000},
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.byKey(const ValueKey('online-vote-timeout-waiting')),
      findsOneWidget,
    );
  });

  testWidgets('host can skip in ready and draw (F14)', (tester) async {
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness);
    emitCard(harness);
    await tester.pumpAndSettle();
    await tapText(tester, 'Saltar');
    expect(_skips(harness), 1);
    emitPhase(harness, phase: OnlineRoomPhase.draw, speakerId: 'p2');
    await tester.pumpAndSettle();
    await tapText(tester, 'Saltar');
    expect(_skips(harness), 2);
  });

  testWidgets('only the host sees skip in ready, draw and last chance (F14)', (
    tester,
  ) async {
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness, myId: 'p2', myName: 'Beto', hostId: 'p1');
    emitCard(harness);
    await tester.pumpAndSettle();
    expect(find.text('Saltar'), findsNothing);
    emitPhase(harness, phase: OnlineRoomPhase.draw, speakerId: 'p2');
    await tester.pumpAndSettle();
    expect(find.text('Saltar'), findsNothing);
    _emitElimination(harness, playerId: 'p3');
    emitPhase(harness, phase: OnlineRoomPhase.lastChance, targetId: 'p3');
    await tester.pumpAndSettle();
    expect(find.text('Saltar'), findsNothing);
  });

  testWidgets('skipping the last chance asks for confirmation (F14)', (
    tester,
  ) async {
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness);
    _emitElimination(harness);
    emitPhase(harness, phase: OnlineRoomPhase.lastChance, targetId: 'p2');
    await tester.pumpAndSettle();
    await dismissReveal(tester);
    await tapText(tester, 'Saltar');
    expect(find.text('¿Saltar la última chance?'), findsOneWidget);
    await tapText(tester, 'Cancelar');
    expect(_skips(harness), 0);
    await tapText(tester, 'Saltar');
    await tester.tap(find.text('Saltar').last);
    await tester.pumpAndSettle();
    expect(_skips(harness), 1);
  });

  testWidgets('a confirmation that arrives late does not skip (F14)', (
    tester,
  ) async {
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness);
    _emitElimination(harness);
    emitPhase(harness, phase: OnlineRoomPhase.lastChance, targetId: 'p2');
    await tester.pumpAndSettle();
    await dismissReveal(tester);
    await tapText(tester, 'Saltar');
    emitPhase(harness, phase: OnlineRoomPhase.clue, speakerId: 'p3');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saltar').last);
    await tester.pumpAndSettle();
    expect(_skips(harness), 0);
  });

  testWidgets('newStroke appends once; vote keeps strokes and grid (F18)', (
    tester,
  ) async {
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness);
    emitRawServer(
      harness,
      _rawPhase(
        'draw',
        extra: {
          'speakerId': 'p2',
          'strokes': [_rawStroke(0.1)],
          'grid': List.generate(16, (i) => 'w$i'),
        },
      ),
    );
    final delta = _rawPhase(
      'draw',
      extra: {
        'speakerId': 'p3',
        'newStroke': _rawStroke(0.2),
        'strokeCount': 2,
        'grid': List.generate(16, (i) => 'w$i'),
      },
    );
    emitRawServer(harness, delta);
    expect(harness.controller.strokes, hasLength(2));
    emitRawServer(harness, delta);
    expect(harness.controller.strokes, hasLength(2));
    emitRawServer(harness, {
      'type': 'vote',
      'round': 1,
      'voterId': 'p2',
      'votedIds': ['p2'],
      'total': 3,
    });
    expect(harness.controller.strokes, hasLength(2));
    expect(harness.controller.grid, hasLength(16));
  });

  testWidgets('host plays again from the final screen (F24)', (tester) async {
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness);
    harness.client.emitMessage(const FinalMessage(podium: [], standings: []));
    await tester.pumpAndSettle();
    await tapText(tester, 'Jugar de nuevo');
    expect(harness.client.sent.whereType<PlayAgainMessage>().single.toJson(), {
      'type': 'playAgain',
    });
  });

  testWidgets('guests wait and a new lobby keeps chat (F24)', (tester) async {
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness, myId: 'p2', myName: 'Beto', hostId: 'p1');
    emitCard(harness);
    harness.client.emitMessage(const SystemMessage(text: 'hola', at: 1));
    harness.client.emitMessage(sampleResult(finalRound: true));
    harness.client.emitMessage(const FinalMessage(podium: [], standings: []));
    await tester.pumpAndSettle();
    expect(find.text('Jugar de nuevo'), findsNothing);
    expect(
      find.text('Esperando que el anfitrión arranque otra partida…'),
      findsOneWidget,
    );
    harness.client.simulateLobby(
      hostId: 'p1',
      players: const [ana, beto, carla],
    );
    await tester.pumpAndSettle();
    final controller = harness.controller;
    expect(controller.phase, OnlineRoomPhase.lobby);
    expect(controller.card, isNull);
    expect(controller.result, isNull);
    expect(controller.finalMessage, isNull);
    expect(controller.round, 0);
    expect(controller.chat.map((e) => e.text), ['hola']);
    expect(find.byType(OnlineFinalScreen), findsNothing);
  });

  testWidgets('a started lobby during final keeps the podium (F24)', (
    tester,
  ) async {
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness);
    harness.client.emitMessage(const FinalMessage(podium: [], standings: []));
    harness.client.simulateLobby(started: true);
    expect(harness.controller.phase, OnlineRoomPhase.finalPhase);
    expect(harness.controller.finalMessage, isNotNull);
  });

  testWidgets('a new game reveals the same first elimination again (F24)', (
    tester,
  ) async {
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness);
    for (var game = 1; game <= 2; game++) {
      emitPhase(harness, phase: OnlineRoomPhase.clue, speakerId: 'p1');
      _emitElimination(harness);
      emitPhase(harness, phase: OnlineRoomPhase.clue, speakerId: 'p1');
      await tester.pumpAndSettle();
      expect(find.byType(RoleReveal), findsOneWidget, reason: 'game $game');
      await tapText(tester, 'Continuar');
      expect(find.byType(RoleReveal), findsNothing);
      harness.client.emitMessage(const FinalMessage(podium: [], standings: []));
      harness.client.simulateLobby(players: const [ana, beto, carla]);
      await tester.pumpAndSettle();
    }
  });

  for (final backInGame in [false, true]) {
    testWidgets(
      'rejoining a new game drops the old one, started: $backInGame (F24)',
      (tester) async {
        final harness = await pumpOnlineApp(tester);
        joinRoom(harness);
        emitPhase(harness, phase: OnlineRoomPhase.clue, speakerId: 'p1');
        harness.client.emitMessage(
          const ClueBroadcastMessage(
            round: 1,
            playerId: 'p2',
            name: 'Beto',
            text: 'vieja',
          ),
        );
        _emitElimination(harness);
        harness.client.emitMessage(sampleResult(finalRound: true));
        joinRoom(harness, started: backInGame);
        harness.client.simulateLobby(started: true);
        emitCard(harness);
        emitPhase(harness, phase: OnlineRoomPhase.clue, speakerId: 'p1');
        final controller = harness.controller;
        expect(controller.clues, isEmpty);
        expect(controller.elimination, isNull);
        expect(controller.result, isNull);
        expect(controller.card, isNotNull);
      },
    );
  }

  testWidgets('skip names the step it is skipping (F14)', (tester) async {
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness);
    emitPhase(harness, phase: OnlineRoomPhase.draw, speakerId: 'p2');
    harness.controller.skipTurn();
    expect(harness.client.sent.whereType<SkipMessage>().single.toJson(), {
      'type': 'skip',
      'phase': 'draw',
      'speakerId': 'p2',
    });
  });

  testWidgets('a phase for a new round drops the previous one (F25)', (
    tester,
  ) async {
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness);
    emitCard(harness);
    emitPhase(
      harness,
      phase: OnlineRoomPhase.vote,
      votedIds: const ['p2'],
      strokes: const [_stroke],
    );
    _emitElimination(harness);
    harness.client.emitMessage(sampleResult());
    final controller = harness.controller;
    // Infiltrado announces the Maestro before dealing the new cards.
    emitPhase(
      harness,
      phase: OnlineRoomPhase.maestro,
      round: 2,
      maestroId: 'p3',
    );
    expect(controller.elimination, isNull);
    expect(controller.result, isNull);
    expect(controller.votedIds, isEmpty);
    expect(controller.strokes, isEmpty);
    emitCard(harness, round: 2);
    expect(controller.maestroId, 'p3');
    expect(controller.card?.round, 2);
  });
}
