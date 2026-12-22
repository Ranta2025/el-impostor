import { useLayoutEffect, useRef, type RefObject } from 'react';

interface StickToEnd<T> {
  ref: RefObject<T | null>;
  onScroll: () => void;
}

/** Keeps a growing list at its newest entry, unless the reader scrolled back. */
export function useStickToEnd<T extends HTMLElement>(count: number, visible = true): StickToEnd<T> {
  const ref = useRef<T>(null);
  const atEnd = useRef(true);

  useLayoutEffect(() => {
    atEnd.current = true;
  }, [visible]);

  useLayoutEffect(() => {
    const list = ref.current;
    if (list !== null && atEnd.current) list.scrollTop = list.scrollHeight;
  }, [count, visible]);

  const onScroll = (): void => {
    const list = ref.current;
    if (list === null) return;
    atEnd.current = list.scrollHeight - list.scrollTop - list.clientHeight < 24;
  };

  return { ref, onScroll };
}
