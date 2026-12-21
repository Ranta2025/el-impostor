import {
  BufonIcon,
  ChevronRightIcon,
  ClockIcon,
  MaskIcon,
  MrWhiteIcon,
  SmileIcon,
  SparkleIcon,
} from '../components/icons';
import { joinNames } from '../rules';
import type { RoomView } from '../state/roomState';

interface EliminationScreenProps {
  view: RoomView;
  onContinue: () => void;
}

const ROLE_HEADLINES = {
  impostor: '¡ERA IMPOSTOR!',
  citizen: '¡ERA INOCENTE!',
  mrWhite: '¡ERA MR. WHITE!',
  bufon: '¡ERA EL BUFÓN!',
} as const;

export function EliminationScreen({ view, onContinue }: EliminationScreenProps) {
  const elimination = view.elimination;
  if (elimination === null) {
    return (
      <div className="screen elimination-screen">
        <p className="muted">Nadie quedó afuera.</p>
      </div>
    );
  }
  const role = elimination.role;
  const isImpostor = role === 'impostor';
  const isMrWhite = role === 'mrWhite';
  const isBufon = role === 'bufon';
  const dangerous = isImpostor || isMrWhite;
  const badgeIcon = isImpostor ? (
    <MaskIcon />
  ) : isMrWhite ? (
    <MrWhiteIcon />
  ) : isBufon ? (
    <BufonIcon />
  ) : (
    <SmileIcon />
  );
  const lastChanceActive =
    view.lastChance?.active === true && (isImpostor || isMrWhite);
  const detail = lastChanceActive
    ? `${elimination.name} tiene una última chance para adivinar la palabra.`
    : isBufon
      ? 'El Bufón gana la ronda en solitario.'
      : 'Misma palabra: den otra vuelta de pistas.';

  return (
    <div className="screen elimination-screen">
      <div className="section-head">
        <p className="kicker">
          <ClockIcon className="kicker-icon" />
          RONDA {elimination.round} DE {view.phase.totalRounds}
        </p>
      </div>

      <div className="elimination-reveal">
        <div
          className={`elimination-badge${dangerous ? ' danger' : ''}${isBufon ? ' bufon' : ''}`}
          aria-hidden="true"
        >
          {badgeIcon}
        </div>
        <p className="kicker sticker">
          <SparkleIcon className="kicker-icon" />
          QUEDÓ AFUERA
        </p>
        <h1 className="elimination-name">{elimination.name}</h1>
        <h2 className={`elimination-role${dangerous ? ' danger-text' : ''}`}>
          {ROLE_HEADLINES[role]}
        </h2>
        <p className="muted">{detail}</p>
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
