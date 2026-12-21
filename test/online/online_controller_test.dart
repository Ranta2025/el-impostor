import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/online/online_api.dart';
import 'package:impostor_app/online/online_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';
import 'test_helpers.dart';

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

void main() {
  group('OnlineSessionStore (S41)', () {
    test('saves, loads and clears the session and player name', () async {
      SharedPreferences.setMockInitialValues({});
      const store = OnlineSessionStore();
      expect(await store.loadName(), '');
      expect(await store.loadSession(), isNull);

      await store.saveName('  Sofía  ');
      expect(await store.loadName(), 'Sofía');

      const session = StoredSession(
        code: 'ABC234',
        playerId: 'p1',
        token: 'tok',
        name: 'Sofía',
      );
      await store.saveSession(session);
      expect(await store.loadSession(), session);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(OnlineSessionStore.sessionKey), isTrue);
      expect(prefs.containsKey('theme'), isFalse);

      await store.clearSession();
      expect(await store.loadSession(), isNull);
      expect(await store.loadName(), 'Sofía');
    });

    test('corrupt or invalid stored sessions are discarded', () async {
      SharedPreferences.setMockInitialValues({
        OnlineSessionStore.sessionKey: '{not json',
      });
      const store = OnlineSessionStore();
      expect(await store.loadSession(), isNull);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(OnlineSessionStore.sessionKey), isFalse);

      SharedPreferences.setMockInitialValues({
        OnlineSessionStore.sessionKey: jsonEncode({
          'code': 'bad',
          'playerId': 'p1',
          'token': 'tok',
          'name': 'Ana',
        }),
      });
      expect(await store.loadSession(), isNull);
    });
  });

  group('OnlineController (S41)', () {
    late FakeOnlineClient client;
    late FakeOnlineApi api;
    late OnlineController controller;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      client = FakeOnlineClient();
      api = FakeOnlineApi();
      controller = OnlineController(client: client, api: api);
    });

    tearDown(() async {
      controller.dispose();
      await client.dispose();
    });

    test('initializes the remembered name and saved session', () async {
      SharedPreferences.setMockInitialValues({
        OnlineSessionStore.nameKey: 'Sofía',
        OnlineSessionStore.sessionKey: jsonEncode({
          'code': 'ABC234',
          'playerId': 'p1',
          'token': 'tok',
          'name': 'Sofía',
        }),
      });
      final c = OnlineController(client: FakeOnlineClient(), api: api);
      await c.initialize();
      expect(c.name, 'Sofía');
      expect(c.savedSession?.code, 'ABC234');
      c.dispose();
    });

    test(
      'create room stores the name and connects with the new code',
      () async {
        await controller.setName('Ana');
        await controller.createAndJoin();
        expect(api.createCalls, 1);
        expect(client.connects.single.code, 'ABC234');
        expect(client.connects.single.name, 'Ana');
        expect(controller.busy, isFalse);
        expect((await OnlineSessionStore().loadName()), 'Ana');
      },
    );

    test('create room failure shows the Spanish API error', () async {
      final failingApi = FakeOnlineApi(
        createError: const OnlineApiException(
          429,
          'rate_limited',
          'Demasiadas salas creadas desde esta conexión. Probá de nuevo más tarde.',
        ),
      );
      final c = OnlineController(client: client, api: failingApi);
      await c.setName('Ana');
      await c.createAndJoin();
      expect(c.error?.message, contains('Demasiadas salas'));
      await c.initialize();
      expect(c.savedSession, isNull);
      c.dispose();
    });

    test(
      'joined saves the session, lobby exposes host rights and settings',
      () async {
        await controller.connectToRoom('ABC234', 'Ana');
        client.simulateJoined(token: 'secret');
        client.simulateLobby(
          hostId: 'p1',
          players: const [ana, beto],
          settings: defaultOnlineSettings(categories: const ['comida']),
        );
        await _flush();
        expect(controller.code, 'ABC234');
        expect(controller.playerId, 'p1');
        expect(controller.ownName, 'Ana');
        expect(controller.isHost, isTrue);
        expect(controller.players.length, 2);
        expect(controller.settings?.categories, ['comida']);
        expect(controller.canStart, isFalse);
        expect(controller.lobby.canStart, isFalse);
        final saved = await OnlineSessionStore().loadSession();
        expect(saved?.token, 'secret');
        expect(saved?.name, 'Ana');
      },
    );

    test(
      'card, clues, ready, vote, elimination, guess and result transitions',
      () async {
        await controller.connectToRoom('ABC234', 'Ana');
        client.simulateJoined();
        client.simulateLobby(players: const [ana, beto, carla], started: true);
        client.emitMessage(
          const CardMessage(
            round: 1,
            mode: OnlineGameMode.classic,
            role: OnlineRole.citizen,
            showsImpostorLabel: true,
            category: 'Comida',
            categoryId: 'comida',
            word: 'Pizza',
          ),
        );
        emitPhaseMessage(
          client,
          const PhaseMessage(
            phase: OnlineRoomPhase.ready,
            round: 1,
            totalRounds: 5,
            order: ['p1', 'p2', 'p3'],
            readyIds: [],
          ),
        );
        expect(controller.phase, OnlineRoomPhase.ready);
        expect(controller.card?.word, 'Pizza');
        client.emitMessage(
          const ReadyStateMessage(
            round: 1,
            playerId: 'p1',
            readyIds: ['p1'],
            total: 3,
          ),
        );
        expect(controller.readyIds, ['p1']);
        expect(controller.readyTotal, 3);
        expect(controller.isReady, isTrue);

        emitPhaseMessage(
          client,
          const PhaseMessage(
            phase: OnlineRoomPhase.clue,
            round: 1,
            totalRounds: 5,
            speakerId: 'p1',
            order: ['p1', 'p2', 'p3'],
          ),
        );
        expect(controller.isMyTurn, isTrue);
        expect(controller.speakerName, 'Ana');
        client.emitMessage(
          const ClueBroadcastMessage(
            round: 1,
            playerId: 'p1',
            name: 'Ana',
            text: 'Pizza',
          ),
        );
        expect(controller.clues.single.text, 'Pizza');

        emitPhaseMessage(
          client,
          const PhaseMessage(
            phase: OnlineRoomPhase.vote,
            round: 1,
            totalRounds: 5,
            order: ['p1', 'p2', 'p3'],
            votedIds: [],
          ),
        );
        client.emitMessage(
          const VoteBroadcastMessage(
            round: 1,
            voterId: 'p1',
            votedIds: ['p1', 'p2'],
            total: 3,
          ),
        );
        expect(controller.votes.votedCount, 2);
        expect(controller.votes.total, 3);
        expect(controller.votes.complete, isFalse);
        expect(controller.hasVoted, isTrue);
        expect(controller.canCloseVote, isTrue);

        client.emitMessage(
          const EliminatedMessage(
            round: 1,
            playerId: 'p2',
            name: 'Beto',
            role: OnlineRole.impostor,
            tieBreak: true,
            tieBreakCandidates: ['p2', 'p3'],
          ),
        );
        emitPhaseMessage(
          client,
          const PhaseMessage(
            phase: OnlineRoomPhase.lastChance,
            round: 1,
            totalRounds: 5,
            targetId: 'p2',
            order: ['p1', 'p2', 'p3'],
          ),
        );
        expect(controller.elimination?.name, 'Beto');
        expect(controller.elimination?.tieBreakCandidates, ['p2', 'p3']);
        expect(controller.lastChance?.active, isTrue);
        expect(controller.lastChance?.isMyGuess, isFalse);
        expect(controller.lastChance?.name, 'Beto');
        client.emitMessage(
          const GuessResultMessage(round: 1, playerId: 'p2', correct: false),
        );
        expect(controller.guessResult?.correct, isFalse);
        expect(controller.lastChance?.guessResult?.correct, isFalse);

        client.emitMessage(sampleResult());
        expect(controller.phase, OnlineRoomPhase.result);
        expect(controller.result?.word, 'Pizza');
        expect(controller.canNextRound, isTrue);
      },
    );

    test('new round resets round-scoped state', () async {
      await controller.connectToRoom('ABC234', 'Ana');
      client.simulateJoined();
      client.simulateLobby(players: const [ana, beto, carla], started: true);
      client.emitMessage(
        const ClueBroadcastMessage(
          round: 1,
          playerId: 'p1',
          name: 'Ana',
          text: 'Vieja',
        ),
      );
      client.emitMessage(
        const EliminatedMessage(
          round: 1,
          playerId: 'p2',
          name: 'Beto',
          role: OnlineRole.citizen,
          tieBreak: false,
          tieBreakCandidates: [],
        ),
      );
      client.emitMessage(
        const CardMessage(
          round: 2,
          mode: OnlineGameMode.classic,
          role: OnlineRole.citizen,
          showsImpostorLabel: true,
          category: 'Comida',
          categoryId: 'comida',
          word: 'Tacos',
        ),
      );
      expect(controller.round, 2);
      expect(controller.clues, isEmpty);
      expect(controller.elimination, isNull);
      expect(controller.result, isNull);
    });

    test('final message switches to final phase', () async {
      await controller.connectToRoom('ABC234', 'Ana');
      client.simulateJoined();
      client.simulateLobby(players: const [ana, beto, carla], started: true);
      client.emitMessage(
        const FinalMessage(
          podium: [FinalStanding(id: 'p1', name: 'Ana', score: 2, place: 1)],
          standings: [
            FinalStanding(id: 'p1', name: 'Ana', score: 2, place: 1),
            FinalStanding(id: 'p2', name: 'Beto', score: 0, place: 2),
          ],
        ),
      );
      expect(controller.phase, OnlineRoomPhase.finalPhase);
      expect(controller.finalMessage?.standings.first.name, 'Ana');
    });

    test(
      'chat increments unread only while closed and skips replayed history',
      () async {
        await controller.connectToRoom('ABC234', 'Ana');
        client.simulateJoined();
        // Replay history arrives before lobby (replayingHistory is true).
        client.emitMessage(
          const ChatBroadcastMessage(
            playerId: 'p2',
            name: 'Beto',
            text: 'viejo',
            at: 1,
          ),
        );
        client.simulateLobby(players: const [ana, beto]);
        expect(controller.unreadChat, 0);
        expect(controller.chat.single.text, 'viejo');

        client.emitMessage(
          const ChatBroadcastMessage(
            playerId: 'p2',
            name: 'Beto',
            text: 'hola',
            at: 2,
          ),
        );
        // Duplicates from a reconnect replay are ignored.
        client.emitMessage(
          const ChatBroadcastMessage(
            playerId: 'p2',
            name: 'Beto',
            text: 'hola',
            at: 2,
          ),
        );
        expect(controller.chat.length, 2);
        expect(controller.unreadChat, 1);

        client.emitMessage(
          const ChatBroadcastMessage(
            playerId: 'p1',
            name: 'Ana',
            text: 'mío',
            at: 3,
          ),
        );
        expect(controller.unreadChat, 1);

        controller.setChatOpen(true);
        expect(controller.unreadChat, 0);
        client.emitMessage(
          const ChatBroadcastMessage(
            playerId: 'p2',
            name: 'Beto',
            text: 'mientras',
            at: 4,
          ),
        );
        expect(controller.unreadChat, 0);
        controller.setChatOpen(false);
        client.emitMessage(const SystemMessage(text: 'Carla entró', at: 5));
        expect(controller.chat.last.kind, 'system');
        expect(controller.chat.last.text, 'Carla entró');
      },
    );

    test(
      'sends every steering message as the typed protocol message',
      () async {
        await controller.connectToRoom('ABC234', 'Ana');
        client.simulateConnected(playerId: 'p1');
        final settings = defaultOnlineSettings(mode: OnlineGameMode.chaos);
        controller.sendSettings(settings);
        controller.startGame();
        controller.sendReady();
        controller.sendClue('Pizza');
        controller.skipTurn();
        controller.sendVote('p2');
        controller.closeVote();
        controller.sendGuess('Pizza');
        controller.nextRound();
        controller.sendChat('hola');
        expect(client.sent.map((m) => m.runtimeType), [
          SettingsMessage,
          StartMessage,
          ReadyMessage,
          ClueMessage,
          SkipMessage,
          VoteMessage,
          CloseVoteMessage,
          GuessMessage,
          NextRoundMessage,
          ChatMessage,
        ]);
        expect((client.sent[2] as ReadyMessage).toJson(), {'type': 'ready'});
      },
    );

    test('fatal not_found and invalid_token clear the saved session', () async {
      await controller.setName('Ana');
      await controller.connectToRoom('ABC234', 'Ana');
      client.simulateJoined();
      client.simulateLobby();
      await _flush();
      expect((await OnlineSessionStore().loadSession())?.code, 'ABC234');

      client.emitMessage(
        const ErrorMessage(code: 'invalid_token', message: 'Token inválido'),
      );
      await _flush();
      expect(controller.playerId, isNull);
      expect(controller.connection, OnlineConnectionStatus.closed);
      expect(controller.error?.message, 'Token inválido');
      expect(await OnlineSessionStore().loadSession(), isNull);
      expect(client.closeCalls, greaterThanOrEqualTo(1));
    });

    test(
      'roomClosed clears the saved session and returns home with the notice',
      () async {
        await controller.connectToRoom('ABC234', 'Ana');
        client.simulateJoined();
        client.simulateLobby(players: const [ana, beto, carla]);
        await _flush();
        expect(await OnlineSessionStore().loadSession(), isNotNull);

        client.emitMessage(
          const RoomClosedMessage(
            reason: 'host_left',
            message: 'El anfitrión cerró la sala.',
          ),
        );
        await _flush();
        expect(controller.playerId, isNull);
        expect(controller.code, isNull);
        expect(controller.players, isEmpty);
        expect(controller.connection, OnlineConnectionStatus.closed);
        expect(controller.error?.message, 'El anfitrión cerró la sala.');
        expect(controller.savedSession, isNull);
        expect(await OnlineSessionStore().loadSession(), isNull);
        expect(client.closeCalls, greaterThanOrEqualTo(1));
      },
    );

    test('pre-join join errors return home with a Spanish error', () async {
      await controller.connectToRoom('ABC234', 'Ana');
      client.emitMessage(
        const ErrorMessage(
          code: 'name_taken',
          message: 'Ya hay alguien con ese nombre en la sala',
        ),
      );
      expect(controller.playerId, isNull);
      expect(
        controller.error?.message,
        'Ya hay alguien con ese nombre en la sala',
      );
      expect(client.closeCalls, 1);
    });

    test('in-room errors keep the room and show the message', () async {
      await controller.connectToRoom('ABC234', 'Ana');
      client.simulateJoined();
      client.simulateLobby();
      client.emitMessage(
        const ErrorMessage(
          code: 'rate_limited',
          message: 'Hablás demasiado rápido. Esperá unos segundos.',
        ),
      );
      expect(controller.playerId, 'p1');
      expect(controller.error?.message, contains('Hablás demasiado'));
      controller.clearError();
      expect(controller.error, isNull);
    });

    test(
      'reconnect events update status and joined clears the attempt',
      () async {
        await controller.connectToRoom('ABC234', 'Ana');
        client.simulateConnected(playerId: 'p1', token: 'tok');
        client.simulateJoined();
        client.simulateReconnecting(attempt: 2, delayMs: 2000);
        expect(controller.connection, OnlineConnectionStatus.reconnecting);
        expect(controller.reconnectAttempt, 2);
        expect(controller.reconnectDelayMs, 2000);
        client.simulateConnected();
        expect(controller.connection, OnlineConnectionStatus.connected);
        expect(controller.reconnectAttempt, 0);
      },
    );

    test('rejoinSaved connects with the saved token', () async {
      SharedPreferences.setMockInitialValues({
        OnlineSessionStore.sessionKey: jsonEncode({
          'code': 'ABC234',
          'playerId': 'p1',
          'token': 'tok',
          'name': 'Sofía',
        }),
      });
      final c = OnlineController(client: client, api: api);
      await c.initialize();
      await c.rejoinSaved();
      expect(client.connects.single.code, 'ABC234');
      expect(client.connects.single.token, 'tok');
      expect(client.connects.single.name, 'Sofía');
      c.dispose();
    });

    test(
      'leave clears the session and room state but keeps the name',
      () async {
        await controller.connectToRoom('ABC234', 'Ana');
        client.simulateJoined();
        client.simulateLobby();
        await _flush();
        await controller.leave();
        await _flush();
        expect(controller.playerId, isNull);
        expect(controller.code, isNull);
        expect(controller.players, isEmpty);
        expect(controller.name, 'Ana');
        expect(await OnlineSessionStore().loadSession(), isNull);
        expect(client.sent.last, isA<LeaveMessage>());
        expect(client.closeCalls, greaterThanOrEqualTo(1));
      },
    );

    test(
      'loadCategories fetches and reports failures with Spanish copy',
      () async {
        await controller.loadCategories();
        expect(controller.categories?.length, 4);
        expect(controller.loadingCategories, isFalse);
        final failing = OnlineController(
          client: FakeOnlineClient(),
          api: FakeOnlineApi(
            categoriesError: const OnlineApiException(
              500,
              'room_unavailable',
              'No se pudo crear la sala',
            ),
          ),
        );
        await failing.loadCategories();
        expect(failing.categoriesError, isNotNull);
        expect(failing.loadingCategories, isFalse);
        failing.dispose();
      },
    );

    test('carries batch 1 card, phase, vote and result extras and clears on new round', () async {
      final grid = List.generate(15, (i) => 'Palabra $i')..add('Secreta');
      await controller.connectToRoom('ABC234', 'Ana');
      client.simulateJoined();
      client.simulateLobby(players: const [ana, beto, carla], started: true);
      client.emitMessage(
        parseServerMessage(
          jsonEncode({
            'type': 'card',
            'round': 1,
            'mode': 'camaleon',
            'role': 'citizen',
            'showsImpostorLabel': false,
            'category': 'Comida',
            'categoryId': 'comida',
            'word': 'Secreta',
            'grid': grid,
          }),
        )!,
      );
      final card = controller.card!;
      expect(card.grid, grid);
      expect(card.category, 'Comida');

      client.emitMessage(
        parseServerMessage(
          jsonEncode({
            'type': 'phase',
            'phase': 'vote',
            'round': 1,
            'totalRounds': 5,
            'order': ['p1', 'p2', 'p3'],
            'votedIds': [],
            'voteDeadline': 1760000000000,
            'grid': grid,
            'category': 'Comida',
          }),
        )!,
      );
      expect(controller.voteDeadline, 1760000000000);
      expect(controller.grid, grid);
      expect(controller.category, 'Comida');

      client.emitMessage(
        parseServerMessage(
          jsonEncode({
            'type': 'vote',
            'round': 1,
            'voterId': 'p1',
            'votedIds': ['p1'],
            'total': 3,
            'voteDeadline': 1760000005000,
            'grid': grid,
          }),
        )!,
      );
      expect(controller.voteDeadline, 1760000005000);
      expect(controller.grid, grid);

      client.emitMessage(
        parseServerMessage(
          jsonEncode({
            'type': 'result',
            'round': 1,
            'totalRounds': 5,
            'mode': 'dosPalabras',
            'word': 'Secreta',
            'secondWord': 'Tacos',
            'grid': grid,
            'category': 'Comida',
            'accusedId': 'p1',
            'accusedRole': 'mrWhite',
            'eliminated': [],
            'impostorIds': ['p3'],
            'citizensWin': false,
            'escapeGuessed': true,
            'timedOut': false,
            'mrWhiteWon': true,
            'bufonWon': false,
            'roles': {'p1': 'mrWhite', 'p2': 'bufon', 'p3': 'impostor'},
            'tieBreak': false,
            'tieBreakCandidates': [],
            'gains': {'p1': 2},
            'scores': {'p1': 2, 'p2': 0, 'p3': 0},
            'finalRound': false,
          }),
        )!,
      );
      final result = controller.result!;
      expect(result.secondWord, 'Tacos');
      expect(result.grid, grid);
      expect(result.mrWhiteWon, isTrue);
      expect(result.roles['p1'], OnlineRole.fromWire('mrWhite'));

      client.emitMessage(
        parseServerMessage(
          jsonEncode({
            'type': 'card',
            'round': 2,
            'mode': 'classic',
            'role': 'citizen',
            'showsImpostorLabel': false,
            'category': 'Comida',
            'categoryId': 'comida',
            'word': 'Pizza',
          }),
        )!,
      );
      expect(controller.voteDeadline, isNull);
      expect(controller.grid, isNull);
      expect(controller.category, isNull);
    });

    test(
      'canStart requires five players when Mr. White or Bufón is enabled',
      () async {
        await controller.connectToRoom('ABC234', 'Ana');
        client.simulateJoined();
        void emitLobby({
          required int count,
          required bool mrWhite,
          required bool bufon,
        }) {
          final players = [
            for (var i = 0; i < count; i++)
              {'id': 'p${i + 1}', 'name': 'J${i + 1}', 'connected': true},
          ];
          client.emitMessage(
            parseServerMessage(
              jsonEncode({
                'type': 'lobby',
                'code': 'ABC234',
                'hostId': 'p1',
                'started': false,
                'players': players,
                'settings': {
                  'mode': 'classic',
                  'categories': ['comida'],
                  'impostors': 1,
                  'hint': true,
                  'rounds': 5,
                  'mrWhite': mrWhite,
                  'bufon': bufon,
                  'contrarreloj': false,
                },
              }),
            )!,
          );
        }

        emitLobby(count: 4, mrWhite: true, bufon: false);
        expect(controller.settings?.toJson()['mrWhite'], isTrue);
        expect(controller.canStart, isFalse);
        emitLobby(count: 5, mrWhite: true, bufon: false);
        expect(controller.canStart, isTrue);
        emitLobby(count: 4, mrWhite: false, bufon: true);
        expect(controller.canStart, isFalse);
        emitLobby(count: 5, mrWhite: false, bufon: true);
        expect(controller.canStart, isTrue);
        emitLobby(count: 2, mrWhite: false, bufon: false);
        expect(controller.canStart, isFalse);
        emitLobby(count: 3, mrWhite: false, bufon: false);
        expect(controller.canStart, isTrue);
      },
    );

    test('sendSettings includes the batch 1 role and timer flags', () {
      final settings = RoomSettings.fromJson({
        'mode': 'camaleon',
        'categories': ['comida'],
        'impostors': 1,
        'hint': true,
        'rounds': 5,
        'mrWhite': true,
        'bufon': true,
        'contrarreloj': true,
      });
      controller.sendSettings(settings);
      final message = client.sent.single as SettingsMessage;
      expect(message.toJson()['mrWhite'], isTrue);
      expect(message.toJson()['bufon'], isTrue);
      expect(message.toJson()['contrarreloj'], isTrue);
    });
  });

  group('OnlineController batch 2 (S50-S52)', () {
    late FakeOnlineClient client;
    late FakeOnlineApi api;
    late OnlineController controller;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      client = FakeOnlineClient();
      api = FakeOnlineApi();
      controller = OnlineController(client: client, api: api);
    });

    tearDown(() async {
      controller.dispose();
      await client.dispose();
    });

    test('sends nextAnswer, dealCards, infiltradoGuessed and drawStroke', () async {
      await controller.connectToRoom('ABC234', 'Ana');
      client.simulateConnected(playerId: 'p1');
      controller.nextAnswer();
      controller.dealCards();
      controller.infiltradoGuessed();
      controller.sendDrawStroke(const [
        [0.0, 0.25],
        [1.0, 0.75],
      ]);
      expect(client.sent.map((m) => m.runtimeType), [
        NextAnswerMessage,
        DealCardsMessage,
        InfiltradoGuessedMessage,
        DrawStrokeMessage,
      ]);
      expect((client.sent[3] as DrawStrokeMessage).toJson(), {
        'type': 'drawStroke',
        'points': [
          [0.0, 0.25],
          [1.0, 0.75],
        ],
      });
    });

    test(
      'propagates new card/phase/vote/result fields and resets on new round',
      () async {
        await controller.connectToRoom('ABC234', 'Ana');
        client.simulateJoined();
        client.simulateLobby(players: const [ana, beto, carla, dani], started: true);
        // Infiltrado: maestro announcement, then card and phases keep maestroId.
        client.emitMessage(
          parseServerMessage(
            jsonEncode({
              'type': 'phase',
              'phase': 'maestro',
              'round': 1,
              'totalRounds': 5,
              'maestroId': 'p2',
              'order': ['p1', 'p2', 'p3', 'p4'],
            }),
          )!,
        );
        expect(controller.phase, OnlineRoomPhase.maestro);
        expect(controller.maestroId, 'p2');
        client.emitMessage(
          parseServerMessage(
            jsonEncode({
              'type': 'card',
              'round': 1,
              'mode': 'infiltrado',
              'role': 'bystander',
              'showsImpostorLabel': false,
              'category': 'Comida',
              'categoryId': 'comida',
            }),
          )!,
        );
        expect(controller.card?.role, OnlineRole.bystander);
        client.emitMessage(
          parseServerMessage(
            jsonEncode({
              'type': 'phase',
              'phase': 'questioning',
              'round': 1,
              'totalRounds': 5,
              'order': ['p1', 'p2', 'p3', 'p4'],
              'category': 'Comida',
              'questionDeadline': 1760000000000,
            }),
          )!,
        );
        expect(controller.phase, OnlineRoomPhase.questioning);
        expect(controller.questionDeadline, 1760000000000);
        expect(controller.category, 'Comida');
        expect(controller.maestroId, 'p2');

        client.emitMessage(
          parseServerMessage(
            jsonEncode({
              'type': 'phase',
              'phase': 'questionReveal',
              'round': 1,
              'totalRounds': 5,
              'order': ['p1', 'p2', 'p3'],
              'citizenQuestion': '¿Qué comés?',
            }),
          )!,
        );
        expect(controller.citizenQuestion, '¿Qué comés?');
        expect(controller.questionDeadline, isNull);

        final strokeJson = [
          {
            'playerId': 'p1',
            'points': [
              [0.0, 0.0],
              [0.5, 1.0],
            ],
          },
        ];
        client.emitMessage(
          parseServerMessage(
            jsonEncode({
              'type': 'phase',
              'phase': 'draw',
              'round': 1,
              'totalRounds': 5,
              'speakerId': 'p2',
              'order': ['p1', 'p2', 'p3', 'p4'],
              'lap': 1,
              'lapTotal': 2,
              'strokes': strokeJson,
            }),
          )!,
        );
        expect(controller.speakerId, 'p2');
        expect(controller.lap, 1);
        expect(controller.lapTotal, 2);
        expect(controller.strokes, hasLength(1));
        expect(controller.strokes.single.points, [
          [0.0, 0.0],
          [0.5, 1.0],
        ]);

        client.emitMessage(
          parseServerMessage(
            jsonEncode({
              'type': 'vote',
              'round': 1,
              'voterId': 'p1',
              'votedIds': ['p1'],
              'total': 4,
              'strokes': [
                ...strokeJson,
                {
                  'playerId': 'p2',
                  'points': [
                    [1.0, 0.0],
                  ],
                },
              ],
            }),
          )!,
        );
        expect(controller.strokes, hasLength(2));

        client.emitMessage(
          parseServerMessage(
            jsonEncode({
              'type': 'result',
              'round': 1,
              'totalRounds': 5,
              'mode': 'dibujo',
              'word': 'Pizza',
              'category': 'Comida',
              'accusedId': 'p2',
              'accusedRole': 'impostor',
              'outcome': 'caught',
              'maestroId': 'p1',
              'infiltradoId': 'p2',
              'eliminated': [],
              'impostorIds': ['p2'],
              'citizensWin': true,
              'escapeGuessed': false,
              'tieBreak': false,
              'tieBreakCandidates': [],
              'gains': {},
              'scores': {},
              'finalRound': false,
            }),
          )!,
        );
        expect(controller.result?.outcome, 'caught');
        expect(controller.result?.maestroId, 'p1');
        expect(controller.result?.infiltradoId, 'p2');

        client.emitMessage(
          parseServerMessage(
            jsonEncode({
              'type': 'card',
              'round': 2,
              'mode': 'dibujo',
              'role': 'citizen',
              'showsImpostorLabel': false,
              'category': 'Comida',
              'categoryId': 'comida',
              'word': 'Tacos',
            }),
          )!,
        );
        expect(controller.citizenQuestion, isNull);
        expect(controller.maestroId, isNull);
        expect(controller.questionDeadline, isNull);
        expect(controller.lap, isNull);
        expect(controller.lapTotal, isNull);
        expect(controller.strokes, isEmpty);
      },
    );

    test('card question is exposed for Preguntas', () async {
      await controller.connectToRoom('ABC234', 'Ana');
      client.simulateJoined();
      client.simulateLobby(players: const [ana, beto, carla], started: true);
      client.emitMessage(
        parseServerMessage(
          jsonEncode({
            'type': 'card',
            'round': 1,
            'mode': 'preguntas',
            'role': 'impostor',
            'showsImpostorLabel': false,
            'question': '¿Cuántas horas usás el celular?',
          }),
        )!,
      );
      expect(controller.card?.question, '¿Cuántas horas usás el celular?');
      expect(controller.card?.isImpostor, isTrue);
    });

    test('canStart uses mode minimums and ignores optional roles in Infiltrado', () async {
      await controller.connectToRoom('ABC234', 'Ana');
      client.simulateJoined();
      void emitLobby({
        required String mode,
        required int count,
        bool mrWhite = false,
      }) {
        final players = [
          for (var i = 0; i < count; i++)
            {'id': 'p${i + 1}', 'name': 'J${i + 1}', 'connected': true},
        ];
        client.emitMessage(
          parseServerMessage(
            jsonEncode({
              'type': 'lobby',
              'code': 'ABC234',
              'hostId': 'p1',
              'started': false,
              'players': players,
              'settings': {
                'mode': mode,
                'categories': mode == 'preguntas' ? <String>[] : ['comida'],
                'impostors': 1,
                'hint': true,
                'rounds': 5,
                'mrWhite': mrWhite,
                'bufon': false,
                'contrarreloj': false,
              },
            }),
          )!,
        );
      }

      emitLobby(mode: 'preguntas', count: 3);
      expect(controller.canStart, isTrue);
      emitLobby(mode: 'infiltrado', count: 3);
      expect(controller.canStart, isFalse);
      emitLobby(mode: 'infiltrado', count: 4, mrWhite: true);
      expect(controller.canStart, isTrue);
      emitLobby(mode: 'dibujo', count: 3);
      expect(controller.canStart, isFalse);
      emitLobby(mode: 'dibujo', count: 4);
      expect(controller.canStart, isTrue);
      emitLobby(mode: 'dibujo', count: 4, mrWhite: true);
      expect(controller.canStart, isFalse);
    });
  });
}

void emitPhaseMessage(FakeOnlineClient client, PhaseMessage message) {
  client.emitMessage(message);
}
