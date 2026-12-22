import type { CSSProperties } from 'react';

interface WordGridProps {
  words: readonly string[];
  /** Secret word to highlight (never passed for impostor/Mr. White views). */
  secret?: string | null;
  /** When set, each word is a button that calls this with the word. */
  onPick?: (word: string) => void;
  disabled?: boolean;
  label?: string;
  className?: string;
}

export function WordGrid({
  words,
  secret = null,
  onPick,
  disabled = false,
  label,
  className,
}: WordGridProps) {
  const interactive = onPick !== undefined;
  const classes = className === undefined ? 'word-grid' : `word-grid ${className}`;
  return (
    <ol className={classes} aria-label={label ?? 'Las 16 palabras'}>
      {words.map((word, index) => {
        const isSecret = secret !== null && word === secret;
        const cellClass = `word-cell${isSecret ? ' secret' : ''}`;
        // Lets the text shrink to its longest part instead of splitting a word.
        const longest = Math.max(...word.split(/\s+/).map((part) => part.length));
        const fit = { '--longest': longest } as CSSProperties;
        return (
          <li key={`${word}-${index}`}>
            {interactive ? (
              <button
                type="button"
                className={cellClass}
                style={fit}
                disabled={disabled}
                aria-label={isSecret ? `${word} (palabra secreta)` : word}
                aria-current={isSecret ? 'true' : undefined}
                onClick={() => onPick(word)}
              >
                {word}
              </button>
            ) : (
              <span
                className={cellClass}
                style={fit}
                aria-label={isSecret ? `${word} (palabra secreta)` : undefined}
                aria-current={isSecret ? 'true' : undefined}
              >
                {word}
              </span>
            )}
          </li>
        );
      })}
    </ol>
  );
}
