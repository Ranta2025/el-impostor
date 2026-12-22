import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/online/online_api.dart';

void main() {
  group('protocol (S41)', () {
    test('client messages serialize exactly like shared/protocol.ts', () {
      final messages = <ClientMessage>[
        const JoinMessage(name: 'Ana'),
        const JoinMessage(name: 'Ana', token: 'tok'),
        SettingsMessage(
          RoomSettings(
            mode: OnlineGameMode.chaos,
            categories: const ['comida', 'cine'],
            impostors: 2,
            hint: false,
            rounds: 7,
          ),
        ),
        const StartMessage(),
        const ReadyMessage(),
        const ClueMessage(text: 'Pizza'),
        const SkipMessage(),
        const VoteMessage(target: 'p2'),
        const CloseVoteMessage(),
        const GuessMessage(word: 'Pizza'),
        const NextRoundMessage(),
        const ChatMessage(text: 'hola'),
        const LeaveMessage(),
        const VoiceJoinMessage(),
        const VoiceLeaveMessage(),
        const VoiceMuteMessage(muted: true),
        const VoiceSignalMessage(
          to: 'p2',
          data: VoiceSignalData(kind: VoiceSignalKind.offer, sdp: 'v=0'),
        ),
      ];
      expect(
        [for (final m in messages) m.toJson()],
        [
          {'type': 'join', 'name': 'Ana'},
          {'type': 'join', 'name': 'Ana', 'token': 'tok'},
          {
            'type': 'settings',
            'mode': 'chaos',
            'categories': ['comida', 'cine'],
            'impostors': 2,
            'hint': false,
            'rounds': 7,
            'mrWhite': false,
            'bufon': false,
            'contrarreloj': false,
          },
          {'type': 'start'},
          {'type': 'ready'},
          {'type': 'clue', 'text': 'Pizza'},
          {'type': 'skip'},
          {'type': 'vote', 'target': 'p2'},
          {'type': 'closeVote'},
          {'type': 'guess', 'word': 'Pizza'},
          {'type': 'nextRound'},
          {'type': 'chat', 'text': 'hola'},
          {'type': 'leave'},
          {'type': 'voiceJoin'},
          {'type': 'voiceLeave'},
          {'type': 'voiceMute', 'muted': true},
          {
            'type': 'voiceSignal',
            'to': 'p2',
            'data': {'kind': 'offer', 'sdp': 'v=0'},
          },
        ],
      );
      expect(
        const ChatMessage(text: 'hola').encode(),
        '{"type":"chat","text":"hola"}',
      );
    });

    test('server messages parse every shared/protocol.ts variant', () {
      final frames = <String, ServerMessage Function()>{
        'joined': () => const JoinedMessage(
          code: 'ABC234',
          playerId: 'p1',
          token: 'tok',
          you: OwnPlayer(id: 'p1', name: 'Ana'),
          hostId: 'p1',
          started: false,
        ),
        'lobby': () => LobbyMessage(
          code: 'ABC234',
          hostId: 'p1',
          started: false,
          players: const [PublicPlayer(id: 'p1', name: 'Ana', connected: true)],
          settings: RoomSettings(
            mode: OnlineGameMode.classic,
            categories: const ['comida'],
            impostors: 1,
            hint: true,
            rounds: 5,
          ),
          voice: const [
            VoiceMember(playerId: 'p1', muted: false),
            VoiceMember(playerId: 'p2', muted: true),
          ],
        ),
        'card': () => const CardMessage(
          round: 1,
          mode: OnlineGameMode.incognito,
          role: OnlineRole.impostor,
          showsImpostorLabel: false,
          category: 'Comida',
          categoryId: 'comida',
          fakeWord: 'Empanada',
        ),
        'phase': () => const PhaseMessage(
          phase: OnlineRoomPhase.clue,
          round: 1,
          totalRounds: 5,
          speakerId: 'p2',
          order: ['p1', 'p2', 'p3'],
        ),
        'ready': () => const ReadyStateMessage(
          round: 1,
          playerId: 'p1',
          readyIds: ['p1'],
          total: 3,
        ),
        'clue': () => const ClueBroadcastMessage(
          round: 1,
          playerId: 'p1',
          name: 'Ana',
          text: 'Pizza',
        ),
        'vote': () => const VoteBroadcastMessage(
          round: 1,
          voterId: 'p1',
          votedIds: ['p1'],
          total: 3,
        ),
        'eliminated': () => const EliminatedMessage(
          round: 1,
          playerId: 'p2',
          name: 'Beto',
          role: OnlineRole.impostor,
          tieBreak: true,
          tieBreakCandidates: ['p2', 'p3'],
        ),
        'guessResult': () =>
            const GuessResultMessage(round: 1, playerId: 'p2', correct: false),
        'result': () => sampleResultMessage(),
        'final': () => const FinalMessage(
          podium: [FinalStanding(id: 'p1', name: 'Ana', score: 2, place: 1)],
          standings: [
            FinalStanding(id: 'p1', name: 'Ana', score: 2, place: 1),
            FinalStanding(id: 'p2', name: 'Beto', score: 0, place: 2),
          ],
        ),
        'chat': () => const ChatBroadcastMessage(
          playerId: 'p1',
          name: 'Ana',
          text: 'hola',
          at: 1234,
        ),
        'system': () => const SystemMessage(text: 'Beto entró', at: 1234),
        'roomClosed': () => const RoomClosedMessage(
          reason: 'host_left',
          message: 'El anfitrión cerró la sala.',
        ),
        'voiceSignal': () => const VoiceSignalBroadcastMessage(
          from: 'p2',
          data: VoiceSignalData(kind: VoiceSignalKind.answer, sdp: 'v=0'),
        ),
        'error': () => const ErrorMessage(
          code: 'name_taken',
          message: 'Ya hay alguien con ese nombre en la sala',
        ),
      };
      for (final entry in frames.entries) {
        final expected = entry.value();
        final json = _serverJson(expected);
        final parsed = parseServerMessage(jsonEncode(json));
        expect(parsed.runtimeType, expected.runtimeType, reason: entry.key);
        expect(_serverJson(parsed!), json, reason: entry.key);
      }
    });

    test('unknown server message types are ignored, invalid frames reject', () {
      expect(parseServerMessage('{"type":"bailar"}'), isNull);
      expect(parseServerMessage('{"type":"route"}'), isNull);
      expect(serverMessageFromJson(const {'type': 'futureMessage'}), isNull);
      expect(
        () => parseServerMessage('{"type":"lobby","voice":[]}'),
        throwsFormatException,
      );
      expect(() => parseServerMessage('{not json'), throwsFormatException);
      expect(() => parseServerMessage('{"type": 42}'), throwsFormatException);
      expect(
        () => parseServerMessage('{"type":"lobby"}'),
        throwsFormatException,
      );
      expect(
        () => parseServerMessage(
          '{"type":"voiceSignal","from":"p2","data":{"kind":"ice","sdp":""}}',
        ),
        throwsFormatException,
      );
    });

    test('lobby without voice field parses as an empty voice list', () {
      final parsed = parseServerMessage(
        jsonEncode({
          'type': 'lobby',
          'code': 'ABC234',
          'hostId': 'p1',
          'started': false,
          'players': [
            {'id': 'p1', 'name': 'Ana', 'connected': true},
          ],
          'settings': {
            'mode': 'classic',
            'categories': ['comida'],
            'impostors': 1,
            'hint': true,
            'rounds': 5,
          },
        }),
      );
      expect(parsed, isA<LobbyMessage>());
      expect((parsed as LobbyMessage).voice, isEmpty);
    });

    test('error mapping covers every server code with Spanish copy', () {
      const codes = [
        'not_implemented',
        'not_found',
        'invalid_body',
        'invalid_json',
        'invalid_message',
        'unknown_message',
        'join_required',
        'already_joined',
        'invalid_name',
        'name_taken',
        'full',
        'started',
        'invalid_token',
        'not_host',
        'invalid_settings',
        'not_enough_players',
        'wrong_phase',
        'not_your_turn',
        'invalid_clue',
        'invalid_target',
        'self_vote',
        'no_votes',
        'invalid_chat',
        'invalid_guess',
        'rate_limited',
        'voice_full',
        'invalid_voice',
      ];
      for (final code in codes) {
        final message = onlineErrorMessageEs(code);
        expect(message, isNot('Ocurrió un error inesperado'), reason: code);
        expect(message, isNot(code), reason: code);
      }
      expect(onlineErrorMessageEs('not_found'), 'No existe esa sala');
      expect(
        onlineErrorMessageEs('voice_full'),
        'La voz está llena (máximo 8).',
      );
      expect(onlineErrorMessageEs('id_rancio'), 'Ocurrió un error inesperado');
      expect(
        onlineErrorMessageEs('name_taken', 'Ese nombre ya está'),
        'Ese nombre ya está',
      );
      expect(
        onlineErrorMessageEs('name_taken', '   '),
        'Ya hay alguien con ese nombre en la sala',
      );
    });

    test('reconnect backoff doubles from 1 s and caps at 10 s', () {
      expect(
        [for (var i = 1; i <= 7; i++) onlineReconnectDelayMs(i)],
        [1000, 2000, 4000, 8000, 10000, 10000, 10000],
      );
      expect(onlineReconnectDelayMs(0), 1000);
    });

    test('impostor limit matches the offline and server rule', () {
      expect(maxOnlineImpostorsFor(3), 1);
      expect(maxOnlineImpostorsFor(4), 1);
      expect(maxOnlineImpostorsFor(5), 2);
      expect(maxOnlineImpostorsFor(6), 2);
      expect(maxOnlineImpostorsFor(7), 3);
      expect(maxOnlineImpostorsFor(20), 3);
    });
  });

  group('online batch 2 protocol (S50-S52)', () {
    test('new modes, phases, roles and invalid_stroke copy', () {
      for (final entry in {
        'preguntas': 'Preguntas',
        'infiltrado': 'Infiltrado',
        'dibujo': 'Dibujo',
      }.entries) {
        final mode = OnlineGameMode.fromWire(entry.key);
        expect(mode.wire, entry.key);
        expect(mode.label, entry.value);
      }
      for (final wire in [
        'maestro',
        'answer',
        'questionReveal',
        'questioning',
        'draw',
      ]) {
        expect(OnlineRoomPhase.fromWire(wire).wire, wire);
      }
      for (final wire in ['maestro', 'infiltrado', 'bystander']) {
        expect(OnlineRole.fromWire(wire).wire, wire);
      }
      expect(onlineErrorMessageEs('invalid_stroke'), 'El trazo no es válido');
    });

    test('client batch 2 messages serialize like shared/protocol.ts', () {
      final messages = <ClientMessage>[
        const NextAnswerMessage(),
        const DealCardsMessage(),
        const InfiltradoGuessedMessage(),
        const DrawStrokeMessage(
          points: [
            [0.0, 0.5],
            [1.0, 1.0],
          ],
        ),
      ];
      expect(
        [for (final m in messages) m.toJson()],
        [
          {'type': 'nextAnswer'},
          {'type': 'dealCards'},
          {'type': 'infiltradoGuessed'},
          {
            'type': 'drawStroke',
            'points': [
              [0.0, 0.5],
              [1.0, 1.0],
            ],
          },
        ],
      );
    });

    test('card parses question for Preguntas citizens and impostor', () {
      for (final role in ['citizen', 'impostor', 'bufon']) {
        final parsed = parseServerMessage(
          jsonEncode({
            'type': 'card',
            'round': 1,
            'mode': 'preguntas',
            'role': role,
            'showsImpostorLabel': false,
            'question': '¿Cuántas horas dormís?',
          }),
        );
        expect(parsed, isA<CardMessage>());
        final card = parsed as CardMessage;
        expect(card.question, '¿Cuántas horas dormís?');
        expect(card.mode, OnlineGameMode.preguntas);
        expect(card.role.wire, role);
        expect(card.showsImpostorLabel, isFalse);
      }
      final legacy = parseServerMessage(
        jsonEncode({
          'type': 'card',
          'round': 1,
          'mode': 'classic',
          'role': 'citizen',
          'showsImpostorLabel': false,
          'word': 'Pizza',
        }),
      ) as CardMessage;
      expect(legacy.question, isNull);
    });

    test('phase, vote and result parse batch 2 fields and DrawStroke', () {
      final strokesJson = [
        {
          'playerId': 'p2',
          'points': [
            [0.1, 0.2],
            [1, 1],
          ],
        },
      ];
      final draw = parseServerMessage(
        jsonEncode({
          'type': 'phase',
          'phase': 'draw',
          'round': 2,
          'totalRounds': 5,
          'speakerId': 'p2',
          'order': ['p1', 'p2', 'p3', 'p4'],
          'lap': 1,
          'lapTotal': 2,
          'strokes': strokesJson,
        }),
      ) as PhaseMessage;
      expect(draw.phase, OnlineRoomPhase.draw);
      expect(draw.speakerId, 'p2');
      expect(draw.lap, 1);
      expect(draw.lapTotal, 2);
      expect(draw.strokes, hasLength(1));
      expect(draw.strokes!.single.playerId, 'p2');
      expect(draw.strokes!.single.points, [
        [0.1, 0.2],
        [1.0, 1.0],
      ]);

      final questioning = parseServerMessage(
        jsonEncode({
          'type': 'phase',
          'phase': 'questioning',
          'round': 1,
          'totalRounds': 5,
          'order': ['p1', 'p2', 'p3', 'p4'],
          'category': 'Comida',
          'questionDeadline': 1760000000000,
        }),
      ) as PhaseMessage;
      expect(questioning.phase, OnlineRoomPhase.questioning);
      expect(questioning.category, 'Comida');
      expect(questioning.questionDeadline, 1760000000000);

      final reveal = parseServerMessage(
        jsonEncode({
          'type': 'phase',
          'phase': 'questionReveal',
          'round': 1,
          'totalRounds': 5,
          'order': ['p1', 'p2', 'p3'],
          'citizenQuestion': '¿Qué comés?',
          'maestroId': 'p2',
        }),
      ) as PhaseMessage;
      expect(reveal.phase, OnlineRoomPhase.questionReveal);
      expect(reveal.citizenQuestion, '¿Qué comés?');
      expect(reveal.maestroId, 'p2');

      final vote = parseServerMessage(
        jsonEncode({
          'type': 'vote',
          'round': 1,
          'voterId': 'p1',
          'votedIds': ['p1'],
          'total': 4,
          'strokes': strokesJson,
        }),
      ) as VoteBroadcastMessage;
      expect(vote.strokes, hasLength(1));
      expect(vote.strokes!.single.playerId, 'p2');

      final result = parseServerMessage(
        jsonEncode({
          'type': 'result',
          'round': 1,
          'totalRounds': 5,
          'mode': 'infiltrado',
          'word': 'Pizza',
          'citizenQuestion': '¿Qué comés?',
          'strokes': strokesJson,
          'outcome': 'timeout',
          'maestroId': 'p1',
          'infiltradoId': 'p2',
          'category': 'Comida',
          'accusedId': '',
          'accusedRole': 'none',
          'eliminated': [],
          'impostorIds': [],
          'citizensWin': false,
          'escapeGuessed': false,
          'tieBreak': false,
          'tieBreakCandidates': [],
          'gains': {},
          'scores': {'p1': 0, 'p2': 0},
          'finalRound': false,
        }),
      ) as ResultMessage;
      expect(result.accusedRole, isNull);
      expect(result.accusedId, '');
      expect(result.outcome, 'timeout');
      expect(result.maestroId, 'p1');
      expect(result.infiltradoId, 'p2');
      expect(result.citizenQuestion, '¿Qué comés?');
      expect(result.strokes, hasLength(1));
      expect(result.strokes!.single.points.last, [1.0, 1.0]);

      final legacy = parseServerMessage(
        jsonEncode({
          'type': 'result',
          'round': 1,
          'totalRounds': 5,
          'mode': 'classic',
          'word': 'Pizza',
          'category': 'Comida',
          'accusedId': 'p2',
          'accusedRole': 'impostor',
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
      ) as ResultMessage;
      expect(legacy.accusedRole, OnlineRole.impostor);
      expect(legacy.citizenQuestion, isNull);
      expect(legacy.strokes, isNull);
      expect(legacy.outcome, isNull);
      expect(legacy.maestroId, isNull);
      expect(legacy.infiltradoId, isNull);
    });

    test('unknown server messages are still ignored and bad strokes reject', () {
      expect(serverMessageFromJson(const {'type': 'drawStroke'}), isNull);
      expect(
        () => parseServerMessage(
          jsonEncode({
            'type': 'phase',
            'phase': 'draw',
            'round': 1,
            'totalRounds': 5,
            'strokes': [
              {
                'playerId': 'p1',
                'points': [
                  [0.2],
                ],
              },
            ],
          }),
        ),
        throwsFormatException,
      );
      expect(
        () => parseServerMessage(
          jsonEncode({
            'type': 'result',
            'round': 1,
            'totalRounds': 5,
            'mode': 'infiltrado',
            'word': 'Pizza',
            'category': 'Comida',
            'accusedId': '',
            'accusedRole': 'none',
            'eliminated': [],
            'impostorIds': [],
            'citizensWin': false,
            'escapeGuessed': false,
            'outcome': 'invented',
            'tieBreak': false,
            'tieBreakCandidates': [],
            'gains': {},
            'scores': {},
            'finalRound': false,
          }),
        ),
        throwsFormatException,
      );
    });
  });

  group('online batch 1 protocol (S46-S49)', () {
    test('new modes and roles parse from the wire', () {
      for (final entry in {
        'dosPalabras': 'Dos palabras',
        'camaleon': 'Camaleón',
      }.entries) {
        final mode = OnlineGameMode.fromWire(entry.key);
        expect(mode.wire, entry.key);
        expect(mode.label, entry.value);
      }
      for (final wire in ['mrWhite', 'bufon']) {
        final role = OnlineRole.fromWire(wire);
        expect(role.wire, wire);
      }
      expect(OnlineGameMode.fromWire('classic'), OnlineGameMode.classic);
      expect(OnlineRole.fromWire('citizen'), OnlineRole.citizen);
    });

    test('room settings parse missing role/timer flags as false and serialize them', () {
      final legacy = RoomSettings.fromJson({
        'mode': 'classic',
        'categories': ['comida'],
        'impostors': 1,
        'hint': true,
        'rounds': 5,
      });
      final legacyJson = legacy.toJson();
      expect(legacyJson['mrWhite'], isFalse);
      expect(legacyJson['bufon'], isFalse);
      expect(legacyJson['contrarreloj'], isFalse);

      final parsed = RoomSettings.fromJson({
        'mode': 'camaleon',
        'categories': ['comida'],
        'impostors': 1,
        'hint': false,
        'rounds': 3,
        'mrWhite': true,
        'bufon': true,
        'contrarreloj': true,
      });
      final json = parsed.toJson();
      expect(json['mode'], 'camaleon');
      expect(json['mrWhite'], isTrue);
      expect(json['bufon'], isTrue);
      expect(json['contrarreloj'], isTrue);
      expect(parsed.mrWhite, isTrue);
      expect(parsed.bufon, isTrue);
      expect(parsed.contrarreloj, isTrue);
      expect(SettingsMessage(parsed).toJson()['bufon'], isTrue);
      expect(parsed.copyWith(mrWhite: false).toJson()['mrWhite'], isFalse);
    });

    test(
      'card parses second word, grid and optional category for Mr. White',
      () {
        final two = parseServerMessage(
          jsonEncode({
            'type': 'card',
            'round': 1,
            'mode': 'dosPalabras',
            'role': 'citizen',
            'showsImpostorLabel': false,
            'category': 'Comida',
            'categoryId': 'comida',
            'word': 'Pizza',
            'secondWord': 'Tacos',
          }),
        );
        expect(two, isA<CardMessage>());
        final twoCard = two as CardMessage;
        expect(twoCard.word, 'Pizza');
        expect(twoCard.secondWord, 'Tacos');
        expect(twoCard.grid, isNull);

        final grid = List.generate(15, (i) => 'Palabra $i')..add('Pizza');
        final mr = parseServerMessage(
          jsonEncode({
            'type': 'card',
            'round': 2,
            'mode': 'camaleon',
            'role': 'mrWhite',
            'showsImpostorLabel': true,
            'grid': grid,
          }),
        );
        expect(mr, isA<CardMessage>());
        final mrCard = mr as CardMessage;
        expect(mrCard.role, OnlineRole.fromWire('mrWhite'));
        expect(mrCard.category, isNull);
        expect(mrCard.categoryId, isNull);
        expect(mrCard.word, isNull);
        expect(mrCard.grid, grid);
      },
    );

    test(
      'phase and vote broadcasts carry deadline and camaleon grid/category',
      () {
        final grid = List.generate(16, (i) => 'Palabra $i');
        final phase = parseServerMessage(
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
        );
        expect(phase, isA<PhaseMessage>());
        final phaseMessage = phase as PhaseMessage;
        expect(phaseMessage.voteDeadline, 1760000000000);
        expect(phaseMessage.grid, grid);
        expect(phaseMessage.category, 'Comida');

        final vote = parseServerMessage(
          jsonEncode({
            'type': 'vote',
            'round': 1,
            'voterId': 'p1',
            'votedIds': ['p1'],
            'total': 3,
            'voteDeadline': 1760000005000,
            'grid': grid,
          }),
        );
        expect(vote, isA<VoteBroadcastMessage>());
        final voteMessage = vote as VoteBroadcastMessage;
        expect(voteMessage.voteDeadline, 1760000005000);
        expect(voteMessage.grid, grid);

        final legacy = parseServerMessage(
          jsonEncode({
            'type': 'phase',
            'phase': 'clue',
            'round': 1,
            'totalRounds': 5,
          }),
        );
        final legacyPhase = legacy as PhaseMessage;
        expect(legacyPhase.voteDeadline, isNull);
        expect(legacyPhase.grid, isNull);
        expect(legacyPhase.category, isNull);
      },
    );

    test(
      'result parses optional batch 1 fields and defaults them when absent',
      () {
        final grid = List.generate(16, (i) => 'Palabra $i');
        final parsed = parseServerMessage(
          jsonEncode({
            'type': 'result',
            'round': 1,
            'totalRounds': 5,
            'mode': 'dosPalabras',
            'word': 'Pizza',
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
        );
        expect(parsed, isA<ResultMessage>());
        final result = parsed as ResultMessage;
        expect(result.word, 'Pizza');
        expect(result.secondWord, 'Tacos');
        expect(result.grid, grid);
        expect(result.timedOut, isFalse);
        expect(result.mrWhiteWon, isTrue);
        expect(result.bufonWon, isFalse);
        final roles = result.roles;
        expect(roles['p1'], OnlineRole.fromWire('mrWhite'));
        expect(roles['p2'], OnlineRole.fromWire('bufon'));
        expect(roles['p3'], OnlineRole.impostor);

        final legacy = parseServerMessage(
          jsonEncode({
            'type': 'result',
            'round': 1,
            'totalRounds': 5,
            'mode': 'classic',
            'word': 'Pizza',
            'category': 'Comida',
            'accusedId': '',
            'accusedRole': 'citizen',
            'eliminated': [],
            'impostorIds': [],
            'citizensWin': false,
            'escapeGuessed': false,
            'tieBreak': false,
            'tieBreakCandidates': [],
            'gains': {},
            'scores': {},
            'finalRound': false,
          }),
        );
        final legacyResult = legacy as ResultMessage;
        expect(legacyResult.secondWord, isNull);
        expect(legacyResult.grid, isNull);
        expect(legacyResult.timedOut, isFalse);
        expect(legacyResult.mrWhiteWon, isFalse);
        expect(legacyResult.bufonWon, isFalse);
        expect(legacyResult.roles, isEmpty);
      },
    );

    test('maxOnlineImpostorsFor accounts for Mr. White seat', () {
      expect(maxOnlineImpostorsFor(5, mrWhite: true), 1);
      expect(maxOnlineImpostorsFor(6, mrWhite: true), 1);
      expect(maxOnlineImpostorsFor(7, mrWhite: true), 2);
      expect(maxOnlineImpostorsFor(9, mrWhite: true), 3);
      expect(maxOnlineImpostorsFor(20, mrWhite: true), 3);
      expect(maxOnlineImpostorsFor(7), 3);
    });
  });
}

ResultMessage sampleResultMessage() => const ResultMessage(
  round: 1,
  totalRounds: 5,
  mode: OnlineGameMode.classic,
  word: 'Pizza',
  category: 'Comida',
  accusedId: 'p2',
  accusedRole: OnlineRole.impostor,
  eliminated: [
    ResultEliminated(id: 'p2', name: 'Beto', role: OnlineRole.impostor),
  ],
  impostorIds: ['p2'],
  citizensWin: true,
  escapeGuessed: false,
  tieBreak: false,
  tieBreakCandidates: [],
  gains: {'p1': 1, 'p3': 1},
  scores: {'p1': 1, 'p2': 0, 'p3': 1},
  finalRound: false,
);

Map<String, dynamic> _serverJson(ServerMessage message) => switch (message) {
  PongMessage() => {'type': 'pong'},
  JoinedMessage() => {
    'type': 'joined',
    'code': message.code,
    'playerId': message.playerId,
    'token': message.token,
    'you': {'id': message.you.id, 'name': message.you.name},
    'hostId': message.hostId,
    'started': message.started,
  },
  LobbyMessage() => {
    'type': 'lobby',
    'code': message.code,
    'hostId': message.hostId,
    'started': message.started,
    'players': [
      for (final p in message.players)
        {'id': p.id, 'name': p.name, 'connected': p.connected},
    ],
    'settings': message.settings.toJson(),
    'voice': [
      for (final member in message.voice)
        {'playerId': member.playerId, 'muted': member.muted},
    ],
  },
  CardMessage() => {
    'type': 'card',
    'round': message.round,
    'mode': message.mode.wire,
    'role': message.role.wire,
    'showsImpostorLabel': message.showsImpostorLabel,
    'category': message.category,
    'categoryId': message.categoryId,
    if (message.word != null) 'word': message.word,
    if (message.secondWord != null) 'secondWord': message.secondWord,
    if (message.hint != null) 'hint': message.hint,
    if (message.fakeWord != null) 'fakeWord': message.fakeWord,
    if (message.grid != null) 'grid': message.grid,
    if (message.question != null) 'question': message.question,
  },
  PhaseMessage() => {
    'type': 'phase',
    'phase': message.phase.wire,
    'round': message.round,
    'totalRounds': message.totalRounds,
    if (message.speakerId != null) 'speakerId': message.speakerId,
    if (message.order != null) 'order': message.order,
    if (message.readyIds != null) 'readyIds': message.readyIds,
    if (message.votedIds != null) 'votedIds': message.votedIds,
    if (message.targetId != null) 'targetId': message.targetId,
    if (message.citizenQuestion != null)
      'citizenQuestion': message.citizenQuestion,
    if (message.maestroId != null) 'maestroId': message.maestroId,
    if (message.questionDeadline != null)
      'questionDeadline': message.questionDeadline,
    if (message.lap != null) 'lap': message.lap,
    if (message.lapTotal != null) 'lapTotal': message.lapTotal,
    if (message.strokes != null)
      'strokes': [
        for (final stroke in message.strokes!)
          {
            'playerId': stroke.playerId,
            'points': [
              for (final point in stroke.points) [point[0], point[1]],
            ],
          },
      ],
  },
  ReadyStateMessage() => {
    'type': 'ready',
    'round': message.round,
    'playerId': message.playerId,
    'readyIds': message.readyIds,
    'total': message.total,
  },
  ClueBroadcastMessage() => {
    'type': 'clue',
    'round': message.round,
    'playerId': message.playerId,
    'name': message.name,
    'text': message.text,
  },
  VoteBroadcastMessage() => {
    'type': 'vote',
    'round': message.round,
    'voterId': message.voterId,
    'votedIds': message.votedIds,
    'total': message.total,
    if (message.strokes != null)
      'strokes': [
        for (final stroke in message.strokes!)
          {
            'playerId': stroke.playerId,
            'points': [
              for (final point in stroke.points) [point[0], point[1]],
            ],
          },
      ],
  },
  EliminatedMessage() => {
    'type': 'eliminated',
    'round': message.round,
    'playerId': message.playerId,
    'name': message.name,
    'role': message.role.wire,
    'tieBreak': message.tieBreak,
    'tieBreakCandidates': message.tieBreakCandidates,
  },
  GuessResultMessage() => {
    'type': 'guessResult',
    'round': message.round,
    'playerId': message.playerId,
    'correct': message.correct,
  },
  ResultMessage() => {
    'type': 'result',
    'round': message.round,
    'totalRounds': message.totalRounds,
    'mode': message.mode.wire,
    'word': message.word,
    'category': message.category,
    'accusedId': message.accusedId,
    'accusedRole': message.accusedRole?.wire ?? 'none',
    'eliminated': [
      for (final e in message.eliminated)
        {'id': e.id, 'name': e.name, 'role': e.role.wire},
    ],
    'impostorIds': message.impostorIds,
    'citizensWin': message.citizensWin,
    'escapeGuessed': message.escapeGuessed,
    if (message.citizenQuestion != null)
      'citizenQuestion': message.citizenQuestion,
    if (message.strokes != null)
      'strokes': [
        for (final stroke in message.strokes!)
          {
            'playerId': stroke.playerId,
            'points': [
              for (final point in stroke.points) [point[0], point[1]],
            ],
          },
      ],
    if (message.outcome != null) 'outcome': message.outcome,
    if (message.maestroId != null) 'maestroId': message.maestroId,
    if (message.infiltradoId != null) 'infiltradoId': message.infiltradoId,
    'tieBreak': message.tieBreak,
    'tieBreakCandidates': message.tieBreakCandidates,
    'gains': message.gains,
    'scores': message.scores,
    'finalRound': message.finalRound,
  },
  FinalMessage() => {
    'type': 'final',
    'podium': [
      for (final row in message.podium)
        {
          'id': row.id,
          'name': row.name,
          'score': row.score,
          'place': row.place,
        },
    ],
    'standings': [
      for (final row in message.standings)
        {
          'id': row.id,
          'name': row.name,
          'score': row.score,
          'place': row.place,
        },
    ],
  },
  ChatBroadcastMessage() => {
    'type': 'chat',
    'playerId': message.playerId,
    'name': message.name,
    'text': message.text,
    'at': message.at,
  },
  SystemMessage() => {'type': 'system', 'text': message.text, 'at': message.at},
  RoomClosedMessage() => {
    'type': 'roomClosed',
    'reason': message.reason,
    'message': message.message,
  },
  VoiceSignalBroadcastMessage() => {
    'type': 'voiceSignal',
    'from': message.from,
    'data': message.data.toJson(),
  },
  ErrorMessage() => {
    'type': 'error',
    'code': message.code,
    'message': message.message,
  },
};
