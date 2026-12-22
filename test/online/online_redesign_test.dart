import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/characters/suspects.dart';
import 'package:impostor_app/online/online_api.dart';
import 'package:impostor_app/share/share_channel.dart';
import 'package:impostor_app/ui/role_reveal.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';
import 'test_helpers.dart';

void _phone(WidgetTester tester, {double keyboard = 0}) {
  tester.view.physicalSize = const Size(360, 640);
  tester.view.devicePixelRatio = 1;
  tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
  addTearDown(tester.view.reset);
}

/// [finder] is painted inside the screen, without scrolling to it.
void _expectOnScreen(
  WidgetTester tester,
  Finder finder, {
  double bottom = 640,
}) {
  expect(finder, findsOneWidget);
  final rect = tester.getRect(finder);
  expect(rect.top, greaterThanOrEqualTo(0), reason: '$finder');
  expect(rect.bottom, lessThanOrEqualTo(bottom), reason: '$finder');
  expect(finder.hitTestable(), findsOneWidget, reason: '$finder');
}

List<PublicPlayer> _players(int count) => [
  for (var i = 1; i <= count; i++)
    PublicPlayer(id: 'p$i', name: 'Jugador $i', connected: true),
];

Set<(Suspect, Expression)> _faces(WidgetTester tester) => {
  for (final avatar in tester.widgetList<SuspectAvatar>(
    find.byType(SuspectAvatar),
  ))
    (avatar.suspect, avatar.expression),
};

List<MethodCall> _mockShare(WidgetTester tester, {required bool accepted}) {
  final calls = <MethodCall>[];
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(shareChannel, (
    call,
  ) async {
    calls.add(call);
    return accepted;
  });
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      shareChannel,
      null,
    ),
  );
  return calls;
}

String? _mockClipboard(WidgetTester tester, List<String> copied) {
  tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
    SystemChannels.platform,
    (call) async {
      if (call.method == 'Clipboard.setData') {
        copied.add((call.arguments as Map)['text'] as String);
      }
      return null;
    },
  );
  addTearDown(
    () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      null,
    ),
  );
  return null;
}

EliminatedMessage _eliminated({
  OnlineRole role = OnlineRole.impostor,
  int round = 1,
}) => EliminatedMessage(
  round: round,
  playerId: 'p2',
  name: 'Beto',
  role: role,
  tieBreak: false,
  tieBreakCandidates: const [],
);

void main() {
  group('Lobby (S4)', () {
    testWidgets('one screen with 20 players keeps Empezar reachable', (
      tester,
    ) async {
      _phone(tester);
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, players: _players(20));
      await tester.pumpAndSettle();

      _expectOnScreen(tester, find.text('Empezar'));
      // Settings are summarised; the controls open on demand.
      expect(find.bySemanticsLabel('Más impostores'), findsNothing);
      await tapText(tester, 'Modo');
      expect(find.bySemanticsLabel('Más impostores'), findsOneWidget);
      await tapText(tester, 'Caos');
      expect(
        (harness.client.sent.last as SettingsMessage).settings.mode,
        OnlineGameMode.chaos,
      );
    });

    testWidgets('invites with the web link and copies it when it cannot', (
      tester,
    ) async {
      final copied = <String>[];
      _mockClipboard(tester, copied);
      final calls = _mockShare(tester, accepted: true);
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness);
      await tester.pumpAndSettle();

      await tapText(tester, 'Invitar amigos');
      expect(
        (calls.single.arguments as Map)['text'],
        contains('https://importor.vercel.app/?sala=ABC234'),
      );
      expect(copied, isEmpty);

      _mockShare(tester, accepted: false);
      await tapText(tester, 'Invitar amigos');
      expect(copied, ['https://importor.vercel.app/?sala=ABC234']);
      expect(find.text('Enlace copiado'), findsOneWidget);
    });

    testWidgets('disconnected players are dimmed and announced', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        players: const [
          ana,
          PublicPlayer(id: 'p2', name: 'Beto', connected: false),
          carla,
        ],
      );
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Desconectado'), findsOneWidget);
      final dimmed = find.ancestor(
        of: find.text('Beto'),
        matching: find.byWidgetPredicate(
          (widget) => widget is Opacity && widget.opacity < 1,
        ),
      );
      expect(dimmed, findsOneWidget);
    });
  });

  testWidgets('voice and chat are header icons with named states (S3)', (
    tester,
  ) async {
    final harness = await pumpOnlineApp(tester, voiceRtc: FakeVoiceRtcEngine());
    joinRoom(harness);
    await tester.pumpAndSettle();
    expect(find.text('Activar voz'), findsNothing);
    await tester.tap(find.byTooltip('Voz apagada'));
    await tester.pumpAndSettle();
    expect(find.textContaining('datos móviles'), findsOneWidget);
    await tapText(tester, 'Activar voz');
    await tapText(tester, 'Silenciar');
    await tester.tap(find.byTooltip('Cerrar chat'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Voz silenciada'), findsOneWidget);
    expect(find.byTooltip('Voz apagada'), findsNothing);
  });

  group('Card (S8, S12)', () {
    testWidgets('the cover must be lifted, and nothing exists before that', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitCard(harness);
      await tester.pumpAndSettle();

      expect(find.text('Tu carta'), findsOneWidget);
      expect(_faces(tester), contains((Suspect.bolo, Expression.closed)));
      final card = find.byKey(const ValueKey('online-card'));
      final gesture = await tester.startGesture(tester.getCenter(card));
      await tester.pump();
      expect(find.text('Pizza'), findsNothing);
      await gesture.moveBy(const Offset(0, -40));
      await gesture.moveBy(const Offset(0, -200));
      await tester.pump();
      expect(find.text('Pizza'), findsOneWidget);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.text('Pizza'), findsNothing);
    });
  });

  testWidgets('clues show who speaks and each clue by its player (S1)', (
    tester,
  ) async {
    _phone(tester);
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness, started: true);
    emitPhase(harness, phase: OnlineRoomPhase.clue, speakerId: 'p2');
    harness.client.emitMessage(
      const ClueBroadcastMessage(
        round: 1,
        playerId: 'p3',
        name: 'Carla',
        text: 'Queso',
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Habla Beto'), findsOneWidget);
    expect(_faces(tester), contains((Suspect.cubi, Expression.normal)));
    final row = find.ancestor(
      of: find.text('Queso'),
      matching: find.byKey(const ValueKey('clue-row-p3')),
    );
    expect(row, findsOneWidget);
  });

  testWidgets('the clue field and send stay above the keyboard (S3)', (
    tester,
  ) async {
    _phone(tester, keyboard: 300);
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness, started: true, players: _players(8));
    emitPhase(
      harness,
      phase: OnlineRoomPhase.clue,
      speakerId: 'p1',
      order: [for (var i = 1; i <= 8; i++) 'p$i'],
    );
    await tester.pumpAndSettle();
    expect(find.text('Te toca, Jugador 1'), findsOneWidget);
    _expectOnScreen(
      tester,
      find.byKey(const ValueKey('online-clue')),
      bottom: 340,
    );
    _expectOnScreen(tester, find.text('Enviar pista'), bottom: 340);
    expect(tester.takeException(), isNull);
  });

  testWidgets('vote fits 8 players at 360x640 with suspicious faces (S3)', (
    tester,
  ) async {
    _phone(tester);
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness, started: true, players: _players(8));
    emitPhase(
      harness,
      phase: OnlineRoomPhase.vote,
      order: [for (var i = 1; i <= 8; i++) 'p$i'],
      votedIds: const [],
    );
    await tester.pumpAndSettle();
    // Above the pinned area, not merely inside the screen: nothing scrolls.
    final actionsTop = tester.getRect(find.text('Votaron 0 de 8')).top;
    for (var i = 2; i <= 8; i++) {
      final cell = find.byKey(ValueKey('online-vote-p$i'));
      _expectOnScreen(tester, cell);
      expect(tester.getRect(cell).bottom, lessThanOrEqualTo(actionsTop));
    }
    _expectOnScreen(tester, find.text('Confirmar voto'));
    expect(_faces(tester), contains((Suspect.cubi, Expression.suspicion)));
    // Nobody has voted, so the host cannot close yet.
    expect(find.text('Cerrar votación'), findsNothing);
  });

  group('Reveal (S2)', () {
    testWidgets('comes before the last chance and never returns', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      harness.client.emitMessage(_eliminated());
      emitPhase(harness, phase: OnlineRoomPhase.lastChance, targetId: 'p2');
      await tester.pumpAndSettle();
      expect(find.byType(RoleReveal), findsOneWidget);
      expect(find.text('¡Era el impostor!'), findsOneWidget);
      await tapText(tester, 'Continuar');
      expect(find.byType(RoleReveal), findsNothing);
      expect(find.text('ÚLTIMA CHANCE'), findsOneWidget);

      harness.client.emitMessage(
        const GuessResultMessage(round: 1, playerId: 'p2', correct: false),
      );
      emitPhase(harness, phase: OnlineRoomPhase.clue, speakerId: 'p1');
      await tester.pumpAndSettle();
      expect(find.byType(RoleReveal), findsNothing);
      expect(find.text('No acertó la palabra.'), findsOneWidget);
    });

    testWidgets('the server may move on during the suspense', (tester) async {
      final harness = await pumpOnlineApp(
        tester,
        prefValues: {'animations': true},
      );
      joinRoom(harness, started: true);
      harness.client.emitMessage(_eliminated(role: OnlineRole.citizen));
      emitPhase(harness, phase: OnlineRoomPhase.clue, speakerId: 'p1');
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byType(RoleReveal), findsOneWidget);
      // Nothing about the role exists yet.
      expect(find.text('¡Era inocente!'), findsNothing);
      harness.client.emitMessage(sampleResult());
      await tester.pump(const Duration(seconds: 2));
      expect(find.byType(RoleReveal), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('the last round says Ver el podio (S7)', (tester) async {
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness, started: true);
    harness.client.emitMessage(sampleResult(round: 5, finalRound: true));
    await tester.pumpAndSettle();
    expect(find.text('Siguiente ronda'), findsNothing);
    _expectOnScreen(tester, find.text('Ver el podio'), bottom: 600);
  });

  testWidgets('the podium shares the result and reports a failure (S5)', (
    tester,
  ) async {
    final calls = _mockShare(tester, accepted: false);
    final harness = await pumpOnlineApp(tester);
    joinRoom(harness, started: true);
    harness.client.emitMessage(sampleResult(finalRound: true));
    harness.client.emitMessage(
      const FinalMessage(
        standings: [
          FinalStanding(id: 'p2', name: 'Beto', score: 5, place: 0),
          FinalStanding(id: 'p1', name: 'Ana', score: 3, place: 0),
          FinalStanding(id: 'p3', name: 'Carla', score: 1, place: 0),
        ],
        podium: [],
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('¡Ganó Beto!'), findsOneWidget);
    expect(_faces(tester), contains((Suspect.cubi, Expression.happy)));
    await tester.runAsync(() async {
      await tester.tap(find.text('Compartir resultado'));
      await Future<void>.delayed(const Duration(milliseconds: 500));
    });
    await tester.pumpAndSettle();
    expect(calls.single.method, 'shareImage');
    expect(find.text('No se pudo compartir el resultado.'), findsOneWidget);
  });
}
