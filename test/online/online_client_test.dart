import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/online/online_api.dart';

class _FakeHubServer {
  late final HttpServer server;
  final received = <List<Map<String, dynamic>>>[];
  final sockets = <WebSocket>[];
  final joins = <Map<String, dynamic>>[];
  int nextSocket = 0;
  int infoRequests = 0;

  /// Close code used instead of answering `join`.
  int? closeOnJoin;

  /// When true `GET /api/rooms/ABC234` answers 404.
  bool roomGone = false;

  /// How many pings get a pong before the socket goes silent.
  int pongs = 0;
  final pings = <String>[];

  String get baseUrl => 'http://127.0.0.1:${server.port}';

  Future<void> start() async {
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((request) async {
      final path = request.uri.path;
      if (request.method == 'POST' && path == '/api/rooms') {
        await _json(request.response, 201, {'code': 'ABC234'});
        return;
      }
      if (request.method == 'GET' && path == '/api/categories') {
        await _json(request.response, 200, [
          {'id': 'comida', 'name': 'Comida', 'wordCount': 45},
          {'id': 'cine', 'name': 'Cine', 'wordCount': 38},
        ]);
        return;
      }
      if (request.method == 'GET' && path == '/api/rooms/ABC234') {
        infoRequests++;
        if (roomGone) {
          await _json(request.response, 404, {
            'error': {'code': 'not_found', 'message': 'No existe esa sala'},
          });
          return;
        }
        await _json(request.response, 200, {
          'exists': true,
          'players': 1,
          'started': false,
        });
        return;
      }
      if (request.method == 'GET' && path == '/api/rooms/ZZZZZZ') {
        await _json(request.response, 404, {
          'error': {'code': 'not_found', 'message': 'No existe esa sala'},
        });
        return;
      }
      if (request.method == 'GET' &&
          path == '/api/rooms/ABC234/ws' &&
          WebSocketTransformer.isUpgradeRequest(request)) {
        final socket = await WebSocketTransformer.upgrade(request);
        sockets.add(socket);
        final list = <Map<String, dynamic>>[];
        received.add(list);
        final index = nextSocket++;
        socket.listen((raw) {
          final map = jsonDecode(raw as String) as Map<String, dynamic>;
          list.add(map);
          if (map['type'] == 'join') {
            joins.add(map);
            final closeCode = closeOnJoin;
            if (closeCode != null) {
              unawaited(socket.close(closeCode, 'bye'));
              return;
            }
            if (map['token'] == 'bad-token') {
              socket.add(
                jsonEncode({
                  'type': 'error',
                  'code': 'invalid_token',
                  'message': 'El token de reconexión no es válido',
                }),
              );
              return;
            }
            final token = (map['token'] as String?) ?? 'tok-ana';
            socket.add(
              jsonEncode({
                'type': 'joined',
                'code': 'ABC234',
                'playerId': 'p1',
                'token': token,
                'you': {'id': 'p1', 'name': map['name']},
                'hostId': 'p1',
                'started': false,
              }),
            );
            socket.add(
              jsonEncode({
                'type': 'chat',
                'playerId': 'p2',
                'name': 'Beto',
                'text': 'historial $index',
                'at': 100 + index,
              }),
            );
            socket.add(
              jsonEncode({
                'type': 'lobby',
                'code': 'ABC234',
                'hostId': 'p1',
                'started': false,
                'players': [
                  {'id': 'p1', 'name': map['name'], 'connected': true},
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
          } else if (map['type'] == 'ping') {
            pings.add(raw);
            if (pongs > 0) {
              pongs--;
              socket.add('{"type":"pong"}');
            }
          } else if (map['type'] == 'chat') {
            socket.add(
              jsonEncode({
                'type': 'chat',
                'playerId': 'p1',
                'name': 'Ana',
                'text': map['text'],
                'at': 999,
              }),
            );
          } else if (map['type'] == 'ready') {
            socket.add(
              jsonEncode({
                'type': 'ready',
                'round': 1,
                'playerId': 'p1',
                'readyIds': ['p1'],
                'total': 3,
              }),
            );
          } else if (map['type'] == 'leave') {
            socket.add(
              jsonEncode({
                'type': 'roomClosed',
                'reason': 'host_left',
                'message': 'El anfitrión cerró la sala.',
              }),
            );
            unawaited(socket.close(1000, 'room closed'));
          }
        });
        return;
      }
      await _json(request.response, 404, {
        'error': {'code': 'not_found', 'message': 'No existe esa ruta'},
      });
    });
  }

  Future<void> _json(HttpResponse response, int status, Object body) async {
    response.statusCode = status;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(body));
    await response.close();
  }

  Future<void> dropCurrentSocket() async {
    await sockets.last.close(4000, 'drop');
  }

  Future<void> stop() async {
    // A reconnect may still be landing while the sockets close.
    for (final socket in sockets.toList()) {
      await socket.close();
    }
    await server.close(force: true);
  }
}

Future<void> _waitFor(
  bool Function() condition, {
  Duration timeout = const Duration(seconds: 3),
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!condition()) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException('Condition not met in $timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// A room lookup cut in the middle of the TLS handshake (F4).
class _BrokenTlsApi extends OnlineApi {
  _BrokenTlsApi() : super(baseUrl: 'http://127.0.0.1:1');

  int lookups = 0;

  @override
  Future<RoomInfo> roomInfo(String code) async {
    lookups++;
    throw const HandshakeException('cut');
  }
}

void main() {
  test('a cut TLS handshake is reported as a network error (F4)', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((socket) => socket.destroy());
    addTearDown(server.close);
    await expectLater(
      OnlineApi(baseUrl: 'https://127.0.0.1:${server.port}').roomInfo('ABC234'),
      throwsA(
        isA<OnlineApiException>().having((e) => e.code, 'code', 'network'),
      ),
    );
  });

  test('keeps reconnecting after an unexpected lookup error (F4)', () async {
    final api = _BrokenTlsApi();
    final client = OnlineClient(
      api: api,
      reconnectBaseDelay: const Duration(milliseconds: 5),
      reconnectMaxDelay: const Duration(milliseconds: 10),
    );
    addTearDown(client.close);
    client.connect('ABC234', 'Ana');
    for (var i = 0; i < 100 && api.lookups < 3; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(api.lookups, greaterThanOrEqualTo(3));
  });

  setUpAll(() {
    // The Flutter test binding blocks real HTTP by default; this integration
    // test intentionally talks to a loopback dart:io server.
    HttpOverrides.global = null;
  });

  test('HTTP helpers talk to the server', () async {
    final hub = _FakeHubServer();
    await hub.start();
    addTearDown(hub.stop);
    final api = OnlineApi(baseUrl: hub.baseUrl);
    expect(await api.createRoom(), 'ABC234');
    final info = await api.roomInfo('ABC234');
    expect(info.exists, isTrue);
    expect(info.players, 1);
    expect(info.started, isFalse);
    final cats = await api.categories();
    expect(cats.map((c) => c.id), ['comida', 'cine']);
    expect(cats.first.wordCount, 45);
    await expectLater(
      api.roomInfo('ZZZZZZ'),
      throwsA(
        isA<OnlineApiException>()
            .having((e) => e.status, 'status', 404)
            .having((e) => e.code, 'code', 'not_found')
            .having((e) => e.message, 'message', 'No existe esa sala'),
      ),
    );
  });

  test('OnlineClient joins, types messages, reconnects with token and closes cleanly', () async {
    final hub = _FakeHubServer();
    await hub.start();
    addTearDown(hub.stop);
    final api = OnlineApi(baseUrl: hub.baseUrl);
    final client = OnlineClient(
      api: api,
      reconnectBaseDelay: const Duration(milliseconds: 20),
      reconnectMaxDelay: const Duration(milliseconds: 80),
    );
    addTearDown(client.close);

    final events = <OnlineEvent>[];
    final joined = Completer<JoinedMessage>();
    final lobby = Completer<LobbyMessage>();
    final chat = Completer<ChatBroadcastMessage>();
    final reconnecting = Completer<ConnectionEvent>();
    client.events.listen((event) {
      events.add(event);
      if (event is ServerEvent) {
        if (event.message case final JoinedMessage message) {
          if (!joined.isCompleted) joined.complete(message);
        } else if (event.message case final LobbyMessage message) {
          if (!lobby.isCompleted) lobby.complete(message);
        } else if (event.message case final ChatBroadcastMessage message
            when message.text == 'hola') {
          if (!chat.isCompleted) chat.complete(message);
        }
      } else if (event is ConnectionEvent &&
          event.status == OnlineConnectionStatus.reconnecting &&
          !reconnecting.isCompleted) {
        reconnecting.complete(event);
      }
    });

    client.connect('ABC234', 'Ana');
    final joinedMessage = await joined.future.timeout(
      const Duration(seconds: 3),
    );
    expect(joinedMessage.playerId, 'p1');
    expect(client.playerId, 'p1');
    expect(client.token, 'tok-ana');
    expect(client.status, OnlineConnectionStatus.connected);
    await lobby.future.timeout(const Duration(seconds: 3));
    expect(hub.joins.single['name'], 'Ana');
    expect(hub.joins.single.containsKey('token'), isFalse);

    expect(client.send(const ChatMessage(text: 'hola')), isTrue);
    final receivedChat = await chat.future.timeout(const Duration(seconds: 3));
    expect(receivedChat.name, 'Ana');
    expect(receivedChat.text, 'hola');
    expect(
      hub.received.first.any((m) => m['type'] == 'chat' && m['text'] == 'hola'),
      isTrue,
    );

    expect(client.send(const ReadyMessage()), isTrue);
    await _waitFor(() => hub.received.first.any((m) => m['type'] == 'ready'));

    // Server drops the socket: the client backs off, reconnects and resends
    // join with the stored token, restoring the same player.
    await hub.dropCurrentSocket();
    final reconnectEvent = await reconnecting.future.timeout(
      const Duration(seconds: 3),
    );
    expect(reconnectEvent.attempt, 1);
    expect(reconnectEvent.delayMs, 20);
    await _waitFor(() => hub.joins.length == 2);
    expect(hub.joins[1]['token'], 'tok-ana');
    await _waitFor(() => client.status == OnlineConnectionStatus.connected);
    expect(client.token, 'tok-ana');
    expect(client.playerId, 'p1');

    await client.close();
    expect(client.status, OnlineConnectionStatus.closed);
    expect(client.token, isNull);
    // Closing cleanly never schedules another reconnect.
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(hub.joins.length, 2);
  });

  test('roomClosed clears credentials and never reconnects', () async {
    final hub = _FakeHubServer();
    await hub.start();
    addTearDown(hub.stop);
    final client = OnlineClient(
      api: OnlineApi(baseUrl: hub.baseUrl),
      reconnectBaseDelay: const Duration(milliseconds: 20),
      reconnectMaxDelay: const Duration(milliseconds: 40),
    );
    addTearDown(client.close);
    final joined = Completer<JoinedMessage>();
    final closed = Completer<RoomClosedMessage>();
    final connectionClosed = Completer<ConnectionEvent>();
    client.events.listen((event) {
      if (event is ServerEvent) {
        if (event.message case final JoinedMessage message) {
          if (!joined.isCompleted) joined.complete(message);
        } else if (event.message case final RoomClosedMessage message) {
          if (!closed.isCompleted) closed.complete(message);
        }
      } else if (event is ConnectionEvent &&
          event.status == OnlineConnectionStatus.closed &&
          !connectionClosed.isCompleted) {
        connectionClosed.complete(event);
      }
    });
    client.connect('ABC234', 'Ana');
    await joined.future.timeout(const Duration(seconds: 3));
    expect(client.send(const LeaveMessage()), isTrue);
    final notice = await closed.future.timeout(const Duration(seconds: 3));
    expect(notice.reason, 'host_left');
    expect(notice.message, 'El anfitrión cerró la sala.');
    await connectionClosed.future.timeout(const Duration(seconds: 3));
    expect(client.status, OnlineConnectionStatus.closed);
    expect(client.token, isNull);
    expect(client.playerId, isNull);
    await Future<void>.delayed(const Duration(milliseconds: 120));
    expect(hub.joins.length, 1);
    expect(hub.sockets.length, 1);
  });

  test('invalid token surfaces as a typed server error', () async {
    final hub = _FakeHubServer();
    await hub.start();
    addTearDown(hub.stop);
    final client = OnlineClient(
      api: OnlineApi(baseUrl: hub.baseUrl),
      reconnectBaseDelay: const Duration(milliseconds: 20),
    );
    addTearDown(client.close);
    final error = Completer<ErrorMessage>();
    client.events.listen((event) {
      if (event is ServerEvent && event.message is ErrorMessage) {
        if (!error.isCompleted) error.complete(event.message as ErrorMessage);
      }
    });
    client.connect('ABC234', 'Ana', token: 'bad-token');
    final message = await error.future.timeout(const Duration(seconds: 3));
    expect(message.code, 'invalid_token');
    expect(message.message, 'El token de reconexión no es válido');
  });

  OnlineClient fastClient(
    _FakeHubServer hub, {
    Duration pingInterval = const Duration(seconds: 25),
    Duration pongTimeout = const Duration(seconds: 10),
  }) => OnlineClient(
    api: OnlineApi(baseUrl: hub.baseUrl),
    reconnectBaseDelay: const Duration(milliseconds: 20),
    reconnectMaxDelay: const Duration(milliseconds: 40),
    pingInterval: pingInterval,
    pongTimeout: pongTimeout,
  );

  Future<_FakeHubServer> startHub() async {
    final hub = _FakeHubServer();
    await hub.start();
    addTearDown(hub.stop);
    return hub;
  }

  test('join advertises the strokeDelta capability (F18)', () async {
    final hub = await startHub();
    final client = fastClient(hub);
    addTearDown(client.close);
    client.connect('ABC234', 'Ana');
    await _waitFor(() => hub.joins.length == 1);
    expect(hub.joins.single['caps'], ['strokeDelta']);
    await hub.dropCurrentSocket();
    await _waitFor(() => hub.joins.length == 2);
    expect(hub.joins[1]['caps'], ['strokeDelta']);
  });

  test('close code 4001 stops reconnecting (F4)', () async {
    final hub = await startHub();
    final client = fastClient(hub);
    addTearDown(client.close);
    client.connect('ABC234', 'Ana');
    await _waitFor(() => client.playerId == 'p1');
    await hub.sockets.last.close(4001, 'replaced');
    await _waitFor(() => client.status == OnlineConnectionStatus.replaced);
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(hub.joins.length, 1);
    expect(hub.infoRequests, 0);
  });

  test('a missing room found after the upgrade is fatal (F4)', () async {
    final hub = await startHub();
    hub
      ..closeOnJoin = 1000
      ..roomGone = true;
    final client = fastClient(hub);
    addTearDown(client.close);
    final errors = <ErrorMessage>[];
    client.events.listen((event) {
      if (event case ServerEvent(message: final ErrorMessage error)) {
        errors.add(error);
      }
    });
    client.connect('ABC234', 'Ana');
    await _waitFor(() => errors.isNotEmpty);
    expect(errors.single.code, 'not_found');
    expect(errors.single.message, 'No existe esa sala');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(hub.joins.length, 1);
    expect(client.status, OnlineConnectionStatus.closed);
  });

  test('close code 4404 after joined also checks the room (F4)', () async {
    final hub = await startHub();
    final client = fastClient(hub);
    addTearDown(client.close);
    client.connect('ABC234', 'Ana');
    await _waitFor(() => client.playerId == 'p1');
    hub.roomGone = true;
    await hub.sockets.last.close(4404, 'room not found');
    await _waitFor(() => client.status == OnlineConnectionStatus.closed);
    expect(hub.infoRequests, 1);
    expect(hub.joins.length, 1);
  });

  test(
    'a socket ending before joined keeps the backoff if the room exists',
    () async {
      final hub = await startHub();
      hub.closeOnJoin = 1000;
      final client = fastClient(hub);
      addTearDown(client.close);
      client.connect('ABC234', 'Ana');
      await _waitFor(() => hub.joins.length >= 2);
      expect(hub.infoRequests, greaterThanOrEqualTo(1));
    },
  );

  test('pings and reconnects when a pong stops arriving (F13)', () async {
    final hub = await startHub();
    hub.pongs = 1;
    final client = fastClient(
      hub,
      pingInterval: const Duration(milliseconds: 30),
      pongTimeout: const Duration(milliseconds: 60),
    );
    addTearDown(client.close);
    client.connect('ABC234', 'Ana');
    await _waitFor(() => hub.joins.length >= 2);
    expect(hub.pings.first, '{"type":"ping"}');
    // The new socket never saw a pong, so silence does not kill it.
    await Future<void>.delayed(const Duration(milliseconds: 200));
    expect(hub.joins.length, 2);
  });

  test('a server without pong support is never dropped (F13)', () async {
    final hub = await startHub();
    final client = fastClient(
      hub,
      pingInterval: const Duration(milliseconds: 20),
      pongTimeout: const Duration(milliseconds: 30),
    );
    addTearDown(client.close);
    client.connect('ABC234', 'Ana');
    await _waitFor(() => hub.pings.length >= 3);
    expect(hub.joins.length, 1);
  });

  test('close leaves no heartbeat timer behind (F13)', () async {
    final hub = await startHub();
    hub.pongs = 1;
    const pingInterval = Duration(milliseconds: 37);
    const pongTimeout = Duration(milliseconds: 4321);
    final timers = <Timer>[];
    final spec = ZoneSpecification(
      createTimer: (self, parent, zone, duration, callback) {
        final timer = parent.createTimer(zone, duration, callback);
        if (duration == pongTimeout) timers.add(timer);
        return timer;
      },
      createPeriodicTimer: (self, parent, zone, period, callback) {
        final timer = parent.createPeriodicTimer(zone, period, callback);
        if (period == pingInterval) timers.add(timer);
        return timer;
      },
    );
    await runZoned(() async {
      final client = fastClient(
        hub,
        pingInterval: pingInterval,
        pongTimeout: pongTimeout,
      );
      client.connect('ABC234', 'Ana');
      await _waitFor(() => hub.pings.length >= 2);
      await client.close();
    }, zoneSpecification: spec);
    expect(timers.length, greaterThanOrEqualTo(2));
    expect(timers.where((timer) => timer.isActive), isEmpty);
  });
}
