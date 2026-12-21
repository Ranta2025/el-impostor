import type { ReactNode, SVGProps } from 'react';

type IconProps = Omit<SVGProps<SVGSVGElement>, 'children' | 'viewBox'>;

/**
 * Inline SVG icon set for the web client (S38). Icons are stroke-only,
 * inherit `currentColor` and are always `aria-hidden`: they never change the
 * visible text or the accessible name of the control that hosts them.
 */
function Icon({ children, className, ...rest }: IconProps & { children: ReactNode }) {
  return (
    <svg
      className={className === undefined ? 'icon' : `icon ${className}`}
      viewBox="0 0 24 24"
      width="1em"
      height="1em"
      fill="none"
      stroke="currentColor"
      strokeWidth="2"
      strokeLinecap="round"
      strokeLinejoin="round"
      aria-hidden="true"
      focusable="false"
      {...rest}
    >
      {children}
    </svg>
  );
}

export function MaskIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M3 8.6C4.9 5.9 8.1 5 12 6.8c3.9-1.8 7.1-.9 9 1.8 0 4.4-2.3 7.3-5.8 8.4-1.5.5-2.5-.1-3.2-1.4-.7 1.3-1.7 1.9-3.2 1.4C5.3 15.9 3 13 3 8.6Z" />
      <circle cx="8.2" cy="10.6" r="1.1" fill="currentColor" stroke="none" />
      <circle cx="15.8" cy="10.6" r="1.1" fill="currentColor" stroke="none" />
    </Icon>
  );
}

export function EyeOffIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M3.2 12c2.2-3.6 5.2-5.2 8.8-5.2 1.5 0 2.9.3 4.1.8" />
      <path d="M20.8 12c-2.2 3.6-5.2 5.2-8.8 5.2-1.5 0-2.9-.3-4.1-.8" />
      <circle cx="12" cy="12" r="2.6" />
      <path d="M4.2 4.2l15.6 15.6" />
    </Icon>
  );
}

export function EyeIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M2.6 12C5.1 7.8 8.2 6.2 12 6.2s6.9 1.6 9.4 5.8c-2.5 4.2-5.6 5.8-9.4 5.8S5.1 16.2 2.6 12Z" />
      <circle cx="12" cy="12" r="2.8" />
    </Icon>
  );
}

export function UsersIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <circle cx="9" cy="8.5" r="3.2" />
      <path d="M3 19.5c.6-3.3 3-5 6-5s5.4 1.7 6 5" />
      <path d="M16 5.7a3 3 0 0 1 0 5.6" />
      <path d="M17.6 14.9c1.7.6 2.9 2.1 3.4 4.6" />
    </Icon>
  );
}

export function KeyIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <circle cx="8" cy="15.5" r="4" />
      <path d="M11 12.7L19.5 4.2" />
      <path d="M15.8 7.9l2.6 2.6" />
      <path d="M18.2 5.5L21 8.3" />
    </Icon>
  );
}

export function PlusIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M12 5v14" />
      <path d="M5 12h14" />
    </Icon>
  );
}

export function CopyIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <rect x="9" y="9" width="11" height="11" rx="2.5" />
      <path d="M15 9V6.5A2.5 2.5 0 0 0 12.5 4h-6A2.5 2.5 0 0 0 4 6.5v6A2.5 2.5 0 0 0 6.5 15H9" />
    </Icon>
  );
}

export function ShareIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <circle cx="18" cy="5.5" r="2.5" />
      <circle cx="6" cy="12" r="2.5" />
      <circle cx="18" cy="18.5" r="2.5" />
      <path d="M8.2 10.8l7.6-4.1" />
      <path d="M8.2 13.2l7.6 4.1" />
    </Icon>
  );
}

export function CrownIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M3.5 8l4.3 3.5L12 5.5l4.2 6L20.5 8l-1.6 9H5.1L3.5 8Z" />
      <path d="M5.1 20.2h13.8" />
    </Icon>
  );
}

export function ChatIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M20 12.2c0 3.9-3.6 7-8 7-1 0-2-.2-2.9-.5L5 20l1.1-3.4C4.8 15.4 4 13.9 4 12.2c0-3.9 3.6-7 8-7s8 3.1 8 7Z" />
      <path d="M9 12h.01" strokeWidth="2.6" />
      <path d="M12 12h.01" strokeWidth="2.6" />
      <path d="M15 12h.01" strokeWidth="2.6" />
    </Icon>
  );
}

export function SendIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M21 3.5L3.5 10.6l7 2.6 2.6 7L21 3.5Z" />
      <path d="M10.5 13.2L21 3.5" />
    </Icon>
  );
}

export function CheckIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M4.5 12.5l4.8 4.8L19.5 7" />
    </Icon>
  );
}

export function HandIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M8.5 12V6.2a1.5 1.5 0 0 1 3 0V11" />
      <path d="M11.5 11V4.8a1.5 1.5 0 0 1 3 0V11" />
      <path d="M14.5 11V6.2a1.5 1.5 0 0 1 3 0v8.3c0 3.3-2.2 5.5-5.3 5.5-2.7 0-4.3-1.3-5.6-3.9l-1.6-3.2a1.5 1.5 0 0 1 2.6-1.4l1.4 2.3V12" />
    </Icon>
  );
}

export function ClockIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <circle cx="12" cy="12" r="8.5" />
      <path d="M12 7.5V12l3 2" />
    </Icon>
  );
}

export function TrophyIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M8 4h8v5c0 2.5-1.7 4.5-4 4.5S8 11.5 8 9V4Z" />
      <path d="M8 5.5H5v1.8C5 9 6 10.2 7.7 10.5" />
      <path d="M16 5.5h3v1.8c0 1.7-1 2.9-2.7 3.2" />
      <path d="M12 13.5V17" />
      <path d="M10 20.5c0-2 .8-3.5 2-3.5s2 1.5 2 3.5" />
      <path d="M8.5 20.5h7" />
    </Icon>
  );
}

export function SlidersIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M4 7h9" />
      <path d="M17 7h3" />
      <circle cx="15" cy="7" r="2" />
      <path d="M4 12h3" />
      <path d="M11 12h9" />
      <circle cx="9" cy="12" r="2" />
      <path d="M4 17h11" />
      <path d="M19 17h1" />
      <circle cx="17" cy="17" r="2" />
    </Icon>
  );
}

export function PaletteIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M12 3.5a8.5 8.5 0 1 0 0 17c1.2 0 1.8-.8 1.8-1.7 0-1.5-1-2.1-1-3.2 0-.9.7-1.6 1.7-1.6h1.8c2.3 0 4.2-1.7 4.2-4.3 0-3.4-3.8-6.2-8.5-6.2Z" />
      <circle cx="8" cy="10.2" r="1" fill="currentColor" stroke="none" />
      <circle cx="11" cy="7.6" r="1" fill="currentColor" stroke="none" />
      <circle cx="15" cy="8.6" r="1" fill="currentColor" stroke="none" />
    </Icon>
  );
}

export function LogoutIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M10 4H6.5A2.5 2.5 0 0 0 4 6.5v11A2.5 2.5 0 0 0 6.5 20H10" />
      <path d="M15 8l4 4-4 4" />
      <path d="M19 12H9.5" />
    </Icon>
  );
}

export function ChevronDownIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M5.5 9l6.5 6.5L18.5 9" />
    </Icon>
  );
}

export function ChevronRightIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M9 5.5l6.5 6.5L9 18.5" />
    </Icon>
  );
}

export function StarIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M12 3.5l2.6 5.3 5.9.9-4.3 4.1 1 5.8-5.2-2.7-5.2 2.7 1-5.8L3.5 9.7l5.9-.9L12 3.5Z" />
    </Icon>
  );
}

export function SparkleIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M11 3l2 5.4 5.4 2-5.4 2-2 5.4-2-5.4L3.6 10.4l5.4-2L11 3Z" />
      <path d="M18.6 14.6l.8 2.1 2.1.8-2.1.8-.8 2.1-.8-2.1-2.1-.8 2.1-.8.8-2.1Z" />
    </Icon>
  );
}

export function SmileIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <circle cx="12" cy="12" r="8.5" />
      <path d="M8.4 14.2c.9 1.4 2.1 2.1 3.6 2.1s2.7-.7 3.6-2.1" />
      <path d="M9 9.6h.01" strokeWidth="2.6" />
      <path d="M15 9.6h.01" strokeWidth="2.6" />
    </Icon>
  );
}

export function XIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M6 6l12 12" />
      <path d="M18 6L6 18" />
    </Icon>
  );
}

export function DownloadIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M12 4v11" />
      <path d="M7.5 10.5L12 15l4.5-4.5" />
      <path d="M5 19h14" />
    </Icon>
  );
}

export function MicIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <rect x="9" y="3.5" width="6" height="10" rx="3" />
      <path d="M5.5 11.5a6.5 6.5 0 0 0 13 0" />
      <path d="M12 18v3" />
      <path d="M8.5 21h7" />
    </Icon>
  );
}

export function MicOffIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <rect x="9" y="3.5" width="6" height="10" rx="3" />
      <path d="M5.5 11.5a6.5 6.5 0 0 0 13 0" />
      <path d="M12 18v3" />
      <path d="M8.5 21h7" />
      <path d="M4 4l16 16" />
    </Icon>
  );
}

export function SmartphoneIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <rect x="7" y="3" width="10" height="18" rx="2.2" />
      <path d="M10.5 18h3" />
    </Icon>
  );
}

export function TimerIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <circle cx="12" cy="13.2" r="7.3" />
      <path d="M12 9.4v3.8l2.6 1.7" />
      <path d="M9.6 3.2h4.8" />
      <path d="M12 3.2v2.7" />
      <path d="M18.2 6.4l1.4-1.4" />
    </Icon>
  );
}

export function TwoWordsIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <rect x="3.5" y="4" width="10.5" height="8.5" rx="2.2" />
      <rect x="10" y="11.5" width="10.5" height="8.5" rx="2.2" />
      <path d="M6.4 8.2h4.6" />
      <path d="M12.8 15.8h4.7" />
    </Icon>
  );
}

export function ChameleonIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M4.2 13.8c1.8-4.2 5.1-6.3 9.2-6.3 2.4 0 4.3.8 5.9 2.3" />
      <path d="M19.3 9.8c1.1 2.4.4 5.1-1.9 6.7-2.1 1.5-4.8 1.6-7.3.4" />
      <path d="M8.2 16.9c-2.2-.7-3.6-2-4-4.1-.4-1.8.2-3.3 1.7-4.4" />
      <circle cx="14.4" cy="10.6" r="2.1" />
      <path d="M14.4 10.6h.01" strokeWidth="2.8" />
      <path d="M4.8 5.4l1.2 2.1" />
      <path d="M8.3 4.3l.4 2.4" />
    </Icon>
  );
}

export function BufonIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M7.2 9.4L5 4.8l4.3 2.5L12 3.8l2.7 3.5L19 4.8l-2.2 4.6" />
      <path d="M7.2 9.4c1.3 1.3 3 2 4.8 2s3.5-.7 4.8-2" />
      <circle cx="5" cy="4.8" r="1.1" />
      <circle cx="19" cy="4.8" r="1.1" />
      <circle cx="12" cy="3.8" r="1.1" />
      <path d="M8.4 14.5c.8 1.4 2 2.1 3.6 2.1s2.8-.7 3.6-2.1" />
      <path d="M9.3 11.9h.01" strokeWidth="2.6" />
      <path d="M14.7 11.9h.01" strokeWidth="2.6" />
    </Icon>
  );
}

export function MrWhiteIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M5 11.5c0-3.4 2.9-6 7-6s7 2.6 7 6" />
      <path d="M4.4 11.5h15.2" />
      <path d="M6.2 11.5v5.7c1.8 1 3.7 1.5 5.8 1.5s4-.5 5.8-1.5v-5.7" />
      <circle cx="15" cy="14" r="1.7" />
      <path d="M6.5 3.8l11 11" />
    </Icon>
  );
}

export function QuestionIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <circle cx="12" cy="12" r="8.5" />
      <path d="M9.4 9.5a2.8 2.8 0 1 1 4.4 2.3c-.9.6-1.6 1.1-1.6 2.1" />
      <path d="M12.2 17h.01" strokeWidth="2.8" />
    </Icon>
  );
}

export function SpyIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M3.5 13c2.1-4.2 5-6.3 8.5-6.3s6.4 2.1 8.5 6.3" />
      <path d="M5.2 13.6c1.9 2.8 4.2 4.2 6.8 4.2s4.9-1.4 6.8-4.2" />
      <circle cx="9.2" cy="12" r="1.2" fill="currentColor" stroke="none" />
      <circle cx="14.8" cy="12" r="1.2" fill="currentColor" stroke="none" />
      <path d="M8.6 5.2L10 3.7M15.4 5.2L14 3.7" />
    </Icon>
  );
}

export function PencilIcon(props: IconProps) {
  return (
    <Icon {...props}>
      <path d="M4 20l1-4.2L16.3 4.5a2.1 2.1 0 0 1 3 3L8 18.8 4 20Z" />
      <path d="M14.8 6l3 3" />
      <path d="M5 15.8l3.1 3.1" />
    </Icon>
  );
}
