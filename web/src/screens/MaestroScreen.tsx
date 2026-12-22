import { ClockIcon, SparkleIcon, SpyIcon } from '../components/icons';
import { PlayerAvatar } from '../components/PlayerAvatar';
import type { RoomView } from '../state/roomState';

interface MaestroScreenProps {
  view: RoomView;
  onDealCards: () => void;
}

export function MaestroScreen({ view, onDealCards }: MaestroScreenProps) {
  const maestroId = view.phase.maestroId;
  const maestroIndex = view.players.findIndex((player) => player.id === maestroId);
  const maestro =
    maestroIndex >= 0
      ? view.players[maestroIndex]
      : maestroId === null
        ? null
        : { id: maestroId, name: view.phase.maestroName ?? maestroId };

  return (
    <div className="screen maestro-screen">
      <div className="section-head">
        <p className="kicker">
          <ClockIcon className="kicker-icon" />
          RONDA {view.phase.round} DE {view.phase.totalRounds}
        </p>
        <p className="muted">Infiltrado</p>
      </div>

      <div className="maestro-announce">
        <p className="kicker sticker">
          <SpyIcon className="kicker-icon" />
          ESTE ES EL MAESTRO
        </p>
        {maestro !== null ? (
          <div className="maestro-avatar" aria-hidden="true">
            <PlayerAvatar playerId={maestro.id} index={Math.max(0, maestroIndex)} />
          </div>
        ) : null}
        <h1 className="screen-title">
          {maestro === null ? 'El MAESTRO' : `${maestro.name} es el MAESTRO`}
        </h1>
        <p className="muted">
          El Maestro sabe la palabra y solo responde Sí, No o No sé.
        </p>
      </div>

      {view.isHost ? (
        <div className="footer-actions">
          <button type="button" className="pill-btn expand" onClick={onDealCards}>
            <SparkleIcon />
            Repartir cartas
          </button>
        </div>
      ) : (
        <p className="muted center waiting-line">
          Esperando que el anfitrión reparta las cartas…
        </p>
      )}
    </div>
  );
}
