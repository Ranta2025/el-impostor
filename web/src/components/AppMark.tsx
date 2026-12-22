/** The app icon (lib/ui/app_mark.dart): a masked suspect behind a card. */
export function AppMark({ className }: { className?: string }) {
  return (
    <svg className={className} viewBox="18 18 72 72" aria-hidden="true" focusable="false">
      <path fill="#7C5CFF" d="M0 0H108V108H0Z" />
      <circle cx="54" cy="59" r="29.6" fill="#FFD84D" />
      <ellipse cx="40" cy="39" rx="6.7" ry="3.3" fill="#fff" opacity=".6" transform="rotate(-28 40 39)" />
      <path fill="#22113D" d="M31 56L21.4 49.4L22.9 62.6ZM77 56L86.6 49.4L85.1 62.6Z" />
      <rect x="28.8" y="45.6" width="50.4" height="20.8" rx="10.4" fill="#22113D" />
      <g fill="#fff">
        <ellipse cx="43.6" cy="56" rx="7.5" ry="6.9" />
        <ellipse cx="64.4" cy="56" rx="7.5" ry="6.9" />
      </g>
      <g fill="#22113D">
        <circle cx="41.7" cy="56.7" r="4.2" />
        <circle cx="62.5" cy="56.7" r="4.2" />
      </g>
      <g fill="#fff">
        <circle cx="44" cy="54.4" r="1.5" />
        <circle cx="64.8" cy="54.4" r="1.5" />
      </g>
      <g transform="rotate(-8 54 80)">
        <rect x="4" y="72" width="100" height="62" rx="9" fill="#22113D" opacity=".35" />
        <rect x="4" y="74" width="100" height="62" rx="9" fill="#C6FF3E" />
      </g>
    </svg>
  );
}
