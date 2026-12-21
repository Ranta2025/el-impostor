import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/online/online_api.dart';
import 'package:impostor_app/online/online_controller.dart';
import 'package:impostor_app/online/voice_rtc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fakes.dart';
import 'test_helpers.dart';

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

class _VoiceHarness {
  _VoiceHarness({
    required this.controller,
    required this.client,
    required this.engine,
  });

  final OnlineController controller;
  final FakeOnlineClient client;
  final FakeVoiceRtcEngine engine;

  Future<void> join({
    String myId = 'p1',
    String myName = 'Ana',
    List<PublicPlayer> players = const [ana, beto, carla],
    List<VoiceMember> voice = const [],
  }) async {
    await controller.connectToRoom('ABC234', myName);
    client.simulateConnected(playerId: myId, token: 'tok-$myId');
    client.simulateJoined(
      code: 'ABC234',
      playerId: myId,
      name: myName,
      token: 'tok-$myId',
      hostId: 'p1',
    );
    client.simulateLobby(hostId: 'p1', players: players, voice: voice);
    await _flush();
  }

  void lobby({
    String hostId = 'p1',
    List<PublicPlayer> players = const [ana, beto, carla],
    required List<VoiceMember> voice,
  }) {
    client.simulateLobby(hostId: hostId, players: players, voice: voice);
  }
}

_VoiceHarness _harness() {
  SharedPreferences.setMockInitialValues({});
  final client = FakeOnlineClient();
  final engine = FakeVoiceRtcEngine();
  final controller = OnlineController(
    client: client,
    api: FakeOnlineApi(),
    voiceRtc: engine,
  );
  addTearDown(() async {
    controller.dispose();
    await client.dispose();
  });
  return _VoiceHarness(controller: controller, client: client, engine: engine);
}

void main() {
  group('OnlineController voice (S45)', () {
    test('later voice member offers to the earlier one', () async {
      final h = _harness();
      await h.join(myId: 'p2', myName: 'Beto');

      await h.controller.enableVoice();
      expect(h.controller.voice.active, isTrue);
      expect(h.engine.captureCalls, 1);
      expect(h.client.sent.whereType<VoiceJoinMessage>(), hasLength(1));

      h.lobby(
        players: const [ana, beto],
        voice: const [
          VoiceMember(playerId: 'p1', muted: false),
          VoiceMember(playerId: 'p2', muted: false),
        ],
      );
      await _flush();

      expect(h.engine.peers, hasLength(1));
      expect(h.engine.lastIceServers, voiceIceServers);
      final signal = h.client.sent.whereType<VoiceSignalMessage>().single;
      expect(signal.to, 'p1');
      expect(signal.data.kind, VoiceSignalKind.offer);
      expect(signal.data.sdp, 'offer-sdp');
      expect(h.controller.voiceStatusFor('p2'), 'con voz');
      expect(h.controller.voiceStatusFor('p1'), 'conectando');

      h.engine.peers.single.emitState(VoicePeerState.connected);
      await _flush();
      expect(h.controller.voiceStatusFor('p1'), 'con voz');
    });

    test('earlier voice member answers the later one offer', () async {
      final h = _harness();
      await h.join(myId: 'p1', myName: 'Ana');
      await h.controller.enableVoice();

      h.lobby(
        players: const [ana, beto],
        voice: const [
          VoiceMember(playerId: 'p1', muted: false),
          VoiceMember(playerId: 'p2', muted: false),
        ],
      );
      await _flush();
      expect(h.client.sent.whereType<VoiceSignalMessage>(), isEmpty);
      final peer = h.engine.peers.single;
      expect(h.controller.voiceStatusFor('p2'), 'conectando');

      h.client.emitMessage(
        const VoiceSignalBroadcastMessage(
          from: 'p2',
          data: VoiceSignalData(kind: VoiceSignalKind.offer, sdp: 'remote'),
        ),
      );
      await _flush();

      expect(peer.remoteDescriptions, [(VoiceSignalKind.offer, 'remote')]);
      final signal = h.client.sent.whereType<VoiceSignalMessage>().single;
      expect(signal.to, 'p2');
      expect(signal.data.kind, VoiceSignalKind.answer);
      expect(signal.data.sdp, 'answer-sdp');

      peer.emitState(VoicePeerState.connected);
      await _flush();
      expect(h.controller.voiceStatusFor('p2'), 'con voz');
    });

    test('mute disables the track and sends voiceMute', () async {
      final h = _harness();
      await h.join(myId: 'p1', myName: 'Ana');
      await h.controller.enableVoice();
      h.lobby(
        players: const [ana],
        voice: const [VoiceMember(playerId: 'p1', muted: false)],
      );
      await _flush();
      expect(h.controller.voiceStatusFor('p1'), 'con voz');

      await h.controller.toggleVoiceMute();
      expect(h.controller.voice.muted, isTrue);
      expect(h.engine.localStream!.muted, isTrue);
      expect(h.client.sent.whereType<VoiceMuteMessage>().last.muted, isTrue);
      expect(h.controller.voiceStatusFor('p1'), 'silenciado');

      await h.controller.toggleVoiceMute();
      expect(h.controller.voice.muted, isFalse);
      expect(h.engine.localStream!.muted, isFalse);
      expect(h.client.sent.whereType<VoiceMuteMessage>().last.muted, isFalse);
      expect(h.controller.voiceStatusFor('p1'), 'con voz');
    });

    testWidgets('peer connection times out after 20 s with Spanish error', (
      tester,
    ) async {
      final h = _harness();
      await h.controller.connectToRoom('ABC234', 'Ana');
      h.client.simulateConnected(playerId: 'p1', token: 'tok-p1');
      h.client.simulateJoined(
        code: 'ABC234',
        playerId: 'p1',
        name: 'Ana',
        token: 'tok-p1',
        hostId: 'p1',
      );
      h.client.simulateLobby(hostId: 'p1', players: const [ana, beto]);
      await tester.pump();
      await h.controller.enableVoice();
      await tester.pump();
      h.lobby(
        players: const [ana, beto],
        voice: const [
          VoiceMember(playerId: 'p1', muted: false),
          VoiceMember(playerId: 'p2', muted: false),
        ],
      );
      await tester.pump();
      expect(h.controller.voiceStatusFor('p2'), 'conectando');
      expect(h.controller.voice.error, isNull);

      await tester.pump(const Duration(seconds: 20));
      await tester.pump();

      expect(h.controller.voiceStatusFor('p2'), 'sin audio');
      expect(h.controller.voice.error, 'No se pudo conectar el audio con Beto');
      expect(h.engine.peers.single.closed, isTrue);

      await h.controller.disableVoice();
      await tester.pump();
    });

    test('mic denied shows the Spanish permission message', () async {
      final h = _harness();
      await h.join();
      h.engine.denyMic = true;

      await h.controller.enableVoice();
      expect(h.controller.voice.active, isFalse);
      expect(h.controller.voice.busy, isFalse);
      expect(
        h.controller.voice.error,
        'No pudimos usar el micrófono. Dale permiso en Ajustes.',
      );
      expect(h.client.sent.whereType<VoiceJoinMessage>(), isEmpty);
      expect(h.engine.peers, isEmpty);
    });

    test(
      'auto sends voiceLeave when the server lists me but local is off',
      () async {
        final h = _harness();
        await h.join(
          myId: 'p1',
          myName: 'Ana',
          voice: const [VoiceMember(playerId: 'p1', muted: false)],
        );
        expect(h.client.sent.whereType<VoiceLeaveMessage>(), hasLength(1));
        expect(h.client.sent.whereType<VoiceJoinMessage>(), isEmpty);
        expect(h.engine.captureCalls, 0);

        h.lobby(
          players: const [ana, beto],
          voice: const [
            VoiceMember(playerId: 'p1', muted: false),
            VoiceMember(playerId: 'p2', muted: false),
          ],
        );
        await _flush();
        expect(h.client.sent.whereType<VoiceLeaveMessage>(), hasLength(1));
      },
    );

    test('reconnect keeps local voice and peer connections alive', () async {
      final h = _harness();
      await h.join(myId: 'p1', myName: 'Ana');
      await h.controller.enableVoice();
      h.lobby(
        players: const [ana, beto],
        voice: const [
          VoiceMember(playerId: 'p1', muted: false),
          VoiceMember(playerId: 'p2', muted: false),
        ],
      );
      await _flush();
      final peer = h.engine.peers.single;
      peer.emitState(VoicePeerState.connected);
      await _flush();
      expect(h.controller.voiceStatusFor('p2'), 'con voz');
      final sentBefore = h.client.sent.length;

      h.client.simulateReconnecting(attempt: 1);
      await _flush();
      expect(h.controller.voice.active, isTrue);
      expect(peer.closed, isFalse);
      expect(h.engine.peers, hasLength(1));

      h.client.simulateConnected(playerId: 'p1', token: 'tok-p1');
      h.client.simulateJoined(
        code: 'ABC234',
        playerId: 'p1',
        name: 'Ana',
        token: 'tok-p1',
        hostId: 'p1',
      );
      h.lobby(
        players: const [ana, beto],
        voice: const [
          VoiceMember(playerId: 'p1', muted: false),
          VoiceMember(playerId: 'p2', muted: false),
        ],
      );
      await _flush();

      expect(h.controller.voice.active, isTrue);
      expect(peer.closed, isFalse);
      expect(h.engine.peers, hasLength(1));
      expect(h.controller.voiceStatusFor('p2'), 'con voz');
      final sentAfter = h.client.sent.sublist(sentBefore);
      expect(sentAfter.whereType<VoiceLeaveMessage>(), isEmpty);
      expect(sentAfter.whereType<VoiceJoinMessage>(), isEmpty);
    });

    test('removing a voice member closes its peer and clears status', () async {
      final h = _harness();
      await h.join(myId: 'p1', myName: 'Ana');
      await h.controller.enableVoice();
      h.lobby(
        players: const [ana, beto],
        voice: const [
          VoiceMember(playerId: 'p1', muted: false),
          VoiceMember(playerId: 'p2', muted: false),
        ],
      );
      await _flush();
      final peer = h.engine.peers.single;
      peer.emitState(VoicePeerState.connected);
      await _flush();
      expect(h.controller.voiceStatusFor('p2'), 'con voz');

      h.lobby(
        players: const [ana],
        voice: const [VoiceMember(playerId: 'p1', muted: false)],
      );
      await _flush();
      expect(peer.closed, isTrue);
      expect(h.controller.voiceStatusFor('p2'), isNull);
    });

    test('other members muted flag is reflected in their indicator', () async {
      final h = _harness();
      await h.join(myId: 'p1', myName: 'Ana');
      await h.controller.enableVoice();
      h.lobby(
        players: const [ana, beto],
        voice: const [
          VoiceMember(playerId: 'p1', muted: false),
          VoiceMember(playerId: 'p2', muted: true),
        ],
      );
      await _flush();
      h.engine.peers.single.emitState(VoicePeerState.connected);
      await _flush();
      expect(h.controller.voiceStatusFor('p2'), 'silenciado');
    });

    test('data usage approximates MB from stats', () async {
      final h = _harness();
      await h.join(myId: 'p1', myName: 'Ana');
      await h.controller.enableVoice();
      h.lobby(
        players: const [ana, beto],
        voice: const [
          VoiceMember(playerId: 'p1', muted: false),
          VoiceMember(playerId: 'p2', muted: false),
        ],
      );
      await _flush();
      h.engine.peers.single.bytesTransferred = 1572864;
      await h.controller.voice.refreshUsage();
      expect(h.controller.voice.usageMb, closeTo(1.5, 0.001));
      expect(h.controller.voice.usageLabel, '≈ 1.5 MB');
    });

    test(
      'voice_full rolls back local capture and surfaces the error',
      () async {
        final h = _harness();
        await h.join(myId: 'p1', myName: 'Ana');
        await h.controller.enableVoice();
        expect(h.controller.voice.active, isTrue);
        h.client.emitMessage(
          const ErrorMessage(
            code: 'voice_full',
            message: 'La voz está llena (máximo 8).',
          ),
        );
        await _flush();
        expect(h.controller.voice.active, isFalse);
        expect(h.engine.localStream!.disposed, isTrue);
        expect(h.controller.error?.message, 'La voz está llena (máximo 8).');
      },
    );

    test('disable leaves voice and cleans up peers and microphone', () async {
      final h = _harness();
      await h.join(myId: 'p1', myName: 'Ana');
      await h.controller.enableVoice();
      h.lobby(
        players: const [ana, beto],
        voice: const [
          VoiceMember(playerId: 'p1', muted: false),
          VoiceMember(playerId: 'p2', muted: false),
        ],
      );
      await _flush();
      final peer = h.engine.peers.single;
      final local = h.engine.localStream!;

      await h.controller.disableVoice();
      expect(h.client.sent.whereType<VoiceLeaveMessage>(), hasLength(1));
      expect(h.controller.voice.active, isFalse);
      expect(peer.closed, isTrue);
      expect(local.disposed, isTrue);
      expect(h.controller.voice.muted, isFalse);
    });

    test('leaving the room or roomClosed cleans up voice', () async {
      final h = _harness();
      await h.join(myId: 'p1', myName: 'Ana');
      await h.controller.enableVoice();
      h.lobby(
        players: const [ana, beto],
        voice: const [
          VoiceMember(playerId: 'p1', muted: false),
          VoiceMember(playerId: 'p2', muted: false),
        ],
      );
      await _flush();
      final firstPeer = h.engine.peers.single;
      await h.controller.leave();
      await _flush();
      expect(firstPeer.closed, isTrue);
      expect(h.engine.localStream!.disposed, isTrue);
      expect(h.controller.voice.active, isFalse);
      expect(h.controller.voice.members, isEmpty);

      final h2 = _harness();
      final secondEngine = h2.engine;
      await h2.join(myId: 'p1', myName: 'Ana');
      await h2.controller.enableVoice();
      h2.lobby(
        players: const [ana, beto],
        voice: const [
          VoiceMember(playerId: 'p1', muted: false),
          VoiceMember(playerId: 'p2', muted: false),
        ],
      );
      await _flush();
      final secondPeer = secondEngine.peers.single;
      h2.client.emitMessage(
        const RoomClosedMessage(
          reason: 'host_left',
          message: 'El anfitrión cerró la sala.',
        ),
      );
      await _flush();
      expect(secondPeer.closed, isTrue);
      expect(secondEngine.localStream!.disposed, isTrue);
      expect(h2.controller.voice.active, isFalse);
    });
  });
}
