import { useEffect, useState } from 'react';

export function formatCountdown(ms: number): string {
  const totalSeconds = Math.max(0, Math.ceil(ms / 1000));
  const minutes = Math.floor(totalSeconds / 60);
  const seconds = totalSeconds % 60;
  return `${minutes}:${String(seconds).padStart(2, '0')}`;
}

export function useCountdown(deadline: number | null): {
  remainingMs: number | null;
  expired: boolean;
  lastTen: boolean;
  label: string | null;
} {
  const [now, setNow] = useState(() => Date.now());

  useEffect(() => {
    if (deadline === null) return;
    setNow(Date.now());
    if (Date.now() >= deadline) return;
    const timer = setInterval(() => {
      const current = Date.now();
      setNow(current);
      if (current >= deadline) clearInterval(timer);
    }, 250);
    return () => clearInterval(timer);
  }, [deadline]);

  if (deadline === null) {
    return { remainingMs: null, expired: false, lastTen: false, label: null };
  }
  const remainingMs = Math.max(0, deadline - now);
  const expired = remainingMs <= 0;
  const lastTen = remainingMs > 0 && remainingMs <= 10_000;
  return {
    remainingMs,
    expired,
    lastTen,
    label: formatCountdown(remainingMs),
  };
}
