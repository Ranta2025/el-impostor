import { useEffect, useState, type KeyboardEvent } from 'react';
import {
  BufonIcon,
  CheckIcon,
  ChevronRightIcon,
  ClockIcon,
  EyeIcon,
  EyeOffIcon,
  HandIcon,
  MaskIcon,
  MrWhiteIcon,
} from '../components/icons';
import { WordGrid } from '../components/WordGrid';
import type { RoomView } from '../state/roomState';

interface CardScreenProps {
  view: RoomView;
  onReady: () => void;
  onSkip?: () => void;
}

function isHoldKey(key: string): boolean {
  return key === ' ' || key === 'Enter' || key === 'Spacebar';
}

export function CardScreen({ view, onReady, onSkip }: CardScreenProps) {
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

  const isCamaleon = card.mode === 'camaleon';
  const isDosPalabras = card.mode === 'dosPalabras';
  const isPreguntas = card.mode === 'preguntas';
  const isInfiltrado = card.mode === 'infiltrado';
  const grid = isCamaleon ? card.grid ?? view.phase.grid ?? [] : [];
  const publicCategory = card.category || view.phase.category || '';
  const word = card.word ?? card.fakeWord ?? '';
  const secretWord = card.word ?? null;
  const showImpostorLabel =
    card.role === 'impostor' &&
    card.showsImpostorLabel &&
    !isCamaleon &&
    !isPreguntas &&
    !isInfiltrado;

  const classicNote =
    'Describila con una palabra, sin decirla. ¡Que el impostor no la adivine!';
  const bufonNote = 'Tenés la palabra, pero ganás si te votan para afuera.';
  const dosWordsNote = 'Tu pista tiene que servir para las dos palabras.';

  const renderFront = () => {
    if (card.role === 'mrWhite') {
      return (
        <div className="holo-card-inner">
          <span className="card-mark" aria-hidden="true">
            <MrWhiteIcon />
          </span>
          <p className="card-role card-role-long">Sos MR. WHITE</p>
          <p className="card-note">
            No tenés palabra. Escuchá a los demás y disimulá.
          </p>
          {isCamaleon && grid.length > 0 ? (
            <div className="card-grid-wrap">
              <WordGrid words={grid} className="card-word-grid" label="Las 16 palabras" />
            </div>
          ) : null}
        </div>
      );
    }

    if (isInfiltrado && card.role === 'maestro') {
      return (
        <div className="holo-card-inner">
          <span className="card-mark" aria-hidden="true">
            <EyeIcon />
          </span>
          <p className="card-role card-role-long">Sos el MAESTRO</p>
          <p className="card-word">{word}</p>
        </div>
      );
    }

    if (isInfiltrado && card.role === 'infiltrado') {
      return (
        <div className="holo-card-inner">
          <span className="card-mark" aria-hidden="true">
            <MaskIcon />
          </span>
          <p className="card-role card-role-long">Sos el INFILTRADO</p>
          <p className="card-word">{word}</p>
          <p className="card-note">Ayudá a adivinarla sin que se note.</p>
        </div>
      );
    }

    if (isInfiltrado && card.role === 'bystander') {
      return (
        <div className="holo-card-inner">
          <span className="card-mark" aria-hidden="true">
            <EyeOffIcon />
          </span>
          <p className="card-role card-role-long">No sabés la palabra</p>
          <p className="card-note">Preguntale al Maestro cosas de sí o no.</p>
        </div>
      );
    }

    if (card.role === 'bufon') {
      if (isPreguntas) {
        return (
          <div className="holo-card-inner">
            <p className="card-question-kicker">TU PREGUNTA</p>
            <p className="card-question">{card.question ?? ''}</p>
            <p className="card-role card-role-long">Sos el BUFÓN</p>
            <p className="card-note">{bufonNote}</p>
          </div>
        );
      }
      return (
        <div className="holo-card-inner">
          <span className="card-mark" aria-hidden="true">
            <BufonIcon />
          </span>
          {card.category.length > 0 ? (
            <p className="card-category">{card.category.toUpperCase()}</p>
          ) : null}
          <p className="card-role card-role-long">Sos el BUFÓN</p>
          <p className="card-note">{bufonNote}</p>
          {isCamaleon ? (
            <>
              <div className="card-grid-wrap">
                <WordGrid
                  words={grid}
                  secret={secretWord}
                  className="card-word-grid"
                  label="Las 16 palabras"
                />
              </div>
              {secretWord !== null ? (
                <p className="card-word">{secretWord}</p>
              ) : null}
            </>
          ) : isDosPalabras ? (
            <>
              <div className="card-words">
                <p className="card-word">{card.word ?? ''}</p>
                <p className="card-word">{card.secondWord ?? ''}</p>
              </div>
              <p className="card-note">{dosWordsNote}</p>
            </>
          ) : (
            <p className="card-word">{word}</p>
          )}
        </div>
      );
    }

    if (card.role === 'impostor') {
      if (isPreguntas) {
        return (
          <div className="holo-card-inner">
            <p className="card-question-kicker">TU PREGUNTA</p>
            <p className="card-question">{card.question ?? ''}</p>
          </div>
        );
      }
      if (isCamaleon) {
        return (
          <div className="holo-card-inner">
            <span className="card-mark" aria-hidden="true">
              <MaskIcon />
            </span>
            {card.category.length > 0 ? (
              <p className="card-category">{card.category.toUpperCase()}</p>
            ) : null}
            <p className="card-role card-role-long">Sos el CAMALEÓN</p>
            <p className="card-note">Una de estas es la secreta. Disimulá.</p>
            <div className="card-grid-wrap">
              <WordGrid
                words={grid}
                className="card-word-grid"
                label="Las 16 palabras"
              />
            </div>
          </div>
        );
      }
      if (isDosPalabras) {
        return (
          <div className="holo-card-inner">
            <span className="card-mark" aria-hidden="true">
              <MaskIcon />
            </span>
            <p className="card-category">{card.category.toUpperCase()}</p>
            <p className="card-role-lead">Sos el</p>
            <p className="card-role">IMPOSTOR</p>
            <p className="card-word">{card.word ?? ''}</p>
            <p className="card-note">
              Te falta una. Tu pista tiene que servir también para la que no ves.
            </p>
          </div>
        );
      }
      if (showImpostorLabel) {
        return (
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
        );
      }
      return (
        <div className="holo-card-inner">
          <p className="card-category">{card.category.toUpperCase()}</p>
          <p className="card-word">{word}</p>
          <p className="card-note">{classicNote}</p>
        </div>
      );
    }

    if (isPreguntas) {
      return (
        <div className="holo-card-inner">
          <p className="card-question-kicker">TU PREGUNTA</p>
          <p className="card-question">{card.question ?? ''}</p>
        </div>
      );
    }

    if (isCamaleon) {
      return (
        <div className="holo-card-inner">
          {card.category.length > 0 ? (
            <p className="card-category">{card.category.toUpperCase()}</p>
          ) : null}
          <div className="card-grid-wrap">
            <WordGrid
              words={grid}
              secret={secretWord}
              className="card-word-grid"
              label="Las 16 palabras"
            />
          </div>
          {secretWord !== null ? (
            <p className="card-word">{secretWord}</p>
          ) : null}
        </div>
      );
    }

    if (isDosPalabras) {
      return (
        <div className="holo-card-inner">
          <p className="card-category">{card.category.toUpperCase()}</p>
          <div className="card-words">
            <p className="card-word">{card.word ?? ''}</p>
            <p className="card-word">{card.secondWord ?? ''}</p>
          </div>
          <p className="card-note">{dosWordsNote}</p>
        </div>
      );
    }

    return (
      <div className="holo-card-inner">
        <p className="card-category">{card.category.toUpperCase()}</p>
        <p className="card-word">{word}</p>
        <p className="card-note">{classicNote}</p>
      </div>
    );
  };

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

      {isCamaleon && grid.length > 0 ? (
        <section className="panel camaleon-public">
          <p className="kicker sticker">ESTAS SON LAS 16 PALABRAS</p>
          {publicCategory.length > 0 ? (
            <p className="camaleon-category">{publicCategory}</p>
          ) : null}
          <WordGrid words={grid} label="Las 16 palabras" />
        </section>
      ) : null}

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
              className={`holo-card flip-face flip-face-front${
                showImpostorLabel ? ' impostor' : ''
              }${card.role === 'mrWhite' ? ' role-mrwhite' : ''}${
                card.role === 'bufon' ? ' role-bufon' : ''
              }`}
              aria-hidden={pressed ? undefined : true}
            >
              {pressed ? (
                renderFront()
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
        {view.isHost && onSkip !== undefined ? (
          <button type="button" className="btn ghost skip-btn" onClick={onSkip}>
            <ChevronRightIcon />
            Saltar
          </button>
        ) : null}
      </div>
    </div>
  );
}
