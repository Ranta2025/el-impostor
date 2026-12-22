import { useState, type FormEvent } from 'react';
import { CheckIcon, ChevronRightIcon, ClockIcon } from '../components/icons';
import { PlayerAvatar } from '../components/PlayerAvatar';
import { WordGrid } from '../components/WordGrid';
import type { RoomView } from '../state/roomState';

interface LastChanceScreenProps {
  view: RoomView;
  onGuess: (word: string) => void;
  onSkip?: () => void;
}

export function LastChanceScreen({ view, onGuess, onSkip }: LastChanceScreenProps) {
  const [draft, setDraft] = useState('');
  const [confirmingSkip, setConfirmingSkip] = useState(false);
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
  const mode = view.card?.mode ?? 'classic';
  const role = lastChance.role;
  const isMrWhite = role === 'mrWhite';
  const isCamaleon = mode === 'camaleon';
  const isDosPalabras = mode === 'dosPalabras';
  const grid = view.phase.grid ?? (view.card?.grid ?? []);

  let prompt: string | null = null;
  if (isCamaleon) {
    prompt = '¿Cuál era la palabra secreta?';
  } else if (isDosPalabras) {
    prompt = isMrWhite
      ? '¿Adivinó alguna de las dos palabras?'
      : '¿Adivinó la palabra que le faltaba?';
  } else if (isMrWhite) {
    prompt = '¿Adivinó la palabra?';
  }

  const intro = isMrWhite
    ? '¡Era Mr. White!'
    : role === 'impostor' && !isDosPalabras && !isCamaleon
      ? '¡Era impostor! Si adivina la palabra, ganan los impostores.'
      : isCamaleon
        ? '¡Era el camaleón!'
        : '¡Era impostor!';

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
        <PlayerAvatar
          playerId={lastChance.playerId ?? ''}
          index={view.players.findIndex((player) => player.id === lastChance.playerId)}
          expression="impostor"
          className="big-suspect"
        />
        <h1 className="screen-title">{name}</h1>
        <p className="muted">{intro}</p>
        {prompt !== null ? <p className="last-chance-prompt">{prompt}</p> : null}
      </div>

      {lastChance.guessResult !== null ? (
        <p className={lastChance.guessResult.correct ? 'result-good' : 'result-bad'}>
          {lastChance.guessResult.correct ? '¡Acertó la palabra!' : 'No acertó la palabra.'}
        </p>
      ) : null}

      {lastChance.isMyGuess && isCamaleon ? (
        <div className="panel camaleon-public last-chance-grid">
          <WordGrid
            words={grid}
            onPick={onGuess}
            disabled={lastChance.guessResult !== null}
            label="Elegí la palabra secreta"
          />
        </div>
      ) : null}

      {!lastChance.isMyGuess ? (
        <div className="panel waiting-panel" role="status">
          <span className="waiting-icon" aria-hidden="true">
            <ClockIcon />
          </span>
          <p>
            {isCamaleon
              ? `Esperando a que ${name} elija una palabra…`
              : `Esperando a que ${name} escriba su palabra…`}
          </p>
        </div>
      ) : null}

      <div className="footer-actions">
        {lastChance.isMyGuess && !isCamaleon ? (
          <form className="clue-form" onSubmit={submit}>
            <label className="sr-only" htmlFor="guess-input">
              Tu palabra
            </label>
            <input
              id="guess-input"
              value={draft}
              maxLength={60}
              autoComplete="off"
              autoCapitalize="off"
              spellCheck={false}
              placeholder="La palabra era…"
              onChange={(event) => setDraft(event.target.value)}
            />
            <button type="submit" className="pill-btn" disabled={trimmed.length === 0}>
              <CheckIcon />
              Adivinar
            </button>
          </form>
        ) : null}
        {view.isHost && onSkip !== undefined && lastChance.guessResult === null ? (
          <button type="button" className="skip-btn" onClick={() => setConfirmingSkip(true)}>
            <ChevronRightIcon />
            Saltar
          </button>
        ) : null}
      </div>

      {confirmingSkip ? (
        <div className="modal-backdrop" role="presentation">
          <div
            className="modal-card"
            role="dialog"
            aria-modal="true"
            aria-labelledby="skip-title"
          >
            <h2 id="skip-title">¿Saltar la última chance?</h2>
            <p className="muted">Cuenta como si no hubiera acertado.</p>
            <div className="modal-actions">
              <button type="button" className="btn ghost" onClick={() => setConfirmingSkip(false)}>
                Cancelar
              </button>
              <button
                type="button"
                className="pill-btn"
                onClick={() => {
                  setConfirmingSkip(false);
                  onSkip?.();
                }}
              >
                <ChevronRightIcon />
                Saltar
              </button>
            </div>
          </div>
        </div>
      ) : null}
    </div>
  );
}
