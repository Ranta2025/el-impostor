import { useEffect, useState, type KeyboardEvent } from 'react';
import {
  CheckIcon,
  ClockIcon,
  EyeIcon,
  HandIcon,
  MaskIcon,
} from '../components/icons';
import type { RoomView } from '../state/roomState';

interface CardScreenProps {
  view: RoomView;
  onReady: () => void;
}

function isHoldKey(key: string): boolean {
  return key === ' ' || key === 'Enter' || key === 'Spacebar';
}

export function CardScreen({ view, onReady }: CardScreenProps) {
  const [pressed, setPressed] = useState(false);
  const [revealedOnce, setRevealedOnce] = useState(false);
  const card = view.card;

  useEffect(() => {
    if (!pressed) return;
    const release = (): void => setPressed(false);
    window.addEventListener('pointerup', release);
    window.addEventListener('pointercancel', release);
    window.addEventListener('blur', release);
    return () => {
      window.removeEventListener('pointerup', release);
      window.removeEventListener('pointercancel', release);
      window.removeEventListener('blur', release);
    };
  }, [pressed]);

  if (card === null) {
    return (
      <div className="screen card-screen">
        <p className="muted">Cargando carta…</p>
      </div>
    );
  }

  const press = (): void => {
    setPressed(true);
    setRevealedOnce(true);
  };

  const handleKeyDown = (event: KeyboardEvent<HTMLButtonElement>): void => {
    if (!isHoldKey(event.key) || event.repeat) return;
    event.preventDefault();
    press();
  };

  const handleKeyUp = (event: KeyboardEvent<HTMLButtonElement>): void => {
    if (!isHoldKey(event.key)) return;
    event.preventDefault();
    setPressed(false);
  };

  const roundLabel =
    view.phase.totalRounds > 0
      ? `RONDA ${card.round} DE ${view.phase.totalRounds}`
      : `RONDA ${card.round}`;

  const word = card.word ?? card.fakeWord ?? '';
  const showImpostorLabel = card.isImpostor && card.showsImpostorLabel;

  return (
    <div className="screen card-screen">
      <div className="section-head">
        <p className="kicker">
          <ClockIcon className="kicker-icon" />
          {roundLabel}
        </p>
        <p className="muted">
          Listos {view.phase.readyCount} de {view.phase.readyTotal}
        </p>
      </div>

      <div className="card-heading">
        <p className="kicker">
          <EyeIcon className="kicker-icon" />
          ESTA CARTA ES PARA
        </p>
        <h1 className="card-owner">{view.me?.name ?? ''}</h1>
      </div>

      <div className={`card-stage${pressed ? ' raised' : ''}`}>
        <div className="card-float">
          <div className={`flip-card${pressed ? ' flipped' : ''}`}>
            <div className="holo-card flip-face flip-face-back face-down" aria-hidden="true">
              <div className="holo-card-inner">
                <span className="face-down-symbol" aria-hidden="true">
                  <MaskIcon />
                </span>
                <p className="face-down-label">CARTA SECRETA</p>
              </div>
            </div>
            <div
              className={`holo-card flip-face flip-face-front${showImpostorLabel ? ' impostor' : ''}`}
              aria-hidden={pressed ? undefined : true}
            >
              {pressed ? (
                showImpostorLabel ? (
                  <div className="holo-card-inner">
                    <span className="card-mark" aria-hidden="true">
                      <MaskIcon />
                    </span>
                    <p className="card-category">{card.category.toUpperCase()}</p>
                    <p className="card-role-lead">Sos el</p>
                    <p className="card-role">IMPOSTOR</p>
                    {card.hint !== null ? (
                      <div className="card-hint">
                        <span className="card-hint-label">
                          TU PISTA · {card.category.toUpperCase()}
                        </span>
                        <span className="card-hint-text">{card.hint}</span>
                      </div>
                    ) : (
                      <p className="card-note">Sin pista: escuchá y mezclate.</p>
                    )}
                  </div>
                ) : (
                  <div className="holo-card-inner">
                    <p className="card-category">{card.category.toUpperCase()}</p>
                    <p className="card-word">{word}</p>
                    <p className="card-note">
                      Describila con una palabra, sin decirla. ¡Que el impostor no la adivine!
                    </p>
                  </div>
                )
              ) : (
                <div className="holo-card-inner face-down-empty" aria-hidden="true">
                  <span className="face-down-symbol" aria-hidden="true">
                    <MaskIcon />
                  </span>
                </div>
              )}
            </div>
          </div>
        </div>
      </div>

      <button
        type="button"
        className={`hold-btn${pressed ? ' pressing' : ''}`}
        onPointerDown={(event) => {
          event.preventDefault();
          press();
        }}
        onPointerUp={() => setPressed(false)}
        onPointerLeave={() => setPressed(false)}
        onPointerCancel={() => setPressed(false)}
        onBlur={() => setPressed(false)}
        onKeyDown={handleKeyDown}
        onKeyUp={handleKeyUp}
        onContextMenu={(event) => event.preventDefault()}
      >
        <span className="hold-icon" aria-hidden="true">
          <HandIcon />
        </span>
        {pressed ? 'Soltá para ocultar' : 'Tocá y mantené para ver tu carta'}
      </button>

      <p className="muted center">
        Los demás, ¡ojos afuera! Al soltar, la carta vuelve a su lugar.
      </p>

      <div className="footer-actions">
        {!revealedOnce ? (
          <p className="muted">Primero mirá tu carta para confirmar.</p>
        ) : null}
        <button
          type="button"
          className="pill-btn expand"
          disabled={!revealedOnce}
          onClick={onReady}
        >
          <CheckIcon />
          Listo
        </button>
      </div>
    </div>
  );
}
