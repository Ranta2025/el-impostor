import type { ReactNode } from 'react';

interface CategoryIconProps {
  id: string;
  className?: string;
}

/**
 * One custom stroke icon per catalog category (S40). The ids match
 * `CATALOG` in server/src/catalog.ts. Icons are decorative (`aria-hidden`)
 * and inherit `currentColor`, so they never change a row's accessible name.
 */
const GLYPHS: Record<string, ReactNode> = {
  comida: (
    <>
      <path d="M7 3v5.5a2.5 2.5 0 0 0 5 0V3" />
      <path d="M9.5 11v10" />
      <path d="M16.5 3c1.8 1.4 2.7 3.4 2.7 6 0 1.7-.9 2.8-2.7 3.1V21" />
      <path d="M16.5 3v9" />
    </>
  ),
  cine: (
    <>
      <rect x="3" y="8.5" width="18" height="11.5" rx="2.5" />
      <path d="M4 8.5l2-4 4 2-2 4" />
      <path d="M10 6.5l4 2 2-4-4-2" />
      <path d="M10 12.8l4.8 2.2-4.8 2.2v-4.4Z" />
    </>
  ),
  futbol: (
    <>
      <circle cx="12" cy="12" r="8.5" />
      <path d="M12 8l3.2 2.3-1.2 3.7h-4L8.8 10.3 12 8Z" />
      <path d="M12 3.5V8" />
      <path d="M19.9 9.5l-4.7.5" />
      <path d="M16.6 19.3l-2.6-4.3" />
      <path d="M7.4 19.3l2.6-4.3" />
      <path d="M4.1 9.5l4.7.5" />
    </>
  ),
  lugares: (
    <>
      <path d="M12 21s6.5-5.5 6.5-11a6.5 6.5 0 1 0-13 0c0 5.5 6.5 11 6.5 11Z" />
      <circle cx="12" cy="10" r="2.3" />
    </>
  ),
  animales: (
    <>
      <ellipse cx="7" cy="8" rx="1.8" ry="2.4" />
      <ellipse cx="11.2" cy="5.5" rx="1.8" ry="2.4" />
      <ellipse cx="15.8" cy="6.2" rx="1.8" ry="2.4" />
      <ellipse cx="19" cy="9.6" rx="1.7" ry="2.2" />
      <path d="M12 12c-2.7 0-5.5 2.2-5.5 4.6 0 1.7 1.3 2.9 3 2.9 1 0 1.7-.4 2.5-.4s1.5.4 2.5.4c1.7 0 3-1.2 3-2.9 0-2.4-2.8-4.6-5.5-4.6Z" />
    </>
  ),
  videojuegos: (
    <>
      <path d="M7.5 8h9c2.4 0 4.3 1.7 4.7 4l.7 4.1c.3 1.8-1.9 2.8-3.2 1.5L16.5 15h-9l-2.2 2.6c-1.3 1.3-3.5.3-3.2-1.5l.7-4.1c.4-2.3 2.3-4 4.7-4Z" />
      <path d="M8 10.3v3.4" />
      <path d="M6.3 12h3.4" />
      <circle cx="15.5" cy="11.2" r="0.8" fill="currentColor" stroke="none" />
      <circle cx="17.6" cy="13.2" r="0.8" fill="currentColor" stroke="none" />
    </>
  ),
  famosos: (
    <>
      <path d="M12 3.2l2.7 5.4 6 .9-4.3 4.2 1 5.9-5.4-2.8-5.4 2.8 1-5.9L3.3 9.5l6-.9L12 3.2Z" />
      <path d="M18.8 3.4l.5 1.3 1.3.5-1.3.5-.5 1.3-.5-1.3-1.3-.5 1.3-.5.5-1.3Z" />
    </>
  ),
  previa: (
    <>
      <path d="M4 20l4.6-11.4 6.8 6.8L4 20Z" />
      <path d="M9.4 12.2l2.4 2.4" />
      <path d="M14 4.5c.5 1.7.1 2.9-1 4" />
      <path d="M18.5 5.2c.1 1.3-.3 2.4-1.2 3.2" />
      <path d="M19 11.5c-1 .3-1.8 1-2.2 2" />
      <path d="M13.5 3v1.6" />
      <circle cx="20" cy="8" r="0.8" fill="currentColor" stroke="none" />
    </>
  ),
  profesiones: (
    <>
      <rect x="3" y="7.5" width="18" height="12" rx="2.5" />
      <path d="M9 7.5V6a2 2 0 0 1 2-2h2a2 2 0 0 1 2 2v1.5" />
      <path d="M3 12.5h18" />
      <path d="M10.5 12.5v2h3v-2" />
    </>
  ),
  casa: (
    <>
      <path d="M4 10.5L12 4l8 6.5" />
      <path d="M6 9.5V20h12V9.5" />
      <path d="M10 20v-5h4v5" />
    </>
  ),
  deportes: (
    <>
      <path d="M3 9.5v5" />
      <path d="M6.5 7v10" />
      <path d="M6.5 12h11" />
      <path d="M17.5 7v10" />
      <path d="M21 9.5v5" />
    </>
  ),
  musica: (
    <>
      <path d="M9 18V6l10-2v12" />
      <path d="M9 10l10-2" />
      <circle cx="6.5" cy="18" r="2.5" />
      <circle cx="16.5" cy="16" r="2.5" />
    </>
  ),
  transporte: (
    <>
      <rect x="4" y="4.5" width="16" height="13" rx="3" />
      <path d="M4 11h16" />
      <circle cx="7.5" cy="17.5" r="2" />
      <circle cx="16.5" cy="17.5" r="2" />
      <path d="M7 8h4" />
      <path d="M14 8h3" />
      <path d="M8 14.5h.01" strokeWidth="2.6" />
      <path d="M16 14.5h.01" strokeWidth="2.6" />
    </>
  ),
  escuela: (
    <>
      <path d="M3 9l9-4.5L21 9l-9 4.5L3 9Z" />
      <path d="M7 11.2V16c0 1.8 2.2 3 5 3s5-1.2 5-3v-4.8" />
      <path d="M21 9v5" />
    </>
  ),
  heroes: (
    <>
      <path d="M4 8.5c2.4-2.4 5.2-2.8 8-1.1 2.8-1.7 5.6-1.3 8 1.1 0 4.6-2.4 7.2-5.8 7.8-1.2.2-2-.4-2.2-1.6-.2 1.2-1 1.8-2.2 1.6C6.4 15.7 4 13.1 4 8.5Z" />
      <path d="M7.2 10.2c.8.7 1.7 1 2.8 1" />
      <path d="M14 11.2c1.1 0 2-.3 2.8-1" />
    </>
  ),
  paises: (
    <>
      <circle cx="12" cy="12" r="8.5" />
      <path d="M3.5 12h17" />
      <path d="M12 3.5c2.4 2.3 3.6 5.1 3.6 8.5s-1.2 6.2-3.6 8.5c-2.4-2.3-3.6-5.1-3.6-8.5S9.6 5.8 12 3.5Z" />
      <path d="M5.5 7.8c1.8.8 4 1.2 6.5 1.2s4.7-.4 6.5-1.2" />
      <path d="M5.5 16.2c1.8-.8 4-1.2 6.5-1.2s4.7.4 6.5 1.2" />
    </>
  ),
};

const FALLBACK = (
  <>
    <rect x="4" y="4" width="16" height="16" rx="4" />
    <path d="M8.5 12h7" />
    <path d="M12 8.5v7" />
  </>
);

export function CategoryIcon({ id, className }: CategoryIconProps) {
  return (
    <svg
      className={className === undefined ? 'icon' : `icon ${className}`}
      viewBox="0 0 24 24"
      width="1em"
      height="1em"
      fill="none"
      stroke="currentColor"
      strokeWidth="1.9"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
      focusable="false"
    >
      {GLYPHS[id] ?? FALLBACK}
    </svg>
  );
}
