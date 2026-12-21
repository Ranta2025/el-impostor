import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/online/online_api.dart';
import 'package:impostor_app/theme/palettes.dart';
import 'package:impostor_app/ui/widgets.dart';
import 'package:impostor_app/ui/word_grid.dart';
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

  group('Online card variants (S46-S49)', () {
    testWidgets('Mr. White classic card has no word or category', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitRawServer(harness, {
        'type': 'card',
        'round': 1,
        'mode': 'classic',
        'role': 'mrWhite',
        'showsImpostorLabel': true,
      });
      emitPhase(harness, phase: OnlineRoomPhase.ready);
      await tester.pumpAndSettle();
      expect(_button(tester, 'Listo').onPressed, isNull);
      await holdCard(tester, release: false);
      expect(find.text('Sos MR. WHITE'), findsOneWidget);
      expect(
        find.text('No tenés palabra. Escuchá a los demás y disimulá.'),
        findsOneWidget,
      );
      expect(find.byType(WordGrid), findsNothing);
      expect(find.textContaining('IMPOSTOR'), findsNothing);
    });

    testWidgets('Bufón card shows the warning and the word', (tester) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitRawServer(harness, {
        'type': 'card',
        'round': 1,
        'mode': 'classic',
        'role': 'bufon',
        'showsImpostorLabel': false,
        'category': 'Comida',
        'categoryId': 'comida',
        'word': 'Pizza',
      });
      emitPhase(harness, phase: OnlineRoomPhase.ready);
      await tester.pumpAndSettle();
      await holdCard(tester, release: false);
      expect(find.text('Sos el BUFÓN'), findsOneWidget);
      expect(
        find.text('Tenés la palabra, pero ganás si te votan para afuera.'),
        findsOneWidget,
      );
      expect(find.text('Pizza'), findsOneWidget);
      expect(find.text('COMIDA'), findsOneWidget);
    });

    testWidgets('Dos palabras citizens and Bufón see both words', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitRawServer(harness, {
        'type': 'card',
        'round': 1,
        'mode': 'dosPalabras',
        'role': 'citizen',
        'showsImpostorLabel': false,
        'category': 'Comida',
        'categoryId': 'comida',
        'word': 'Pizza',
        'secondWord': 'Tacos',
      });
      emitPhase(harness, phase: OnlineRoomPhase.ready);
      await tester.pumpAndSettle();
      await holdCard(tester, release: false);
      expect(find.text('Pizza'), findsOneWidget);
      expect(find.text('Tacos'), findsOneWidget);
      expect(
        find.text('Tu pista tiene que servir para las dos palabras.'),
        findsOneWidget,
      );

      emitRawServer(harness, {
        'type': 'card',
        'round': 2,
        'mode': 'dosPalabras',
        'role': 'bufon',
        'showsImpostorLabel': false,
        'category': 'Comida',
        'categoryId': 'comida',
        'word': 'Queso',
        'secondWord': 'Pan',
      });
      emitPhase(harness, phase: OnlineRoomPhase.ready, round: 2);
      await tester.pumpAndSettle();
      await holdCard(tester, release: false);
      expect(find.text('Sos el BUFÓN'), findsOneWidget);
      expect(find.text('Queso'), findsOneWidget);
      expect(find.text('Pan'), findsOneWidget);
      expect(
        find.text('Tu pista tiene que servir para las dos palabras.'),
        findsOneWidget,
      );
    });

    testWidgets('Dos palabras impostor sees one word and the missing clue', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitRawServer(harness, {
        'type': 'card',
        'round': 1,
        'mode': 'dosPalabras',
        'role': 'impostor',
        'showsImpostorLabel': true,
        'category': 'Comida',
        'categoryId': 'comida',
        'word': 'Pizza',
      });
      emitPhase(harness, phase: OnlineRoomPhase.ready);
      await tester.pumpAndSettle();
      await holdCard(tester, release: false);
      expect(find.text('Sos el IMPOSTOR'), findsOneWidget);
      expect(find.text('Pizza'), findsOneWidget);
      expect(
        find.text(
          'Te falta una. Tu pista tiene que servir también para la que no ves.',
        ),
        findsOneWidget,
      );
      expect(find.text('Tacos'), findsNothing);
    });

    testWidgets('Camaleón shows the public grid before reveal and highlights '
        'the secret after hold', (tester) async {
      final grid = _grid16('Pizza');
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitRawServer(harness, {
        'type': 'card',
        'round': 1,
        'mode': 'camaleon',
        'role': 'citizen',
        'showsImpostorLabel': false,
        'category': 'Comida',
        'categoryId': 'comida',
        'word': 'Pizza',
        'grid': grid,
      });
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'ready',
        'round': 1,
        'totalRounds': 5,
        'order': ['p1', 'p2', 'p3'],
        'readyIds': [],
        'grid': grid,
        'category': 'Comida',
      });
      await tester.pumpAndSettle();
      expect(find.text('ESTAS SON LAS 16 PALABRAS'), findsOneWidget);
      expect(find.text('Comida'), findsOneWidget);
      expect(
        tester
            .widgetList<WordGrid>(find.byType(WordGrid))
            .every((widget) => widget.highlighted == null),
        isTrue,
      );
      await holdCard(tester, release: false);
      expect(
        tester
            .widgetList<WordGrid>(find.byType(WordGrid))
            .any((widget) => widget.highlighted == 'Pizza'),
        isTrue,
      );
    });

    testWidgets('Camaleón impostor sees a plain grid and never the secret', (
      tester,
    ) async {
      final grid = _grid16('Pizza');
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitRawServer(harness, {
        'type': 'card',
        'round': 1,
        'mode': 'camaleon',
        'role': 'impostor',
        'showsImpostorLabel': true,
        'category': 'Comida',
        'categoryId': 'comida',
        'grid': grid,
      });
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'ready',
        'round': 1,
        'totalRounds': 5,
        'order': ['p1', 'p2', 'p3'],
        'readyIds': [],
        'grid': grid,
        'category': 'Comida',
      });
      await tester.pumpAndSettle();
      await holdCard(tester, release: false);
      expect(find.text('Sos el CAMALEÓN'), findsOneWidget);
      expect(
        find.text('Una de estas es la secreta. Disimulá.'),
        findsOneWidget,
      );
      expect(find.textContaining('IMPOSTOR'), findsNothing);
      expect(find.text('Pizza'), findsWidgets);
      expect(
        tester
            .widgetList<WordGrid>(find.byType(WordGrid))
            .every((widget) => widget.highlighted == null),
        isTrue,
      );
    });

    testWidgets('Camaleón Mr. White sees Mr. White copy and a plain grid', (
      tester,
    ) async {
      final grid = _grid16('Pizza');
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitRawServer(harness, {
        'type': 'card',
        'round': 1,
        'mode': 'camaleon',
        'role': 'mrWhite',
        'showsImpostorLabel': true,
        'grid': grid,
      });
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'ready',
        'round': 1,
        'totalRounds': 5,
        'order': ['p1', 'p2', 'p3'],
        'readyIds': [],
        'grid': grid,
        'category': 'Comida',
      });
      await tester.pumpAndSettle();
      await holdCard(tester, release: false);
      expect(find.text('Sos MR. WHITE'), findsOneWidget);
      expect(
        find.text('No tenés palabra. Escuchá a los demás y disimulá.'),
        findsOneWidget,
      );
      expect(
        tester
            .widgetList<WordGrid>(find.byType(WordGrid))
            .every((widget) => widget.highlighted == null),
        isTrue,
      );
    });

    testWidgets('Dos palabras Mr. White gets no category or words', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitRawServer(harness, {
        'type': 'card',
        'round': 1,
        'mode': 'dosPalabras',
        'role': 'mrWhite',
        'showsImpostorLabel': true,
      });
      emitPhase(harness, phase: OnlineRoomPhase.ready);
      await tester.pumpAndSettle();
      await holdCard(tester, release: false);
      expect(find.text('Sos MR. WHITE'), findsOneWidget);
      expect(
        find.text('No tenés palabra. Escuchá a los demás y disimulá.'),
        findsOneWidget,
      );
      expect(find.text('Pizza'), findsNothing);
      expect(find.text('Tacos'), findsNothing);
    });
  });

  group('Online vote timer and Camaleón grid (S47, S49)', () {
    testWidgets('Camaleón vote shows a read-only plain grid', (tester) async {
      final grid = _grid16('Pizza');
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'vote',
        'round': 1,
        'totalRounds': 5,
        'order': ['p1', 'p2', 'p3'],
        'votedIds': [],
        'grid': grid,
        'category': 'Comida',
      });
      await tester.pumpAndSettle();
      expect(find.byType(WordGrid), findsOneWidget);
      final gridWidget = tester.widget<WordGrid>(find.byType(WordGrid));
      expect(gridWidget.onWordTap, isNull);
      expect(gridWidget.highlighted, isNull);
      await tester.tap(find.byKey(const ValueKey('word-grid-cell-Pizza')));
      await tester.pumpAndSettle();
      expect(harness.client.sent.whereType<GuessMessage>(), isEmpty);

      await tester.tap(find.bySemanticsLabel('Votar a Beto'));
      await tester.pumpAndSettle();
      expect(_button(tester, 'Confirmar voto a Beto').onPressed, isNotNull);
    });

    testWidgets('countdown uses voteDeadline and highlights the last 10 s', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      final deadline = DateTime.now().millisecondsSinceEpoch + 5000;
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'vote',
        'round': 1,
        'totalRounds': 5,
        'order': ['p1', 'p2', 'p3'],
        'votedIds': [],
        'voteDeadline': deadline,
      });
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('online-vote-countdown')),
        findsOneWidget,
      );
      final label = tester.widget<Text>(
        find.byKey(const ValueKey('online-countdown-label')),
      );
      expect(label.data, matches(RegExp(r'^0:0[45]$')));
      expect(label.style?.color, ImpostorPalette.aurora_.accent);
      expect(
        find.byKey(const ValueKey('online-vote-timeout-waiting')),
        findsNothing,
      );
    });

    testWidgets(
      'expired deadline shows waiting for the server and disables votes',
      (tester) async {
        final harness = await pumpOnlineApp(tester);
        joinRoom(harness, started: true);
        final deadline = DateTime.now().millisecondsSinceEpoch - 1000;
        emitRawServer(harness, {
          'type': 'phase',
          'phase': 'vote',
          'round': 1,
          'totalRounds': 5,
          'order': ['p1', 'p2', 'p3'],
          'votedIds': [],
          'voteDeadline': deadline,
        });
        await tester.pumpAndSettle();
        expect(
          find.text('Se acabó el tiempo. Esperando el resultado del servidor…'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('online-vote-timeout-waiting')),
          findsOneWidget,
        );
        expect(
          tester
              .widget<Text>(
                find.byKey(const ValueKey('online-countdown-label')),
              )
              .data,
          '0:00',
        );

        await tester.tap(find.bySemanticsLabel('Votar a Beto'));
        await tester.pumpAndSettle();
        expect(_button(tester, 'Confirmar voto').onPressed, isNull);

        emitRawServer(harness, {
          'type': 'vote',
          'round': 1,
          'voterId': 'p1',
          'votedIds': ['p1'],
          'total': 3,
          'voteDeadline': deadline,
        });
        await tester.pumpAndSettle();
        expect(_button(tester, 'Cerrar votación').onPressed, isNull);
        expect(harness.client.sent.whereType<VoteMessage>(), isEmpty);
        expect(harness.client.sent.whereType<CloseVoteMessage>(), isEmpty);
        expect(find.text('¡SE ACABÓ EL TIEMPO!'), findsNothing);
      },
    );
  });

  group('Online last chance variants (S46-S49)', () {
    testWidgets('Dos palabras caught impostor types the missing word', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        myId: 'p2',
        myName: 'Beto',
        hostId: 'p1',
        players: const [ana, beto, carla],
        started: true,
      );
      emitRawServer(harness, {
        'type': 'card',
        'round': 1,
        'mode': 'dosPalabras',
        'role': 'impostor',
        'showsImpostorLabel': true,
        'category': 'Comida',
        'categoryId': 'comida',
        'word': 'Pizza',
      });
      emitRawServer(harness, {
        'type': 'eliminated',
        'round': 1,
        'playerId': 'p2',
        'name': 'Beto',
        'role': 'impostor',
        'tieBreak': false,
        'tieBreakCandidates': [],
      });
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'lastChance',
        'round': 1,
        'totalRounds': 5,
        'targetId': 'p2',
        'order': ['p1', 'p2', 'p3'],
      });
      await tester.pumpAndSettle();
      expect(find.text('¿Adivinó la palabra que le faltaba?'), findsOneWidget);
      final input = find.byKey(const ValueKey('online-guess'));
      expect(input, findsOneWidget);
      await tester.enterText(input, 'Tacos');
      await tester.pump();
      await tester.ensureVisible(find.text('Adivinar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Adivinar'));
      await tester.pumpAndSettle();
      expect((harness.client.sent.last as GuessMessage).word, 'Tacos');
    });

    testWidgets('Dos palabras Mr. White typed guess asks either word', (
      tester,
    ) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        myId: 'p2',
        myName: 'Beto',
        hostId: 'p1',
        players: const [ana, beto, carla],
        started: true,
      );
      emitRawServer(harness, {
        'type': 'card',
        'round': 1,
        'mode': 'dosPalabras',
        'role': 'mrWhite',
        'showsImpostorLabel': true,
      });
      emitRawServer(harness, {
        'type': 'eliminated',
        'round': 1,
        'playerId': 'p2',
        'name': 'Beto',
        'role': 'mrWhite',
        'tieBreak': false,
        'tieBreakCandidates': [],
      });
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'lastChance',
        'round': 1,
        'totalRounds': 5,
        'targetId': 'p2',
        'order': ['p1', 'p2', 'p3'],
      });
      await tester.pumpAndSettle();
      expect(find.text('¡ERA MR. WHITE!'), findsOneWidget);
      expect(find.text('Si adivina la palabra, gana solo.'), findsOneWidget);
      expect(find.text('¿Adivinó alguna de las dos palabras?'), findsOneWidget);
      final input = find.byKey(const ValueKey('online-guess'));
      expect(input, findsOneWidget);
      await tester.enterText(input, 'Pizza');
      await tester.pump();
      await tester.ensureVisible(find.text('Adivinar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Adivinar'));
      await tester.pumpAndSettle();
      expect((harness.client.sent.last as GuessMessage).word, 'Pizza');
    });

    testWidgets(
      'Camaleón last chance taps a grid word and sends GuessMessage',
      (tester) async {
        final grid = _grid16('Pizza');
        final harness = await pumpOnlineApp(tester);
        joinRoom(
          harness,
          myId: 'p2',
          myName: 'Beto',
          hostId: 'p1',
          players: const [ana, beto, carla],
          started: true,
        );
        emitRawServer(harness, {
          'type': 'card',
          'round': 1,
          'mode': 'camaleon',
          'role': 'impostor',
          'showsImpostorLabel': true,
          'category': 'Comida',
          'categoryId': 'comida',
          'grid': grid,
        });
        emitRawServer(harness, {
          'type': 'eliminated',
          'round': 1,
          'playerId': 'p2',
          'name': 'Beto',
          'role': 'impostor',
          'tieBreak': false,
          'tieBreakCandidates': [],
        });
        emitRawServer(harness, {
          'type': 'phase',
          'phase': 'lastChance',
          'round': 1,
          'totalRounds': 5,
          'targetId': 'p2',
          'order': ['p1', 'p2', 'p3'],
          'grid': grid,
          'category': 'Comida',
        });
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('online-guess')), findsNothing);
        expect(find.byType(WordGrid), findsOneWidget);
        expect(
          tester.widget<WordGrid>(find.byType(WordGrid)).onWordTap,
          isNotNull,
        );
        await tester.ensureVisible(
          find.byKey(const ValueKey('word-grid-cell-Pizza')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('word-grid-cell-Pizza')));
        await tester.pumpAndSettle();
        expect((harness.client.sent.last as GuessMessage).word, 'Pizza');
      },
    );

    testWidgets('Camaleón Mr. White last chance also uses the grid', (
      tester,
    ) async {
      final grid = _grid16('Pizza');
      final harness = await pumpOnlineApp(tester);
      joinRoom(
        harness,
        myId: 'p2',
        myName: 'Beto',
        hostId: 'p1',
        players: const [ana, beto, carla],
        started: true,
      );
      emitRawServer(harness, {
        'type': 'card',
        'round': 1,
        'mode': 'camaleon',
        'role': 'mrWhite',
        'showsImpostorLabel': true,
        'grid': grid,
      });
      emitRawServer(harness, {
        'type': 'eliminated',
        'round': 1,
        'playerId': 'p2',
        'name': 'Beto',
        'role': 'mrWhite',
        'tieBreak': false,
        'tieBreakCandidates': [],
      });
      emitRawServer(harness, {
        'type': 'phase',
        'phase': 'lastChance',
        'round': 1,
        'totalRounds': 5,
        'targetId': 'p2',
        'order': ['p1', 'p2', 'p3'],
        'grid': grid,
        'category': 'Comida',
      });
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('online-guess')), findsNothing);
      expect(find.byType(WordGrid), findsOneWidget);
      await tester.ensureVisible(
        find.byKey(const ValueKey('word-grid-cell-Pizza')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('word-grid-cell-Pizza')));
      await tester.pumpAndSettle();
      expect((harness.client.sent.last as GuessMessage).word, 'Pizza');
    });
  });

  group('Online result variants and elimination labels (S46-S49)', () {
    testWidgets('elimination reveal shows Mr. White label', (tester) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitPhase(harness, phase: OnlineRoomPhase.clue, speakerId: 'p1');
      emitRawServer(harness, {
        'type': 'eliminated',
        'round': 1,
        'playerId': 'p2',
        'name': 'Beto',
        'role': 'mrWhite',
        'tieBreak': false,
        'tieBreakCandidates': [],
      });
      emitPhase(harness, phase: OnlineRoomPhase.clue, speakerId: 'p1');
      await tester.pumpAndSettle();
      expect(find.text('¡ERA MR. WHITE!'), findsOneWidget);
    });

    testWidgets('Bufón result headline and score', (tester) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitRawServer(
        harness,
        _resultJson(
          mode: 'classic',
          accusedId: 'p2',
          accusedRole: 'bufon',
          eliminated: const [
            {'id': 'p2', 'name': 'Beto', 'role': 'bufon'},
          ],
          impostorIds: const ['p3'],
          citizensWin: false,
          bufonWon: true,
          roles: const {'p1': 'citizen', 'p2': 'bufon', 'p3': 'impostor'},
          gains: const {'p2': 3},
          scores: const {'p1': 0, 'p2': 3, 'p3': 0},
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('¡ERA EL BUFÓN!'), findsOneWidget);
      expect(find.text('BUFÓN'), findsWidgets);
      expect(find.text('+3'), findsOneWidget);
    });

    testWidgets('Mr. White result headline and +2', (tester) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitRawServer(
        harness,
        _resultJson(
          mode: 'classic',
          accusedId: 'p2',
          accusedRole: 'mrWhite',
          eliminated: const [
            {'id': 'p2', 'name': 'Beto', 'role': 'mrWhite'},
          ],
          impostorIds: const ['p3'],
          citizensWin: false,
          escapeGuessed: true,
          mrWhiteWon: true,
          roles: const {'p1': 'citizen', 'p2': 'mrWhite', 'p3': 'impostor'},
          gains: const {'p2': 2},
          scores: const {'p1': 0, 'p2': 2, 'p3': 0},
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('¡MR. WHITE LA ADIVINÓ!'), findsOneWidget);
      expect(find.text('MR. WHITE'), findsWidgets);
      expect(find.text('+2'), findsOneWidget);
    });

    testWidgets('timeout result headline and no accused line', (tester) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitRawServer(
        harness,
        _resultJson(
          mode: 'classic',
          accusedId: '',
          accusedRole: 'citizen',
          eliminated: const [],
          impostorIds: const ['p2'],
          citizensWin: false,
          timedOut: true,
          roles: const {'p1': 'citizen', 'p2': 'impostor', 'p3': 'citizen'},
          gains: const {'p2': 1},
          scores: const {'p1': 0, 'p2': 1, 'p3': 0},
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('¡SE ACABÓ EL TIEMPO!'), findsOneWidget);
      expect(find.textContaining('Acusaron a'), findsNothing);
      expect(find.text('+1'), findsOneWidget);
    });

    testWidgets('Dos palabras result shows both words', (tester) async {
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitRawServer(
        harness,
        _resultJson(
          mode: 'dosPalabras',
          word: 'Pizza',
          secondWord: 'Tacos',
          roles: const {'p1': 'citizen', 'p2': 'impostor', 'p3': 'citizen'},
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('LAS PALABRAS ERAN'), findsOneWidget);
      expect(find.text('Pizza'), findsOneWidget);
      expect(find.text('Tacos'), findsOneWidget);
    });

    testWidgets('Camaleón result shows the grid with the secret highlighted', (
      tester,
    ) async {
      final grid = _grid16('Pizza');
      final harness = await pumpOnlineApp(tester);
      joinRoom(harness, started: true);
      emitRawServer(
        harness,
        _resultJson(
          mode: 'camaleon',
          word: 'Pizza',
          grid: grid,
          roles: const {'p1': 'citizen', 'p2': 'impostor', 'p3': 'citizen'},
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(WordGrid), findsOneWidget);
      expect(
        tester.widget<WordGrid>(find.byType(WordGrid)).highlighted,
        'Pizza',
      );
    });
  });
}

void emulateGuessMiss(OnlineHarness harness) {
  harness.client.emitMessage(
    const GuessResultMessage(round: 1, playerId: 'p2', correct: false),
  );
  emitPhase(harness, phase: OnlineRoomPhase.clue, speakerId: 'p1');
}

List<String> _grid16(String secret) => [
  for (var i = 0; i < 15; i++) 'Palabra $i',
  secret,
];

Map<String, dynamic> _resultJson({
  required String mode,
  String word = 'Pizza',
  String? secondWord,
  List<String>? grid,
  String accusedId = 'p2',
  String accusedRole = 'impostor',
  List<Map<String, dynamic>> eliminated = const [
    {'id': 'p2', 'name': 'Beto', 'role': 'impostor'},
  ],
  List<String> impostorIds = const ['p2'],
  bool citizensWin = true,
  bool escapeGuessed = false,
  bool timedOut = false,
  bool mrWhiteWon = false,
  bool bufonWon = false,
  Map<String, String>? roles,
  Map<String, int> gains = const {'p1': 1, 'p3': 1},
  Map<String, int> scores = const {'p1': 1, 'p2': 0, 'p3': 1},
}) => {
  'type': 'result',
  'round': 1,
  'totalRounds': 5,
  'mode': mode,
  'word': word,
  'secondWord': ?secondWord,
  'grid': ?grid,
  'category': 'Comida',
  'accusedId': accusedId,
  'accusedRole': accusedRole,
  'eliminated': eliminated,
  'impostorIds': impostorIds,
  'citizensWin': citizensWin,
  'escapeGuessed': escapeGuessed,
  'timedOut': timedOut,
  'mrWhiteWon': mrWhiteWon,
  'bufonWon': bufonWon,
  'roles': ?roles,
  'tieBreak': false,
  'tieBreakCandidates': <String>[],
  'gains': gains,
  'scores': scores,
  'finalRound': false,
};
