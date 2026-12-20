import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/online/online_api.dart';
import 'package:impostor_app/ui/widgets.dart';
import 'package:material_ui/material_ui.dart';

import 'test_helpers.dart';

PillButton _button(WidgetTester tester, String label) =>
    tester.widget<PillButton>(
      find.ancestor(of: find.text(label), matching: find.byType(PillButton)),
    );

void main() {
  group('OnlineCardScreen (S41)', () {
    testWidgets(
      'hold-to-reveal shows the word only while pressed and Listo needs reveal',
      (tester) async {
        final harness = await pumpOnlineApp(tester);
        joinRoom(harness, started: true);
        emitCard(harness, role: OnlineRole.citizen, word: 'Pizza');
        await tester.pumpAndSettle();

        expect(find.text('ESTA CARTA ES PARA'), findsOneWidget);
        expect(find.text('Ana'), findsWidgets);
        expect(find.text('RONDA 1 DE 5'), findsOneWidget);
        expect(find.text('Listos 0 de 3'), findsOneWidget);
        expect(_button(tester, 'Listo').onPressed, isNull);
        expect(find.text('Pizza'), findsNothing);
        expect(find.text('CARTA SECRETA'), findsOneWidget);

        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(const ValueKey('online-card'))),
        );
        await tester.pump();
        expect(find.text('Pizza'), findsOneWidget);
        expect(find.text('Soltá para ocultar'), findsOneWidget);
        expect(find.text('IMPOSTOR'), findsNothing);
        await gesture.up();
        await tester.pumpAndSettle();
        expect(find.text('Pizza'), findsNothing);

        expect(_button(tester, 'Listo').onPressed, isNotNull);
        await tester.ensureVisible(find.text('Listo'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Listo'));
        await tester.pumpAndSettle();
        expect(harness.client.sent.whereType<ReadyMessage>(), hasLength(1));

        harness.client.emitMessage(
          const ReadyStateMessage(
            round: 1,
            playerId: 'p1',
            readyIds: ['p1'],
            total: 3,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Listos 1 de 3'), findsOneWidget);
        expect(_button(tester, 'Listo').onPressed, isNull);
      },
    );

    testWidgets('classic impostor shows role, category and hint; no word', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitCard(
        harness,
        role: OnlineRole.impostor,
        showsImpostorLabel: true,
        category: 'Comida',
        word: null,
        hint: 'Masa con queso',
      );
      await tester.pumpAndSettle();
      await holdCard(tester, release: false);
      expect(find.text('Sos el'), findsOneWidget);
      expect(find.text('IMPOSTOR'), findsOneWidget);
      expect(find.text('COMIDA'), findsOneWidget);
      expect(find.text('Masa con queso'), findsOneWidget);
      expect(find.textContaining('TU PISTA'), findsOneWidget);
    });

    testWidgets('incognito impostor sees a fake word and no IMPOSTOR label', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitCard(
        harness,
        mode: OnlineGameMode.incognito,
        role: OnlineRole.impostor,
        showsImpostorLabel: false,
        word: null,
        fakeWord: 'Empanada',
      );
      await tester.pumpAndSettle();
      await holdCard(tester, release: false);
      expect(find.text('Empanada'), findsOneWidget);
      expect(find.text('IMPOSTOR'), findsNothing);
      expect(find.textContaining('IMPOSTOR'), findsNothing);
    });
  });

  group('OnlineCluesScreen (S41)', () {
    testWidgets(
      'speaker types a clue up to 24 chars, can skip, and sees the feed',
      (tester) async {
        final harness = await pumpOnlineApp(tester);
        joinRoom(harness, started: true);
        emitPhase(harness, phase: OnlineRoomPhase.clue, speakerId: 'p1');
        await tester.pumpAndSettle();

        expect(find.text('AHORA HABLA'), findsOneWidget);
        expect(find.text('ANA'), findsOneWidget);
        expect(
          find.text('Te toca a vos: una palabra o una frase corta.'),
          findsOneWidget,
        );
        final input = find.byKey(const ValueKey('online-clue'));
        expect(tester.widget<TextField>(input).maxLength, 24);
        expect(_button(tester, 'Enviar pista').onPressed, isNull);

        await tester.enterText(input, 'Pizza');
        await tester.pump();
        expect(find.text('5 de 24 caracteres'), findsOneWidget);
        await tester.tap(find.text('Enviar pista'));
        await tester.pumpAndSettle();
        expect((harness.client.sent.last as ClueMessage).text, 'Pizza');
        expect(tester.widget<TextField>(input).controller?.text, isEmpty);

        harness.client.emitMessage(
          const ClueBroadcastMessage(
            round: 1,
            playerId: 'p1',
            name: 'Ana',
            text: 'Pizza',
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Pistas'), findsOneWidget);
        expect(find.text('Vos'), findsOneWidget);
        expect(find.text('Pizza'), findsWidgets);

        await tester.tap(find.text('Saltar'));
        await tester.pumpAndSettle();
        expect(harness.client.sent.whereType<SkipMessage>(), hasLength(1));

        emitPhase(harness, phase: OnlineRoomPhase.clue, speakerId: 'p2');
        await tester.pumpAndSettle();
        expect(find.text('BETO'), findsOneWidget);
        expect(find.byKey(const ValueKey('online-clue')), findsNothing);
        expect(find.text('Enviar pista'), findsNothing);
        // The host can still skip someone else's turn.
        expect(find.text('Saltar'), findsOneWidget);
        expect(find.text('HABLANDO'), findsOneWidget);
      },
    );
  });

  group('OnlineVoteScreen (S41)', () {
    testWidgets('secret vote excludes me, allows changes and host can close', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitPhase(harness, phase: OnlineRoomPhase.vote, votedIds: const []);
      await tester.pumpAndSettle();

      expect(find.text('¿Quién es el impostor?'), findsOneWidget);
      expect(find.text('Votaron 0 de 3'), findsOneWidget);
      expect(find.bySemanticsLabel('Votar a Ana'), findsNothing);
      expect(find.bySemanticsLabel('Votar a Beto'), findsOneWidget);
      expect(find.bySemanticsLabel('Votar a Carla'), findsOneWidget);
      expect(_button(tester, 'Confirmar voto').onPressed, isNull);
      expect(_button(tester, 'Cerrar votación').onPressed, isNull);

      await tester.tap(find.bySemanticsLabel('Votar a Beto'));
      await tester.pumpAndSettle();
      expect(_button(tester, 'Confirmar voto a Beto').onPressed, isNotNull);
      await tester.tap(find.text('Confirmar voto a Beto'));
      await tester.pumpAndSettle();
      expect((harness.client.sent.last as VoteMessage).target, 'p2');

      harness.client.emitMessage(
        const VoteBroadcastMessage(
          round: 1,
          voterId: 'p1',
          votedIds: ['p1'],
          total: 3,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Votaron 1 de 3'), findsOneWidget);
      expect(
        find.text(
          'Voto enviado. Podés cambiarlo hasta que cierren la votación.',
        ),
        findsOneWidget,
      );
      expect(_button(tester, 'Cerrar votación').onPressed, isNotNull);

      await tester.tap(find.bySemanticsLabel('Votar a Carla'));
      await tester.pumpAndSettle();
      expect(_button(tester, 'Cambiar voto a Carla').onPressed, isNotNull);
      await tester.tap(find.text('Cambiar voto a Carla'));
      await tester.pumpAndSettle();
      expect((harness.client.sent.last as VoteMessage).target, 'p3');

      await tester.ensureVisible(find.text('Cerrar votación'));
      await tester.tap(find.text('Cerrar votación'));
      await tester.pumpAndSettle();
      expect(harness.client.sent.whereType<CloseVoteMessage>(), hasLength(1));
    });

    testWidgets('guests cannot close the vote', (tester) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        myId: 'p2',
        myName: 'Beto',
        hostId: 'p1',
        started: true,
      );
      emitPhase(harness, phase: OnlineRoomPhase.vote, votedIds: const []);
      await tester.pumpAndSettle();
      expect(find.text('Cerrar votación'), findsNothing);
      expect(find.bySemanticsLabel('Votar a Ana'), findsOneWidget);
      expect(find.bySemanticsLabel('Votar a Beto'), findsNothing);
    });
  });

  group('Elimination and last chance (S41)', () {
    testWidgets(
      'eliminated citizen reveal shows name, role and tie, then continues',
      (tester) async {
        final harness = await pumpOnlineApp(tester);
        joinRoom(harness, started: true);
        emitPhase(harness, phase: OnlineRoomPhase.clue, speakerId: 'p1');
        harness.client.emitMessage(
          const EliminatedMessage(
            round: 1,
            playerId: 'p2',
            name: 'Beto',
            role: OnlineRole.citizen,
            tieBreak: true,
            tieBreakCandidates: ['p2', 'p3'],
          ),
        );
        emitPhase(harness, phase: OnlineRoomPhase.clue, speakerId: 'p1');
        await tester.pumpAndSettle();

        expect(find.text('QUEDÓ AFUERA'), findsOneWidget);
        expect(find.text('Beto'), findsWidgets);
        expect(find.text('¡ERA INOCENTE!'), findsOneWidget);
        expect(find.text('EMPATE'), findsOneWidget);
        expect(
          find.text('Empate entre Beto y Carla; se eligió al azar.'),
          findsOneWidget,
        );
        await tester.ensureVisible(find.text('Continuar'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Continuar'));
        await tester.pumpAndSettle();
        expect(find.text('AHORA HABLA'), findsOneWidget);
      },
    );

    testWidgets('caught impostor types a guess', (tester) async {
      final caught = await pumpOnlineApp(tester);
      joinRoom(caught, myId: 'p2', myName: 'Beto', hostId: 'p1', started: true);
      caught.client.emitMessage(
        const EliminatedMessage(
          round: 1,
          playerId: 'p2',
          name: 'Beto',
          role: OnlineRole.impostor,
          tieBreak: false,
          tieBreakCandidates: [],
        ),
      );
      emitPhase(caught, phase: OnlineRoomPhase.lastChance, targetId: 'p2');
      await tester.pumpAndSettle();
      expect(find.text('ÚLTIMA CHANCE'), findsOneWidget);
      expect(find.text('¡ERA IMPOSTOR!'), findsOneWidget);
      expect(
        find.text(
          '¡Era impostor! Si adivina la palabra, ganan los impostores.',
        ),
        findsOneWidget,
      );
      final input = find.byKey(const ValueKey('online-guess'));
      expect(input, findsOneWidget);
      expect(_button(tester, 'Adivinar').onPressed, isNull);
      await tester.enterText(input, 'Pizza');
      await tester.pump();
      await tester.ensureVisible(find.text('Adivinar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Adivinar'));
      await tester.pumpAndSettle();
      expect((caught.client.sent.last as GuessMessage).word, 'Pizza');
    });

    testWidgets('other players wait during the last chance', (tester) async {
      final waiting = await pumpOnlineApp(tester);
      joinRoom(waiting, started: true);
      waiting.client.emitMessage(
        const EliminatedMessage(
          round: 1,
          playerId: 'p2',
          name: 'Beto',
          role: OnlineRole.impostor,
          tieBreak: false,
          tieBreakCandidates: [],
        ),
      );
      emitPhase(waiting, phase: OnlineRoomPhase.lastChance, targetId: 'p2');
      await tester.pumpAndSettle();
      expect(
        find.text('Esperando a que Beto escriba su palabra…'),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('online-guess')), findsNothing);
      expect(find.text('Adivinar'), findsNothing);
    });

    testWidgets('a wrong guess shows its result before the next clue round', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      harness.client.emitMessage(
        const EliminatedMessage(
          round: 1,
          playerId: 'p2',
          name: 'Beto',
          role: OnlineRole.impostor,
          tieBreak: false,
          tieBreakCandidates: [],
        ),
      );
      emulateGuessMiss(harness);
      await tester.pumpAndSettle();
      expect(find.text('No acertó la palabra.'), findsOneWidget);
      await tester.ensureVisible(find.text('Continuar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Continuar'));
      await tester.pumpAndSettle();
      expect(find.text('AHORA HABLA'), findsOneWidget);
    });
  });

  group('OnlineResultScreen and OnlineFinalScreen (S41)', () {
    testWidgets('host sees round result details, scores and Siguiente ronda', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      harness.client.emitMessage(
        sampleResult(
          tieBreak: true,
          tieBreakCandidates: const ['p2', 'p3'],
          finalRound: true,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('¡LO ATRAPARON!'), findsOneWidget);
      expect(find.text('Beto era el impostor'), findsOneWidget);
      expect(find.text('Acusaron a Beto (IMPOSTOR)'), findsOneWidget);
      expect(find.text('LA PALABRA ERA'), findsOneWidget);
      expect(find.text('Pizza'), findsOneWidget);
      expect(find.text('Comida'), findsOneWidget);
      expect(find.text('EMPATE'), findsOneWidget);
      expect(
        find.text('Empate entre Beto y Carla; se eligió al azar.'),
        findsOneWidget,
      );
      expect(find.text('Roles y puntos'), findsOneWidget);
      expect(find.text('Marcador'), findsOneWidget);
      expect(find.text('AFUERA'), findsOneWidget);
      expect(find.text('+1'), findsNWidgets(2));
      expect(
        find.text('Es la última ronda: al seguir se ve el podio.'),
        findsOneWidget,
      );
      await tester.ensureVisible(find.text('Siguiente ronda'));
      await tester.tap(find.text('Siguiente ronda'));
      await tester.pumpAndSettle();
      expect(harness.client.sent.whereType<NextRoundMessage>(), hasLength(1));
    });

    testWidgets(
      'guests see the result but wait for the host; escape headline',
      (tester) async {
        final harness = await pumpOnlineApp(tester);
        joinRoom(
          harness,
          myId: 'p2',
          myName: 'Beto',
          hostId: 'p1',
          started: true,
        );
        harness.client.emitMessage(
          sampleResult(
            citizensWin: false,
            escapeGuessed: true,
            gains: const {'p2': 1},
            scores: const {'p1': 0, 'p2': 1, 'p3': 0},
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('¡ADIVINÓ LA PALABRA!'), findsOneWidget);
        expect(find.text('Siguiente ronda'), findsNothing);
        expect(find.text('Esperando que el anfitrión siga…'), findsOneWidget);
      },
    );

    testWidgets('final podium shares ranks and lists scores', (tester) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      harness.client.emitMessage(
        const FinalMessage(
          podium: [
            FinalStanding(id: 'p1', name: 'Ana', score: 3, place: 1),
            FinalStanding(id: 'p2', name: 'Beto', score: 3, place: 2),
            FinalStanding(id: 'p3', name: 'Carla', score: 1, place: 3),
          ],
          standings: [
            FinalStanding(id: 'p1', name: 'Ana', score: 3, place: 1),
            FinalStanding(id: 'p2', name: 'Beto', score: 3, place: 2),
            FinalStanding(id: 'p3', name: 'Carla', score: 1, place: 3),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('FIN DE LA PARTIDA'), findsOneWidget);
      expect(find.text('Podio final'), findsOneWidget);
      expect(find.text('¡GANADORES!'), findsOneWidget);
      expect(find.text('Ana y Beto empataron con 3 puntos'), findsOneWidget);
      expect(find.bySemanticsLabel('Primer puesto'), findsNWidgets(2));
      expect(find.text('1°'), findsNWidgets(2));
      expect(find.text('3°'), findsOneWidget);
      expect(find.text('Marcador'), findsOneWidget);
      expect(find.text('3'), findsWidgets);
      expect(find.text('1'), findsWidgets);
    });
  });
}

void emulateGuessMiss(OnlineHarness harness) {
  harness.client.emitMessage(
    const GuessResultMessage(round: 1, playerId: 'p2', correct: false),
  );
  emitPhase(harness, phase: OnlineRoomPhase.clue, speakerId: 'p1');
}
