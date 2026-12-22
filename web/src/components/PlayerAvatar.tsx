import { suspectFor, type Expression } from '../suspects';
import { SuspectArt } from './SuspectArt';

const TONES = ['tone-a', 'tone-b', 'tone-c', 'tone-d'] as const;

/** Cycles the four palette accents (accent + aurora 0/2/3) for category tiles. */
export function toneClass(index: number): string {
  return TONES[((index % TONES.length) + TONES.length) % TONES.length]!;
}

interface PlayerAvatarProps {
  playerId: string;
  /** Roster position, used when the id has no number. */
  index: number;
  expression?: Expression;
  className?: string;
}

export function PlayerAvatar({ playerId, index, expression, className }: PlayerAvatarProps) {
  return (
    <SuspectArt
      suspect={suspectFor(playerId, index)}
      expression={expression}
      className={className === undefined ? 'avatar' : `avatar ${className}`}
    />
  );
}
