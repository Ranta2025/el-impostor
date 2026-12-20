import 'dart:async';

import 'package:impostor_app/online/online_api.dart';

class FakeOnlineClient implements OnlineClientBase {
  final StreamController<OnlineEvent> _events =
      StreamController<OnlineEvent>.broadcast(sync: true);

  OnlineConnectionStatus _status = OnlineConnectionStatus.idle;
  String? _token;
  String? _playerId;

  final List<ClientMessage> sent = [];
  final List<({String code, String name, String? token})> connects = [];
  int closeCalls = 0;

  @override
  Stream<OnlineEvent> get events => _events.stream;

  @override
  OnlineConnectionStatus get status => _status;

  @override
  String? get token => _token;

  @override
  String? get playerId => _playerId;

  @override
  void connect(String code, String name, {String? token}) {
    connects.add((code: code, name: name, token: token));
    _token = token;
    _status = OnlineConnectionStatus.connecting;
    emit(ConnectionEvent(status: OnlineConnectionStatus.connecting));
  }

  @override
  bool send(ClientMessage message) {
    sent.add(message);
    return _status == OnlineConnectionStatus.connected;
  }

  @override
  Future<void> close() async {
    closeCalls++;
    _status = OnlineConnectionStatus.closed;
    _token = null;
    _playerId = null;
    scheduleMicrotask(() {
      emit(ConnectionEvent(status: OnlineConnectionStatus.closed));
    });
  }

  void emit(OnlineEvent event) {
    if (!_events.isClosed) _events.add(event);
  }

  void emitMessage(ServerMessage message) => emit(ServerEvent(message));

  void simulateConnected({String? playerId, String? token}) {
    if (playerId != null) _playerId = playerId;
    if (token != null) _token = token;
    _status = OnlineConnectionStatus.connected;
    emit(ConnectionEvent(status: OnlineConnectionStatus.connected));
  }

  void simulateReconnecting({int attempt = 1, int delayMs = 1000}) {
    _status = OnlineConnectionStatus.reconnecting;
    emit(
      ConnectionEvent(
        status: OnlineConnectionStatus.reconnecting,
        attempt: attempt,
        delayMs: delayMs,
      ),
    );
  }

  void simulateClosed() {
    _status = OnlineConnectionStatus.closed;
    _token = null;
    _playerId = null;
    emit(ConnectionEvent(status: OnlineConnectionStatus.closed));
  }

  void simulateJoined({
    String code = 'ABC234',
    String playerId = 'p1',
    String name = 'Ana',
    String token = 'tok-p1',
    String? hostId,
    bool started = false,
  }) {
    _playerId = playerId;
    _token = token;
    emitMessage(
      JoinedMessage(
        code: code,
        playerId: playerId,
        token: token,
        you: OwnPlayer(id: playerId, name: name),
        hostId: hostId ?? playerId,
        started: started,
      ),
    );
  }

  void simulateLobby({
    String code = 'ABC234',
    String hostId = 'p1',
    bool started = false,
    List<PublicPlayer>? players,
    RoomSettings? settings,
  }) {
    emitMessage(
      LobbyMessage(
        code: code,
        hostId: hostId,
        started: started,
        players:
            players ??
            const [PublicPlayer(id: 'p1', name: 'Ana', connected: true)],
        settings: settings ?? defaultOnlineSettings(),
      ),
    );
  }

  Future<void> dispose() => _events.close();
}

RoomSettings defaultOnlineSettings({
  OnlineGameMode mode = OnlineGameMode.classic,
  List<String> categories = const ['comida', 'cine', 'futbol'],
  int impostors = 1,
  bool hint = true,
  int rounds = 5,
}) => RoomSettings(
  mode: mode,
  categories: categories,
  impostors: impostors,
  hint: hint,
  rounds: rounds,
);

class FakeOnlineApi extends OnlineApi {
  FakeOnlineApi({
    this.code = 'ABC234',
    this.categoriesList = const [
      CategoryInfo(id: 'comida', name: 'Comida', wordCount: 45),
      CategoryInfo(id: 'cine', name: 'Cine', wordCount: 38),
      CategoryInfo(id: 'futbol', name: 'Fútbol', wordCount: 32),
      CategoryInfo(id: 'animales', name: 'Animales', wordCount: 40),
    ],
    this.createError,
    this.categoriesError,
    this.infoError,
  }) : super(baseUrl: 'http://test.local');

  final String code;
  final List<CategoryInfo> categoriesList;
  final OnlineApiException? createError;
  final OnlineApiException? categoriesError;
  final OnlineApiException? infoError;

  int createCalls = 0;
  int categoryCalls = 0;

  @override
  Future<String> createRoom() async {
    createCalls++;
    if (createError != null) throw createError!;
    return code;
  }

  @override
  Future<RoomInfo> roomInfo(String code) async {
    if (infoError != null) throw infoError!;
    return const RoomInfo(exists: true, players: 1, started: false);
  }

  @override
  Future<List<CategoryInfo>> categories() async {
    categoryCalls++;
    if (categoriesError != null) throw categoriesError!;
    return categoriesList;
  }
}
