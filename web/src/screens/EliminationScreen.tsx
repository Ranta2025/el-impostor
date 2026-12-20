import {
  ChevronRightIcon,
  ClockIcon,
  MaskIcon,
  SmileIcon,
  SparkleIcon,
} from '../components/icons';
import { joinNames } from '../rules';
import type { RoomView } from '../state/roomState';

interface EliminationScreenProps {
  view: RoomView;
  onContinue: () => void;
}

export function EliminationScreen({ view, onContinue }: EliminationScreenProps) {
  const elimination = view.elimination;
  if (elimination === null) {
    return (
      <div className="screen elimination-screen">
        <p className="muted">Nadie quedó afuera.</p>
      </div>
    );
  }
  const impostor = elimination.role === 'impostor';
  return (
    <div className="screen elimination-screen">
      <div className="section-head">
        <p className="kicker">
          <ClockIcon className="kicker-icon" />
          RONDA {elimination.round} DE {view.phase.totalRounds}
        </p>
      </div>

      <div className="elimination-reveal">
        <div className={`elimination-badge${impostor ? ' danger' : ''}`} aria-hidden="true">
          {impostor ? <MaskIcon /> : <SmileIcon />}
        </div>
        <p className="kicker sticker">
          <SparkleIcon className="kicker-icon" />
          QUEDÓ AFUERA
        </p>
        <h1 className="elimination-name">{elimination.name}</h1>
        <h2 className={`elimination-role${impostor ? ' danger-text' : ''}`}>
          {impostor ? '¡ERA IMPOSTOR!' : '¡ERA INOCENTE!'}
        </h2>
        <p className="muted">
          {view.lastChance?.active && impostor
            ? `${elimination.name} tiene una última chance para adivinar la palabra.`
            : 'Misma palabra: den otra vuelta de pistas.'}
        </p>
      </div>

      {elimination.tieBreak ? (
        <div className="panel tie-panel">
          <p className="kicker accent-text">EMPATE</p>
          <p>
            Empate entre {joinNames(elimination.tieBreakCandidateNames)}; se eligió al azar.
          </p>
        </div>
      ) : null}

      <div className="footer-actions">
        <button type="button" className="pill-btn expand" onClick={onContinue}>
          <ChevronRightIcon />
          Continuar
        </button>
      </div>
    </div>
  );
}
