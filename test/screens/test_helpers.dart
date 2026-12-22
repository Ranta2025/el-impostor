import 'dart:async';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/app.dart';
import 'package:impostor_app/game/game.dart';
import 'package:impostor_app/feedback/feedback.dart';
import 'package:impostor_app/game/prefs.dart';
import 'package:impostor_app/online/online_controller.dart';
import 'package:impostor_app/update/updater.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AppPrefs> testPrefs([Map<String, Object> values = const {}]) async {
  SharedPreferences.setMockInitialValues({'animations': false, ...values});
  return AppPrefs.load();
}

Future<void> pumpImpostorApp(
  WidgetTester tester,
  AppPrefs prefs, {
  GameFactory? createGame,
  Updater? updater,
  FeedbackLauncher? feedback,
  OnlineController? onlineController,
}) async {
  await tester.pumpWidget(
    ImpostorApp(
      prefs: prefs,
      createGame: createGame,
      updater: updater ?? FakeUpdater(),
      feedback: feedback ?? FakeFeedback(),
      onlineController: onlineController,
    ),
  );
  await tester.pumpAndSettle();
}

/// Opens the new player sheet from the home screen.
Future<void> openNewPlayer(WidgetTester tester) async {
  final button = find.text('Sumar jugador');
  await tester.ensureVisible(button);
  await tester.pumpAndSettle();
  await tester.tap(button);
  await tester.pumpAndSettle();
}

/// Opens the control behind one row of the home summary.
Future<void> openSetupRow(WidgetTester tester, String row) async {
  final label = find.text(row);
  await tester.ensureVisible(label);
  await tester.pumpAndSettle();
  await tester.tap(label);
  await tester.pumpAndSettle();
}

Future<void> closeSheet(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Cerrar'));
  await tester.pumpAndSettle();
}

/// Picks a game mode in the "Modo" sheet.
Future<void> chooseMode(WidgetTester tester, GameMode mode) async {
  await openSetupRow(tester, 'Modo');
  final option = find.descendant(
    of: find.byKey(const ValueKey('setup-sheet')),
    matching: find.text(mode.label),
  );
  await tester.ensureVisible(option);
  await tester.pumpAndSettle();
  await tester.tap(option);
  await tester.pumpAndSettle();
}

Future<void> addPlayer(WidgetTester tester, String name) async {
  await openNewPlayer(tester);
  await tester.enterText(find.byType(TextField), name);
  await tester.pump();
  await tester.tap(find.text('Agregar'));
  await tester.pumpAndSettle();
}

typedef StartedGame = ({Game game, AppPrefs prefs});

Future<StartedGame> startThreePlayerGame(
  WidgetTester tester, {
  int seed = 13,
}) => startGame(tester, const ['Sofía', 'Nacho', 'Vale'], seed: seed);

Future<StartedGame> startGame(
  WidgetTester tester,
  List<String> names, {
  int seed = 13,
  int impostors = 1,
  GameMode mode = GameMode.classic,
  bool mrWhite = false,
  bool bufon = false,
  bool contrarreloj = false,
}) async {
  final prefs = await testPrefs();
  if (mrWhite) await prefs.setMrWhite(true);
  if (bufon) await prefs.setBufon(true);
  if (contrarreloj) await prefs.setContrarreloj(true);
  late Game created;
  await pumpImpostorApp(
    tester,
    prefs,
    createGame: (settings, recent) {
      created = Game(settings, random: Random(seed), recentWords: recent);
      return created;
    },
  );
  for (final name in names) {
    await addPlayer(tester, name);
  }
  if (mode != GameMode.classic) await chooseMode(tester, mode);
  if (impostors > 1) {
    await openSetupRow(tester, 'Impostores');
    for (var i = 1; i < impostors; i++) {
      await tester.tap(find.bySemanticsLabel('Más impostores'));
      await tester.pumpAndSettle();
    }
    await closeSheet(tester);
  }
  await tester.tap(find.text('Repartir cartas'));
  await tester.pumpAndSettle();
  return (game: created, prefs: prefs);
}

/// Lifts the current card all the way and drops it, the way a player
/// peeks at their role on the handoff screen (S11).
Future<void> peekCard(WidgetTester tester) async {
  final card = find.byKey(const ValueKey('handoff-card'));
  final gesture = await tester.startGesture(tester.getCenter(card));
  for (var i = 0; i < 10; i++) {
    await gesture.moveBy(const Offset(0, -40));
    await tester.pump();
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

/// Passes the phone around until every player has seen their card.
Future<void> dealAll(WidgetTester tester, Game game) async {
  final players = game.settings.players;
  final lastLabel = game.settings.mode == GameMode.drawing
      ? 'Empezar a dibujar'
      : game.settings.mode == GameMode.questions
      ? 'Empezar ronda de preguntas'
      : game.settings.mode == GameMode.infiltrado
      ? 'Empezar a preguntar'
      : 'Empezar ronda de pistas';
  for (var i = 0; i < players.length; i++) {
    await peekCard(tester);
    await tester.tap(
      find.text(
        i < players.length - 1
            ? 'Listo, pasar a ${players[i + 1].name}'
            : lastLabel,
      ),
    );
    await tester.pumpAndSettle();
  }
}

/// Draws one continuous stroke on the shared Dibujo canvas (S24).
Future<void> drawStroke(
  WidgetTester tester, {
  Offset start = Offset.zero,
  Offset delta = const Offset(60, 24),
}) async {
  final canvas = find.byKey(const ValueKey('drawing-canvas'));
  final gesture = await tester.startGesture(tester.getCenter(canvas) + start);
  await tester.pump();
  const steps = 4;
  for (var i = 0; i < steps; i++) {
    await gesture.moveBy(delta / steps.toDouble());
    await tester.pump();
  }
  await gesture.up();
  await tester.pump();
}

/// Lets everybody still in the round speak, then opens the vote.
Future<void> talkAll(WidgetTester tester, Game game) async {
  final players = game.settings.players;
  final order = game.current!.activeOrder;
  for (var i = 1; i < order.length; i++) {
    await tester.tap(find.text('Siguiente: ${players[order[i]].name}'));
    await tester.pump();
  }
  if (game.settings.mode == GameMode.questions) {
    await tester.tap(find.text('Revelar la pregunta'));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.text('Ir a votar'));
  await tester.pumpAndSettle();
}

/// Votes [player] out through the vote screen. A vote that ends the clue
/// rounds shows the reveal first; [proceed] moves past it.
Future<void> voteOut(
  WidgetTester tester,
  Game game,
  int player, {
  bool proceed = true,
}) async {
  final name = game.settings.players[player].name;
  final target = find.bySemanticsLabel(
    RegExp('^Votar a ${RegExp.escape(name)}'),
  );
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
  await tester.tap(find.text('Revelar a $name'));
  await tester.pumpAndSettle();
  final next = find.text('Continuar');
  if (proceed && next.evaluate().isNotEmpty) {
    await tester.tap(next);
    await tester.pumpAndSettle();
  }
}

/// Stand-in for the GitHub updater so widget tests never touch the network.
class FakeUpdater implements Updater {
  FakeUpdater({this.latest, this.error, this.installStarts = true, this.hold});

  UpdateInfo? latest;

  /// When set, fetchLatest waits for it so tests can see the loading state.
  Completer<void>? hold;
  UpdateException? error;
  bool installStarts;
  final installed = <UpdateInfo>[];

  @override
  Future<AppVersion> currentVersion() async =>
      const AppVersion(name: '0.1.0', code: 1);

  @override
  Future<UpdateInfo> fetchLatest() async {
    if (hold != null) await hold!.future;
    if (error != null) throw error!;
    return latest ??
        UpdateInfo.parse(
          '{"versionName":"0.1.0","versionCode":1,"apkUrl":"https://github.com/Ranta2025/el-impostor/releases/download/v0.1.0/el-impostor.apk","sha256":"${'a' * 64}"}',
        );
  }

  @override
  Future<bool> downloadAndInstall(
    UpdateInfo info, {
    void Function(double)? onProgress,
  }) async {
    onProgress?.call(1);
    installed.add(info);
    return installStarts;
  }
}

/// Stand-in for the relay so widget tests never touch the network.
class FakeFeedback implements FeedbackLauncher {
  FakeFeedback({this.error});

  FeedbackException? error;
  final reports = <FeedbackReport>[];
  int nextNumber = 42;

  @override
  Future<FeedbackReceipt> submit(FeedbackReport report) async {
    if (error != null) throw error!;
    reports.add(report);
    return FeedbackReceipt(
      number: nextNumber,
      url: Uri.parse(
        'https://github.com/Ranta2025/el-impostor/issues/$nextNumber',
      ),
    );
  }
}
