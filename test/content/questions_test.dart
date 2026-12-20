import 'package:flutter_test/flutter_test.dart';
import 'package:impostor_app/content/questions.dart';

List<QuestionPair> _bank(int n) => [
  for (var i = 0; i < n; i++)
    QuestionPair(
      citizens: '¿Pregunta ciudadana $i?',
      impostor: '¿Pregunta impostora $i?',
    ),
];

void main() {
  group('validateQuestions (S28)', () {
    test('the bundled bank ships at least 70 valid pairs', () {
      expect(QuestionBank.all.length, greaterThanOrEqualTo(minQuestionPairs));
      expect(QuestionBank.all.length, greaterThanOrEqualTo(70));
      expect(validateQuestions(QuestionBank.all), isEmpty);
    });

    test('rejects a bank with fewer than 70 pairs', () {
      final problems = validateQuestions(_bank(69));
      expect(problems, contains('Bank has 69 pairs, needs at least 70'));
    });

    test('rejects empty questions and questions not ending in "?"', () {
      final bank = _bank(70);
      bank[0] = const QuestionPair(
        citizens: '',
        impostor: '¿Pregunta impostora 0?',
      );
      bank[1] = const QuestionPair(
        citizens: '¿Pregunta ciudadana 1?',
        impostor: 'Pregunta sin signo 1',
      );
      bank[2] = const QuestionPair(
        citizens: 'Pregunta sin signo 2',
        impostor: '¿Pregunta impostora 2?',
      );
      final problems = validateQuestions(bank);
      expect(
        problems,
        containsAll([
          'Empty citizens question in pair 0',
          'Impostor question must end in "?": "Pregunta sin signo 1"',
          'Citizens question must end in "?": "Pregunta sin signo 2"',
        ]),
      );
    });

    test('rejects a pair whose two questions are the same', () {
      final bank = _bank(70);
      bank[4] = const QuestionPair(
        citizens: '¿Qué comida pedirías hoy?',
        impostor: '¿Que comida pedirias hoy?',
      );
      final problems = validateQuestions(bank);
      expect(problems, contains('Pair 4 has two identical questions'));
      expect(
        problems,
        contains('Duplicate question "¿Que comida pedirias hoy?"'),
      );
    });

    test('rejects duplicate questions and duplicated pairs', () {
      final bank = _bank(70);
      bank[5] = const QuestionPair(
        citizens: '¿Repetida?',
        impostor: '¿Otra repetida?',
      );
      bank[6] = const QuestionPair(
        citizens: '¿Repetida?',
        impostor: '¿Otra repetida?',
      );
      final problems = validateQuestions(bank);
      expect(problems, contains('Duplicate question "¿Repetida?"'));
      expect(problems, contains('Duplicate question "¿Otra repetida?"'));
      expect(
        problems,
        contains('Duplicate pair "¿Repetida?" / "¿Otra repetida?"'),
      );
    });
  });
}
