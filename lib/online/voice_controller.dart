import 'dart:async';

import 'package:flutter/foundation.dart';

import 'online_api.dart';
import 'voice_rtc.dart';

typedef VoiceMessageSender = bool Function(ClientMessage message);
typedef VoiceNameResolver = String Function(String playerId);

class _VoicePeer {
  _VoicePeer({required this.playerId});

  final String playerId;
  VoicePeerState state = VoicePeerState.connecting;
  VoicePeerConnection? connection;
  StreamSubscription<VoicePeerState>? subscription;
  Timer? timeout;
  Future<void>? init;
  bool removed = false;
  bool offerSent = false;
  bool remoteSet = false;

  /// Recovery after a lost connection (F15).
  Timer? grace;
  Timer? recovery;
  bool backingOff = false;
  int restarts = 0;
  String? lastOfferSdp;
  Future<void> signaling = Future<void>.value();

  void cancelTimers() {
    timeout?.cancel();
    timeout = null;
    grace?.cancel();
    grace = null;
    recovery?.cancel();
    recovery = null;
    backingOff = false;
  }
}

/// Peer-to-peer audio mesh (S45) driven by the room's `voice` membership and
/// `voiceSignal` relays. All WebRTC calls go through [VoiceRtcEngine] so the
/// mesh rules can be tested without the plugin.
class VoiceController extends ChangeNotifier {
  VoiceController({
    required this.engine,
    required this.send,
    required this.playerName,
    this.connectTimeout = voiceConnectTimeout,
    this.usageInterval = const Duration(seconds: 3),
  });

  static const String micPermissionError =
      'No pudimos usar el micrófono. Dale permiso en Ajustes.';

  final VoiceRtcEngine engine;
  final VoiceMessageSender send;
  final VoiceNameResolver playerName;
  final Duration connectTimeout;
  final Duration usageInterval;
  final Map<String, _VoicePeer> _peers = {};

  List<VoiceMember> _members = const [];
  VoiceLocalStream? _local;
  Timer? _usageTimer;
  bool _active = false;
  bool _busy = false;
  bool _muted = false;
  bool _confirmedInServer = false;
  bool _autoLeaveSent = false;
  String? _selfId;
  String? _error;
  double _usageMb = 0;
  int _generation = 0;
  bool _disposed = false;

  bool get active => _active;
  bool get muted => _muted;
  bool get busy => _busy;
  double get usageMb => _usageMb;
  String get usageLabel => '≈ ${_usageMb.toStringAsFixed(1)} MB';
  bool get confirmedInServer => _confirmedInServer;
  List<VoiceMember> get members => _members;

  String? get error {
    final direct = _error;
    if (direct != null) return direct;
    for (final peer in _peers.values) {
      if (peer.state == VoicePeerState.failed) {
        return _failedMessage(peer.playerId);
      }
    }
    return null;
  }

  String _failedMessage(String playerId) =>
      'No se pudo conectar el audio con ${playerName(playerId)}';

  VoiceMember? memberFor(String playerId) {
    for (final member in _members) {
      if (member.playerId == playerId) return member;
    }
    return null;
  }

  VoicePeerState? peerStateFor(String playerId) => _peers[playerId]?.state;

  Future<void> enable() async {
    if (_active || _busy || _disposed) return;
    final generation = _generation;
    _busy = true;
    _error = null;
    _notify();
    try {
      final local = await engine.captureMicrophone();
      if (_disposed || generation != _generation) {
        await _disposeLocal(local);
        return;
      }
      _local = local;
      _active = true;
      _busy = false;
      _muted = false;
      _confirmedInServer = false;
      _autoLeaveSent = false;
      _usageMb = 0;
      send(const VoiceJoinMessage());
      _ensureUsageTimer();
      _notify();
    } catch (_) {
      if (_disposed || generation != _generation) return;
      _busy = false;
      _active = false;
      _error = micPermissionError;
      _notify();
    }
  }

  Future<void> disable() async {
    if (!_active && !_busy && _local == null && _peers.isEmpty) return;
    send(const VoiceLeaveMessage());
    _autoLeaveSent = false;
    _generation++;
    final selfId = _selfId;
    if (selfId != null) {
      _members = List.unmodifiable([
        for (final member in _members)
          if (member.playerId != selfId) member,
      ]);
    }
    _error = null;
    await _teardown(clearMembers: false);
  }

  Future<void> toggleMute() => setMuted(!_muted);

  Future<void> setMuted(bool value) async {
    if (!_active || _muted == value || _disposed) return;
    _muted = value;
    send(VoiceMuteMessage(muted: value));
    final local = _local;
    if (local != null) {
      try {
        await local.setMuted(value);
      } catch (_) {
        // The UI still reflects the requested mute; the server knows too.
      }
    }
    _notify();
  }

  /// Called on every server `lobby` message with the optional `voice` list.
  void onLobbyVoice(List<VoiceMember> members, {required String? selfId}) {
    if (_disposed) return;
    _selfId = selfId;
    _members = List.unmodifiable(members);
    final ids = {for (final member in members) member.playerId};
    if (selfId != null && !ids.contains(selfId)) {
      _autoLeaveSent = false;
    }

    final removed = [
      for (final id in _peers.keys)
        if (!ids.contains(id)) id,
    ];
    for (final id in removed) {
      _removePeer(id);
    }

    if (!_active) {
      if (selfId != null && ids.contains(selfId) && !_autoLeaveSent) {
        _autoLeaveSent = true;
        send(const VoiceLeaveMessage());
      }
      _notify();
      return;
    }

    if (selfId == null || !ids.contains(selfId)) {
      if (_confirmedInServer) {
        // The server dropped us from the voice list; stop local audio too.
        _confirmedInServer = false;
        _generation++;
        unawaited(_teardown(clearMembers: false));
      } else {
        _notify();
      }
      return;
    }

    _confirmedInServer = true;
    final myIndex = members.indexWhere((member) => member.playerId == selfId);
    for (final member in members) {
      if (member.playerId == selfId) continue;
      final peerIndex = members.indexWhere(
        (candidate) => candidate.playerId == member.playerId,
      );
      final iOffer = myIndex > peerIndex;
      final existing = _peers[member.playerId];
      if (existing == null) {
        final peer = _ensurePeer(member.playerId);
        if (iOffer) unawaited(_sendOffer(peer));
      }
    }
    _notify();
  }

  /// Called for a server `voiceSignal` relayed only to us.
  void onSignal(String from, VoiceSignalData data) {
    if (_disposed || !_active) return;
    if (memberFor(from) == null) return;
    if (data.kind == VoiceSignalKind.offer) {
      final peer = _peers[from] ?? _ensurePeer(from);
      // Offers are applied one at a time: an ICE restart may follow closely.
      peer.signaling = peer.signaling.then((_) => _handleOffer(peer, data));
      return;
    }
    final peer = _peers[from];
    if (peer == null) return;
    unawaited(_handleAnswer(peer, data));
  }

  /// Roll back an optimistic join rejected by the server (`voice_full`).
  void onJoinRejected() {
    if (_disposed) return;
    if (!_active && !_busy && _local == null && _peers.isEmpty) return;
    _generation++;
    _autoLeaveSent = false;
    _error = null;
    unawaited(_teardown(clearMembers: true));
  }

  Future<void> refreshUsage() async {
    if (_disposed) return;
    var total = 0;
    for (final peer in _peers.values.toList()) {
      final connection = peer.connection;
      if (connection == null) continue;
      try {
        total += await connection.getBytesTransferred();
      } catch (_) {
        // Ignore a peer that just closed.
      }
    }
    final mb = total / (1024 * 1024);
    if ((mb - _usageMb).abs() > 0.0001) {
      _usageMb = mb;
      _notify();
    }
  }

  /// Cleanup for room leave / room closed: closes everything without sending.
  void reset() {
    _generation++;
    _autoLeaveSent = false;
    _error = null;
    _selfId = null;
    _members = const [];
    unawaited(_teardown(clearMembers: true));
    _notify();
  }

  _VoicePeer _ensurePeer(String playerId) {
    final existing = _peers[playerId];
    if (existing != null) return existing;
    final peer = _VoicePeer(playerId: playerId);
    _peers[playerId] = peer;
    peer.timeout = Timer(connectTimeout, () {
      if (_disposed || peer.removed || !identical(_peers[playerId], peer)) {
        return;
      }
      if (peer.state == VoicePeerState.connecting) {
        _failPeer(peer);
      }
    });
    peer.init = _openPeer(peer);
    return peer;
  }

  Future<void> _openPeer(_VoicePeer peer) async {
    try {
      final connection = await engine.createPeerConnection(
        iceServers: voiceIceServers,
      );
      if (_disposed ||
          peer.removed ||
          !_active ||
          !identical(_peers[peer.playerId], peer)) {
        await _safeClose(connection);
        return;
      }
      peer.connection = connection;
      peer.subscription = connection.states.listen(
        (state) => _onPeerState(peer, state),
      );
      final local = _local;
      if (local != null) await connection.attachLocalStream(local);
    } catch (_) {
      if (!_disposed &&
          !peer.removed &&
          identical(_peers[peer.playerId], peer)) {
        _failPeer(peer);
      }
    }
  }

  Future<void> _sendOffer(_VoicePeer peer) async {
    try {
      await peer.init;
      final connection = peer.connection;
      if (connection == null ||
          _disposed ||
          peer.removed ||
          !_active ||
          peer.offerSent ||
          !identical(_peers[peer.playerId], peer)) {
        return;
      }
      peer.offerSent = true;
      final sdp = await connection.createOffer();
      if (_disposed ||
          peer.removed ||
          !_active ||
          !identical(_peers[peer.playerId], peer)) {
        return;
      }
      send(
        VoiceSignalMessage(
          to: peer.playerId,
          data: VoiceSignalData(kind: VoiceSignalKind.offer, sdp: sdp),
        ),
      );
    } catch (_) {
      if (!_disposed &&
          !peer.removed &&
          identical(_peers[peer.playerId], peer)) {
        _failPeer(peer);
      }
    }
  }

  Future<void> _handleOffer(_VoicePeer peer, VoiceSignalData data) async {
    try {
      await peer.init;
      final connection = peer.connection;
      if (connection == null ||
          _disposed ||
          peer.removed ||
          !_active ||
          peer.offerSent ||
          peer.lastOfferSdp == data.sdp ||
          !identical(_peers[peer.playerId], peer)) {
        return;
      }
      peer.lastOfferSdp = data.sdp;
      // A new offer during a recovery gives the offerer a fresh window.
      if (peer.recovery != null) _awaitRestart(peer);
      await connection.setRemoteDescription(VoiceSignalKind.offer, data.sdp);
      if (_disposed || peer.removed || !_active) return;
      final sdp = await connection.createAnswer();
      if (_disposed ||
          peer.removed ||
          !_active ||
          !identical(_peers[peer.playerId], peer)) {
        return;
      }
      send(
        VoiceSignalMessage(
          to: peer.playerId,
          data: VoiceSignalData(kind: VoiceSignalKind.answer, sdp: sdp),
        ),
      );
    } catch (_) {
      if (!_disposed &&
          !peer.removed &&
          identical(_peers[peer.playerId], peer)) {
        _failPeer(peer);
      }
    }
  }

  Future<void> _handleAnswer(_VoicePeer peer, VoiceSignalData data) async {
    try {
      await peer.init;
      final connection = peer.connection;
      if (connection == null ||
          _disposed ||
          peer.removed ||
          !_active ||
          peer.remoteSet ||
          !identical(_peers[peer.playerId], peer)) {
        return;
      }
      peer.remoteSet = true;
      await connection.setRemoteDescription(VoiceSignalKind.answer, data.sdp);
    } catch (_) {
      if (!_disposed &&
          !peer.removed &&
          identical(_peers[peer.playerId], peer)) {
        _failPeer(peer);
      }
    }
  }

  void _onPeerState(_VoicePeer peer, VoicePeerState state) {
    if (_disposed || peer.removed || !identical(_peers[peer.playerId], peer)) {
      return;
    }
    switch (state) {
      case VoicePeerState.connected:
        peer.state = VoicePeerState.connected;
        peer.cancelTimers();
        peer.restarts = 0;
        _notify();
      case VoicePeerState.connecting:
        if (peer.state != VoicePeerState.connected) {
          peer.state = VoicePeerState.connecting;
          _notify();
        }
      case VoicePeerState.disconnected:
        // Often transient: give it a moment before recovering.
        if (peer.recovery == null) {
          peer.grace ??= Timer(voiceDisconnectGrace, () => _recover(peer));
        }
      case VoicePeerState.failed:
        _recover(peer);
      case VoicePeerState.closed:
        _failPeer(peer);
    }
  }

  /// The side that made the offer restarts ICE; the other waits for it (F15).
  void _recover(_VoicePeer peer) {
    if (peer.removed) return;
    peer.grace?.cancel();
    peer.grace = null;
    peer.timeout?.cancel();
    peer.timeout = null;
    peer.state = VoicePeerState.connecting;
    if (!peer.offerSent) {
      if (peer.recovery == null) _awaitRestart(peer);
    } else if (!peer.backingOff) {
      _scheduleRestart(peer);
    }
    _notify();
  }

  void _awaitRestart(_VoicePeer peer) {
    peer.recovery?.cancel();
    peer.recovery = Timer(voiceRestartWindow, () => _failPeer(peer));
  }

  void _scheduleRestart(_VoicePeer peer) {
    peer.recovery?.cancel();
    if (peer.restarts >= voiceRestartBackoff.length) {
      _failPeer(peer);
      return;
    }
    peer.backingOff = true;
    peer.recovery = Timer(voiceRestartBackoff[peer.restarts], () {
      peer.backingOff = false;
      peer.restarts++;
      peer.recovery = Timer(voiceRestartTimeout, () => _scheduleRestart(peer));
      unawaited(_sendRestartOffer(peer));
    });
  }

  Future<void> _sendRestartOffer(_VoicePeer peer) async {
    final connection = peer.connection;
    if (connection == null) return;
    try {
      await connection.restartIce();
      final sdp = await connection.createOffer();
      if (_disposed || peer.removed || !_active) return;
      peer.remoteSet = false;
      send(
        VoiceSignalMessage(
          to: peer.playerId,
          data: VoiceSignalData(kind: VoiceSignalKind.offer, sdp: sdp),
        ),
      );
    } catch (_) {
      // The attempt timer moves on to the next one.
    }
  }

  void _failPeer(_VoicePeer peer) {
    if (peer.removed) return;
    _disposePeer(peer);
    peer.state = VoicePeerState.failed;
    // Keep the entry (state failed) so the roster still shows "sin audio"
    // until the player leaves voice or reconnects.
    _notify();
  }

  void _removePeer(String playerId) {
    final peer = _peers.remove(playerId);
    if (peer != null) _disposePeer(peer);
  }

  void _disposePeer(_VoicePeer peer) {
    peer.removed = true;
    peer.cancelTimers();
    final subscription = peer.subscription;
    peer.subscription = null;
    if (subscription != null) unawaited(subscription.cancel());
    final connection = peer.connection;
    if (connection != null) unawaited(_safeClose(connection));
  }

  Future<void> _teardown({required bool clearMembers}) async {
    _cancelTimers();
    final local = _local;
    _local = null;
    final peers = _peers.values.toList();
    _peers.clear();
    _active = false;
    _busy = false;
    _muted = false;
    _confirmedInServer = false;
    _usageMb = 0;
    if (clearMembers) {
      _members = const [];
      _selfId = null;
    }
    for (final peer in peers) {
      _disposePeer(peer);
    }
    if (local != null) await _disposeLocal(local);
    _notify();
  }

  void _ensureUsageTimer() {
    _usageTimer ??= Timer.periodic(usageInterval, (_) {
      unawaited(refreshUsage());
    });
  }

  void _cancelTimers() {
    _usageTimer?.cancel();
    _usageTimer = null;
  }

  Future<void> _safeClose(VoicePeerConnection connection) async {
    try {
      await connection.close();
    } catch (_) {
      // Already closed.
    }
  }

  Future<void> _disposeLocal(VoiceLocalStream local) async {
    try {
      await local.dispose();
    } catch (_) {
      // Already released.
    }
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    _cancelTimers();
    final local = _local;
    _local = null;
    final peers = _peers.values.toList();
    _peers.clear();
    _active = false;
    _busy = false;
    _muted = false;
    for (final peer in peers) {
      _disposePeer(peer);
    }
    if (local != null) unawaited(_disposeLocal(local));
    super.dispose();
  }
}
