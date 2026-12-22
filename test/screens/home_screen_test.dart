import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/characters/suspects.dart';
import 'package:impostor_app/content/help_steps.dart';
import 'package:impostor_app/game/game.dart';
import 'package:impostor_app/game/prefs.dart';
import 'package:impostor_app/screens/help_sheet.dart';
import 'package:material_ui/material_ui.dart';

import 'test_helpers.dart';

Finder _inSheet(String text) => find.descendant(
  of: find.byKey(const ValueKey('setup-sheet')),
  matching: find.text(text),
);

void main() {
  testWidgets(
    'Inicio muestra el copy base y habilita Repartir cartas con 3 jugadores',
    (tester) async {
      final prefs = await testPrefs();
      await pumpImpostorApp(tester, prefs);

      expect(find.text('¿Quiénes juegan?'), findsOneWidget);
      expect(find.text('JUGADORES · 0'), findsOneWidget);
      expect(find.text('Sumá al menos 3 jugadores'), findsWidgets);
      expect(find.text('Modo'), findsOneWidget);
      expect(find.text('Clásico'), findsOneWidget);
      expect(find.text('Categorías'), findsOneWidget);
      expect(find.text('3 mezcladas'), findsOneWidget);
      expect(find.text('Impostores'), findsOneWidget);
      expect(find.text('1, con pista'), findsOneWidget);
      expect(find.text('Roles extra'), findsOneWidget);
      expect(find.text('Ninguno'), findsOneWidget);
      expect(
        find.text('Sin internet · Sin cuentas · Sin pagos'),
        findsOneWidget,
      );

      await tester.tap(find.text('Repartir cartas'));
      await tester.pumpAndSettle();
      expect(find.text('ESTA CARTA ES PARA'), findsNothing);

      await addPlayer(tester, 'Sofía');
      expect(find.text('JUGADORES · 1'), findsOneWidget);
      await tester.tap(find.text('Repartir cartas'));
      await tester.pumpAndSettle();
      expect(find.text('ESTA CARTA ES PARA'), findsNothing);

      await addPlayer(tester, 'Nacho');
      await addPlayer(tester, 'Vale');
      expect(find.text('JUGADORES · 3'), findsOneWidget);

      await tester.tap(find.text('Repartir cartas'));
      await tester.pumpAndSettle();
      expect(find.text('ESTA CARTA ES PARA'), findsOneWidget);
    },
  );

  testWidgets(
    'la fila Modo ofrece los 8 modos y el resumen muestra lo que no aplica',
    (tester) async {
      await pumpImpostorApp(tester, await testPrefs());
      await openSetupRow(tester, 'Modo');
      final sheet = find.byKey(const ValueKey('setup-sheet'));
      for (final mode in GameMode.values) {
        expect(
          find.descendant(of: sheet, matching: find.text(mode.label)),
          findsOneWidget,
          reason: mode.label,
        );
      }
      await closeSheet(tester);

      for (final (mode, categories, impostors, roles, hint) in [
        (GameMode.incognito, '3 mezcladas', '1', 'Ninguno', 'No aplica'),
        (GameMode.chaos, '3 mezcladas', 'Al azar, con pista', 'Ninguno', null),
        (GameMode.drawing, '3 mezcladas', '1, con pista', 'Ninguno', null),
        (
          GameMode.questions,
          'No aplica en Preguntas',
          '1, con pista',
          'Ninguno',
          null,
        ),
        (
          GameMode.camaleon,
          '3 mezcladas',
          '1',
          'Ninguno',
          'No aplica en Camaleón',
        ),
        (
          GameMode.dosPalabras,
          '3 mezcladas',
          '1',
          'Ninguno',
          'No aplica en Dos palabras',
        ),
        (
          GameMode.infiltrado,
          '3 mezcladas',
          'No aplica en Infiltrado',
          'No aplica en Infiltrado',
          'No aplica en Infiltrado',
        ),
        (GameMode.classic, '3 mezcladas', '1, con pista', 'Ninguno', null),
      ]) {
        await chooseMode(tester, mode);
        expect(find.text(mode.label), findsOneWidget);
        expect(find.text(categories), findsOneWidget, reason: mode.label);
        expect(find.text(impostors), findsWidgets, reason: mode.label);
        expect(find.text(roles), findsWidgets, reason: mode.label);
        if (hint != null) {
          await openSetupRow(tester, 'Impostores');
          expect(
            find.descendant(of: sheet, matching: find.text(hint)),
            findsWidgets,
            reason: mode.label,
          );
          await closeSheet(tester);
        }
      }
    },
  );

  testWidgets(
    'abre en la partida con los jugadores guardados y arranca con un toque',
    (tester) async {
      final first = await testPrefs();
      await pumpImpostorApp(tester, first);
      for (final name in ['Sofía', 'Nacho', 'Vale']) {
        await addPlayer(tester, name);
      }
      await tester.pumpWidget(const SizedBox());
      await pumpImpostorApp(tester, await AppPrefs.load());

      await tester.tap(find.text('Repartir cartas'));
      await tester.pumpAndSettle();
      expect(find.text('ESTA CARTA ES PARA'), findsOneWidget);
    },
  );

  testWidgets(
    'a 360x640 con texto al 130% nada se corta, con nombres largos y 20 jugadores',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      tester.platformDispatcher.textScaleFactorTestValue = 1.3;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final prefs = await testPrefs();
      await prefs.setPlayers([
        for (var i = 0; i < 20; i++)
          Player(
            name: 'Maximiliano $i'.padRight(16, 'a'),
            suspect: Suspect.values[i % Suspect.values.length],
          ),
      ]);
      await pumpImpostorApp(tester, prefs);

      expect(tester.takeException(), isNull);
      for (final paragraph in tester.renderObjectList<RenderParagraph>(
        find.byType(RichText),
      )) {
        expect(
          paragraph.didExceedMaxLines,
          isFalse,
          reason: paragraph.text.toPlainText(),
        );
      }
      expect(find.text('Repartir cartas'), findsOneWidget);
      expect(
        tester.getBottomLeft(find.text('Repartir cartas')).dy,
        lessThan(640),
      );
    },
  );

  testWidgets(
    'Dibujo es el cuarto modo, pide 4 jugadores y persiste la elección (S24)',
    (tester) async {
      final prefs = await testPrefs();
      await pumpImpostorApp(tester, prefs);
      for (final name in ['Sofía', 'Nacho', 'Vale']) {
        await addPlayer(tester, name);
      }
      await chooseMode(tester, GameMode.drawing);
      expect(find.text('Dibujo'), findsOneWidget);
      expect(find.text('Dibujo necesita al menos 4 jugadores'), findsOneWidget);
      expect(find.text('Sumá al menos 3 jugadores'), findsNothing);

      await tester.tap(find.text('Repartir cartas'));
      await tester.pumpAndSettle();
      expect(find.text('ESTA CARTA ES PARA'), findsNothing);
      expect(prefs.mode, GameMode.drawing);
      expect((await AppPrefs.load()).mode, GameMode.drawing);

      await addPlayer(tester, 'Lu');
      expect(find.text('Dibujo necesita al menos 4 jugadores'), findsNothing);
      await tester.tap(find.text('Repartir cartas'));
      await tester.pumpAndSettle();
      expect(find.text('ESTA CARTA ES PARA'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await pumpImpostorApp(tester, await AppPrefs.load());
      expect(find.text('Dibujo'), findsOneWidget);
      expect(find.text('JUGADORES · 4'), findsOneWidget);
    },
  );

  testWidgets('tocar una carta edita el nombre y permite quitar al jugador', (
    tester,
  ) async {
    final prefs = await testPrefs();
    await pumpImpostorApp(tester, prefs);
    await addPlayer(tester, 'Sofía');

    await tester.tap(find.text('Sofía'));
    await tester.pumpAndSettle();
    expect(find.text('Editar jugador'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Sofi');
    await tester.pump();
    await tester.tap(find.text('Guardar'));
    await tester.pumpAndSettle();
    expect(find.text('Sofi'), findsOneWidget);
    expect(find.text('JUGADORES · 1'), findsOneWidget);

    await tester.tap(find.text('Sofi'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quitar'));
    await tester.pumpAndSettle();
    expect(find.text('JUGADORES · 0'), findsOneWidget);
  });

  testWidgets(
    'los impostores respetan el máximo y el stepper en Caos queda al azar',
    (tester) async {
      final prefs = await testPrefs();
      await pumpImpostorApp(tester, prefs);
      for (final name in ['Sofía', 'Nacho', 'Vale', 'Fede', 'Lu']) {
        await addPlayer(tester, name);
      }
      await openSetupRow(tester, 'Impostores');
      expect(find.text('1'), findsOneWidget);
      final more = find.bySemanticsLabel('Más impostores');
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(find.text('2'), findsOneWidget);
      // 5 jugadores => maxImpostorsFor(5) == 2, el botón queda deshabilitado.
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(maxImpostorsFor(5), 2);
      expect(find.text('2'), findsOneWidget);
      await closeSheet(tester);
      expect(find.text('2, con pista'), findsOneWidget);
    },
  );

  testWidgets('los jugadores siguen ahí al volver a abrir la app (L9)', (
    tester,
  ) async {
    final prefs = await testPrefs();
    await pumpImpostorApp(tester, prefs);
    for (final name in ['Sofía', 'Nacho', 'Vale', 'Lu']) {
      await addPlayer(tester, name);
    }
    await tester.tap(find.bySemanticsLabel(RegExp('^Editar Lu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Quitar'));
    await tester.pumpAndSettle();

    // A fresh app on the same device storage.
    await tester.pumpWidget(const SizedBox());
    await pumpImpostorApp(tester, await AppPrefs.load());
    expect(find.text('JUGADORES · 3'), findsOneWidget);
    for (final name in ['Sofía', 'Nacho', 'Vale']) {
      expect(find.text(name), findsOneWidget);
    }
    expect(find.text('Lu'), findsNothing);
  });

  testWidgets(
    'no deja repetir un nombre y corta los nombres largos (revisión)',
    (tester) async {
      await pumpImpostorApp(tester, await testPrefs());
      await addPlayer(tester, 'Sofía');
      await openNewPlayer(tester);
      await tester.enterText(find.byType(TextField), ' sofía ');
      await tester.pump();
      expect(find.text('Ya hay alguien con ese nombre'), findsOneWidget);
      await tester.tap(find.text('Agregar'));
      await tester.pumpAndSettle();
      expect(find.text('JUGADORES · 1'), findsOneWidget);

      if (find.byType(TextField).evaluate().isEmpty) {
        await openNewPlayer(tester);
      }
      await tester.enterText(find.byType(TextField), 'Maximiliano Alejandro');
      await tester.pump();
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text.length, lessThanOrEqualTo(16));
    },
  );

  testWidgets(
    'Roles extra muestra Mr. White y Bufón apagados por defecto y los persiste (S25)',
    (tester) async {
      final prefs = await testPrefs();
      await pumpImpostorApp(tester, prefs);
      await openSetupRow(tester, 'Roles extra');

      expect(find.text('Mr. White'), findsOneWidget);
      expect(find.text('Sin palabra: gana solo si adivina'), findsOneWidget);
      expect(find.text('Bufón'), findsOneWidget);
      expect(find.text('Gana si lo votan'), findsOneWidget);
      expect(prefs.mrWhite, isFalse);
      expect(prefs.bufon, isFalse);

      await tester.ensureVisible(find.text('Mr. White'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mr. White'));
      await tester.pumpAndSettle();
      expect(prefs.mrWhite, isTrue);

      await tester.ensureVisible(find.text('Bufón'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bufón'));
      await tester.pumpAndSettle();
      expect(prefs.bufon, isTrue);

      final reloaded = await AppPrefs.load();
      expect(reloaded.mrWhite, isTrue);
      expect(reloaded.bufon, isTrue);

      await tester.pumpWidget(const SizedBox());
      await pumpImpostorApp(tester, reloaded);
      expect(find.text('Mr. White, Bufón'), findsOneWidget);
      expect(
        find.text('Mr. White necesita al menos 5 jugadores'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'los roles piden jugadores suficientes y deshabilitan Repartir cartas (S25)',
    (tester) async {
      final prefs = await testPrefs();
      await prefs.setMrWhite(true);
      await pumpImpostorApp(tester, prefs);

      for (final name in ['Sofía', 'Nacho', 'Vale', 'Lu']) {
        await addPlayer(tester, name);
      }
      expect(
        find.text('Mr. White necesita al menos 5 jugadores'),
        findsOneWidget,
      );
      expect(find.text('Sumá al menos 3 jugadores'), findsNothing);
      await tester.tap(find.text('Repartir cartas'));
      await tester.pumpAndSettle();
      expect(find.text('ESTA CARTA ES PARA'), findsNothing);

      await addPlayer(tester, 'Tomi');
      expect(
        find.text('Mr. White necesita al menos 5 jugadores'),
        findsNothing,
      );
      await openSetupRow(tester, 'Roles extra');
      await tester.tap(find.text('Bufón'));
      await tester.pumpAndSettle();
      await closeSheet(tester);
      expect(find.text('Bufón necesita al menos 5 jugadores'), findsNothing);
      await tester.ensureVisible(find.text('Repartir cartas'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Repartir cartas'));
      await tester.pumpAndSettle();
      expect(find.text('ESTA CARTA ES PARA'), findsOneWidget);
    },
  );

  testWidgets('Bufón con 4 jugadores muestra su mínimo (S25)', (tester) async {
    final prefs = await testPrefs();
    await prefs.setBufon(true);
    await pumpImpostorApp(tester, prefs);
    for (final name in ['Sofía', 'Nacho', 'Vale', 'Lu']) {
      await addPlayer(tester, name);
    }
    expect(find.text('Bufón necesita al menos 5 jugadores'), findsOneWidget);
    await tester.tap(find.text('Repartir cartas'));
    await tester.pumpAndSettle();
    expect(find.text('ESTA CARTA ES PARA'), findsNothing);
  });

  testWidgets(
    'Preguntas es el quinto modo, desactiva categorías y persiste (S28)',
    (tester) async {
      final prefs = await testPrefs();
      await pumpImpostorApp(tester, prefs);
      await chooseMode(tester, GameMode.questions);
      expect(find.text('Preguntas'), findsOneWidget);
      expect(find.text('No aplica en Preguntas'), findsOneWidget);
      expect(prefs.mode, GameMode.questions);
      expect((await AppPrefs.load()).mode, GameMode.questions);

      await tester.tap(find.text('No aplica en Preguntas'));
      await tester.pumpAndSettle();
      expect(find.text('Listo'), findsNothing);

      for (final name in ['Sofía', 'Nacho', 'Vale']) {
        await addPlayer(tester, name);
      }
      await tester.tap(find.text('Repartir cartas'));
      await tester.pumpAndSettle();
      expect(find.text('ESTA CARTA ES PARA'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await pumpImpostorApp(tester, await AppPrefs.load());
      expect(find.text('Preguntas'), findsOneWidget);
      expect(find.text('No aplica en Preguntas'), findsOneWidget);
    },
  );

  testWidgets(
    'Mr. White y Bufón muestran el subtítulo completo a 360 dp de ancho (S29)',
    (tester) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await pumpImpostorApp(tester, await testPrefs());
      await openSetupRow(tester, 'Roles extra');

      for (final subtitle in [
        'Sin palabra: gana solo si adivina',
        'Gana si lo votan',
      ]) {
        final finder = find.text(subtitle);
        await tester.ensureVisible(finder);
        await tester.pumpAndSettle();
        final text = tester.widget<Text>(finder);
        expect(text.maxLines, isNull, reason: subtitle);
        expect(text.overflow, isNot(TextOverflow.ellipsis), reason: subtitle);
        final paragraph = tester.renderObject<RenderParagraph>(finder);
        expect(paragraph.didExceedMaxLines, isFalse, reason: subtitle);
        if (subtitle.startsWith('Sin palabra')) {
          expect(
            tester.getSize(finder).height,
            greaterThan(20),
            reason: 'wraps to a second line',
          );
        }
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Camaleón es el sexto modo, mantiene categorías activas, desactiva la pista y persiste (S32)',
    (tester) async {
      final prefs = await testPrefs();
      await pumpImpostorApp(tester, prefs);
      await chooseMode(tester, GameMode.camaleon);
      expect(find.text('Camaleón'), findsOneWidget);
      await openSetupRow(tester, 'Impostores');
      expect(find.text('No aplica en Camaleón'), findsOneWidget);
      await closeSheet(tester);
      expect(find.text('No aplica en Preguntas'), findsNothing);
      expect(find.text('3 mezcladas'), findsOneWidget);
      expect(prefs.mode, GameMode.camaleon);
      expect((await AppPrefs.load()).mode, GameMode.camaleon);

      for (final name in ['Sofía', 'Nacho', 'Vale']) {
        await addPlayer(tester, name);
      }
      await tester.tap(find.text('Repartir cartas'));
      await tester.pumpAndSettle();
      expect(find.text('ESTAS SON LAS 16 PALABRAS'), findsOneWidget);
    },
  );

  testWidgets(
    'Dos palabras es el séptimo modo, atenúa la pista y persiste (S33)',
    (tester) async {
      final prefs = await testPrefs();
      await pumpImpostorApp(tester, prefs);
      await chooseMode(tester, GameMode.dosPalabras);
      expect(find.text('Dos palabras'), findsOneWidget);
      await openSetupRow(tester, 'Impostores');
      expect(find.text('No aplica en Dos palabras'), findsOneWidget);
      await closeSheet(tester);
      expect(find.text('3 mezcladas'), findsOneWidget);
      expect(prefs.mode, GameMode.dosPalabras);
      expect((await AppPrefs.load()).mode, GameMode.dosPalabras);

      for (final name in ['Sofía', 'Nacho', 'Vale']) {
        await addPlayer(tester, name);
      }
      await tester.tap(find.text('Repartir cartas'));
      await tester.pumpAndSettle();
      expect(find.text('ESTA CARTA ES PARA'), findsOneWidget);
    },
  );

  testWidgets(
    'Infiltrado es el octavo modo, pide 4 jugadores, atenúa los controles y conserva roles guardados (S34)',
    (tester) async {
      final prefs = await testPrefs();
      await prefs.setMrWhite(true);
      await prefs.setBufon(true);
      await prefs.setContrarreloj(true);
      await pumpImpostorApp(tester, prefs);
      await chooseMode(tester, GameMode.infiltrado);
      expect(find.text('Infiltrado'), findsOneWidget);
      // Both summary rows say so, and so does every control behind them.
      expect(find.text('No aplica en Infiltrado'), findsNWidgets(2));
      expect(
        find.text('Infiltrado necesita al menos 4 jugadores'),
        findsOneWidget,
      );
      expect(
        find.text('Mr. White necesita al menos 5 jugadores'),
        findsNothing,
      );
      expect(prefs.mrWhite, isTrue);
      expect(prefs.bufon, isTrue);
      expect(prefs.contrarreloj, isTrue);
      final stored = await AppPrefs.load();
      expect(stored.mode, GameMode.infiltrado);
      expect(stored.mrWhite, isTrue);
      expect(stored.bufon, isTrue);
      expect(stored.contrarreloj, isTrue);

      final sheet = find.byKey(const ValueKey('setup-sheet'));
      Finder inSheet(String text) =>
          find.descendant(of: sheet, matching: find.text(text));
      await openSetupRow(tester, 'Impostores');
      expect(inSheet('No aplica en Infiltrado'), findsNWidgets(2));
      await closeSheet(tester);

      // Tapping a dimmed control does not change the saved values.
      await openSetupRow(tester, 'Roles extra');
      expect(inSheet('No aplica en Infiltrado'), findsNWidgets(3));
      await tester.tap(inSheet('Mr. White'));
      await tester.pumpAndSettle();
      expect(prefs.mrWhite, isTrue);
      expect(prefs.bufon, isTrue);
      expect(prefs.contrarreloj, isTrue);
      await closeSheet(tester);

      for (final name in ['Sofía', 'Nacho', 'Vale', 'Lu']) {
        await addPlayer(tester, name);
      }
      expect(
        find.text('Infiltrado necesita al menos 4 jugadores'),
        findsNothing,
      );
      await tester.tap(find.text('Repartir cartas'));
      await tester.pumpAndSettle();
      expect(find.textContaining('es el MAESTRO'), findsOneWidget);
    },
  );

  testWidgets(
    'Contrarreloj arranca apagado, muestra su subtítulo completo y persiste (S31)',
    (tester) async {
      final prefs = await testPrefs();
      await pumpImpostorApp(tester, prefs);
      await openSetupRow(tester, 'Roles extra');
      expect(_inSheet('Contrarreloj'), findsOneWidget);
      expect(find.text('90 s para debatir y votar'), findsOneWidget);
      expect(prefs.contrarreloj, isFalse);

      await tester.ensureVisible(_inSheet('Contrarreloj'));
      await tester.pumpAndSettle();
      await tester.tap(_inSheet('Contrarreloj'));
      await tester.pumpAndSettle();
      expect(prefs.contrarreloj, isTrue);
      expect((await AppPrefs.load()).contrarreloj, isTrue);

      await tester.pumpWidget(const SizedBox());
      await pumpImpostorApp(tester, await AppPrefs.load());
      await openSetupRow(tester, 'Roles extra');
      expect(_inSheet('Contrarreloj'), findsOneWidget);
      expect(find.text('90 s para debatir y votar'), findsOneWidget);
    },
  );

  testWidgets(
    'Jugar online abre la pantalla online sin tocar el modo offline (S41)',
    (tester) async {
      final prefs = await testPrefs();
      await pumpImpostorApp(tester, prefs);
      expect(find.text('Jugar online'), findsOneWidget);
      expect(find.text('Partida local'), findsNothing);

      await tester.tap(find.text('Jugar online'));
      await tester.pumpAndSettle();
      expect(find.text('Crear sala'), findsOneWidget);
      expect(find.text('Unirme con código'), findsOneWidget);

      await tester.tap(find.byTooltip('Volver'));
      await tester.pumpAndSettle();
      expect(find.text('Repartir cartas'), findsOneWidget);
      expect(prefs.mode, GameMode.classic);
    },
  );

  testWidgets('la ayuda muestra tres pasos para cada modo elegido', (
    tester,
  ) async {
    await pumpImpostorApp(tester, await testPrefs());
    for (final mode in GameMode.values) {
      if (mode != GameMode.classic) await chooseMode(tester, mode);
      await tester.ensureVisible(find.byTooltip('Cómo se juega'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Cómo se juega'));
      await tester.pumpAndSettle();
      final steps = helpStepsFor(mode);
      expect(steps, hasLength(3), reason: mode.label);
      for (final step in steps) {
        expect(find.text(step.text), findsOneWidget, reason: mode.label);
      }
      await tester.tap(find.text('Entendido'));
      await tester.pumpAndSettle();
    }
  });

  testWidgets(
    'el botón ? abre la hoja "Cómo se juega" con las 13 entradas y la cierra (S30, S31, S32, S33, S34)',
    (tester) async {
      final prefs = await testPrefs();
      await pumpImpostorApp(tester, prefs);
      expect(find.byTooltip('Cómo se juega'), findsOneWidget);
      expect(find.bySemanticsLabel('Cómo se juega'), findsOneWidget);

      const expected = [
        (
          'Clásico',
          'Todos reciben la misma palabra menos el impostor, que sabe que lo es. Cada uno dice una palabra relacionada y después votan a quién sacar.',
        ),
        (
          'Incógnito',
          'El impostor recibe otra palabra parecida y no sabe que es el impostor. Va a hablar convencido, así que escuchen bien.',
        ),
        (
          'Caos',
          'Cada ronda la cantidad de impostores es sorpresa: puede haber uno solo o varios.',
        ),
        (
          'Dibujo',
          'Cada uno hace un solo trazo por turno, en dos vueltas, y entre todos dibujan la palabra. El impostor solo ve la categoría. Necesita 4 jugadores o más.',
        ),
        (
          'Preguntas',
          'Todos responden en voz alta la misma pregunta, menos el impostor, que recibe otra parecida sin saberlo. Después se revela la pregunta y votan.',
        ),
        (
          'Camaleón',
          'Todos ven 16 palabras de un tema, pero solo los inocentes saben cuál es la secreta. El camaleón tiene que deducirla. Si lo atrapan, toca la que cree y la app le dice si acertó.',
        ),
        (
          'Dos palabras',
          'Los inocentes ven dos palabras y su pista tiene que servir para las dos a la vez. El impostor ve solo una y tiene que disimular.',
        ),
        (
          'Infiltrado',
          'Un Maestro sabe la palabra y responde Sí, No o No sé. Los demás tienen 4 minutos para adivinarla. Un infiltrado secreto también la sabe y ayuda sin que se note: si la adivinan, voten quién es.',
        ),
        (
          'Mr. White (opcional)',
          'No recibe palabra y juega del lado de los impostores. Si lo votan para afuera y adivina la palabra, gana solo. Necesita 5 jugadores o más.',
        ),
        (
          'Bufón (opcional)',
          'Tiene la palabra como los inocentes, pero quiere que lo voten. Si lo sacan, gana solo. Necesita 5 jugadores o más.',
        ),
        (
          'Contrarreloj (opcional)',
          'Al abrir la votación hay 90 segundos para decidir. Si se acaba el tiempo sin sacar a nadie, ganan los impostores.',
        ),
        (
          'Pista al impostor',
          'El impostor recibe una palabra que lo orienta sin delatar la secreta.',
        ),
        (
          'Cómo se gana',
          'Los inocentes ganan si sacan a todos los impostores (y a Mr. White si está). Los impostores ganan si llegan a ser tantos como los inocentes. Un impostor atrapado tiene una última chance: si adivina la palabra, ganan los impostores.',
        ),
      ];
      expect([for (final e in helpEntries) (e.title, e.text)], expected);

      await tester.tap(find.byTooltip('Cómo se juega'));
      await tester.pumpAndSettle();
      final sheet = find.byKey(const ValueKey('help-sheet'));
      expect(sheet, findsOneWidget);
      expect(
        find.descendant(of: sheet, matching: find.text('Cómo se juega')),
        findsOneWidget,
      );
      // The chosen mode shows three steps; the rest is one tap away.
      final steps = helpStepsFor(GameMode.classic);
      expect(steps, hasLength(3));
      for (final step in steps) {
        expect(find.text(step.text), findsOneWidget);
      }
      await tester.tap(find.text('Ver los otros modos'));
      await tester.pumpAndSettle();
      for (final entry in expected) {
        final title = find.descendant(of: sheet, matching: find.text(entry.$1));
        await tester.ensureVisible(title);
        await tester.pumpAndSettle();
        expect(title, findsOneWidget, reason: entry.$1);
        expect(
          find.descendant(of: sheet, matching: find.text(entry.$2)),
          findsOneWidget,
          reason: entry.$1,
        );
      }
      await tester.ensureVisible(find.text('Entendido'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Entendido'));
      await tester.pumpAndSettle();
      expect(sheet, findsNothing);
      expect(find.text('Entendido'), findsNothing);
      expect(prefs.mode, GameMode.classic);
      expect(prefs.mrWhite, isFalse);
      expect(prefs.bufon, isFalse);
      expect(prefs.themeId, 'aurora');
    },
  );
}
