import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'flutter_voice_rtc.dart';
import 'online_api.dart';
import 'voice_controller.dart';
import 'voice_rtc.dart';

class StoredSession {
  const StoredSession({
    required this.code,
    required this.playerId,
    required this.token,
    required this.name,
  });

  final String code;
  final String playerId;
  final String token;
  final String name;

  Map<String, dynamic> toJson() => {
    'code': code,
    'playerId': playerId,
    'token': token,
    'name': name,
  };

  static StoredSession? fromJson(Object? decoded) {
    if (decoded is! Map) return null;
    final code = decoded['code'];
    final playerId = decoded['playerId'];
    final token = decoded['token'];
    final name = decoded['name'];
    if (code is! String ||
        !onlineRoomCodePattern.hasMatch(code) ||
        playerId is! String ||
        playerId.isEmpty ||
        token is! String ||
        token.isEmpty ||
        name is! String ||
        name.isEmpty) {
      return null;
    }
    return StoredSession(
      code: code,
      playerId: playerId,
      token: token,
      name: name,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is StoredSession &&
      other.code == code &&
      other.playerId == playerId &&
      other.token == token &&
      other.name == name;

  @override
  int get hashCode => Object.hash(code, playerId, token, name);
}

/// SharedPreferences-backed online session and remembered player name (S41).
/// Uses its own keys so AppPrefs keys and tests stay untouched.
class OnlineSessionStore {
  const OnlineSessionStore();

  static const String nameKey = 'online_player_name';
  static const String sessionKey = 'online_session_v1';

  Future<String> loadName() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(nameKey);
    if (raw == null) return '';
    final trimmed = raw.trim();
    return trimmed.length > maxOnlineNameLength
        ? trimmed.substring(0, maxOnlineNameLength)
        : trimmed;
  }

  Future<void> saveName(String name) async {
    final prefs = await SharedPreferences.getInstance();
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      await prefs.remove(nameKey);
    } else {
      await prefs.setString(nameKey, trimmed);
    }
  }

  Future<StoredSession?> loadSession() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(sessionKey);
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      final session = StoredSession.fromJson(decoded);
      if (session != null) return session;
    } on FormatException {
      // Fall through to clearing corrupt storage.
    }
    await prefs.remove(sessionKey);
    return null;
  }

  Future<void> saveSession(StoredSession session) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(sessionKey, jsonEncode(session.toJson()));
  }

  Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(sessionKey);
  }
}

class LobbyState {
  const LobbyState({
    required this.code,
    required this.hostId,
    required this.players,
    required this.settings,
    required this.isHost,
    required this.canStart,
    required this.isFull,
    required this.started,
  });

  final String code;
  final String? hostId;
  final List<PublicPlayer> players;
  final RoomSettings? settings;
  final bool isHost;
  final bool canStart;
  final bool isFull;
  final bool started;
}

class VoteProgress {
  const VoteProgress({
    required this.round,
    required this.votedIds,
    required this.votedCount,
    required this.total,
    required this.complete,
  });

  final int round;
  final List<String> votedIds;
  final int votedCount;
  final int total;
  final bool complete;
}

class LastChanceState {
  const LastChanceState({
    required this.active,
    required this.playerId,
    required this.name,
    required this.role,
    required this.isMyGuess,
    required this.guessResult,
  });

  final bool active;
  final String playerId;
  final String name;
  final OnlineRole role;
  final bool isMyGuess;
  final GuessResultMessage? guessResult;
}

class OnlineController extends ChangeNotifier {
  OnlineController({
    OnlineClientBase? client,
    OnlineApi api = const OnlineApi(),
    OnlineSessionStore? store,
    VoiceRtcEngine? voiceRtc,
  }) : _api = api,
       _client = client ?? OnlineClient(api: api),
       _store = store ?? const OnlineSessionStore() {
    _voice = VoiceController(
      engine: voiceRtc ?? FlutterVoiceRtcEngine(),
      send: (message) => _client.send(message),
      playerName: playerName,
    );
    _voice.addListener(_onVoiceChanged);
    _subscription = _client.events.listen(_onEvent);
  }

  final OnlineClientBase _client;
  final OnlineApi _api;
  final OnlineSessionStore _store;
  late final VoiceController _voice;
  late final StreamSubscription<OnlineEvent> _subscription;
  Future<void>? _initFuture;
  bool _disposed = false;

  String _name = '';
  StoredSession? _savedSession;
  bool _busy = false;
  OnlineConnectionStatus _connection = OnlineConnectionStatus.idle;
  int _reconnectAttempt = 0;
  int? _reconnectDelayMs;

  String? _code;
  String? _playerId;
  String? _ownName;
  String? _hostId;
  bool _started = false;
  List<PublicPlayer> _players = const [];
  RoomSettings? _settings;
  OnlineRoomPhase _phase = OnlineRoomPhase.lobby;
  int _round = 0;
  int _totalRounds = 0;
  String? _speakerId;
  List<String> _order = const [];
  List<String> _readyIds = const [];
  int _readyTotal = 0;
  List<String> _votedIds = const [];
  int _votesTotal = 0;
  String? _targetId;
  int? _voteDeadline;
  int? _questionDeadline;
  List<String>? _grid;
  String? _category;
  String? _citizenQuestion;
  String? _maestroId;
  int? _lap;
  int? _lapTotal;
  List<DrawStroke> _strokes = const [];
  CardMessage? _card;
  int _clockOffsetMs = 0;
  List<ClueBroadcastMessage> _clues = const [];
  EliminatedMessage? _elimination;
  GuessResultMessage? _guessResult;
  ResultMessage? _result;
  FinalMessage? _final;
  List<ChatEntry> _chat = const [];
  int _unreadChat = 0;
  bool _chatOpen = false;
  bool _replayingHistory = false;
  OnlineError? _error;
  List<CategoryInfo>? _categories;
  bool _loadingCategories = false;
  String? _categoriesError;

  String get name => _name;
  StoredSession? get savedSession => _savedSession;
  bool get busy => _busy;
  OnlineConnectionStatus get connection => _connection;
  int get reconnectAttempt => _reconnectAttempt;
  int? get reconnectDelayMs => _reconnectDelayMs;

  String? get code => _code;
  String? get playerId => _playerId;
  String? get ownName => _ownName;
  String? get hostId => _hostId;
  bool get started => _started;
  List<PublicPlayer> get players => _players;
  RoomSettings? get settings => _settings;
  OnlineRoomPhase get phase => _phase;
  int get round => _round;
  int get totalRounds => _totalRounds;
  String? get speakerId => _speakerId;
  List<String> get order => _order;
  List<String> get readyIds => _readyIds;
  int get readyCount => _readyIds.length;
  int get readyTotal => _readyTotal > 0
      ? _readyTotal
      : (_order.isNotEmpty ? _order.length : _players.length);
  List<String> get votedIds => _votedIds;
  int get votesTotal => _votesTotal > 0
      ? _votesTotal
      : (_order.isNotEmpty ? _order.length : _players.length);
  String? get targetId => _targetId;
  int? get voteDeadline => _voteDeadline;
  int? get questionDeadline => _questionDeadline;

  /// Current time on the server clock; compare deadlines with this (F11).
  int serverNowMs() => DateTime.now().millisecondsSinceEpoch + _clockOffsetMs;

  void _syncClock(int? serverNow) {
    _clockOffsetMs = serverNow == null
        ? 0
        : serverNow - DateTime.now().millisecondsSinceEpoch;
  }

  List<String>? get grid => _grid;
  String? get category => _category;
  String? get citizenQuestion => _citizenQuestion;
  String? get maestroId => _maestroId;
  int? get lap => _lap;
  int? get lapTotal => _lapTotal;
  List<DrawStroke> get strokes => _strokes;
  CardMessage? get card => _card;
  List<ClueBroadcastMessage> get clues => _clues;
  EliminatedMessage? get elimination => _elimination;
  GuessResultMessage? get guessResult => _guessResult;
  ResultMessage? get result => _result;
  FinalMessage? get finalMessage => _final;
  List<ChatEntry> get chat => _chat;
  int get unreadChat => _unreadChat;
  bool get chatOpen => _chatOpen;
  OnlineError? get error => _error;
  List<CategoryInfo>? get categories => _categories;
  bool get loadingCategories => _loadingCategories;
  String? get categoriesError => _categoriesError;
  VoiceController get voice => _voice;

  bool get isHost => _playerId != null && _hostId == _playerId;
  bool get isReady => _playerId != null && _readyIds.contains(_playerId);
  bool get hasVoted => _playerId != null && _votedIds.contains(_playerId);
  bool get isMyTurn =>
      (_phase == OnlineRoomPhase.clue ||
          _phase == OnlineRoomPhase.draw ||
          _phase == OnlineRoomPhase.answer) &&
      _speakerId != null &&
      _speakerId == _playerId;
  bool get isDrawer =>
      _phase == OnlineRoomPhase.draw &&
      _speakerId != null &&
      _speakerId == _playerId;
  bool get canStart {
    if (_started || !isHost) return false;
    final current = _settings;
    final mode = current?.mode;
    final minPlayers = mode == null
        ? minOnlinePlayers
        : minOnlinePlayersForMode(mode);
    if (_players.length < minPlayers) return false;
    if (current != null && mode != OnlineGameMode.infiltrado) {
      if (current.mrWhite && _players.length < onlineMinRolePlayers) {
        return false;
      }
      if (current.bufon && _players.length < onlineMinRolePlayers) {
        return false;
      }
    }
    return true;
  }

  bool get canCloseVote =>
      isHost && _phase == OnlineRoomPhase.vote && _votedIds.isNotEmpty;
  bool get canNextRound =>
      isHost && _phase == OnlineRoomPhase.result && _result != null;

  String? get speakerName =>
      _speakerId == null ? null : playerName(_speakerId!);

  String playerName(String id) {
    for (final player in _players) {
      if (player.id == id) return player.name;
    }
    if (id == _playerId && _ownName != null) return _ownName!;
    return id;
  }

  List<PublicPlayer> get activePlayers {
    if (_order.isEmpty) return _players;
    final result = <PublicPlayer>[];
    for (final id in _order) {
      for (final player in _players) {
        if (player.id == id) {
          result.add(player);
          break;
        }
      }
    }
    return result;
  }

  LobbyState get lobby => LobbyState(
    code: _code ?? '',
    hostId: _hostId,
    players: _players,
    settings: _settings,
    isHost: isHost,
    canStart: canStart,
    isFull: _players.length >= maxOnlinePlayers,
    started: _started,
  );

  VoteProgress get votes => VoteProgress(
    round: _round,
    votedIds: _votedIds,
    votedCount: _votedIds.length,
    total: votesTotal,
    complete: votesTotal > 0 && _votedIds.length >= votesTotal,
  );

  LastChanceState? get lastChance {
    final eliminated = _elimination;
    if (eliminated == null) return null;
    return LastChanceState(
      active: _phase == OnlineRoomPhase.lastChance,
      playerId: eliminated.playerId,
      name: eliminated.name,
      role: eliminated.role,
      isMyGuess:
          _phase == OnlineRoomPhase.lastChance &&
          _playerId == eliminated.playerId,
      guessResult: _guessResult,
    );
  }

  Future<void> initialize() => _initFuture ??= _loadInitial();

  Future<void> _loadInitial() async {
    final savedName = await _store.loadName();
    final session = await _store.loadSession();
    _savedSession = session;
    if (savedName.isNotEmpty) {
      _name = savedName;
    } else if (session != null) {
      _name = session.name;
    }
    _notify();
  }

  Future<void> setName(String value) async {
    _name = value;
    _notify();
    await _store.saveName(value);
  }

  Future<void> createAndJoin() async {
    if (_busy) return;
    final cleanName = _name.trim();
    if (cleanName.isEmpty || cleanName.length > maxOnlineNameLength) {
      _error = OnlineError(
        code: 'invalid_name',
        message: onlineErrorMessageEs('invalid_name'),
      );
      _notify();
      return;
    }
    _busy = true;
    _error = null;
    _notify();
    try {
      final newCode = await _api.createRoom();
      _busy = false;
      await connectToRoom(newCode, cleanName);
    } on OnlineApiException catch (error) {
      _busy = false;
      _error = OnlineError(code: error.code, message: error.message);
      _notify();
    } catch (_) {
      _busy = false;
      _error = const OnlineError(
        code: 'network',
        message: 'No se pudo crear la sala',
      );
      _notify();
    }
  }

  Future<void> joinWithCode(String code) async {
    final cleanCode = code.trim().toUpperCase();
    if (!onlineRoomCodePattern.hasMatch(cleanCode)) {
      _error = OnlineError(
        code: 'invalid_code',
        message: onlineErrorMessageEs('invalid_code'),
      );
      _notify();
      return;
    }
    await connectToRoom(cleanCode, _name);
  }

  Future<void> rejoinSaved() async {
    final session = _savedSession;
    if (session == null) return;
    await connectToRoom(session.code, session.name, token: session.token);
  }

  Future<void> connectToRoom(String code, String name, {String? token}) async {
    final cleanCode = code.trim().toUpperCase();
    final cleanName = name.trim();
    _name = cleanName;
    _clearRoomState();
    _error = null;
    _busy = false;
    _notify();
    await _store.saveName(cleanName);
    _client.connect(cleanCode, cleanName, token: token);
  }

  Future<void> leave() async {
    if (_playerId != null) {
      _client.send(const LeaveMessage());
    }
    _savedSession = null;
    await _store.clearSession();
    _clearRoomState();
    _connection = OnlineConnectionStatus.closed;
    _reconnectAttempt = 0;
    _reconnectDelayMs = null;
    _notify();
    await _client.close();
    _connection = OnlineConnectionStatus.closed;
    _notify();
  }

  void sendSettings(RoomSettings settings) {
    _client.send(SettingsMessage(settings));
  }

  void startGame() {
    _client.send(const StartMessage());
  }

  void sendReady() {
    _client.send(const ReadyMessage());
  }

  void sendClue(String text) {
    _client.send(ClueMessage(text: text.trim()));
  }

  void skipTurn() {
    _client.send(SkipMessage(phase: _phase, speakerId: _speakerId));
  }

  void sendVote(String targetId) {
    _client.send(VoteMessage(target: targetId));
  }

  void closeVote() {
    _client.send(const CloseVoteMessage());
  }

  void playAgain() {
    _client.send(const PlayAgainMessage());
  }

  /// Takes the room back after it was opened elsewhere (F4).
  void useHere() {
    final session = _savedSession;
    if (session == null) return;
    _error = null;
    _client.connect(session.code, session.name, token: session.token);
  }

  void sendGuess(String word) {
    _client.send(GuessMessage(word: word.trim()));
  }

  void nextRound() {
    _client.send(const NextRoundMessage());
  }

  void nextAnswer() {
    _client.send(const NextAnswerMessage());
  }

  void dealCards() {
    _client.send(const DealCardsMessage());
  }

  void infiltradoGuessed() {
    _client.send(const InfiltradoGuessedMessage());
  }

  void sendDrawStroke(List<List<double>> points) {
    _client.send(DrawStrokeMessage(points: points));
  }

  void sendChat(String text) {
    _client.send(ChatMessage(text: text.trim()));
  }

  void setChatOpen(bool open) {
    _chatOpen = open;
    if (open) _unreadChat = 0;
    _notify();
  }

  void clearError() {
    _error = null;
    _notify();
  }

  Future<void> enableVoice() => _voice.enable();

  Future<void> disableVoice() => _voice.disable();

  Future<void> toggleVoiceMute() => _voice.toggleMute();

  String? voiceStatusFor(String playerId) {
    final member = _voice.memberFor(playerId);
    if (playerId == _playerId) {
      if (!_voice.active) return null;
      if (!_voice.confirmedInServer) return 'conectando';
      return _voice.muted ? 'silenciado' : 'con voz';
    }
    final peerState = _voice.peerStateFor(playerId);
    if (member == null && peerState == null) return null;
    if (peerState == VoicePeerState.failed ||
        peerState == VoicePeerState.disconnected) {
      return 'sin audio';
    }
    if (peerState == VoicePeerState.connecting) return 'conectando';
    if (peerState == VoicePeerState.connected) {
      return (member?.muted ?? false) ? 'silenciado' : 'con voz';
    }
    if (member == null) return null;
    return member.muted ? 'silenciado' : 'con voz';
  }

  Future<void> loadCategories({bool force = false}) async {
    if (_loadingCategories) return;
    if (!force && _categories != null) return;
    _loadingCategories = true;
    _categoriesError = null;
    _notify();
    try {
      final list = await _api.categories();
      _categories = list;
      _categoriesError = null;
    } catch (_) {
      _categoriesError = 'No se pudieron cargar las categorías';
    } finally {
      _loadingCategories = false;
      _notify();
    }
  }

  void _onEvent(OnlineEvent event) {
    if (_disposed) return;
    switch (event) {
      case ServerEvent(:final message):
        _onServerMessage(message);
      case ConnectionEvent(:final status, :final attempt, :final delayMs):
        _connection = status;
        if (status == OnlineConnectionStatus.connected) {
          _reconnectAttempt = 0;
          _reconnectDelayMs = null;
        } else if (status == OnlineConnectionStatus.reconnecting) {
          _reconnectAttempt = attempt ?? _reconnectAttempt + 1;
          _reconnectDelayMs = delayMs;
        } else {
          _reconnectAttempt = 0;
          _reconnectDelayMs = null;
        }
        if (status == OnlineConnectionStatus.replaced) {
          // The other device owns the room now: release the microphone.
          _voice.reset();
          if (_playerId == null) {
            _error = const OnlineError(
              code: 'replaced',
              message: 'Abriste la sala en otro lugar',
            );
          }
        }
        _notify();
      case ProtocolErrorEvent(:final message):
        _error = OnlineError(
          code: 'protocol',
          message: onlineErrorMessageEs('protocol', message),
        );
        _notify();
    }
  }

  void _onServerMessage(ServerMessage message) {
    switch (message) {
      case final JoinedMessage joined:
        final differentRoom =
            _code != null &&
            (_code != joined.code ||
                (_playerId != null && _playerId != joined.playerId));
        if (differentRoom) _clearRoomState();
        _code = joined.code;
        _playerId = joined.playerId;
        _ownName = joined.you.name;
        _hostId = joined.hostId;
        _started = joined.started;
        // Back to a lobby: whatever game this client remembers is over (F24).
        if (!joined.started) _resetGameState();
        _replayingHistory = true;
        _error = null;
        _savedSession = StoredSession(
          code: joined.code,
          playerId: joined.playerId,
          token: joined.token,
          name: joined.you.name,
        );
        unawaited(_store.saveSession(_savedSession!));
      case final LobbyMessage lobby:
        _code = lobby.code;
        _hostId = lobby.hostId;
        _started = lobby.started;
        _players = List.unmodifiable(lobby.players);
        _settings = lobby.settings;
        if (!lobby.started) {
          if (_phase == OnlineRoomPhase.finalPhase) _resetGameState();
          _phase = OnlineRoomPhase.lobby;
        }
        _replayingHistory = false;
        _voice.onLobbyVoice(lobby.voice, selfId: _playerId);
      case final CardMessage card:
        _enterRound(card.round);
        _card = card;
        _round = card.round;
      case final PhaseMessage phase:
        _enterRound(phase.round);
        // A round never continues after its result: this is another game (F24).
        if (_result != null || _final != null) {
          _resetRoundState();
          _final = null;
        }
        if (phase.voteDeadline != null || phase.questionDeadline != null) {
          _syncClock(phase.serverNow);
        }
        final enteringVote =
            phase.phase == OnlineRoomPhase.vote &&
            _phase != OnlineRoomPhase.vote;
        _phase = phase.phase;
        _totalRounds = phase.totalRounds;
        if (phase.order != null) {
          _order = List.unmodifiable(phase.order!);
        }
        _speakerId =
            phase.phase == OnlineRoomPhase.clue ||
                phase.phase == OnlineRoomPhase.draw ||
                phase.phase == OnlineRoomPhase.answer
            ? phase.speakerId
            : null;
        if (phase.readyIds != null) {
          _readyIds = List.unmodifiable(phase.readyIds!);
        }
        if (phase.votedIds != null) {
          _votedIds = List.unmodifiable(phase.votedIds!);
        } else if (enteringVote) {
          _votedIds = const [];
        }
        if (phase.phase == OnlineRoomPhase.vote) {
          _votesTotal = phase.order?.length ?? _votesTotal;
        }
        _targetId = phase.phase == OnlineRoomPhase.lastChance
            ? phase.targetId ?? _elimination?.playerId
            : null;
        _voteDeadline = phase.voteDeadline;
        _questionDeadline = phase.questionDeadline;
        _grid = phase.grid == null ? null : List.unmodifiable(phase.grid!);
        _category = phase.category;
        _citizenQuestion = phase.citizenQuestion;
        if (phase.maestroId != null) _maestroId = phase.maestroId;
        _lap = phase.lap;
        _lapTotal = phase.lapTotal;
        if (phase.strokes != null) {
          _strokes = List.unmodifiable(phase.strokes!);
        } else if (phase.newStroke != null &&
            phase.strokeCount == _strokes.length + 1) {
          _strokes = List.unmodifiable([..._strokes, phase.newStroke!]);
        }
        if (phase.clues != null) {
          _clues = List.unmodifiable([
            for (final clue in phase.clues!)
              ClueBroadcastMessage(
                round: phase.round,
                playerId: clue.playerId,
                name: clue.name,
                text: clue.text,
              ),
          ]);
        }
      // Keep the last guess result until the next elimination/new round so
      // the elimination reveal can show it.
      case final ReadyStateMessage ready:
        _round = ready.round;
        _readyIds = List.unmodifiable(ready.readyIds);
        _readyTotal = ready.total;
      case final ClueBroadcastMessage clue:
        _clues = [..._clues, clue];
      case final VoteBroadcastMessage vote:
        _round = vote.round;
        _votedIds = List.unmodifiable(vote.votedIds);
        _votesTotal = vote.total;
        if (vote.voteDeadline != null) {
          _voteDeadline = vote.voteDeadline;
          _syncClock(vote.serverNow);
        }
        if (vote.grid != null) _grid = List.unmodifiable(vote.grid!);
        if (vote.strokes != null) {
          _strokes = List.unmodifiable(vote.strokes!);
        }
      case final EliminatedMessage eliminated:
        _enterRound(eliminated.round);
        _elimination = eliminated;
        _guessResult = null;
      case final GuessResultMessage guess:
        _round = guess.round;
        _guessResult = guess;
      case final ResultMessage result:
        _round = result.round;
        _totalRounds = result.totalRounds;
        _result = result;
        _voteDeadline = null;
        _questionDeadline = null;
        if (result.maestroId != null) _maestroId = result.maestroId;
        if (result.citizenQuestion != null) {
          _citizenQuestion = result.citizenQuestion;
        }
        if (result.strokes != null) {
          _strokes = List.unmodifiable(result.strokes!);
        }
        _phase = OnlineRoomPhase.result;
      case final FinalMessage finalMessage:
        _final = finalMessage;
        _phase = OnlineRoomPhase.finalPhase;
      case final ChatBroadcastMessage chat:
        final duplicate = _chat.any(
          (entry) =>
              entry.kind == 'chat' &&
              entry.playerId == chat.playerId &&
              entry.at == chat.at &&
              entry.text == chat.text,
        );
        if (duplicate) return;
        final isUnread =
            !_replayingHistory && chat.playerId != _playerId && !_chatOpen;
        _chat = [
          ..._chat,
          ChatEntry(
            id: 'chat-${chat.playerId}-${chat.at}-${_chat.length}',
            kind: 'chat',
            playerId: chat.playerId,
            name: chat.name,
            text: chat.text,
            at: chat.at,
          ),
        ];
        if (isUnread) _unreadChat += 1;
      case final SystemMessage system:
        _chat = [
          ..._chat,
          ChatEntry(
            id: 'system-${system.at}-${_chat.length}',
            kind: 'system',
            text: system.text,
            at: system.at,
          ),
        ];
      case PongMessage():
        return;
      case final VoiceSignalBroadcastMessage signal:
        _voice.onSignal(signal.from, signal.data);
        return;
      case final RoomClosedMessage closed:
        _savedSession = null;
        unawaited(_store.clearSession());
        _clearRoomState();
        _connection = OnlineConnectionStatus.closed;
        _reconnectAttempt = 0;
        _reconnectDelayMs = null;
        _error = OnlineError(
          code: 'room_closed',
          message: closed.message.trim().isNotEmpty
              ? closed.message
              : 'El anfitrión cerró la sala.',
        );
        _notify();
        unawaited(_client.close());
        return;
      case final ErrorMessage error:
        final text = onlineErrorMessageEs(error.code, error.message);
        final fatal =
            error.code == 'invalid_token' || error.code == 'not_found';
        final preJoin = _playerId == null;
        if (error.code == 'voice_full') {
          _voice.onJoinRejected();
        }
        if (fatal) {
          _savedSession = null;
          unawaited(_store.clearSession());
        }
        if (fatal || preJoin) {
          _clearRoomState();
          _connection = OnlineConnectionStatus.closed;
          _error = OnlineError(code: error.code, message: text);
          _notify();
          unawaited(_client.close());
          return;
        }
        _error = OnlineError(code: error.code, message: text);
    }
    _notify();
  }

  /// Drops what belongs to the previous round when [round] is a new one.
  void _enterRound(int round) {
    if (_round == round) return;
    _round = round;
    _resetRoundState();
  }

  void _resetRoundState() {
    _readyIds = const [];
    _readyTotal = 0;
    _targetId = null;
    _clues = const [];
    _votedIds = const [];
    _votesTotal = 0;
    _voteDeadline = null;
    _questionDeadline = null;
    _grid = null;
    _category = null;
    _citizenQuestion = null;
    _maestroId = null;
    _lap = null;
    _lapTotal = null;
    _strokes = const [];
    _elimination = null;
    _guessResult = null;
    _result = null;
  }

  /// Back to an untouched lobby; players, chat and voice stay.
  void _resetGameState() {
    _resetRoundState();
    _phase = OnlineRoomPhase.lobby;
    _round = 0;
    _totalRounds = 0;
    _speakerId = null;
    _order = const [];
    _card = null;
    _final = null;
  }

  void _clearRoomState() {
    _code = null;
    _playerId = null;
    _ownName = null;
    _hostId = null;
    _started = false;
    _players = const [];
    _settings = null;
    _resetGameState();
    _clockOffsetMs = 0;
    _chat = const [];
    _unreadChat = 0;
    _chatOpen = false;
    _replayingHistory = false;
    _error = null;
    _voice.reset();
  }

  void _onVoiceChanged() {
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _voice.removeListener(_onVoiceChanged);
    _voice.dispose();
    unawaited(_subscription.cancel());
    unawaited(_client.close());
    super.dispose();
  }
}
