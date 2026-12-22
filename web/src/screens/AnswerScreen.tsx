import {
  CheckIcon,
  ChevronRightIcon,
  ClockIcon,
} from '../components/icons';
import { PlayerAvatar } from '../components/PlayerAvatar';
import { VoiceChip } from '../components/VoiceChip';
import type { VoiceState } from '../net/voice';
import type { PlayerView, RoomView } from '../state/roomState';

interface AnswerScreenProps {
  view: RoomView;
  voiceState?: VoiceState;
  onNextAnswer: () => void;
}

export function AnswerScreen({ view, voiceState, onNextAnswer }: AnswerScreenProps) {
  const orderIds =
    view.phase.order.length > 0
      ? view.phase.order
      : view.players.map((player) => player.id);
  const orderPlayers = orderIds
    .map((id) => view.players.find((player) => player.id === id))
    .filter((player): player is PlayerView => player !== undefined);
  const speakerId = view.phase.speakerId;
  const speakerIndex = speakerId === null ? -1 : orderIds.indexOf(speakerId);
  const speakerName =
    view.phase.speakerName ??
    orderPlayers.find((player) => player.id === speakerId)?.name ??
    '';
  const nextId =
    speakerIndex >= 0 && speakerIndex < orderIds.length - 1
      ? orderIds[speakerIndex + 1] ?? null
      : null;
  const nextName =
    nextId === null
      ? null
      : view.players.find((player) => player.id === nextId)?.name ?? nextId;

  return (
    <div className="screen answer-screen">
      <div className="section-head">
        <p className="kicker">
          <ClockIcon className="kicker-icon" />
          RONDA {view.phase.round} DE {view.phase.totalRounds}
        </p>
        <p className="muted">Preguntas en orden</p>
      </div>

      <div className="two-zone answer-layout">
        <div className="zone-main">
          <section className="panel speaker-panel answer-panel">
            <PlayerAvatar
              playerId={speakerId ?? ''}
              index={view.players.findIndex((player) => player.id === speakerId)}
              className="speaker-suspect"
            />
            <h1 className="speaker-name">Responde {speakerName}</h1>
            <p className="muted">Respondé en voz alta, corto.</p>
            {nextName !== null ? (
              <p className="answer-next">Siguiente: {nextName}</p>
            ) : (
              <p className="answer-next">Última respuesta: después se revela la pregunta.</p>
            )}
          </section>
        </div>

        <aside className="zone-rail">
          <ol className="order-list answer-order">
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
                  {isCurrent ? (
                    <span
                      className="order-name order-current"
                      aria-label={`Turno actual: ${player.name}`}
                    >
                      Turno actual
                    </span>
                  ) : (
                    <span className="order-name">{player.name}</span>
                  )}
                  <VoiceChip
                    playerId={player.id}
                    voice={view.voice}
                    voiceState={voiceState}
                    myPlayerId={view.playerId}
                  />
                  {isCurrent ? <span className="badge-speaking">RESPONDE</span> : null}
                  {!isCurrent && isDone ? (
                    <span className="order-done" aria-label="Ya respondió">
                      <CheckIcon />
                    </span>
                  ) : null}
                </li>
              );
            })}
          </ol>
        </aside>
      </div>

      {view.isHost ? (
        <div className="footer-actions">
          <button type="button" className="pill-btn expand" onClick={onNextAnswer}>
            <ChevronRightIcon />
            Siguiente
          </button>
        </div>
      ) : (
        <p className="muted center waiting-line">
          Esperando que el anfitrión siga con las respuestas…
        </p>
      )}
    </div>
  );
}
