import 'catalog.dart' show normalizeWord;
import 'questions_data.dart';

/// One Preguntas pair: citizens answer [citizens], the impostor answers
/// [impostor] without knowing it is different (S28).
class QuestionPair {
  const QuestionPair({required this.citizens, required this.impostor});

  final String citizens;
  final String impostor;

  /// Accent-free form of the citizens question, used for uniqueness and
  /// recent-pair memory.
  String get key => normalizeWord(citizens);
}

const minQuestionPairs = 70;

class QuestionBank {
  static const List<QuestionPair> all = questionPairs;
}

/// Returns every rule violation in [pairs]; empty means valid (S28).
List<String> validateQuestions(List<QuestionPair> pairs) {
  final problems = <String>[];
  if (pairs.length < minQuestionPairs) {
    problems.add(
      'Bank has ${pairs.length} pairs, needs at least $minQuestionPairs',
    );
  }
  final seenQuestions = <String>{};
  final seenPairs = <String>{};
  for (var index = 0; index < pairs.length; index++) {
    final pair = pairs[index];
    final citizens = pair.citizens.trim();
    final impostor = pair.impostor.trim();
    if (citizens.isEmpty) {
      problems.add('Empty citizens question in pair $index');
    } else if (!citizens.endsWith('?')) {
      problems.add('Citizens question must end in "?": "$citizens"');
    }
    if (impostor.isEmpty) {
      problems.add('Empty impostor question in pair $index');
    } else if (!impostor.endsWith('?')) {
      problems.add('Impostor question must end in "?": "$impostor"');
    }
    final normCitizens = normalizeWord(citizens);
    final normImpostor = normalizeWord(impostor);
    if (normCitizens.isNotEmpty &&
        normImpostor.isNotEmpty &&
        normCitizens == normImpostor) {
      problems.add('Pair $index has two identical questions');
    }
    if (normCitizens.isNotEmpty && !seenQuestions.add(normCitizens)) {
      problems.add('Duplicate question "$citizens"');
    }
    if (normImpostor.isNotEmpty && !seenQuestions.add(normImpostor)) {
      problems.add('Duplicate question "$impostor"');
    }
    final pairKey = '$normCitizens|$normImpostor';
    if (!seenPairs.add(pairKey)) {
      problems.add('Duplicate pair "$citizens" / "$impostor"');
    }
  }
  return problems;
}
