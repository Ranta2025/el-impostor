import { useId } from 'react';
import { suspectMarkup, type Expression, type Suspect } from '../suspects';

interface SuspectArtProps {
  suspect: Suspect;
  expression?: Expression;
  className?: string;
}

/** Decorative: the player's name next to it is what assistive tech reads. */
export function SuspectArt({ suspect, expression = 'normal', className }: SuspectArtProps) {
  const id = `sg${useId().replace(/[^a-zA-Z0-9]/g, '')}`;
  return (
    <svg
      className={className === undefined ? 'suspect' : `suspect ${className}`}
      viewBox="0 0 100 100"
      aria-hidden="true"
      focusable="false"
      data-suspect={suspect}
      data-expression={expression}
      dangerouslySetInnerHTML={{ __html: suspectMarkup(suspect, expression, id) }}
    />
  );
}
