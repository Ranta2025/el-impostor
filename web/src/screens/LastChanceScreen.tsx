import { useState, type FormEvent } from 'react';
import { CheckIcon, ClockIcon } from '../components/icons';
import type { RoomView } from '../state/roomState';

interface LastChanceScreenProps {
  view: RoomView;
  onGuess: (word: string) => void;
}

export function LastChanceScreen({ view, onGuess }: LastChanceScreenProps) {
  const [draft, setDraft] = useState('');
  const lastChance = view.lastChance;
  if (lastChance === null) {
    return (
      <div className="screen last-chance-screen">
        <p className="muted">No hay una última chance en este momento.</p>
      </div>
    );
  }
  const trimmed = draft.trim();
  const name = lastChance.name ?? '';

  const submit = (event: FormEvent<HTMLFormElement>): void => {
    event.preventDefault();
    if (trimmed.length === 0) return;
    onGuess(trimmed);
    setDraft('');
  };

  return (
    <div className="screen last-chance-screen">
      <div className="section-head">
        <p className="kicker">
          <ClockIcon className="kicker-icon" />
          RONDA {view.phase.round} DE {view.phase.totalRounds}
        </p>
      </div>

      <div className="last-chance-head">
        <p className="kicker accent-text sticker">
          <ClockIcon className="kicker-icon" />
          ÚLTIMA CHANCE
        </p>
        <h1 className="screen-title">{name}</h1>
        <p className="muted">
          ¡Era impostor! Si adivina la palabra, ganan los impostores.
        </p>
      </div>

      {lastChance.guessResult !== null ? (
        <p className={lastChance.guessResult.correct ? 'result-good' : 'result-bad'}>
          {lastChance.guessResult.correct ? '¡Acertó la palabra!' : 'No acertó la palabra.'}
        </p>
      ) : null}

      {lastChance.isMyGuess ? (
        <form className="panel form-panel" onSubmit={submit}>
          <div className="field">
            <label htmlFor="guess-input">Tu palabra</label>
            <input
              id="guess-input"
              value={draft}
              maxLength={60}
              autoComplete="off"
              autoCapitalize="off"
              spellCheck={false}
              placeholder="Escribí la palabra que creés que era"
              onChange={(event) => setDraft(event.target.value)}
            />
          </div>
          <button type="submit" className="pill-btn expand" disabled={trimmed.length === 0}>
            <CheckIcon />
            Adivinar
          </button>
        </form>
      ) : (
        <div className="panel waiting-panel" role="status">
          <span className="waiting-icon" aria-hidden="true">
            <ClockIcon />
          </span>
          <p>Esperando a que {name} escriba su palabra…</p>
        </div>
      )}
    </div>
  );
}
