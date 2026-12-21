import { useState, type FormEvent } from 'react';
import { MAX_CLUE_LENGTH } from '../../../shared/protocol';
import {
  ChatIcon,
  CheckIcon,
  ChevronRightIcon,
  ClockIcon,
  SendIcon,
} from '../components/icons';
import { VoiceChip } from '../components/VoiceChip';
import type { VoiceState } from '../net/voice';
import type { PlayerView, RoomView } from '../state/roomState';

interface CluesScreenProps {
  view: RoomView;
  voiceState?: VoiceState;
  onClue: (text: string) => void;
  onSkip: () => void;
}

export function CluesScreen({ view, voiceState, onClue, onSkip }: CluesScreenProps) {
  const [draft, setDraft] = useState('');
  const orderIds =
    view.phase.order.length > 0 ? view.phase.order : view.players.map((player) => player.id);
  const orderPlayers = orderIds
    .map((id) => view.players.find((player) => player.id === id))
    .filter((player): player is PlayerView => player !== undefined);
  const speakerId = view.phase.speakerId;
  const speakerIndex = speakerId === null ? -1 : orderIds.indexOf(speakerId);
  const speakerName =
    view.phase.speakerName ??
    orderPlayers.find((player) => player.id === speakerId)?.name ??
    '';
  const canSkip = view.phase.isMyTurn || view.isHost;
  const trimmed = draft.trim();
  const roundClues = view.clues.filter((clue) => clue.round === view.phase.round);

  const submit = (event: FormEvent<HTMLFormElement>): void => {
    event.preventDefault();
    if (trimmed.length === 0) return;
    onClue(trimmed);
    setDraft('');
  };

  return (
    <div className="screen clues-screen">
      <div className="section-head">
        <p className="kicker">
          <ClockIcon className="kicker-icon" />
          RONDA {view.phase.round} DE {view.phase.totalRounds}
        </p>
        <p className="muted">Pistas en orden</p>
      </div>

      <div className="two-zone clues-layout">
        <div className="zone-main">
          <section className="panel speaker-panel">
            <p className="kicker accent-text sticker">
              <ChatIcon className="kicker-icon" />
              AHORA HABLA
            </p>
            <h1 className="speaker-name">{speakerName}</h1>
            <p className="muted">
              {view.phase.isMyTurn
                ? 'Te toca a vos: una palabra o una frase corta.'
                : 'Una palabra o una frase corta. Esperá tu turno.'}
            </p>
            {view.card?.mode === 'dosPalabras' ? (
              <p className="muted clue-mode-note">
                Tu pista tiene que servir para las dos palabras.
              </p>
            ) : null}
          </section>

          {view.phase.isMyTurn ? (
            <form className="panel clue-form" onSubmit={submit}>
              <div className="field">
                <label htmlFor="clue-input">Tu pista</label>
                <input
                  id="clue-input"
                  value={draft}
                  maxLength={MAX_CLUE_LENGTH}
                  autoComplete="off"
                  placeholder="Una palabra o frase corta"
                  onChange={(event) => setDraft(event.target.value)}
                />
                <p className="hint">
                  {draft.length} de {MAX_CLUE_LENGTH} caracteres
                </p>
              </div>
              <button type="submit" className="pill-btn expand" disabled={trimmed.length === 0}>
                <SendIcon />
                Enviar pista
              </button>
            </form>
          ) : null}

          {canSkip ? (
            <button type="button" className="btn ghost skip-btn" onClick={onSkip}>
              <ChevronRightIcon />
              Saltar
            </button>
          ) : null}
        </div>

        <aside className="zone-rail">
          <ol className="order-list">
            {orderPlayers.map((player, index) => {
              const isCurrent = player.id === speakerId;
              const isDone = speakerIndex >= 0 && index < speakerIndex;
              return (
                <li
                  key={player.id}
                  className={`order-item${isCurrent ? ' current' : ''}${isDone ? ' done' : ''}`}
                  aria-current={isCurrent ? 'true' : undefined}
                >
                  <span className="order-number">{String(index + 1).padStart(2, '0')}</span>
                  <span className="order-name">{player.name}</span>
                  <VoiceChip
                    playerId={player.id}
                    voice={view.voice}
                    voiceState={voiceState}
                    myPlayerId={view.playerId}
                  />
                  {isCurrent ? <span className="badge-speaking">HABLANDO</span> : null}
                  {!isCurrent && isDone ? (
                    <span className="order-done" aria-label="Ya habló">
                      <CheckIcon />
                    </span>
                  ) : null}
                </li>
              );
            })}
          </ol>

          <section className="panel clues-feed">
            <div className="section-head">
              <h2 className="panel-title">
                <ChatIcon className="title-icon" />
                Pistas
              </h2>
            </div>
            {roundClues.length === 0 ? (
              <p className="muted">Todavía no hay pistas.</p>
            ) : (
              <ul className="clue-list">
                {roundClues.map((clue) => (
                  <li key={clue.id} className={`clue-item${clue.isMine ? ' mine' : ''}`}>
                    <span className="clue-name">{clue.isMine ? 'Vos' : clue.name}</span>
                    <p className="clue-text">{clue.text}</p>
                  </li>
                ))}
              </ul>
            )}
          </section>
        </aside>
      </div>
    </div>
  );
}
