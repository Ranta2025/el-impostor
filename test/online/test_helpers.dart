import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/online/online_api.dart';
import 'package:impostor_app/online/online_controller.dart';
import 'package:impostor_app/online/voice_rtc.dart';
import 'package:material_ui/material_ui.dart';

import '../screens/test_helpers.dart';
import 'fakes.dart';

class OnlineHarness {
  OnlineHarness({
    required this.controller,
    required this.client,
    required this.api,
  });

  final OnlineController controller;
  final FakeOnlineClient client;
  final FakeOnlineApi api;
}

Future<OnlineHarness> pumpOnlineApp(
  WidgetTester tester, {
  FakeOnlineClient? client,
  FakeOnlineApi? api,
  VoiceRtcEngine? voiceRtc,
  Map<String, Object> prefValues = const {},
}) async {
  final prefs = await testPrefs(prefValues);
  final fakeClient = client ?? FakeOnlineClient();
  final fakeApi = api ?? FakeOnlineApi();
  final controller = OnlineController(
    client: fakeClient,
    api: fakeApi,
    voiceRtc: voiceRtc,
  );
  await pumpImpostorApp(tester, prefs, onlineController: controller);
  await tester.tap(find.text('Jugar online'));
  await tester.pumpAndSettle();
  addTearDown(() async {
    controller.dispose();
    await fakeClient.dispose();
  });
  return OnlineHarness(
    controller: controller,
    client: fakeClient,
    api: fakeApi,
  );
}

const ana = PublicPlayer(id: 'p1', name: 'Ana', connected: true);
const beto = PublicPlayer(id: 'p2', name: 'Beto', connected: true);
const carla = PublicPlayer(id: 'p3', name: 'Carla', connected: true);
const dani = PublicPlayer(id: 'p4', name: 'Dani', connected: true);

void joinRoom(
  OnlineHarness harness, {
  String code = 'ABC234',
  String myId = 'p1',
  String myName = 'Ana',
  String? hostId,
  List<PublicPlayer> players = const [ana, beto, carla],
  RoomSettings? settings,
  bool started = false,
  List<VoiceMember> voice = const [],
}) {
  harness.client.simulateConnected(playerId: myId, token: 'tok-$myId');
  harness.client.simulateJoined(
    code: code,
    playerId: myId,
    name: myName,
    token: 'tok-$myId',
    hostId: hostId ?? myId,
    started: started,
  );
  harness.client.simulateLobby(
    code: code,
    hostId: hostId ?? myId,
    started: started,
    players: players,
    settings: settings ?? defaultOnlineSettings(),
    voice: voice,
  );
}

void emitRawServer(OnlineHarness harness, Map<String, dynamic> json) {
  final message = parseServerMessage(jsonEncode(json));
  if (message == null) {
    throw StateError('Unsupported raw server message: ${json['type']}');
  }
  harness.client.emitMessage(message);
}

void emitCard(
  OnlineHarness harness, {
  int round = 1,
  int totalRounds = 5,
  OnlineGameMode mode = OnlineGameMode.classic,
  OnlineRole role = OnlineRole.citizen,
  bool showsImpostorLabel = false,
  String category = 'Comida',
  String? word = 'Pizza',
  String? hint,
  String? fakeWord,
  String? question,
}) {
  harness.client.emitMessage(
    CardMessage(
      round: round,
      mode: mode,
      role: role,
      showsImpostorLabel: showsImpostorLabel,
      category: category,
      categoryId: 'comida',
      word: word,
      hint: hint,
      fakeWord: fakeWord,
      question: question,
    ),
  );
  harness.client.emitMessage(
    PhaseMessage(
      phase: OnlineRoomPhase.ready,
      round: round,
      totalRounds: totalRounds,
      order: const ['p1', 'p2', 'p3'],
      readyIds: const [],
    ),
  );
}

void emitPhase(
  OnlineHarness harness, {
  required OnlineRoomPhase phase,
  int round = 1,
  int totalRounds = 5,
  List<String> order = const ['p1', 'p2', 'p3'],
  String? speakerId,
  List<String>? readyIds,
  List<String>? votedIds,
  String? targetId,
  String? citizenQuestion,
  String? maestroId,
  int? questionDeadline,
  int? lap,
  int? lapTotal,
  List<DrawStroke>? strokes,
}) {
  harness.client.emitMessage(
    PhaseMessage(
      phase: phase,
      round: round,
      totalRounds: totalRounds,
      order: order,
      speakerId: speakerId,
      readyIds: readyIds,
      votedIds: votedIds,
      targetId: targetId,
      citizenQuestion: citizenQuestion,
      maestroId: maestroId,
      questionDeadline: questionDeadline,
      lap: lap,
      lapTotal: lapTotal,
      strokes: strokes,
    ),
  );
}

ResultMessage sampleResult({
  int round = 1,
  int totalRounds = 5,
  bool citizensWin = true,
  bool escapeGuessed = false,
  bool tieBreak = false,
  List<String> tieBreakCandidates = const [],
  Map<String, int>? gains,
  Map<String, int>? scores,
  bool finalRound = false,
}) => ResultMessage(
  round: round,
  totalRounds: totalRounds,
  mode: OnlineGameMode.classic,
  word: 'Pizza',
  category: 'Comida',
  accusedId: 'p2',
  accusedRole: OnlineRole.impostor,
  eliminated: const [
    ResultEliminated(id: 'p2', name: 'Beto', role: OnlineRole.impostor),
  ],
  impostorIds: const ['p2'],
  citizensWin: citizensWin,
  escapeGuessed: escapeGuessed,
  tieBreak: tieBreak,
  tieBreakCandidates: tieBreakCandidates,
  gains: gains ?? const {'p1': 1, 'p3': 1},
  scores: scores ?? const {'p1': 1, 'p2': 0, 'p3': 1},
  finalRound: finalRound,
);

/// Lifts the covered card with the finger, as in person. With [release] false
/// the card stays up so the test can read it.
Future<TestGesture> holdCard(WidgetTester tester, {bool release = true}) async {
  final card = find.byKey(const ValueKey('online-card'));
  await tester.ensureVisible(card);
  await tester.pumpAndSettle();
  final gesture = await tester.startGesture(tester.getCenter(card));
  await gesture.moveBy(const Offset(0, -40));
  await gesture.moveBy(const Offset(0, -320));
  await tester.pump();
  if (release) {
    await gesture.up();
    await tester.pumpAndSettle();
  }
  return gesture;
}

/// Opens the host settings from their summary row in the lobby.
Future<void> openSettings(WidgetTester tester) => tapText(tester, 'Modo');

/// A text inside the settings sheet; the lobby summary repeats some values.
Finder inSettings(String text) => find.descendant(
  of: find.byKey(const ValueKey('online-settings-sheet')),
  matching: find.text(text),
);

Future<void> tapSetting(WidgetTester tester, String text) async {
  await tester.ensureVisible(inSettings(text));
  await tester.pumpAndSettle();
  await tester.tap(inSettings(text));
  await tester.pumpAndSettle();
}

/// Passes the full-screen reveal of the voted player.
Future<void> dismissReveal(WidgetTester tester) => tapText(tester, 'Continuar');

Future<void> tapText(WidgetTester tester, String text) async {
  final finder = find.text(text);
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}
