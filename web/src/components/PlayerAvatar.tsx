const TONES = ['tone-a', 'tone-b', 'tone-c', 'tone-d'] as const;

/** Cycles the four palette accents (accent + aurora 0/2/3) for player chips. */
export function toneClass(index: number): string {
  return TONES[((index % TONES.length) + TONES.length) % TONES.length]!;
}

interface PlayerAvatarProps {
  name: string;
  index: number;
  className?: string;
}

export function PlayerAvatar({ name, index, className }: PlayerAvatarProps) {
  const initial = name.trim().slice(0, 1).toUpperCase() || '?';
  const classes = className === undefined
    ? `avatar ${toneClass(index)}`
    : `avatar ${toneClass(index)} ${className}`;
  return (
    <span className={classes} aria-hidden="true">
      {initial}
    </span>
  );
}
