import { useEffect, useState, type FormEvent, type ReactNode } from 'react';
import { createPortal } from 'react-dom';
import { MAX_CHAT_LENGTH } from '../../../shared/protocol';
import { useStickToEnd } from '../useStickToEnd';
import { ChatIcon, SendIcon, XIcon } from './icons';
import type { ChatView } from '../state/roomState';

interface ChatDrawerProps {
  chat: ChatView;
  open: boolean;
  onOpenChange: (open: boolean) => void;
  onSend: (text: string) => void;
  /** Laptop layout: always open in the right column, without a button or dialog. */
  docked?: boolean;
}

export function ChatDrawer({ chat, open, onOpenChange, onSend, docked = false }: ChatDrawerProps) {
  const [draft, setDraft] = useState('');
  const trimmed = draft.trim();
  const list = useStickToEnd<HTMLDivElement>(chat.messages.length, open || docked);
  const buttonLabel = chat.unread > 0 ? `Chat (${chat.unread} sin leer)` : 'Chat';

  const submit = (event: FormEvent<HTMLFormElement>): void => {
    event.preventDefault();
    if (trimmed.length === 0) return;
    onSend(trimmed);
    setDraft('');
  };

  // A docked chat is on screen, so its messages never count as unread.
  useEffect(() => {
    if (docked && !open) onOpenChange(true);
  }, [docked, open]);
  useEffect(() => {
    if (!docked) return;
    return () => onOpenChange(false);
  }, [docked]);

  const messages: ReactNode = (
    <div className="chat-messages" aria-live="polite" ref={list.ref} onScroll={list.onScroll}>
      {chat.messages.length === 0 ? (
        <p className="muted">Todavía no hay mensajes.</p>
      ) : (
        chat.messages.map((message) =>
          message.kind === 'system' ? (
            <p key={message.id} className="chat-system">
              {message.text}
            </p>
          ) : (
            <div key={message.id} className={`chat-bubble${message.mine ? ' mine' : ''}`}>
              <span className="chat-name">{message.mine ? 'Vos' : message.name}</span>
              <p>{message.text}</p>
            </div>
          ),
        )
      )}
    </div>
  );

  const form: ReactNode = (
    <form className="chat-form" onSubmit={submit}>
      <label htmlFor="chat-input">Mensaje</label>
      <div className="chat-form-row">
        <input
          id="chat-input"
          value={draft}
          maxLength={MAX_CHAT_LENGTH}
          autoComplete="off"
          placeholder="Escribí un mensaje…"
          onChange={(event) => setDraft(event.target.value)}
        />
        <button type="submit" className="pill-btn compact" disabled={trimmed.length === 0}>
          <SendIcon />
          Enviar
        </button>
      </div>
    </form>
  );

  if (docked) {
    return (
      <section className="chat-docked" aria-label="Chat">
        {messages}
        {form}
      </section>
    );
  }

  return (
    <>
      <button
        type="button"
        className="icon-btn head-icon"
        aria-label={buttonLabel}
        onClick={() => onOpenChange(true)}
      >
        <ChatIcon />
        {chat.unread > 0 ? <span className="chat-badge">{chat.unread}</span> : null}
      </button>
      {open
        ? createPortal(
            <div
              className="modal-backdrop chat-backdrop"
              role="presentation"
              onClick={() => onOpenChange(false)}
            >
              <section
                className="sheet chat-sheet"
                role="dialog"
                aria-modal="true"
                aria-labelledby="chat-title"
                onClick={(event) => event.stopPropagation()}
              >
                <div className="sheet-head">
                  <h2 id="chat-title">
                    <ChatIcon className="title-icon" />
                    Chat
                  </h2>
                  <button
                    type="button"
                    className="icon-btn"
                    aria-label="Cerrar chat"
                    onClick={() => onOpenChange(false)}
                  >
                    <XIcon />
                  </button>
                </div>
                {messages}
                {form}
              </section>
            </div>,
            document.body,
          )
        : null}
    </>
  );
}
