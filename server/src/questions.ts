import { normalizeWord } from './catalog';
import { QUESTION_PAIRS, type RawQuestionPair } from './questions_data';

/** One Preguntas pair with its normalized key for used/recent memory. */
export interface QuestionPair extends RawQuestionPair {
  key: string;
}

export const MIN_QUESTION_PAIRS = 70;

export function questionKey(pair: RawQuestionPair): string {
  return normalizeWord(pair.citizens);
}

export const QUESTION_BANK: readonly QuestionPair[] = Object.freeze(
  QUESTION_PAIRS.map((pair) => ({
    citizens: pair.citizens,
    impostor: pair.impostor,
    key: questionKey(pair),
  })),
);

/** Returns every rule violation in the pairs; empty means valid (S50). */
export function validateQuestions(
  pairs: readonly RawQuestionPair[],
): string[] {
  const problems: string[] = [];
  if (pairs.length < MIN_QUESTION_PAIRS) {
    problems.push(
      `Bank has ${pairs.length} pairs, needs at least ${MIN_QUESTION_PAIRS}`,
    );
  }
  const seenQuestions = new Set<string>();
  const seenPairs = new Set<string>();
  for (let index = 0; index < pairs.length; index++) {
    const pair = pairs[index]!;
    const citizens = pair.citizens.trim();
    const impostor = pair.impostor.trim();
    if (citizens.length === 0) {
      problems.push(`Empty citizens question in pair ${index}`);
    } else if (!citizens.endsWith('?')) {
      problems.push(`Citizens question must end in "?": "${citizens}"`);
    }
    if (impostor.length === 0) {
      problems.push(`Empty impostor question in pair ${index}`);
    } else if (!impostor.endsWith('?')) {
      problems.push(`Impostor question must end in "?": "${impostor}"`);
    }
    const normCitizens = normalizeWord(citizens);
    const normImpostor = normalizeWord(impostor);
    if (
      normCitizens.length > 0 &&
      normImpostor.length > 0 &&
      normCitizens === normImpostor
    ) {
      problems.push(`Pair ${index} has two identical questions`);
    }
    if (normCitizens.length > 0 && !seenQuestions.has(normCitizens)) {
      seenQuestions.add(normCitizens);
    } else if (normCitizens.length > 0) {
      problems.push(`Duplicate question "${citizens}"`);
    }
    if (normImpostor.length > 0 && !seenQuestions.has(normImpostor)) {
      seenQuestions.add(normImpostor);
    } else if (normImpostor.length > 0) {
      problems.push(`Duplicate question "${impostor}"`);
    }
    const pairKey = `${normCitizens}|${normImpostor}`;
    if (!seenPairs.has(pairKey)) {
      seenPairs.add(pairKey);
    } else {
      problems.push(`Duplicate pair "${citizens}" / "${impostor}"`);
    }
  }
  return problems;
}

export function findQuestionPair(
  citizens: string,
  impostor?: string,
): QuestionPair | undefined {
  const key = normalizeWord(citizens);
  return QUESTION_BANK.find(
    (pair) =>
      pair.key === key &&
      (impostor === undefined || pair.impostor === impostor),
  );
}
