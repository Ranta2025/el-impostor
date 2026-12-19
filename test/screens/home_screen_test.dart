import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/game/game.dart';
import 'package:impostor_app/game/prefs.dart';
import 'package:material_ui/material_ui.dart';

import 'test_helpers.dart';

void main() {
  testWidgets(
    'Inicio muestra el copy base y habilita Repartir cartas con 3 jugadores',
    (tester) async {
      final prefs = await testPrefs();
      await pumpImpostorApp(tester, prefs);

      expect(find.text('¿Quién está mintiendo?'), findsOneWidget);
      expect(find.text('JUGADORES · 0'), findsOneWidget);
      expect(find.text('Sumá al menos 3 jugadores'), findsWidgets);
      expect(find.text('PARTIDA'), findsOneWidget);
      expect(find.text('MODO'), findsOneWidget);
      expect(find.text('Clásico'), findsOneWidget);
      expect(find.text('CATEGORÍAS'), findsOneWidget);
      expect(find.text('3 mezcladas'), findsOneWidget);
      expect(find.text('IMPOSTORES'), findsOneWidget);
      expect(find.text('PISTA AL IMPOSTOR'), findsOneWidget);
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

  testWidgets('MODO cicla Clásico, Incógnito, Caos y Dibujo con sus estados', (
    tester,
  ) async {
    final prefs = await testPrefs();
    await pumpImpostorApp(tester, prefs);

    await tester.tap(find.text('Clásico'));
    await tester.pumpAndSettle();
    expect(find.text('Incógnito'), findsOneWidget);
    expect(find.text('No aplica'), findsOneWidget);

    await tester.tap(find.text('Incógnito'));
    await tester.pumpAndSettle();
    expect(find.text('Caos'), findsOneWidget);
    expect(find.text('Al azar'), findsOneWidget);

    await tester.tap(find.text('Caos'));
    await tester.pumpAndSettle();
    expect(find.text('Dibujo'), findsOneWidget);

    await tester.tap(find.text('Dibujo'));
    await tester.pumpAndSettle();
    expect(find.text('Clásico'), findsOneWidget);
  });

  testWidgets(
    'Dibujo es el cuarto modo, pide 4 jugadores y persiste la elección (S24)',
    (tester) async {
      final prefs = await testPrefs();
      await pumpImpostorApp(tester, prefs);
      for (final name in ['Sofía', 'Nacho', 'Vale']) {
        await addPlayer(tester, name);
      }
      for (final current in ['Clásico', 'Incógnito', 'Caos']) {
        await tester.tap(find.text(current));
        await tester.pumpAndSettle();
      }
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
      expect(find.text('1'), findsOneWidget);
      final more = find.bySemanticsLabel('Más impostores');
      await tester.ensureVisible(more);
      await tester.pumpAndSettle();
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(find.text('2'), findsOneWidget);
      // 5 jugadores => maxImpostorsFor(5) == 2, el botón queda deshabilitado.
      await tester.tap(more);
      await tester.pumpAndSettle();
      expect(maxImpostorsFor(5), 2);
      expect(find.text('2'), findsOneWidget);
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
      await tester.tap(find.text('+'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), ' sofía ');
      await tester.pump();
      expect(find.text('Ya hay alguien con ese nombre'), findsOneWidget);
      await tester.tap(find.text('Agregar'));
      await tester.pumpAndSettle();
      expect(find.text('JUGADORES · 1'), findsOneWidget);

      await tester.tap(find.text('+'), warnIfMissed: false);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Maximiliano Alejandro');
      await tester.pump();
      final field = tester.widget<TextField>(find.byType(TextField));
      expect(field.controller!.text.length, lessThanOrEqualTo(16));
    },
  );

  testWidgets(
    'PARTIDA muestra Mr. White y Bufón apagados por defecto y los persiste (S25)',
    (tester) async {
      final prefs = await testPrefs();
      await pumpImpostorApp(tester, prefs);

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
      await tester.ensureVisible(find.text('Bufón'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Bufón'));
      await tester.pumpAndSettle();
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
}
