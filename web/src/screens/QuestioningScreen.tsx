import { useCountdown } from '../countdown';
import { ClockIcon, SpyIcon, TimerIcon } from '../components/icons';
import { PlayerAvatar } from '../components/PlayerAvatar';
import type { RoomView } from '../state/roomState';

interface QuestioningScreenProps {
  view: RoomView;
  onGuessed: () => void;
}

export function QuestioningScreen({ view, onGuessed }: QuestioningScreenProps) {
  const category = view.phase.category ?? view.card?.category ?? '';
  const { remainingMs, expired, lastTen, label } = useCountdown(
    view.phase.questionDeadline,
  );

  return (
    <div className="screen questioning-screen">
      <div className="section-head">
        <p className="kicker">
          <ClockIcon className="kicker-icon" />
          RONDA {view.phase.round} DE {view.phase.totalRounds}
        </p>
        <p className="muted">Infiltrado</p>
      </div>

      <div className="questioning-layout">
        {view.phase.maestroId !== null ? (
          <div className="maestro-badge">
            <PlayerAvatar
              playerId={view.phase.maestroId}
              index={view.players.findIndex((player) => player.id === view.phase.maestroId)}
              className="big-suspect"
            />
            <p>Maestro: {view.phase.maestroName}</p>
          </div>
        ) : null}
        <section className="panel questioning-panel">
          <p className="kicker">
            <SpyIcon className="kicker-icon" />
            CATEGORÍA
          </p>
          <h1 className="questioning-category">{category}</h1>
          <p className="muted">Preguntale al Maestro cosas de sí o no.</p>
          <p className="muted">El Maestro solo responde Sí, No o No sé.</p>
          {remainingMs !== null ? (
            <div
              className={`panel vote-timer-panel questioning-timer${lastTen ? ' last-ten' : ''}${
                expired ? ' expired' : ''
              }`}
            >
              <p className="kicker">
                <TimerIcon className="kicker-icon" />
                TIEMPO
              </p>
              <p
                role="timer"
                aria-label="Tiempo restante"
                className={`vote-timer-value${lastTen ? ' last-ten' : ''}`}
              >
                {label}
              </p>
              {expired ? (
                <p role="status" className="vote-timer-expired">
                  Se acabó el tiempo. Esperando el resultado…
                </p>
              ) : null}
            </div>
          ) : null}
        </section>

        {view.isHost ? (
          <div className="footer-actions">
            <button
              type="button"
              className="pill-btn expand"
              disabled={expired}
              onClick={() => {
                if (!expired) onGuessed();
              }}
            >
              <SpyIcon />
              ¡La adivinaron!
            </button>
          </div>
        ) : (
          <p className="muted center waiting-line">
            Esperando que el anfitrión confirme si la adivinaron…
          </p>
        )}
      </div>
    </div>
  );
}
