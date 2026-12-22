/**
 * "Los Sospechosos": the six characters of the app, ported from
 * lib/characters/suspects.dart to inline SVG markup (no image files).
 * The same markup feeds the React component and the shareable result image.
 */
export const SUSPECTS = ['bolo', 'cubi', 'gota', 'tubi', 'fanti', 'michi'] as const;

export type Suspect = (typeof SUSPECTS)[number];
export type Expression = 'normal' | 'closed' | 'suspicion' | 'impostor' | 'happy';

/**
 * Derived from the numeric player id `p<n>`, so every client agrees without a
 * protocol change. Unknown id formats fall back to the roster position.
 */
export function suspectFor(playerId: string, rosterIndex = 0): Suspect {
  const match = /^p([1-9]\d*)$/.exec(playerId);
  const n = match === null ? Math.max(0, rosterIndex) : Number(match[1]) - 1;
  return SUSPECTS[n % SUSPECTS.length]!;
}

/** Colour, eye height, highlight position and body. */
const RECIPES: Record<Suspect, [string, number, number, number, string]> = {
  bolo: ['#FFD84D', 52, 31, 29, '<circle cx="50" cy="54" r="40"/>'],
  cubi: ['#FF8FB8', 52, 30, 30, '<rect x="12" y="16" width="76" height="76" rx="24"/>'],
  gota: ['#6FD6FF', 62, 37, 42, '<path d="M50 8C50 8 84 42 84 62A34 34 0 0 1 16 62C16 42 50 8 50 8Z"/>'],
  tubi: ['#9BE36B', 44, 36, 23, '<rect x="22" y="8" width="56" height="88" rx="28"/>'],
  fanti: ['#E2D8FF', 48, 31, 29, '<path d="M14 56C14 30 30 12 50 12C70 12 86 30 86 56V90L74 82L62 90L50 82L38 90L26 82L14 90Z"/>'],
  michi: ['#FFA96B', 58, 31, 40, '<path d="M20 42L23 8L46 27ZM80 42L54 27L77 8Z"/><circle cx="50" cy="58" r="36"/>'],
};

const INK = '#22113D';

function shade(hex: string, factor: number): string {
  const n = Number.parseInt(hex.slice(1), 16);
  return `rgb(${[n >> 16, (n >> 8) & 255, n & 255]
    .map((channel) => Math.min(255, Math.round(channel * factor)))
    .join(',')})`;
}

/** Inner markup of a `0 0 100 100` SVG. `gradientId` must be document-unique. */
export function suspectMarkup(suspect: Suspect, expression: Expression, gradientId: string): string {
  const [color, y, hx, hy, body] = RECIPES[suspect];
  const narrow = suspect === 'tubi';
  const l = narrow ? 40 : 37;
  const r = narrow ? 60 : 63;
  const rx = narrow ? 8 : 9;

  const eye = (x: number, px: number, py: number, w = rx, h = rx + 1.5): string =>
    `<ellipse cx="${x}" cy="${y}" rx="${w}" ry="${h}" fill="#fff"/><circle cx="${x + px}" cy="${y + py}" r="${Math.min(w, h) * 0.6}" fill="${INK}"/><circle cx="${x + px + 2.2}" cy="${y + py - 2.2}" r="1.7" fill="#fff"/>`;
  const line = (d: string, width = 3.2): string =>
    `<path d="${d}" fill="none" stroke="${INK}" stroke-width="${width}" stroke-linecap="round"/>`;
  const arc = (x: number, dy: number): string => {
    const q = y + (dy > 0 ? -1 : 2);
    return line(`M${x - 7} ${q}Q${x} ${q + dy} ${x + 7} ${q}`, 3.6);
  };
  const blush = `<g fill="#FF5E92" opacity=".5"><ellipse cx="${l - 8}" cy="${y + 13}" rx="6" ry="3.4"/><ellipse cx="${r + 8}" cy="${y + 13}" rx="6" ry="3.4"/></g>`;

  let face: string;
  if (expression === 'closed') {
    face = `${arc(l, 7)}${arc(r, 7)}${blush}<circle cx="50" cy="${y + 15}" r="2.6" fill="${INK}"/>`;
  } else if (expression === 'happy') {
    face = `${arc(l, -9)}${arc(r, -9)}${blush}<path d="M43 ${y + 11}Q50 ${y + 22} 57 ${y + 11}Z" fill="${INK}"/><ellipse cx="50" cy="${y + 16.5}" rx="3.4" ry="1.8" fill="#FF6F9C"/>`;
  } else if (expression === 'suspicion') {
    face =
      [l, r]
        .map(
          (x) =>
            `${eye(x, 3.6, 1.5)}<rect x="${x - rx - 1.5}" y="${y - rx - 4}" width="${2 * rx + 3}" height="${rx + 4}" fill="${color}"/>${line(`M${x - rx} ${y}H${x + rx}`, 3)}`,
        )
        .join('') + line(`M45 ${y + 17}L55 ${y + 15}`);
  } else if (expression === 'impostor') {
    const x0 = l - rx - 7;
    const w = r - l + 2 * rx + 14;
    face = `<g fill="${INK}"><path d="M${x0 + 2} ${y - 3}l-11 -6l2 11ZM${x0 + w - 2} ${y - 3}l11 -6l-2 11Z"/><rect x="${x0}" y="${y - rx - 2}" width="${w}" height="${2 * rx + 4}" rx="${rx + 2}"/></g>${eye(l, -2, 1, rx * 0.78, rx * 0.66)}${eye(r, -2, 1, rx * 0.78, rx * 0.66)}${line(`M44 ${y + 17}Q51 ${y + 21} 56 ${y + 15}`)}`;
  } else {
    face = `${eye(l, 1, 1.5)}${eye(r, 1, 1.5)}${blush}${line(`M45 ${y + 15}Q50 ${y + 20} 55 ${y + 15}`)}`;
  }

  const feet =
    suspect === 'fanti'
      ? ''
      : `<g fill="${shade(color, 0.66)}"><ellipse cx="37" cy="94" rx="9" ry="5"/><ellipse cx="63" cy="94" rx="9" ry="5"/></g>`;
  return `<linearGradient id="${gradientId}" x1="0" y1="8" x2="0" y2="98" gradientUnits="userSpaceOnUse"><stop offset="0" stop-color="${shade(color, 1.06)}"/><stop offset=".6" stop-color="${color}"/><stop offset="1" stop-color="${shade(color, 0.8)}"/></linearGradient>${feet}<g fill="url(#${gradientId})">${body}</g><ellipse cx="${hx}" cy="${hy}" rx="9" ry="4.5" fill="#fff" opacity=".5" transform="rotate(-28 ${hx} ${hy})"/>${face}`;
}
