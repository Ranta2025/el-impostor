import { useState, type FormEvent } from 'react';
import { MAX_CHAT_LENGTH } from '../../../shared/protocol';
import { ChatIcon, SendIcon, XIcon } from './icons';
import type { ChatView } from '../state/roomState';

interface ChatDrawerProps {
  chat: ChatView;
  open: boolean;
  onOpenChange: (open: boolean) => void;
  onSend: (text: string) => void;
}

export function ChatDrawer({ chat, open, onOpenChange, onSend }: ChatDrawerProps) {
  const [draft, setDraft] = useState('');
  const trimmed = draft.trim();
  const buttonLabel = chat.unread > 0 ? `Chat (${chat.unread} sin leer)` : 'Chat';

  const submit = (event: FormEvent<HTMLFormElement>): void => {
    event.preventDefault();
    if (trimmed.length === 0) return;
    onSend(trimmed);
    setDraft('');
  };

  return (
    <>
      <button
        type="button"
        className="chat-fab"
        aria-label={buttonLabel}
        onClick={() => onOpenChange(true)}
      >
        <span className="chat-fab-icon" aria-hidden="true">
          <ChatIcon />
        </span>
        <span>Chat</span>
        {chat.unread > 0 ? <span className="chat-badge">{chat.unread}</span> : null}
      </button>
      {open ? (
        <div className="modal-backdrop chat-backdrop" role="presentation" onClick={() => onOpenChange(false)}>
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
            <div className="chat-messages" aria-live="polite">
              {chat.messages.length === 0 ? (
                <p className="muted">Todavía no hay mensajes.</p>
              ) : (
                chat.messages.map((message) =>
                  message.kind === 'system' ? (
                    <p key={message.id} className="chat-system">
                      {message.text}
                    </p>
                  ) : (
                    <div
                      key={message.id}
                      className={`chat-bubble${message.mine ? ' mine' : ''}`}
                    >
                      <span className="chat-name">{message.mine ? 'Vos' : message.name}</span>
                      <p>{message.text}</p>
                    </div>
                  ),
                )
              )}
            </div>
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
          </section>
        </div>
      ) : null}
    </>
  );
}
