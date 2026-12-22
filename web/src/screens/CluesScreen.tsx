import { useState, type FormEvent } from 'react';
import { MAX_CLUE_LENGTH } from '../../../shared/protocol';
import {
  CheckIcon,
  ChevronRightIcon,
  ClockIcon,
  SendIcon,
} from '../components/icons';
import { PlayerAvatar } from '../components/PlayerAvatar';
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
  // Players who left or were voted out keep the clues they gave this round.
  const otherClues = roundClues.filter((clue) => !orderIds.includes(clue.playerId));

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

      <section className="panel speaker-panel">
        <PlayerAvatar
          playerId={speakerId ?? ''}
          index={view.players.findIndex((player) => player.id === speakerId)}
          className="speaker-suspect"
        />
        <div className="speaker-copy">
          <h1 className="speaker-name">Habla {speakerName}</h1>
          <p className="muted">
            {view.phase.isMyTurn
              ? 'Te toca a vos: una palabra o una frase corta.'
              : 'Una palabra o una frase corta. Esperá tu turno.'}
          </p>
          {view.card?.mode === 'dosPalabras' ? (
            <p className="muted clue-mode-note">Tu pista tiene que servir para las dos palabras.</p>
          ) : null}
        </div>
      </section>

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
              <PlayerAvatar
                playerId={player.id}
                index={view.players.findIndex((entry) => entry.id === player.id)}
              />
              <span className="order-name">{player.name}</span>
              <span className="order-clues">
                {roundClues
                  .filter((clue) => clue.playerId === player.id)
                  .map((clue) => (
                    <span key={clue.id}>{clue.text}</span>
                  ))}
              </span>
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

      {otherClues.length > 0 ? (
        <ul className="order-list other-clues" aria-label="Pistas de quienes ya no juegan">
          {otherClues.map((clue) => (
            <li key={clue.id} className="order-item done">
              <span className="order-name">{clue.isMine ? 'Vos' : clue.name}</span>
              <span className="order-clues">
                <span>{clue.text}</span>
              </span>
            </li>
          ))}
        </ul>
      ) : null}

      {view.phase.isMyTurn || canSkip ? (
        <div className="footer-actions">
          {view.phase.isMyTurn ? (
            <form className="clue-form" onSubmit={submit}>
              <label className="sr-only" htmlFor="clue-input">
                Tu pista
              </label>
              <input
                id="clue-input"
                value={draft}
                maxLength={MAX_CLUE_LENGTH}
                autoComplete="off"
                placeholder="Tu pista: una palabra"
                onChange={(event) => setDraft(event.target.value)}
              />
              <button type="submit" className="pill-btn" disabled={trimmed.length === 0}>
                <SendIcon />
                Enviar pista
              </button>
            </form>
          ) : null}
          {canSkip ? (
            <button type="button" className="skip-btn" onClick={onSkip}>
              <ChevronRightIcon />
              Saltar
            </button>
          ) : null}
        </div>
      ) : null}
    </div>
  );
}
