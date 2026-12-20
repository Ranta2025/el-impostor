import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

interface RawWord {
  word: string;
  hint: string;
  difficulty: number;
}

interface RawCategory {
  id: string;
  name: string;
  icon: string;
  spicy: boolean;
  words: RawWord[];
}

const sourcePath = fileURLToPath(
  new URL('../../lib/content/catalog_data.dart', import.meta.url),
);
const outputPath = fileURLToPath(new URL('../src/catalog.ts', import.meta.url));

const source = readFileSync(sourcePath, 'utf8');

const categoryPattern =
  /\(\s*'([^']*)',\s*'([^']*)',\s*CategoryIcon\.([A-Za-z]+),\s*(true|false),\s*\[([\s\S]*?)\],\s*\)/g;

const categories: RawCategory[] = [];
for (const match of source.matchAll(categoryPattern)) {
  const [, id, name, icon, spicyRaw, wordsBlock] = match;
  if (id === undefined || name === undefined || icon === undefined || spicyRaw === undefined || wordsBlock === undefined) {
    throw new Error('Unexpected category tuple while reading catalog_data.dart');
  }
  const words: RawWord[] = [];
  for (const wordMatch of wordsBlock.matchAll(/'([^']*)'/g)) {
    const raw = wordMatch[1];
    if (raw === undefined) continue;
    const parts = raw.split('|');
    const word = (parts[0] ?? '').trim();
    const hint = (parts[1] ?? '').trim();
    const difficulty = parts[2] === undefined ? 1 : Number.parseInt(parts[2].trim(), 10);
    if (word === '') throw new Error(`Empty word in category ${id}`);
    if (hint === '') throw new Error(`Missing hint for "${word}" in category ${id}`);
    if (!Number.isInteger(difficulty) || difficulty < 1 || difficulty > 3) {
      throw new Error(`Invalid difficulty for "${word}" in category ${id}`);
    }
    words.push({ word, hint, difficulty });
  }
  categories.push({
    id,
    name,
    icon,
    spicy: spicyRaw === 'true',
    words,
  });
}

if (categories.length < 16) {
  throw new Error(`Expected at least 16 categories, found ${categories.length}`);
}

const iconUnion = [...new Set(categories.map((category) => category.icon))]
  .sort()
  .map((icon) => JSON.stringify(icon))
  .join(' | ');

const serializedCategories = categories
  .map((category) => {
    const words = category.words
      .map(
        (word) =>
          `      { word: ${JSON.stringify(word.word)}, hint: ${JSON.stringify(word.hint)}, difficulty: ${word.difficulty} },`,
      )
      .join('\n');
    return `  {
    id: ${JSON.stringify(category.id)},
    name: ${JSON.stringify(category.name)},
    icon: ${JSON.stringify(category.icon)},
    spicy: ${category.spicy},
    words: [
${words}
    ],
  },`;
  })
  .join('\n');

const output = `// GENERATED FILE - do not edit by hand.
// Source: lib/content/catalog_data.dart
// Regenerate with: npm run generate:catalog (from server/)
// The catalog test fails if fewer than 16 categories exist or any word lacks a hint.

export type CategoryIcon = ${iconUnion};

export interface WordEntry {
  readonly word: string;
  readonly hint: string;
  readonly difficulty: number;
}

export interface Category {
  readonly id: string;
  readonly name: string;
  readonly icon: CategoryIcon;
  readonly spicy: boolean;
  readonly words: readonly WordEntry[];
}

export const MIN_WORDS_PER_CATEGORY = 20;

export const CATALOG: readonly Category[] = [
${serializedCategories}
];

export function catalogByIds(ids: readonly string[]): Category[] {
  const wanted = new Set(ids);
  return CATALOG.filter((category) => wanted.has(category.id));
}

const ACCENTS: Readonly<Record<string, string>> = {
  'á': 'a',
  'é': 'e',
  'í': 'i',
  'ó': 'o',
  'ú': 'u',
  'ü': 'u',
  'ñ': 'n',
};

/** Lower-case, accent-free, single-spaced form used for matching and checks. */
export function normalizeWord(value: string): string {
  const lowered = value.toLowerCase().trim().replace(/\\s+/g, ' ');
  return [...lowered].map((character) => ACCENTS[character] ?? character).join('');
}

/** Returns every rule violation in the catalog; empty means valid. */
export function validateCatalog(categories: readonly Category[]): string[] {
  const problems: string[] = [];
  const ids = new Set<string>();
  const words = new Set<string>();
  for (const category of categories) {
    if (ids.has(category.id)) {
      problems.push(\`Duplicate category id "\${category.id}"\`);
    }
    ids.add(category.id);
    if (category.words.length < MIN_WORDS_PER_CATEGORY) {
      problems.push(
        \`Category "\${category.id}" has \${category.words.length} words, needs \${MIN_WORDS_PER_CATEGORY}\`,
      );
    }
    for (const word of category.words) {
      const norm = normalizeWord(word.word);
      if (words.has(norm)) {
        problems.push(\`Duplicate word "\${norm}" in "\${category.id}"\`);
      }
      words.add(norm);
      const hint = normalizeWord(word.hint);
      if (hint === '') {
        problems.push(\`Empty hint for "\${word.word}" in "\${category.id}"\`);
      } else if (hint.includes(norm)) {
        problems.push(\`Hint reveals the word "\${word.word}" in "\${category.id}"\`);
      }
      if (word.difficulty < 1 || word.difficulty > 3) {
        problems.push(
          \`Difficulty \${word.difficulty} out of range for "\${word.word}" in "\${category.id}"\`,
        );
      }
    }
  }
  return problems;
}
`;

writeFileSync(outputPath, output, 'utf8');
