import { useEffect, useState } from 'react';
import {
  CheckIcon,
  ClockIcon,
  MaskIcon,
  TimerIcon,
  UsersIcon,
} from '../components/icons';
import { PlayerAvatar } from '../components/PlayerAvatar';
import { VoiceChip } from '../components/VoiceChip';
import { WordGrid } from '../components/WordGrid';
import type { VoiceState } from '../net/voice';
import type { PlayerView, RoomView } from '../state/roomState';

interface VoteScreenProps {
  view: RoomView;
  voiceState?: VoiceState;
  onVote: (targetId: string) => void;
  onCloseVote: () => void;
}

function formatCountdown(ms: number): string {
  const totalSeconds = Math.max(0, Math.ceil(ms / 1000));
  const minutes = Math.floor(totalSeconds / 60);
  const seconds = totalSeconds % 60;
  return `${minutes}:${String(seconds).padStart(2, '0')}`;
}

function useClock(deadline: number | null): number {
  const [now, setNow] = useState(() => Date.now());

  useEffect(() => {
    if (deadline === null) return;
    setNow(Date.now());
    if (Date.now() >= deadline) return;
    const timer = setInterval(() => {
      const current = Date.now();
      setNow(current);
      if (current >= deadline) clearInterval(timer);
    }, 250);
    return () => clearInterval(timer);
  }, [deadline]);

  return now;
}

export function VoteScreen({ view, voiceState, onVote, onCloseVote }: VoteScreenProps) {
  const [selected, setSelected] = useState<string | null>(null);
  const deadline = view.phase.voteDeadline;
  const now = useClock(deadline);
  const remainingMs = deadline === null ? null : Math.max(0, deadline - now);
  const expired = remainingMs !== null && remainingMs <= 0;
  const lastTen = remainingMs !== null && remainingMs > 0 && remainingMs <= 10_000;

  useEffect(() => {
    setSelected(null);
  }, [view.phase.round]);

  const activeIds = view.phase.order.length > 0 ? view.phase.order : view.players.map((p) => p.id);
  const targets = activeIds
    .map((id) => view.players.find((player) => player.id === id))
    .filter((player): player is PlayerView => player !== undefined)
    .filter((player) => !player.isMe);
  const selectedPlayer = targets.find((player) => player.id === selected) ?? null;
  const hasVoted = view.playerId !== null && view.votes.votedIds.includes(view.playerId);
  const confirmLabel =
    selectedPlayer === null
      ? 'Confirmar voto'
      : hasVoted
        ? `Cambiar voto a ${selectedPlayer.name}`
        : `Confirmar voto a ${selectedPlayer.name}`;
  const voteRatio =
    view.votes.total > 0 ? view.votes.votedCount / view.votes.total : 0;
  const grid = view.phase.grid;

  return (
    <div className="screen vote-screen">
      <div className="section-head">
        <p className="kicker">
          <ClockIcon className="kicker-icon" />
          RONDA {view.phase.round} DE {view.phase.totalRounds}
        </p>
        <p className="muted">Voto secreto</p>
      </div>

      <div className="two-zone vote-layout">
        <div className="zone-main">
          <div className="vote-intro">
            <div className="title-mark" aria-hidden="true">
              <MaskIcon />
            </div>
            <h1 className="screen-title">¿Quién es el impostor?</h1>
            <p className="muted">Decidan en voz alta y marquen al más votado.</p>
          </div>

          {remainingMs !== null ? (
            <section
              className={`panel vote-timer-panel${lastTen ? ' last-ten' : ''}${
                expired ? ' expired' : ''
              }`}
            >
              <p className="kicker">
                <TimerIcon className="kicker-icon" />
                CONTRARRELOJ
              </p>
              <p
                role="timer"
                aria-label="Tiempo restante"
                className={`vote-timer-value${lastTen ? ' last-ten' : ''}`}
              >
                {formatCountdown(remainingMs)}
              </p>
              {expired ? (
                <p role="status" className="vote-timer-expired">
                  Se acabó el tiempo. Esperando el resultado…
                </p>
              ) : null}
            </section>
          ) : null}

          {grid !== null && grid.length > 0 ? (
            <section className="panel camaleon-public vote-grid-panel">
              <p className="kicker">LAS 16 PALABRAS</p>
              {view.phase.category !== null ? (
                <p className="camaleon-category">{view.phase.category}</p>
              ) : null}
              <WordGrid words={grid} label="Las 16 palabras" />
            </section>
          ) : null}

          <section className="panel progress-panel">
            <p className="progress-text">
              <UsersIcon className="kicker-icon" />
              Votaron {view.votes.votedCount} de {view.votes.total}
            </p>
            <div className="progress-bar" aria-hidden="true">
              <span style={{ transform: `scaleX(${voteRatio})` }} />
            </div>
          </section>

          <ul className="vote-grid">
            {targets.map((player, index) => {
              const isSelected = selected === player.id;
              return (
                <li key={player.id}>
                  <button
                    type="button"
                    className={`vote-card${isSelected ? ' selected' : ''}`}
                    aria-label={`Votar a ${player.name}`}
                    aria-pressed={isSelected}
                    disabled={expired}
                    onClick={() => {
                      if (!expired) setSelected(player.id);
                    }}
                  >
                    <PlayerAvatar name={player.name} index={index} className="vote-avatar" />
                    <span className="vote-name">{player.name}</span>
                    <VoiceChip
                      playerId={player.id}
                      voice={view.voice}
                      voiceState={voiceState}
                      myPlayerId={view.playerId}
                    />
                    {isSelected ? (
                      <span className="vote-selected">
                        <CheckIcon />
                        ELEGIDO
                      </span>
                    ) : null}
                  </button>
                </li>
              );
            })}
          </ul>

          {hasVoted ? (
            <p className="muted center">Voto enviado. Podés cambiarlo hasta que cierren la votación.</p>
          ) : null}

          <div className="footer-actions">
            <button
              type="button"
              className="pill-btn expand"
              disabled={selected === null || expired}
              onClick={() => {
                if (selected !== null && !expired) onVote(selected);
              }}
            >
              <CheckIcon />
              {confirmLabel}
            </button>
            {view.isHost ? (
              <button
                type="button"
                className="btn ghost"
                disabled={!view.phase.canCloseVote || expired}
                onClick={onCloseVote}
              >
                Cerrar votación
              </button>
            ) : null}
          </div>
        </div>

        <aside className="zone-rail">
          <section className="panel vote-status-panel">
            <ul className="vote-status-list">
              {view.players.map((player) => (
                <li
                  key={player.id}
                  className={`vote-status${player.voted ? ' voted' : ''}`}
                  aria-label={`${player.name}: ${player.voted ? 'ya votó' : 'falta votar'}`}
                >
                  <span>
                    {player.name}
                    <VoiceChip
                      playerId={player.id}
                      voice={view.voice}
                      voiceState={voiceState}
                      myPlayerId={view.playerId}
                    />
                  </span>
                  <span className="vote-status-icon" aria-hidden="true">
                    {player.voted ? <CheckIcon /> : <ClockIcon />}
                  </span>
                </li>
              ))}
            </ul>
          </section>
        </aside>
      </div>
    </div>
  );
}
