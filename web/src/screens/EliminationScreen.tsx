import { useEffect, useRef, useState } from 'react';
import { ChevronRightIcon } from '../components/icons';
import { PlayerAvatar } from '../components/PlayerAvatar';
import { matchesMedia } from '../media';
import { joinNames } from '../rules';
import type { Role } from '../../../shared/protocol';
import type { RoomView } from '../state/roomState';

/** Silence before the role is shown. */
export const SUSPENSE_MS = 1200;

interface EliminationScreenProps {
  view: RoomView;
  onContinue: () => void;
}

const ROLE_HEADLINES: Record<Role, string> = {
  impostor: '¡Era el impostor!',
  citizen: '¡Era inocente!',
  mrWhite: '¡ERA MR. WHITE!',
  bufon: '¡ERA EL BUFÓN!',
  maestro: '¡ERA EL MAESTRO!',
  infiltrado: '¡ERA EL INFILTRADO!',
  bystander: '¡Era inocente!',
};

const ROLE_TONES: Record<Role, 'danger' | 'good' | 'other'> = {
  impostor: 'danger',
  mrWhite: 'danger',
  infiltrado: 'danger',
  citizen: 'good',
  bystander: 'good',
  bufon: 'other',
  maestro: 'other',
};

/** Without motion support the final state shows at once. */
function animationsOff(): boolean {
  return typeof window.matchMedia !== 'function' || matchesMedia('(prefers-reduced-motion: reduce)');
}

export function EliminationScreen({ view, onContinue }: EliminationScreenProps) {
  const [still] = useState(animationsOff);
  const [shown, setShown] = useState(still);
  const rootRef = useRef<HTMLDivElement>(null);
  const elimination = view.elimination;

  useEffect(() => {
    rootRef.current?.focus();
    if (still) return;
    const timer = setTimeout(() => {
      setShown(true);
      navigator.vibrate?.([120, 60, 220]);
    }, SUSPENSE_MS);
    return () => clearTimeout(timer);
  }, [still]);

  if (elimination === null) {
    return (
      <div className="screen elimination-screen">
        <p className="muted">Nadie quedó afuera.</p>
      </div>
    );
  }
  const role = elimination.role;
  const lastChanceActive =
    view.lastChance?.active === true && (role === 'impostor' || role === 'mrWhite');
  const detail = lastChanceActive
    ? `${elimination.name} tiene una última chance para adivinar la palabra.`
    : role === 'bufon'
      ? 'El Bufón gana la ronda en solitario.'
      : 'Misma palabra: den otra vuelta de pistas.';
  // Nothing role-dependent may reach the DOM during the suspense.
  const state = shown ? `shown ${ROLE_TONES[role]}${still ? '' : ' jump'}` : 'suspense';

  return (
    <div
      ref={rootRef}
      tabIndex={-1}
      className={`screen elimination-screen reveal ${state}`}
    >
      <p className="reveal-round">
        RONDA {elimination.round} DE {view.phase.totalRounds} · QUEDÓ AFUERA
      </p>

      <div className="reveal-body" aria-live="assertive">
        <PlayerAvatar
          playerId={elimination.playerId}
          index={view.players.findIndex((player) => player.id === elimination.playerId)}
          expression={
            !shown ? 'normal' : role === 'impostor' ? 'impostor' : ROLE_TONES[role] === 'good' ? 'happy' : 'normal'
          }
          className="reveal-suspect"
        />
        <h1 className="elimination-name">{elimination.name}</h1>
        {shown ? (
          <>
            <h2 className="elimination-role">{ROLE_HEADLINES[role]}</h2>
            <p>{detail}</p>
          </>
        ) : null}
        {elimination.tieBreak ? (
          <p className="reveal-tie">
            <strong>EMPATE</strong> Empate entre{' '}
            {joinNames(elimination.tieBreakCandidateNames)}; se eligió al azar.
          </p>
        ) : null}
      </div>

      <div className="footer-actions">
        <button type="button" className="pill-btn expand" onClick={onContinue}>
          <ChevronRightIcon />
          Continuar
        </button>
      </div>
    </div>
  );
}
