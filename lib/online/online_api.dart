import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Base URL of the deployed online server (S41). Tests and development builds
/// can point it anywhere else.
const String defaultOnlineBaseUrl = 'https://importor.vercel.app';

/// Address people can open in a browser to play from the web (S43).
const String onlineWebUrl = 'https://importor.vercel.app';
const String onlineWebHost = 'importor.vercel.app';

const String roomCodeAlphabet = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
const int roomCodeLength = 6;
const int minOnlinePlayers = 3;
const int maxOnlinePlayers = 20;
const int defaultOnlineRounds = 5;
const int minOnlineRounds = 1;
const int maxOnlineRounds = 50;
const int maxOnlineNameLength = 16;
const int maxClueLength = 24;
const int maxChatLength = 200;
const int maxVoiceMembers = 8;
const int onlineMinRolePlayers = 5;
const int onlineCamaleonGridSize = 16;
const int onlineVoteDurationMs = 90000;
const int onlineDibujoMinPlayers = 4;
const int onlineInfiltradoMinPlayers = 4;
const int maxOnlineStrokePoints = 500;
const int onlineStrokeDecimals = 4;
const int onlineCloseReplaced = 4001;
const int onlineCloseRoomNotFound = 4404;

/// Optional protocol features this client understands (F18).
const List<String> onlineClientCaps = ['strokeDelta'];

int minOnlinePlayersForMode(OnlineGameMode mode) => switch (mode) {
  OnlineGameMode.dibujo => onlineDibujoMinPlayers,
  OnlineGameMode.infiltrado => onlineInfiltradoMinPlayers,
  _ => minOnlinePlayers,
};

final RegExp onlineRoomCodePattern = RegExp(
  '^[$roomCodeAlphabet]{$roomCodeLength}\$',
);

int maxOnlineImpostorsFor(int players, {bool mrWhite = false}) {
  if (mrWhite) {
    final computed = (players - 3) ~/ 2;
    if (computed < 0) return 0;
    if (computed > 3) return 3;
    return computed;
  }
  final computed = (players - 1) ~/ 2;
  if (computed < 1) return 1;
  if (computed > 3) return 3;
  return computed;
}

const Map<String, String> _errorMessagesEs = {
  'not_implemented': 'Esa función todavía no está disponible',
  'not_found': 'No existe esa sala',
  'invalid_body': 'El cuerpo de la solicitud no es válido',
  'invalid_json': 'El mensaje no es JSON válido',
  'invalid_message': 'El mensaje no es válido',
  'unknown_message': 'El servidor no reconoce ese mensaje',
  'join_required': 'Primero tenés que unirte a la sala',
  'already_joined': 'Ya estás en la sala',
  'invalid_name': 'El nombre debe tener entre 1 y 16 caracteres',
  'name_taken': 'Ya hay alguien con ese nombre en la sala',
  'full': 'La sala está llena (máximo 20 jugadores)',
  'started': 'La partida ya empezó',
  'invalid_token': 'El token de reconexión no es válido',
  'not_host': 'Solo el anfitrión puede hacer eso',
  'invalid_settings': 'Los ajustes no son válidos',
  'not_enough_players': 'Se necesitan al menos 3 jugadores para empezar',
  'wrong_phase': 'No es momento para eso',
  'not_your_turn': 'No es tu turno',
  'invalid_clue': 'La pista debe tener entre 1 y 24 caracteres',
  'invalid_target': 'Elegí a quién votar',
  'self_vote': 'No te podés votar a vos mismo',
  'no_votes': 'Todavía no hay votos para cerrar',
  'invalid_chat': 'El mensaje debe tener entre 1 y 200 caracteres',
  'invalid_guess': 'Escribí la palabra que creés que era',
  'invalid_stroke': 'El trazo no es válido',
  'rate_limited': 'Demasiados mensajes seguidos. Esperá un momento.',
  'voice_full': 'La voz está llena (máximo 8).',
  'invalid_voice': 'El mensaje de voz no es válido',
  'exists': 'Esa sala ya existe',
  'invalid_code': 'Código de sala inválido',
  'upgrade_required': 'Se necesita una conexión WebSocket',
  'method_not_allowed': 'Método no permitido',
  'rate_limit_unavailable':
      'No se pudo verificar el límite de creación de salas',
  'room_unavailable': 'No se pudo crear la sala',
  'network': 'No se pudo conectar con el servidor. Revisá tu conexión.',
  'protocol': 'El servidor envió un mensaje inválido',
  'http_error': 'El servidor respondió con un error',
};

String onlineErrorMessageEs(String code, [String? serverMessage]) {
  final trimmed = serverMessage?.trim() ?? '';
  if (trimmed.isNotEmpty) return trimmed;
  return _errorMessagesEs[code] ?? 'Ocurrió un error inesperado';
}

int onlineReconnectDelayMs(int attempt) {
  final exponent = attempt < 1 ? 0 : attempt - 1;
  final raw = 1000 * (1 << exponent);
  return raw > 10000 ? 10000 : raw;
}

/* --------------------------------- models -------------------------------- */

class OnlineApiException implements Exception {
  const OnlineApiException(this.status, this.code, this.message);

  final int status;
  final String code;
  final String message;

  @override
  String toString() => 'OnlineApiException($status, $code): $message';
}

enum OnlineConnectionStatus {
  idle,
  connecting,
  connected,
  reconnecting,
  closed,

  /// The same player opened the room elsewhere (F4): no reconnection.
  replaced,
}

enum OnlineGameMode {
  classic('classic', 'Clásico'),
  incognito('incognito', 'Incógnito'),
  chaos('chaos', 'Caos'),
  dosPalabras('dosPalabras', 'Dos palabras'),
  camaleon('camaleon', 'Camaleón'),
  preguntas('preguntas', 'Preguntas'),
  infiltrado('infiltrado', 'Infiltrado'),
  dibujo('dibujo', 'Dibujo');

  const OnlineGameMode(this.wire, this.label);

  final String wire;
  final String label;

  String get description => switch (this) {
    OnlineGameMode.classic => 'Palabra para todos; pista para el impostor.',
    OnlineGameMode.incognito => 'El impostor ve una palabra falsa.',
    OnlineGameMode.chaos => 'Los impostores se sortean cada ronda.',
    OnlineGameMode.dosPalabras => 'Dos palabras; el impostor ve solo una.',
    OnlineGameMode.camaleon => '16 palabras; el camaleón adivina la secreta.',
    OnlineGameMode.preguntas =>
      'Todos responden una pregunta; el impostor recibe otra parecida.',
    OnlineGameMode.infiltrado =>
      'Un Maestro sabe la palabra y responde sí o no.',
    OnlineGameMode.dibujo =>
      'Cada uno dibuja un trazo por turno, en dos vueltas.',
  };

  static OnlineGameMode fromWire(String value) => values.firstWhere(
    (mode) => mode.wire == value,
    orElse: () => throw FormatException('Unknown mode: $value'),
  );
}

enum OnlineRole {
  impostor('impostor'),
  citizen('citizen'),
  mrWhite('mrWhite'),
  bufon('bufon'),
  maestro('maestro'),
  infiltrado('infiltrado'),
  bystander('bystander');

  const OnlineRole(this.wire);
  final String wire;

  static OnlineRole fromWire(String value) => values.firstWhere(
    (role) => role.wire == value,
    orElse: () => throw FormatException('Unknown role: $value'),
  );
}

enum OnlineRoomPhase {
  lobby('lobby'),
  ready('ready'),
  maestro('maestro'),
  answer('answer'),
  questionReveal('questionReveal'),
  questioning('questioning'),
  draw('draw'),
  clue('clue'),
  vote('vote'),
  lastChance('lastChance'),
  result('result'),
  finalPhase('final');

  const OnlineRoomPhase(this.wire);
  final String wire;

  static OnlineRoomPhase fromWire(String value) {
    if (value == 'final') return OnlineRoomPhase.finalPhase;
    return values.firstWhere(
      (phase) => phase.wire == value,
      orElse: () => throw FormatException('Unknown phase: $value'),
    );
  }
}

bool _listEquals<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

class RoomSettings {
  const RoomSettings({
    required this.mode,
    required this.categories,
    required this.impostors,
    required this.hint,
    required this.rounds,
    this.mrWhite = false,
    this.bufon = false,
    this.contrarreloj = false,
  });

  final OnlineGameMode mode;
  final List<String> categories;
  final int impostors;
  final bool hint;
  final int rounds;
  final bool mrWhite;
  final bool bufon;
  final bool contrarreloj;

  factory RoomSettings.fromJson(Map<String, dynamic> json) => RoomSettings(
    mode: OnlineGameMode.fromWire(_string(json, 'mode')),
    categories: List.unmodifiable(_stringList(json, 'categories')),
    impostors: _int(json, 'impostors'),
    hint: _bool(json, 'hint'),
    rounds: _int(json, 'rounds'),
    mrWhite: _optionalBool(json, 'mrWhite') ?? false,
    bufon: _optionalBool(json, 'bufon') ?? false,
    contrarreloj: _optionalBool(json, 'contrarreloj') ?? false,
  );

  Map<String, dynamic> toJson() => {
    'mode': mode.wire,
    'categories': [...categories],
    'impostors': impostors,
    'hint': hint,
    'rounds': rounds,
    'mrWhite': mrWhite,
    'bufon': bufon,
    'contrarreloj': contrarreloj,
  };

  RoomSettings copyWith({
    OnlineGameMode? mode,
    List<String>? categories,
    int? impostors,
    bool? hint,
    int? rounds,
    bool? mrWhite,
    bool? bufon,
    bool? contrarreloj,
  }) => RoomSettings(
    mode: mode ?? this.mode,
    categories: categories ?? this.categories,
    impostors: impostors ?? this.impostors,
    hint: hint ?? this.hint,
    rounds: rounds ?? this.rounds,
    mrWhite: mrWhite ?? this.mrWhite,
    bufon: bufon ?? this.bufon,
    contrarreloj: contrarreloj ?? this.contrarreloj,
  );

  @override
  bool operator ==(Object other) =>
      other is RoomSettings &&
      other.mode == mode &&
      _listEquals(other.categories, categories) &&
      other.impostors == impostors &&
      other.hint == hint &&
      other.rounds == rounds &&
      other.mrWhite == mrWhite &&
      other.bufon == bufon &&
      other.contrarreloj == contrarreloj;

  @override
  int get hashCode => Object.hash(
    mode,
    Object.hashAll(categories),
    impostors,
    hint,
    rounds,
    mrWhite,
    bufon,
    contrarreloj,
  );
}

class PublicPlayer {
  const PublicPlayer({
    required this.id,
    required this.name,
    required this.connected,
  });

  final String id;
  final String name;
  final bool connected;

  factory PublicPlayer.fromJson(Map<String, dynamic> json) => PublicPlayer(
    id: _string(json, 'id'),
    name: _string(json, 'name'),
    connected: _bool(json, 'connected'),
  );

  @override
  bool operator ==(Object other) =>
      other is PublicPlayer &&
      other.id == id &&
      other.name == name &&
      other.connected == connected;

  @override
  int get hashCode => Object.hash(id, name, connected);
}

class VoiceMember {
  const VoiceMember({required this.playerId, required this.muted});

  final String playerId;
  final bool muted;

  factory VoiceMember.fromJson(Map<String, dynamic> json) => VoiceMember(
    playerId: _string(json, 'playerId'),
    muted: _bool(json, 'muted'),
  );

  Map<String, dynamic> toJson() => {'playerId': playerId, 'muted': muted};

  @override
  bool operator ==(Object other) =>
      other is VoiceMember &&
      other.playerId == playerId &&
      other.muted == muted;

  @override
  int get hashCode => Object.hash(playerId, muted);
}

enum VoiceSignalKind {
  offer('offer'),
  answer('answer');

  const VoiceSignalKind(this.wire);
  final String wire;

  static VoiceSignalKind fromWire(String value) => values.firstWhere(
    (kind) => kind.wire == value,
    orElse: () => throw FormatException('Unknown voice signal kind: $value'),
  );
}

class VoiceSignalData {
  const VoiceSignalData({required this.kind, required this.sdp});

  final VoiceSignalKind kind;
  final String sdp;

  factory VoiceSignalData.fromJson(Map<String, dynamic> json) =>
      VoiceSignalData(
        kind: VoiceSignalKind.fromWire(_string(json, 'kind')),
        sdp: _string(json, 'sdp'),
      );

  Map<String, dynamic> toJson() => {'kind': kind.wire, 'sdp': sdp};

  @override
  bool operator ==(Object other) =>
      other is VoiceSignalData && other.kind == kind && other.sdp == sdp;

  @override
  int get hashCode => Object.hash(kind, sdp);
}

class OwnPlayer {
  const OwnPlayer({required this.id, required this.name});

  final String id;
  final String name;

  factory OwnPlayer.fromJson(Map<String, dynamic> json) =>
      OwnPlayer(id: _string(json, 'id'), name: _string(json, 'name'));

  @override
  bool operator ==(Object other) =>
      other is OwnPlayer && other.id == id && other.name == name;

  @override
  int get hashCode => Object.hash(id, name);
}

class RoomInfo {
  const RoomInfo({
    required this.exists,
    required this.players,
    required this.started,
  });

  final bool exists;
  final int players;
  final bool started;

  factory RoomInfo.fromJson(Map<String, dynamic> json) => RoomInfo(
    exists: _bool(json, 'exists'),
    players: _int(json, 'players'),
    started: _bool(json, 'started'),
  );

  @override
  bool operator ==(Object other) =>
      other is RoomInfo &&
      other.exists == exists &&
      other.players == players &&
      other.started == started;

  @override
  int get hashCode => Object.hash(exists, players, started);
}

class CategoryInfo {
  const CategoryInfo({
    required this.id,
    required this.name,
    required this.wordCount,
  });

  final String id;
  final String name;
  final int wordCount;

  factory CategoryInfo.fromJson(Map<String, dynamic> json) => CategoryInfo(
    id: _string(json, 'id'),
    name: _string(json, 'name'),
    wordCount: _int(json, 'wordCount'),
  );

  @override
  bool operator ==(Object other) =>
      other is CategoryInfo &&
      other.id == id &&
      other.name == name &&
      other.wordCount == wordCount;

  @override
  int get hashCode => Object.hash(id, name, wordCount);
}

class ChatEntry {
  const ChatEntry({
    required this.id,
    required this.kind,
    required this.text,
    required this.at,
    this.playerId,
    this.name,
  });

  final String id;
  final String kind;
  final String text;
  final int at;
  final String? playerId;
  final String? name;

  bool get isSystem => kind == 'system';
}

class OnlineError {
  const OnlineError({required this.code, required this.message});

  final String code;
  final String message;
}

/// One public drawing stroke, normalized to a 0..1 square (S52).
class DrawStroke {
  const DrawStroke({required this.playerId, required this.points});

  final String playerId;
  final List<List<double>> points;

  factory DrawStroke.fromJson(Map<String, dynamic> json) => DrawStroke(
    playerId: _string(json, 'playerId'),
    points: List.unmodifiable(_strokePoints(json, 'points')),
  );

  Map<String, dynamic> toJson() => {
    'playerId': playerId,
    'points': [
      for (final point in points) [point[0], point[1]],
    ],
  };

  @override
  bool operator ==(Object other) {
    if (other is! DrawStroke || other.playerId != playerId) return false;
    if (other.points.length != points.length) return false;
    for (var i = 0; i < points.length; i++) {
      if (other.points[i][0] != points[i][0] ||
          other.points[i][1] != points[i][1]) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    playerId,
    Object.hashAll(points.map((point) => Object.hash(point[0], point[1]))),
  );
}

/* ------------------------------ client messages -------------------------- */

sealed class ClientMessage {
  const ClientMessage();

  Map<String, dynamic> toJson();

  String encode() => jsonEncode(toJson());
}

class JoinMessage extends ClientMessage {
  const JoinMessage({required this.name, this.token, this.caps});

  final String name;
  final String? token;
  final List<String>? caps;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'join',
    'name': name,
    if (token != null) 'token': token,
    if (caps != null) 'caps': caps,
  };
}

class SettingsMessage extends ClientMessage {
  const SettingsMessage(this.settings);

  final RoomSettings settings;

  @override
  Map<String, dynamic> toJson() => {'type': 'settings', ...settings.toJson()};
}

class StartMessage extends ClientMessage {
  const StartMessage();

  @override
  Map<String, dynamic> toJson() => {'type': 'start'};
}

class ReadyMessage extends ClientMessage {
  const ReadyMessage();

  @override
  Map<String, dynamic> toJson() => {'type': 'ready'};
}

class ClueMessage extends ClientMessage {
  const ClueMessage({required this.text});

  final String text;

  @override
  Map<String, dynamic> toJson() => {'type': 'clue', 'text': text};
}

class SkipMessage extends ClientMessage {
  const SkipMessage({this.phase, this.speakerId});

  /// Step seen when skipping; the server ignores the skip if it is over (F14).
  final OnlineRoomPhase? phase;
  final String? speakerId;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'skip',
    if (phase != null) 'phase': phase!.wire,
    if (speakerId != null) 'speakerId': speakerId,
  };
}

class VoteMessage extends ClientMessage {
  const VoteMessage({required this.target});

  final String target;

  @override
  Map<String, dynamic> toJson() => {'type': 'vote', 'target': target};
}

class CloseVoteMessage extends ClientMessage {
  const CloseVoteMessage();

  @override
  Map<String, dynamic> toJson() => {'type': 'closeVote'};
}

class GuessMessage extends ClientMessage {
  const GuessMessage({required this.word});

  final String word;

  @override
  Map<String, dynamic> toJson() => {'type': 'guess', 'word': word};
}

class NextRoundMessage extends ClientMessage {
  const NextRoundMessage();

  @override
  Map<String, dynamic> toJson() => {'type': 'nextRound'};
}

class NextAnswerMessage extends ClientMessage {
  const NextAnswerMessage();

  @override
  Map<String, dynamic> toJson() => {'type': 'nextAnswer'};
}

class DealCardsMessage extends ClientMessage {
  const DealCardsMessage();

  @override
  Map<String, dynamic> toJson() => {'type': 'dealCards'};
}

class InfiltradoGuessedMessage extends ClientMessage {
  const InfiltradoGuessedMessage();

  @override
  Map<String, dynamic> toJson() => {'type': 'infiltradoGuessed'};
}

class DrawStrokeMessage extends ClientMessage {
  const DrawStrokeMessage({required this.points});

  final List<List<double>> points;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'drawStroke',
    'points': [
      for (final point in points) [point[0], point[1]],
    ],
  };
}

/// Host sends the room back to the lobby after the final podium (F24).
class PlayAgainMessage extends ClientMessage {
  const PlayAgainMessage();

  @override
  Map<String, dynamic> toJson() => {'type': 'playAgain'};
}

/// Heartbeat (F13); encodes to the exact frame the server auto-answers.
class PingMessage extends ClientMessage {
  const PingMessage();

  @override
  Map<String, dynamic> toJson() => {'type': 'ping'};
}

class ChatMessage extends ClientMessage {
  const ChatMessage({required this.text});

  final String text;

  @override
  Map<String, dynamic> toJson() => {'type': 'chat', 'text': text};
}

class LeaveMessage extends ClientMessage {
  const LeaveMessage();

  @override
  Map<String, dynamic> toJson() => {'type': 'leave'};
}

class VoiceJoinMessage extends ClientMessage {
  const VoiceJoinMessage();

  @override
  Map<String, dynamic> toJson() => {'type': 'voiceJoin'};
}

class VoiceLeaveMessage extends ClientMessage {
  const VoiceLeaveMessage();

  @override
  Map<String, dynamic> toJson() => {'type': 'voiceLeave'};
}

class VoiceMuteMessage extends ClientMessage {
  const VoiceMuteMessage({required this.muted});

  final bool muted;

  @override
  Map<String, dynamic> toJson() => {'type': 'voiceMute', 'muted': muted};
}

class VoiceSignalMessage extends ClientMessage {
  const VoiceSignalMessage({required this.to, required this.data});

  final String to;
  final VoiceSignalData data;

  @override
  Map<String, dynamic> toJson() => {
    'type': 'voiceSignal',
    'to': to,
    'data': data.toJson(),
  };
}

/* ------------------------------ server messages -------------------------- */

sealed class ServerMessage {
  const ServerMessage();

  String get type;
}

class JoinedMessage extends ServerMessage {
  const JoinedMessage({
    required this.code,
    required this.playerId,
    required this.token,
    required this.you,
    required this.hostId,
    required this.started,
  });

  final String code;
  final String playerId;
  final String token;
  final OwnPlayer you;
  final String hostId;
  final bool started;

  factory JoinedMessage.fromJson(Map<String, dynamic> json) => JoinedMessage(
    code: _string(json, 'code'),
    playerId: _string(json, 'playerId'),
    token: _string(json, 'token'),
    you: OwnPlayer.fromJson(_map(json, 'you')),
    hostId: _string(json, 'hostId'),
    started: _bool(json, 'started'),
  );

  @override
  String get type => 'joined';
}

class LobbyMessage extends ServerMessage {
  const LobbyMessage({
    required this.code,
    required this.hostId,
    required this.started,
    required this.players,
    required this.settings,
    this.voice = const [],
  });

  final String code;
  final String hostId;
  final bool started;
  final List<PublicPlayer> players;
  final RoomSettings settings;
  final List<VoiceMember> voice;

  factory LobbyMessage.fromJson(Map<String, dynamic> json) => LobbyMessage(
    code: _string(json, 'code'),
    hostId: _string(json, 'hostId'),
    started: _bool(json, 'started'),
    players: List.unmodifiable(
      _mapList(json, 'players').map(PublicPlayer.fromJson),
    ),
    settings: RoomSettings.fromJson(_map(json, 'settings')),
    voice: List.unmodifiable(
      (json['voice'] == null
              ? const <Map<String, dynamic>>[]
              : _mapList(json, 'voice'))
          .map(VoiceMember.fromJson),
    ),
  );

  @override
  String get type => 'lobby';
}

class CardMessage extends ServerMessage {
  const CardMessage({
    required this.round,
    required this.mode,
    required this.role,
    required this.showsImpostorLabel,
    this.category,
    this.categoryId,
    this.word,
    this.secondWord,
    this.hint,
    this.fakeWord,
    this.grid,
    this.question,
  });

  final int round;
  final OnlineGameMode mode;
  final OnlineRole role;
  final bool showsImpostorLabel;
  final String? category;
  final String? categoryId;
  final String? word;
  final String? secondWord;
  final String? hint;
  final String? fakeWord;
  final List<String>? grid;
  final String? question;

  bool get isImpostor => role == OnlineRole.impostor;
  bool get isMrWhite => role == OnlineRole.mrWhite;
  bool get isBufon => role == OnlineRole.bufon;
  bool get isMaestro => role == OnlineRole.maestro;
  bool get isInfiltrado => role == OnlineRole.infiltrado;
  bool get isBystander => role == OnlineRole.bystander;

  factory CardMessage.fromJson(Map<String, dynamic> json) => CardMessage(
    round: _int(json, 'round'),
    mode: OnlineGameMode.fromWire(_string(json, 'mode')),
    role: OnlineRole.fromWire(_string(json, 'role')),
    showsImpostorLabel: _bool(json, 'showsImpostorLabel'),
    category: _optionalString(json, 'category'),
    categoryId: _optionalString(json, 'categoryId'),
    word: _optionalString(json, 'word'),
    secondWord: _optionalString(json, 'secondWord'),
    hint: _optionalString(json, 'hint'),
    fakeWord: _optionalString(json, 'fakeWord'),
    grid: _optionalStringList(json, 'grid'),
    question: _optionalString(json, 'question'),
  );

  @override
  String get type => 'card';
}

class PhaseMessage extends ServerMessage {
  const PhaseMessage({
    required this.phase,
    required this.round,
    required this.totalRounds,
    this.speakerId,
    this.order,
    this.readyIds,
    this.votedIds,
    this.targetId,
    this.voteDeadline,
    this.grid,
    this.category,
    this.citizenQuestion,
    this.maestroId,
    this.questionDeadline,
    this.lap,
    this.lapTotal,
    this.strokes,
    this.newStroke,
    this.strokeCount,
    this.serverNow,
    this.clues,
  });

  final OnlineRoomPhase phase;
  final int round;
  final int totalRounds;
  final String? speakerId;
  final List<String>? order;
  final List<String>? readyIds;
  final List<String>? votedIds;
  final String? targetId;
  final int? voteDeadline;
  final List<String>? grid;
  final String? category;
  final String? citizenQuestion;
  final String? maestroId;
  final int? questionDeadline;
  final int? lap;
  final int? lapTotal;
  final List<DrawStroke>? strokes;

  /// Sent instead of [strokes] when one stroke was just added (F18).
  final DrawStroke? newStroke;
  final int? strokeCount;

  /// Server epoch ms when sent, used to correct the local clock (F11).
  final int? serverNow;

  /// Clues so far, only in the view sent on (re)join (F5).
  final List<ClueEntry>? clues;

  factory PhaseMessage.fromJson(Map<String, dynamic> json) => PhaseMessage(
    phase: OnlineRoomPhase.fromWire(_string(json, 'phase')),
    round: _int(json, 'round'),
    totalRounds: _int(json, 'totalRounds'),
    speakerId: _optionalString(json, 'speakerId'),
    order: _optionalStringList(json, 'order'),
    readyIds: _optionalStringList(json, 'readyIds'),
    votedIds: _optionalStringList(json, 'votedIds'),
    targetId: _optionalString(json, 'targetId'),
    voteDeadline: _optionalInt(json, 'voteDeadline'),
    grid: _optionalStringList(json, 'grid'),
    category: _optionalString(json, 'category'),
    citizenQuestion: _optionalString(json, 'citizenQuestion'),
    maestroId: _optionalString(json, 'maestroId'),
    questionDeadline: _optionalInt(json, 'questionDeadline'),
    lap: _optionalInt(json, 'lap'),
    lapTotal: _optionalInt(json, 'lapTotal'),
    strokes: _optionalStrokes(json, 'strokes'),
    newStroke: json['newStroke'] == null
        ? null
        : DrawStroke.fromJson(_map(json, 'newStroke')),
    strokeCount: _optionalInt(json, 'strokeCount'),
    serverNow: _optionalInt(json, 'serverNow'),
    clues: json['clues'] == null
        ? null
        : List.unmodifiable(_mapList(json, 'clues').map(ClueEntry.fromJson)),
  );

  @override
  String get type => 'phase';
}

/// One clue already given in the current clue round (F5).
class ClueEntry {
  const ClueEntry({
    required this.playerId,
    required this.name,
    required this.text,
  });

  final String playerId;
  final String name;
  final String text;

  factory ClueEntry.fromJson(Map<String, dynamic> json) => ClueEntry(
    playerId: _string(json, 'playerId'),
    name: _string(json, 'name'),
    text: _string(json, 'text'),
  );
}

/// Heartbeat answer (F13); consumed by [OnlineClient].
class PongMessage extends ServerMessage {
  const PongMessage();

  @override
  String get type => 'pong';
}

class ReadyStateMessage extends ServerMessage {
  const ReadyStateMessage({
    required this.round,
    required this.playerId,
    required this.readyIds,
    required this.total,
  });

  final int round;
  final String playerId;
  final List<String> readyIds;
  final int total;

  factory ReadyStateMessage.fromJson(Map<String, dynamic> json) =>
      ReadyStateMessage(
        round: _int(json, 'round'),
        playerId: _string(json, 'playerId'),
        readyIds: List.unmodifiable(_stringList(json, 'readyIds')),
        total: _int(json, 'total'),
      );

  @override
  String get type => 'ready';
}

class ClueBroadcastMessage extends ServerMessage {
  const ClueBroadcastMessage({
    required this.round,
    required this.playerId,
    required this.name,
    required this.text,
  });

  final int round;
  final String playerId;
  final String name;
  final String text;

  factory ClueBroadcastMessage.fromJson(Map<String, dynamic> json) =>
      ClueBroadcastMessage(
        round: _int(json, 'round'),
        playerId: _string(json, 'playerId'),
        name: _string(json, 'name'),
        text: _string(json, 'text'),
      );

  @override
  String get type => 'clue';
}

class VoteBroadcastMessage extends ServerMessage {
  const VoteBroadcastMessage({
    required this.round,
    required this.voterId,
    required this.votedIds,
    required this.total,
    this.voteDeadline,
    this.grid,
    this.strokes,
    this.serverNow,
  });

  final int round;
  final String voterId;
  final List<String> votedIds;
  final int total;
  final int? voteDeadline;
  final List<String>? grid;
  final List<DrawStroke>? strokes;
  final int? serverNow;

  factory VoteBroadcastMessage.fromJson(Map<String, dynamic> json) =>
      VoteBroadcastMessage(
        round: _int(json, 'round'),
        voterId: _string(json, 'voterId'),
        votedIds: List.unmodifiable(_stringList(json, 'votedIds')),
        total: _int(json, 'total'),
        voteDeadline: _optionalInt(json, 'voteDeadline'),
        grid: _optionalStringList(json, 'grid'),
        strokes: _optionalStrokes(json, 'strokes'),
        serverNow: _optionalInt(json, 'serverNow'),
      );

  @override
  String get type => 'vote';
}

class EliminatedMessage extends ServerMessage {
  const EliminatedMessage({
    required this.round,
    required this.playerId,
    required this.name,
    required this.role,
    required this.tieBreak,
    required this.tieBreakCandidates,
  });

  final int round;
  final String playerId;
  final String name;
  final OnlineRole role;
  final bool tieBreak;
  final List<String> tieBreakCandidates;

  factory EliminatedMessage.fromJson(Map<String, dynamic> json) =>
      EliminatedMessage(
        round: _int(json, 'round'),
        playerId: _string(json, 'playerId'),
        name: _string(json, 'name'),
        role: OnlineRole.fromWire(_string(json, 'role')),
        tieBreak: _bool(json, 'tieBreak'),
        tieBreakCandidates: List.unmodifiable(
          _stringList(json, 'tieBreakCandidates'),
        ),
      );

  @override
  String get type => 'eliminated';
}

class GuessResultMessage extends ServerMessage {
  const GuessResultMessage({
    required this.round,
    required this.playerId,
    required this.correct,
  });

  final int round;
  final String playerId;
  final bool correct;

  factory GuessResultMessage.fromJson(Map<String, dynamic> json) =>
      GuessResultMessage(
        round: _int(json, 'round'),
        playerId: _string(json, 'playerId'),
        correct: _bool(json, 'correct'),
      );

  @override
  String get type => 'guessResult';
}

class ResultEliminated {
  const ResultEliminated({
    required this.id,
    required this.name,
    required this.role,
  });

  final String id;
  final String name;
  final OnlineRole role;

  factory ResultEliminated.fromJson(Map<String, dynamic> json) =>
      ResultEliminated(
        id: _string(json, 'id'),
        name: _string(json, 'name'),
        role: OnlineRole.fromWire(_string(json, 'role')),
      );

  @override
  bool operator ==(Object other) =>
      other is ResultEliminated &&
      other.id == id &&
      other.name == name &&
      other.role == role;

  @override
  int get hashCode => Object.hash(id, name, role);
}

class ResultMessage extends ServerMessage {
  const ResultMessage({
    required this.round,
    required this.totalRounds,
    required this.mode,
    required this.word,
    required this.category,
    required this.accusedId,
    this.accusedRole,
    required this.eliminated,
    required this.impostorIds,
    required this.citizensWin,
    required this.escapeGuessed,
    required this.tieBreak,
    required this.tieBreakCandidates,
    required this.gains,
    required this.scores,
    required this.finalRound,
    this.secondWord,
    this.grid,
    this.citizenQuestion,
    this.strokes,
    this.outcome,
    this.maestroId,
    this.infiltradoId,
    this.timedOut = false,
    this.mrWhiteWon = false,
    this.bufonWon = false,
    this.roles = const {},
  });

  final int round;
  final int totalRounds;
  final OnlineGameMode mode;
  final String word;
  final String? secondWord;
  final List<String>? grid;
  final String? citizenQuestion;
  final List<DrawStroke>? strokes;
  final String? outcome;
  final String? maestroId;
  final String? infiltradoId;
  final String category;
  final String accusedId;
  final OnlineRole? accusedRole;
  final List<ResultEliminated> eliminated;
  final List<String> impostorIds;
  final bool citizensWin;
  final bool escapeGuessed;
  final bool timedOut;
  final bool mrWhiteWon;
  final bool bufonWon;
  final Map<String, OnlineRole> roles;
  final bool tieBreak;
  final List<String> tieBreakCandidates;
  final Map<String, int> gains;
  final Map<String, int> scores;
  final bool finalRound;

  factory ResultMessage.fromJson(Map<String, dynamic> json) => ResultMessage(
    round: _int(json, 'round'),
    totalRounds: _int(json, 'totalRounds'),
    mode: OnlineGameMode.fromWire(_string(json, 'mode')),
    word: _string(json, 'word'),
    secondWord: _optionalString(json, 'secondWord'),
    grid: _optionalStringList(json, 'grid'),
    citizenQuestion: _optionalString(json, 'citizenQuestion'),
    strokes: _optionalStrokes(json, 'strokes'),
    outcome: _optionalOutcome(json, 'outcome'),
    maestroId: _optionalString(json, 'maestroId'),
    infiltradoId: _optionalString(json, 'infiltradoId'),
    category: _string(json, 'category'),
    accusedId: _string(json, 'accusedId'),
    accusedRole: _optionalAccusedRole(json, 'accusedRole'),
    eliminated: List.unmodifiable(
      _mapList(json, 'eliminated').map(ResultEliminated.fromJson),
    ),
    impostorIds: List.unmodifiable(_stringList(json, 'impostorIds')),
    citizensWin: _bool(json, 'citizensWin'),
    escapeGuessed: _bool(json, 'escapeGuessed'),
    timedOut: _optionalBool(json, 'timedOut') ?? false,
    mrWhiteWon: _optionalBool(json, 'mrWhiteWon') ?? false,
    bufonWon: _optionalBool(json, 'bufonWon') ?? false,
    roles: _optionalRoleMap(json, 'roles'),
    tieBreak: _bool(json, 'tieBreak'),
    tieBreakCandidates: List.unmodifiable(
      _stringList(json, 'tieBreakCandidates'),
    ),
    gains: Map.unmodifiable(_intMap(json, 'gains')),
    scores: Map.unmodifiable(_intMap(json, 'scores')),
    finalRound: _bool(json, 'finalRound'),
  );

  @override
  String get type => 'result';
}

class FinalStanding {
  const FinalStanding({
    required this.id,
    required this.name,
    required this.score,
    required this.place,
  });

  final String id;
  final String name;
  final int score;
  final int place;

  factory FinalStanding.fromJson(Map<String, dynamic> json) => FinalStanding(
    id: _string(json, 'id'),
    name: _string(json, 'name'),
    score: _int(json, 'score'),
    place: _int(json, 'place'),
  );

  @override
  bool operator ==(Object other) =>
      other is FinalStanding &&
      other.id == id &&
      other.name == name &&
      other.score == score &&
      other.place == place;

  @override
  int get hashCode => Object.hash(id, name, score, place);
}

class FinalMessage extends ServerMessage {
  const FinalMessage({required this.podium, required this.standings});

  final List<FinalStanding> podium;
  final List<FinalStanding> standings;

  factory FinalMessage.fromJson(Map<String, dynamic> json) => FinalMessage(
    podium: List.unmodifiable(
      _mapList(json, 'podium').map(FinalStanding.fromJson),
    ),
    standings: List.unmodifiable(
      _mapList(json, 'standings').map(FinalStanding.fromJson),
    ),
  );

  @override
  String get type => 'final';
}

class ChatBroadcastMessage extends ServerMessage {
  const ChatBroadcastMessage({
    required this.playerId,
    required this.name,
    required this.text,
    required this.at,
  });

  final String playerId;
  final String name;
  final String text;
  final int at;

  factory ChatBroadcastMessage.fromJson(Map<String, dynamic> json) =>
      ChatBroadcastMessage(
        playerId: _string(json, 'playerId'),
        name: _string(json, 'name'),
        text: _string(json, 'text'),
        at: _int(json, 'at'),
      );

  @override
  String get type => 'chat';
}

class SystemMessage extends ServerMessage {
  const SystemMessage({required this.text, required this.at});

  final String text;
  final int at;

  factory SystemMessage.fromJson(Map<String, dynamic> json) =>
      SystemMessage(text: _string(json, 'text'), at: _int(json, 'at'));

  @override
  String get type => 'system';
}

class RoomClosedMessage extends ServerMessage {
  const RoomClosedMessage({required this.reason, required this.message});

  final String reason;
  final String message;

  factory RoomClosedMessage.fromJson(Map<String, dynamic> json) =>
      RoomClosedMessage(
        reason: _string(json, 'reason'),
        message: _string(json, 'message'),
      );

  @override
  String get type => 'roomClosed';
}

class VoiceSignalBroadcastMessage extends ServerMessage {
  const VoiceSignalBroadcastMessage({required this.from, required this.data});

  final String from;
  final VoiceSignalData data;

  factory VoiceSignalBroadcastMessage.fromJson(Map<String, dynamic> json) =>
      VoiceSignalBroadcastMessage(
        from: _string(json, 'from'),
        data: VoiceSignalData.fromJson(_map(json, 'data')),
      );

  @override
  String get type => 'voiceSignal';
}

class ErrorMessage extends ServerMessage {
  const ErrorMessage({required this.code, required this.message});

  final String code;
  final String message;

  factory ErrorMessage.fromJson(Map<String, dynamic> json) => ErrorMessage(
    code: _string(json, 'code'),
    message: _string(json, 'message'),
  );

  @override
  String get type => 'error';
}

/* ----------------------------- JSON validation --------------------------- */

Map<String, dynamic> _asMap(Object? value, String what) {
  if (value is Map<String, dynamic>) return value;
  if (value is Map) return value.cast<String, dynamic>();
  throw FormatException('Expected $what to be an object');
}

Map<String, dynamic> _map(Map<String, dynamic> json, String key) =>
    _asMap(json[key], key);

List<Map<String, dynamic>> _mapList(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! List) throw FormatException('Expected $key to be a list');
  return [for (final entry in value) _asMap(entry, '$key entry')];
}

String _string(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is String) return value;
  throw FormatException('Expected $key to be a string');
}

String? _optionalString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is String) return value;
  throw FormatException('Expected $key to be an optional string');
}

int _int(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is int) return value;
  if (value is num) return value.toInt();
  throw FormatException('Expected $key to be a number');
}

bool _bool(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is bool) return value;
  throw FormatException('Expected $key to be a boolean');
}

bool? _optionalBool(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is bool) return value;
  throw FormatException('Expected $key to be a boolean');
}

int? _optionalInt(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  throw FormatException('Expected $key to be a number');
}

List<String> _stringList(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! List) throw FormatException('Expected $key to be a list');
  return [
    for (final entry in value)
      if (entry is String) entry else throw FormatException('Expected string'),
  ];
}

List<String>? _optionalStringList(Map<String, dynamic> json, String key) {
  if (json[key] == null) return null;
  return List.unmodifiable(_stringList(json, key));
}

List<List<double>> _strokePoints(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! List) throw FormatException('Expected $key to be a list');
  if (value.isEmpty) throw FormatException('Expected $key to be non-empty');
  if (value.length > maxOnlineStrokePoints) {
    throw FormatException(
      'Expected $key to have at most $maxOnlineStrokePoints points',
    );
  }
  final points = <List<double>>[];
  for (final entry in value) {
    if (entry is! List || entry.length != 2) {
      throw FormatException('Expected $key point to be [x, y]');
    }
    final x = entry[0];
    final y = entry[1];
    if (x is! num || y is! num) {
      throw FormatException('Expected $key point to be numeric');
    }
    final dx = x.toDouble();
    final dy = y.toDouble();
    if (!dx.isFinite || !dy.isFinite || dx < 0 || dx > 1 || dy < 0 || dy > 1) {
      throw FormatException('Expected $key point to be normalized 0..1');
    }
    points.add(List<double>.unmodifiable([dx, dy]));
  }
  return List.unmodifiable(points);
}

List<DrawStroke>? _optionalStrokes(Map<String, dynamic> json, String key) {
  if (json[key] == null) return null;
  final value = json[key];
  if (value is! List) throw FormatException('Expected $key to be a list');
  return List.unmodifiable([
    for (final entry in value) DrawStroke.fromJson(_asMap(entry, '$key entry')),
  ]);
}

OnlineRole? _optionalAccusedRole(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null || value == 'none') return null;
  if (value is String) return OnlineRole.fromWire(value);
  throw FormatException('Expected $key to be a role or none');
}

String? _optionalOutcome(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value == null) return null;
  if (value is String &&
      (value == 'caught' || value == 'escaped' || value == 'timeout')) {
    return value;
  }
  throw FormatException('Expected $key to be caught, escaped or timeout');
}

Map<String, int> _intMap(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! Map) throw FormatException('Expected $key to be a map');
  final result = <String, int>{};
  for (final entry in value.entries) {
    if (entry.key is! String || entry.value is! num) {
      throw FormatException('Expected $key to map ids to numbers');
    }
    result[entry.key as String] = (entry.value as num).toInt();
  }
  return result;
}

Map<String, OnlineRole> _optionalRoleMap(
  Map<String, dynamic> json,
  String key,
) {
  final value = json[key];
  if (value == null) return const {};
  if (value is! Map) throw FormatException('Expected $key to be a map');
  final result = <String, OnlineRole>{};
  for (final entry in value.entries) {
    if (entry.key is! String || entry.value is! String) {
      throw FormatException('Expected $key to map ids to roles');
    }
    result[entry.key as String] = OnlineRole.fromWire(entry.value as String);
  }
  return Map.unmodifiable(result);
}

ServerMessage? serverMessageFromJson(Map<String, dynamic> json) {
  final type = _string(json, 'type');
  return switch (type) {
    'joined' => JoinedMessage.fromJson(json),
    'lobby' => LobbyMessage.fromJson(json),
    'card' => CardMessage.fromJson(json),
    'phase' => PhaseMessage.fromJson(json),
    'ready' => ReadyStateMessage.fromJson(json),
    'clue' => ClueBroadcastMessage.fromJson(json),
    'vote' => VoteBroadcastMessage.fromJson(json),
    'eliminated' => EliminatedMessage.fromJson(json),
    'guessResult' => GuessResultMessage.fromJson(json),
    'result' => ResultMessage.fromJson(json),
    'final' => FinalMessage.fromJson(json),
    'chat' => ChatBroadcastMessage.fromJson(json),
    'system' => SystemMessage.fromJson(json),
    'roomClosed' => RoomClosedMessage.fromJson(json),
    'voiceSignal' => VoiceSignalBroadcastMessage.fromJson(json),
    'error' => ErrorMessage.fromJson(json),
    'pong' => const PongMessage(),
    _ => null,
  };
}

ServerMessage? parseServerMessage(String raw) {
  final decoded = jsonDecode(raw);
  return serverMessageFromJson(_asMap(decoded, 'message'));
}

/* ---------------------------------- HTTP --------------------------------- */

Future<Object?> _requestJson({
  required String method,
  required String baseUrl,
  required String path,
  String? body,
  HttpClient? client,
}) async {
  final ownClient = client == null;
  final http =
      client ?? (HttpClient()..connectionTimeout = const Duration(seconds: 15));
  try {
    final normalizedBase = baseUrl.replaceAll(RegExp(r'/+$'), '');
    final uri = Uri.parse('$normalizedBase$path');
    final request = await http.openUrl(method, uri);
    request.headers.set(HttpHeaders.acceptHeader, 'application/json');
    if (body != null) {
      request.headers.set(
        HttpHeaders.contentTypeHeader,
        'application/json; charset=utf-8',
      );
      request.write(body);
    }
    final response = await request.close();
    final text = await utf8.decoder.bind(response).join();
    Object? decoded;
    if (text.trim().isNotEmpty) {
      try {
        decoded = jsonDecode(text);
      } on FormatException {
        decoded = null;
      }
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw _apiErrorFromResponse(response.statusCode, decoded);
    }
    if (decoded == null) {
      throw const OnlineApiException(
        0,
        'protocol',
        'El servidor envió una respuesta inválida',
      );
    }
    return decoded;
  } on OnlineApiException {
    rethrow;
  } on TimeoutException {
    throw const OnlineApiException(
      0,
      'network',
      'No se pudo conectar con el servidor. Revisá tu conexión.',
    );
  } on IOException {
    // Sockets, HTTP and TLS handshakes cut by a bad network.
    throw const OnlineApiException(
      0,
      'network',
      'No se pudo conectar con el servidor. Revisá tu conexión.',
    );
  } finally {
    if (ownClient) http.close(force: true);
  }
}

OnlineApiException _apiErrorFromResponse(int status, Object? decoded) {
  var code = 'http_error';
  String? serverMessage;
  if (decoded is Map) {
    final error = decoded['error'];
    if (error is Map) {
      final rawCode = error['code'];
      final rawMessage = error['message'];
      if (rawCode is String && rawCode.isNotEmpty) code = rawCode;
      if (rawMessage is String && rawMessage.trim().isNotEmpty) {
        serverMessage = rawMessage.trim();
      }
    }
  }
  final message =
      serverMessage ??
      (code == 'http_error'
          ? 'Error del servidor ($status)'
          : onlineErrorMessageEs(code));
  return OnlineApiException(status, code, message);
}

Future<String> _createRoom({
  required String baseUrl,
  HttpClient? client,
}) async {
  final decoded = await _requestJson(
    method: 'POST',
    baseUrl: baseUrl,
    path: '/api/rooms',
    body: '{}',
    client: client,
  );
  return _string(_asMap(decoded, 'createRoom'), 'code');
}

Future<RoomInfo> _roomInfo({
  required String code,
  required String baseUrl,
  HttpClient? client,
}) async {
  final decoded = await _requestJson(
    method: 'GET',
    baseUrl: baseUrl,
    path: '/api/rooms/${Uri.encodeComponent(code)}',
    client: client,
  );
  return RoomInfo.fromJson(_asMap(decoded, 'roomInfo'));
}

Future<List<CategoryInfo>> _categories({
  required String baseUrl,
  HttpClient? client,
}) async {
  final decoded = await _requestJson(
    method: 'GET',
    baseUrl: baseUrl,
    path: '/api/categories',
    client: client,
  );
  if (decoded is! List) {
    throw const OnlineApiException(
      0,
      'protocol',
      'El servidor envió una respuesta inválida',
    );
  }
  return List.unmodifiable([
    for (final entry in decoded)
      CategoryInfo.fromJson(_asMap(entry, 'category')),
  ]);
}

Future<String> createRoom({
  String baseUrl = defaultOnlineBaseUrl,
  HttpClient? client,
}) => _createRoom(baseUrl: baseUrl, client: client);

Future<RoomInfo> roomInfo(
  String code, {
  String baseUrl = defaultOnlineBaseUrl,
  HttpClient? client,
}) => _roomInfo(code: code, baseUrl: baseUrl, client: client);

Future<List<CategoryInfo>> categories({
  String baseUrl = defaultOnlineBaseUrl,
  HttpClient? client,
}) => _categories(baseUrl: baseUrl, client: client);

class OnlineApi {
  const OnlineApi({this.baseUrl = defaultOnlineBaseUrl});

  final String baseUrl;

  Future<String> createRoom() => _createRoom(baseUrl: baseUrl);

  Future<RoomInfo> roomInfo(String code) =>
      _roomInfo(code: code, baseUrl: baseUrl);

  Future<List<CategoryInfo>> categories() => _categories(baseUrl: baseUrl);
}

/* --------------------------------- client -------------------------------- */

sealed class OnlineEvent {
  const OnlineEvent();
}

class ServerEvent extends OnlineEvent {
  const ServerEvent(this.message);
  final ServerMessage message;
}

class ConnectionEvent extends OnlineEvent {
  const ConnectionEvent({required this.status, this.attempt, this.delayMs});

  final OnlineConnectionStatus status;
  final int? attempt;
  final int? delayMs;
}

class ProtocolErrorEvent extends OnlineEvent {
  const ProtocolErrorEvent(this.message);
  final String message;
}

abstract class OnlineClientBase {
  Stream<OnlineEvent> get events;
  OnlineConnectionStatus get status;
  String? get token;
  String? get playerId;
  void connect(String code, String name, {String? token});
  bool send(ClientMessage message);
  Future<void> close();
}

String buildOnlineSocketUrl(String baseUrl, String code) {
  var socketBase = baseUrl.replaceAll(RegExp(r'/+$'), '');
  if (socketBase.startsWith('https://')) {
    socketBase = 'wss://${socketBase.substring('https://'.length)}';
  } else if (socketBase.startsWith('http://')) {
    socketBase = 'ws://${socketBase.substring('http://'.length)}';
  }
  return '$socketBase/api/rooms/${Uri.encodeComponent(code)}/ws';
}

class _Credentials {
  const _Credentials(this.code, this.name, this.token);

  final String code;
  final String name;
  final String? token;
}

class OnlineClient implements OnlineClientBase {
  OnlineClient({
    OnlineApi? api,
    String baseUrl = defaultOnlineBaseUrl,
    this.reconnectBaseDelay = const Duration(seconds: 1),
    this.reconnectMaxDelay = const Duration(seconds: 10),
    this.pingInterval = const Duration(seconds: 25),
    this.pongTimeout = const Duration(seconds: 10),
  }) : _api = api ?? OnlineApi(baseUrl: baseUrl);

  final OnlineApi _api;
  final Duration reconnectBaseDelay;
  final Duration reconnectMaxDelay;
  final Duration pingInterval;
  final Duration pongTimeout;
  final StreamController<OnlineEvent> _events =
      StreamController<OnlineEvent>.broadcast();

  WebSocket? _socket;
  StreamSubscription<dynamic>? _socketSubscription;
  _Credentials? _credentials;
  bool _manualClose = true;
  Timer? _reconnectTimer;
  int _attempt = 0;
  int _generation = 0;
  OnlineConnectionStatus _status = OnlineConnectionStatus.idle;
  String? _token;
  String? _playerId;
  Timer? _pingTimer;
  Timer? _pongTimer;
  bool _seenPong = false;
  bool _joined = false;

  @override
  Stream<OnlineEvent> get events => _events.stream;

  @override
  OnlineConnectionStatus get status => _status;

  @override
  String? get token => _token;

  @override
  String? get playerId => _playerId;

  int _delayMsFor(int attempt) {
    final base = reconnectBaseDelay.inMilliseconds;
    final maxDelay = reconnectMaxDelay.inMilliseconds;
    final exponent = attempt < 1 ? 0 : attempt - 1;
    var delay = base;
    for (var i = 0; i < exponent && delay < maxDelay; i++) {
      delay *= 2;
    }
    if (delay > maxDelay) return maxDelay;
    if (delay < 0) return base;
    return delay;
  }

  @override
  void connect(String code, String name, {String? token}) {
    _clearReconnectTimer();
    _generation += 1;
    final generation = _generation;
    _closeCurrentSocket();
    _credentials = _Credentials(code, name, token);
    _token = token;
    _playerId = null;
    _attempt = 0;
    _manualClose = false;
    _setStatus(OnlineConnectionStatus.connecting);
    unawaited(_openSocket(generation));
  }

  @override
  bool send(ClientMessage message) {
    final socket = _socket;
    if (socket == null || socket.readyState != WebSocket.open) return false;
    try {
      socket.add(message.encode());
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> close() async {
    _manualClose = true;
    _clearReconnectTimer();
    _generation += 1;
    _credentials = null;
    _token = null;
    _playerId = null;
    _attempt = 0;
    await _closeCurrentSocket();
    _setStatus(OnlineConnectionStatus.closed);
  }

  Future<void> _openSocket(int generation) async {
    final credentials = _credentials;
    if (credentials == null || _manualClose || generation != _generation) {
      return;
    }
    final url = buildOnlineSocketUrl(_api.baseUrl, credentials.code);
    WebSocket socket;
    try {
      socket = await WebSocket.connect(url);
    } catch (_) {
      if (generation != _generation || _manualClose) return;
      await _handleConnectFailure(generation, credentials);
      return;
    }
    if (generation != _generation || _manualClose) {
      try {
        await socket.close(1000, 'leave');
      } catch (_) {
        // Already closed.
      }
      return;
    }
    _socket = socket;
    _joined = false;
    _seenPong = false;
    void ended() {
      if (generation != _generation || _socket != socket) return;
      _stopHeartbeat();
      _socket = null;
      _socketSubscription = null;
      _onSocketEnded(socket.closeCode);
    }

    _socketSubscription = socket.listen(
      (dynamic data) {
        if (generation != _generation || _socket != socket) return;
        // Any frame proves the connection is alive.
        _pongTimer?.cancel();
        _pongTimer = null;
        _onFrame(data);
      },
      onDone: ended,
      onError: (Object _) => ended(),
      cancelOnError: true,
    );
    _setStatus(OnlineConnectionStatus.connected);
    send(
      JoinMessage(
        name: credentials.name,
        token: _token,
        caps: onlineClientCaps,
      ),
    );
    _pingTimer = Timer.periodic(pingInterval, (_) => _ping());
  }

  void _ping() {
    if (!send(const PingMessage())) return;
    // A server that never answered a ping may not support the heartbeat.
    if (!_seenPong || _pongTimer != null) return;
    _pongTimer = Timer(pongTimeout, _onPongTimeout);
  }

  void _onPongTimeout() {
    _pongTimer = null;
    // Not awaited: the close handshake of a dead socket never completes.
    unawaited(_closeCurrentSocket());
    _onSocketEnded(null);
  }

  void _stopHeartbeat() {
    _pingTimer?.cancel();
    _pingTimer = null;
    _pongTimer?.cancel();
    _pongTimer = null;
  }

  Future<void> _handleConnectFailure(
    int generation,
    _Credentials credentials,
  ) async {
    try {
      final info = await _api.roomInfo(credentials.code);
      if (generation != _generation || _manualClose) return;
      if (!info.exists) {
        _emitFatalError('not_found');
        return;
      }
    } on OnlineApiException catch (error) {
      if (generation != _generation || _manualClose) return;
      if (error.code == 'not_found' || error.status == 404) {
        _emitFatalError('not_found');
        return;
      }
      // Console/network hiccup: keep trying with backoff.
    } catch (_) {
      // Whatever went wrong, giving up would leave the player stuck.
    }
    if (generation != _generation || _manualClose) return;
    _scheduleReconnect();
  }

  void _emitFatalError(String code, [String? message]) {
    final text = onlineErrorMessageEs(code, message);
    _events.add(ServerEvent(ErrorMessage(code: code, message: text)));
    _manualClose = true;
    _clearReconnectTimer();
    _credentials = null;
    _token = null;
    _playerId = null;
    _setStatus(OnlineConnectionStatus.closed);
  }

  void _onSocketEnded(int? closeCode) {
    if (_manualClose) {
      _setStatus(OnlineConnectionStatus.closed);
      return;
    }
    if (closeCode == onlineCloseReplaced) {
      _manualClose = true;
      _clearReconnectTimer();
      _credentials = null;
      _token = null;
      _playerId = null;
      _setStatus(OnlineConnectionStatus.replaced);
      return;
    }
    // The upgrade can succeed for a room that does not exist, so ask before
    // retrying a socket that never joined.
    final credentials = _credentials;
    if (credentials != null &&
        (!_joined || closeCode == onlineCloseRoomNotFound)) {
      _setStatus(OnlineConnectionStatus.reconnecting, attempt: _attempt + 1);
      unawaited(_handleConnectFailure(_generation, credentials));
      return;
    }
    _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_manualClose || _credentials == null || _reconnectTimer != null) {
      return;
    }
    _attempt += 1;
    final delayMs = _delayMsFor(_attempt);
    final attempt = _attempt;
    _setStatus(
      OnlineConnectionStatus.reconnecting,
      attempt: attempt,
      delayMs: delayMs,
    );
    _reconnectTimer = Timer(Duration(milliseconds: delayMs), () {
      _reconnectTimer = null;
      if (_manualClose || _credentials == null) return;
      unawaited(_openSocket(_generation));
    });
  }

  void _clearReconnectTimer() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  Future<void> _closeCurrentSocket() async {
    _stopHeartbeat();
    final socket = _socket;
    final subscription = _socketSubscription;
    _socket = null;
    _socketSubscription = null;
    if (subscription != null) {
      await subscription.cancel();
    }
    if (socket == null) return;
    try {
      await socket.close(1000, 'leave');
    } catch (_) {
      // May already be closed.
    }
  }

  void _onFrame(dynamic data) {
    String raw;
    if (data is String) {
      raw = data;
    } else if (data is List<int>) {
      raw = utf8.decode(data);
    } else {
      _events.add(
        const ProtocolErrorEvent('El servidor envió un mensaje inválido'),
      );
      return;
    }
    ServerMessage? message;
    try {
      message = parseServerMessage(raw);
    } on FormatException {
      _events.add(
        const ProtocolErrorEvent('El servidor envió un mensaje inválido'),
      );
      return;
    } on TypeError {
      _events.add(
        const ProtocolErrorEvent('El servidor envió un mensaje inválido'),
      );
      return;
    }
    if (message == null) return;
    if (message is RoomClosedMessage) {
      _manualClose = true;
      _clearReconnectTimer();
      _credentials = null;
      _token = null;
      _playerId = null;
      _events.add(ServerEvent(message));
      unawaited(_closeCurrentSocket());
      _setStatus(OnlineConnectionStatus.closed);
      return;
    }
    if (message is PongMessage) {
      _seenPong = true;
      return;
    }
    if (message is JoinedMessage) {
      _joined = true;
      _token = message.token;
      _playerId = message.playerId;
      _attempt = 0;
    }
    _events.add(ServerEvent(message));
  }

  void _setStatus(OnlineConnectionStatus status, {int? attempt, int? delayMs}) {
    _status = status;
    _events.add(
      ConnectionEvent(status: status, attempt: attempt, delayMs: delayMs),
    );
  }
}
