import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/content/catalog.dart';
import 'package:material_ui/material_ui.dart';

import 'test_helpers.dart';

Future<void> openCategories(WidgetTester tester) async {
  await tester.tap(find.text('3 mezcladas'));
  await tester.pumpAndSettle();
  expect(find.text('Categorías'), findsOneWidget);
}

double averageDifficulty(Category c) =>
    c.words.fold<int>(0, (s, w) => s + w.difficulty) / c.words.length;

void main() {
  testWidgets('Categorías busca y filtra por Fácil y Picante', (tester) async {
    final prefs = await testPrefs();
    await pumpImpostorApp(tester, prefs);
    await openCategories(tester);

    final field = find.byType(TextField);
    expect(
      tester.widget<TextField>(field).decoration!.hintText,
      'Buscar entre ${Catalog.builtIn.length} categorías',
    );
    expect(find.text('Todas'), findsOneWidget);
    expect(find.text('Fácil'), findsOneWidget);
    expect(find.text('Picante'), findsOneWidget);
    expect(find.text('Al azar'), findsOneWidget);

    await tester.enterText(field, 'animal');
    await tester.pump();
    expect(find.text('Animales'), findsOneWidget);
    expect(find.text('Comida'), findsNothing);

    await tester.enterText(field, 'zzz');
    await tester.pump();
    expect(find.text('Animales'), findsNothing);

    await tester.enterText(field, '');
    await tester.pump();
    await tester.tap(find.text('Picante'));
    await tester.pump();
    expect(find.text('Previa del finde'), findsOneWidget);
    expect(find.text('Comida'), findsNothing);

    await tester.tap(find.text('Fácil'));
    await tester.pump();
    final easy = Catalog.builtIn
        .where((c) => averageDifficulty(c) <= 1.6)
        .toList();
    final hard = Catalog.builtIn
        .where((c) => averageDifficulty(c) > 1.6)
        .toList();
    expect(easy, isNotEmpty);
    expect(hard, isNotEmpty);
    expect(find.text(easy.first.name), findsOneWidget);
    expect(find.text(hard.first.name), findsNothing);
  });

  testWidgets(
    'Categorías resume la selección, exige al menos una y devuelve el resultado',
    (tester) async {
      final prefs = await testPrefs();
      await pumpImpostorApp(tester, prefs);
      await openCategories(tester);

      final initialWords = Catalog.byIds(['comida', 'cine', 'futbol'])
          .fold<int>(0, (s, c) => s + c.words.length);
      expect(find.text('3 mazos'), findsOneWidget);
      expect(find.text('$initialWords palabras · sin repetir'), findsOneWidget);

      for (final name in ['Comida', 'Cine y series', 'Fútbol']) {
        await tester.tap(find.text(name));
        await tester.pump();
      }
      expect(find.text('0 mazos'), findsOneWidget);
      expect(find.text('0 palabras · sin repetir'), findsOneWidget);

      await tester.tap(find.text('Listo'));
      await tester.pumpAndSettle();
      expect(find.text('Categorías'), findsOneWidget);

      await tester.tap(find.text('Comida'));
      await tester.pump();
      final comida = Catalog.byIds(['comida']).single;
      expect(find.text('1 mazo'), findsOneWidget);
      expect(
        find.text('${comida.words.length} palabras · sin repetir'),
        findsOneWidget,
      );
      await tester.tap(find.text('Listo'));
      await tester.pumpAndSettle();
      expect(find.text('¿Quién está mintiendo?'), findsOneWidget);
      expect(find.text('1 mezclada'), findsOneWidget);

      await tester.tap(find.text('1 mezclada'));
      await tester.pumpAndSettle();
      expect(find.text('1 mazo'), findsOneWidget);
      await tester.ensureVisible(find.text('Al azar'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Al azar'));
      await tester.pump();
      expect(find.text('3 mazos'), findsOneWidget);
    },
  );
}
