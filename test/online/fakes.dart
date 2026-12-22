import 'dart:async';

import 'package:impostor_app/online/online_api.dart';
import 'package:impostor_app/online/voice_rtc.dart';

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
    List<VoiceMember> voice = const [],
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
        voice: voice,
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
  bool mrWhite = false,
  bool bufon = false,
  bool contrarreloj = false,
}) => RoomSettings(
  mode: mode,
  categories: categories,
  impostors: impostors,
  hint: hint,
  rounds: rounds,
  mrWhite: mrWhite,
  bufon: bufon,
  contrarreloj: contrarreloj,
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

class FakeVoiceLocalStream implements VoiceLocalStream {
  bool disposed = false;
  bool muted = false;
  int muteCalls = 0;

  @override
  Future<void> setMuted(bool value) async {
    muted = value;
    muteCalls++;
  }

  @override
  Future<void> dispose() async {
    disposed = true;
  }
}

class FakeVoicePeerConnection implements VoicePeerConnection {
  FakeVoicePeerConnection({
    this.offerSdp = 'offer-sdp',
    this.answerSdp = 'answer-sdp',
  });

  final String offerSdp;
  final String answerSdp;
  final StreamController<VoicePeerState> _states =
      StreamController<VoicePeerState>.broadcast(sync: true);
  final List<(VoiceSignalKind, String)> remoteDescriptions = [];
  final List<VoiceLocalStream> attachedStreams = [];
  bool closed = false;
  int bytesTransferred = 0;
  int offerCalls = 0;
  int answerCalls = 0;
  int restartCalls = 0;

  @override
  Future<void> restartIce() async {
    restartCalls++;
  }

  @override
  Stream<VoicePeerState> get states => _states.stream;

  @override
  Future<void> attachLocalStream(VoiceLocalStream stream) async {
    attachedStreams.add(stream);
  }

  @override
  Future<String> createOffer() async {
    offerCalls++;
    await Future<void>.value();
    return offerSdp;
  }

  @override
  Future<String> createAnswer() async {
    answerCalls++;
    await Future<void>.value();
    return answerSdp;
  }

  @override
  Future<void> setRemoteDescription(VoiceSignalKind kind, String sdp) async {
    remoteDescriptions.add((kind, sdp));
  }

  @override
  Future<int> getBytesTransferred() async => bytesTransferred;

  @override
  Future<void> close() async {
    closed = true;
    await _states.close();
  }

  void emitState(VoicePeerState state) {
    if (!_states.isClosed) _states.add(state);
  }
}

class FakeVoiceRtcEngine implements VoiceRtcEngine {
  bool denyMic = false;
  int captureCalls = 0;
  final List<FakeVoicePeerConnection> peers = [];
  List<Map<String, dynamic>>? lastIceServers;
  FakeVoiceLocalStream? localStream;

  @override
  Future<VoiceLocalStream> captureMicrophone() async {
    captureCalls++;
    if (denyMic) throw Exception('mic denied');
    return localStream ??= FakeVoiceLocalStream();
  }

  @override
  Future<VoicePeerConnection> createPeerConnection({
    required List<Map<String, dynamic>> iceServers,
  }) async {
    lastIceServers = iceServers;
    final peer = FakeVoicePeerConnection();
    peers.add(peer);
    return peer;
  }
}
