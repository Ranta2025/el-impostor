import 'online_api.dart';

/// Public STUN servers only (S45): no TURN, no secrets.
const List<Map<String, dynamic>> voiceIceServers = [
  {'urls': 'stun:stun.cloudflare.com:3478'},
  {'urls': 'stun:stun.l.google.com:19302'},
];

/// Non-trickle ICE: wait for gathering to finish, but never hang forever.
const Duration voiceIceGatherTimeout = Duration(seconds: 3);

/// How long a peer may stay connecting before we tell the player it failed.
const Duration voiceConnectTimeout = Duration(seconds: 20);

/// How long a dropped peer may recover on its own before it counts as failed.
const Duration voiceDisconnectGrace = Duration(seconds: 5);

/// Wait before each ICE restart offer; its length is the number of attempts.
const List<Duration> voiceRestartBackoff = [
  Duration(seconds: 1),
  Duration(seconds: 2),
  Duration(seconds: 4),
];

/// How long one ICE restart may take to reconnect.
const Duration voiceRestartTimeout = Duration(seconds: 10);

/// How long the answering side waits for the offerer to fix the connection.
const Duration voiceRestartWindow = Duration(seconds: 45);

enum VoicePeerState { connecting, connected, failed, disconnected, closed }

abstract class VoiceLocalStream {
  Future<void> setMuted(bool muted);
  Future<void> dispose();
}

abstract class VoicePeerConnection {
  Future<void> attachLocalStream(VoiceLocalStream stream);

  /// Makes the next [createOffer] restart ICE on this connection (F15).
  Future<void> restartIce();
  Future<String> createOffer();
  Future<String> createAnswer();
  Future<void> setRemoteDescription(VoiceSignalKind kind, String sdp);
  Stream<VoicePeerState> get states;
  Future<int> getBytesTransferred();
  Future<void> close();
}

abstract class VoiceRtcEngine {
  Future<VoiceLocalStream> captureMicrophone();

  Future<VoicePeerConnection> createPeerConnection({
    required List<Map<String, dynamic>> iceServers,
  });
}
