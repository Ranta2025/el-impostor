import 'dart:async';

import 'package:flutter_webrtc/flutter_webrtc.dart' as rtc;

import 'online_api.dart';
import 'voice_rtc.dart';

/// Real WebRTC engine backed by flutter_webrtc (S45).
class FlutterVoiceRtcEngine implements VoiceRtcEngine {
  @override
  Future<VoiceLocalStream> captureMicrophone() async {
    final stream = await rtc.navigator.mediaDevices.getUserMedia({
      'audio': true,
      'video': false,
    });
    await rtc.Helper.setSpeakerphoneOn(true);
    return _FlutterVoiceLocalStream(stream);
  }

  @override
  Future<VoicePeerConnection> createPeerConnection({
    required List<Map<String, dynamic>> iceServers,
  }) async {
    final pc = await rtc.createPeerConnection({
      'iceServers': iceServers,
      'sdpSemantics': 'unified-plan',
    });
    return _FlutterVoicePeerConnection(pc);
  }
}

class _FlutterVoiceLocalStream implements VoiceLocalStream {
  _FlutterVoiceLocalStream(this._stream);

  final rtc.MediaStream _stream;

  @override
  Future<void> setMuted(bool muted) async {
    for (final track in _stream.getAudioTracks()) {
      track.enabled = !muted;
    }
  }

  @override
  Future<void> dispose() async {
    for (final track in _stream.getTracks()) {
      try {
        await track.stop();
      } catch (_) {
        // Track may already be stopped.
      }
    }
    try {
      await _stream.dispose();
    } catch (_) {
      // Stream may already be released.
    }
  }
}

class _FlutterVoicePeerConnection implements VoicePeerConnection {
  _FlutterVoicePeerConnection(this._pc) {
    _pc.onConnectionState = _onConnectionState;
  }

  final rtc.RTCPeerConnection _pc;
  final StreamController<VoicePeerState> _states =
      StreamController<VoicePeerState>.broadcast();
  bool _closed = false;
  bool _negotiated = false;

  void _onConnectionState(rtc.RTCPeerConnectionState state) {
    final mapped = switch (state) {
      rtc.RTCPeerConnectionState.RTCPeerConnectionStateConnected =>
        VoicePeerState.connected,
      rtc.RTCPeerConnectionState.RTCPeerConnectionStateConnecting =>
        VoicePeerState.connecting,
      rtc.RTCPeerConnectionState.RTCPeerConnectionStateNew =>
        VoicePeerState.connecting,
      rtc.RTCPeerConnectionState.RTCPeerConnectionStateFailed =>
        VoicePeerState.failed,
      rtc.RTCPeerConnectionState.RTCPeerConnectionStateDisconnected =>
        VoicePeerState.disconnected,
      rtc.RTCPeerConnectionState.RTCPeerConnectionStateClosed =>
        VoicePeerState.closed,
    };
    if (!_states.isClosed) _states.add(mapped);
  }

  @override
  Stream<VoicePeerState> get states => _states.stream;

  @override
  Future<void> attachLocalStream(VoiceLocalStream stream) async {
    if (stream is! _FlutterVoiceLocalStream) {
      throw ArgumentError('Unsupported local stream');
    }
    for (final track in stream._stream.getAudioTracks()) {
      await _pc.addTrack(track, stream._stream);
    }
  }

  @override
  Future<void> restartIce() => _pc.restartIce();

  @override
  Future<String> createOffer() async {
    final offer = await _pc.createOffer({
      'offerToReceiveAudio': true,
      'offerToReceiveVideo': false,
    });
    return _setLocalAndGather(offer);
  }

  @override
  Future<String> createAnswer() async {
    final answer = await _pc.createAnswer({
      'offerToReceiveAudio': true,
      'offerToReceiveVideo': false,
    });
    return _setLocalAndGather(answer);
  }

  Future<String> _setLocalAndGather(
    rtc.RTCSessionDescription description,
  ) async {
    final done = Completer<void>();
    void check(rtc.RTCIceGatheringState? state) {
      if (state == rtc.RTCIceGatheringState.RTCIceGatheringStateComplete &&
          !done.isCompleted) {
        done.complete();
      }
    }

    _pc.onIceGatheringState = check;
    // On a renegotiation the state may still read "complete" from the previous
    // gathering, so only the event (or the timeout) is trusted.
    final renegotiation = _negotiated;
    _negotiated = true;
    final timer = Timer(voiceIceGatherTimeout, () {
      if (!done.isCompleted) done.complete();
    });
    try {
      await _pc.setLocalDescription(description);
      if (!renegotiation) check(await _pc.getIceGatheringState());
      await done.future;
    } finally {
      timer.cancel();
    }
    final local = await _pc.getLocalDescription();
    return local?.sdp ?? description.sdp ?? '';
  }

  @override
  Future<void> setRemoteDescription(VoiceSignalKind kind, String sdp) async {
    await _pc.setRemoteDescription(rtc.RTCSessionDescription(sdp, kind.wire));
  }

  @override
  Future<int> getBytesTransferred() async {
    final reports = await _pc.getStats();
    var total = 0;
    for (final report in reports) {
      if (report.type != 'outbound-rtp' && report.type != 'inbound-rtp') {
        continue;
      }
      final values = report.values;
      final sent = values['bytesSent'];
      if (sent is num) total += sent.toInt();
      final received = values['bytesReceived'];
      if (received is num) total += received.toInt();
    }
    return total;
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    try {
      await _pc.close();
    } catch (_) {
      // Already closed.
    }
    if (!_states.isClosed) {
      await _states.close();
    }
  }
}
