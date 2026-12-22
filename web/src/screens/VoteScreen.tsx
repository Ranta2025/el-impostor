import { useEffect, useState } from 'react';
import { useCountdown } from '../countdown';
import { DrawingCanvas } from '../components/DrawingCanvas';
import {
  CheckIcon,
  ClockIcon,
  TimerIcon,
  UsersIcon,
} from '../components/icons';
import { PlayerAvatar } from '../components/PlayerAvatar';
import { VoiceChip } from '../components/VoiceChip';
import { WordGrid } from '../components/WordGrid';
import { isDialogOpen, isTyping } from '../media';
import type { VoiceState } from '../net/voice';
import type { PlayerView, RoomView } from '../state/roomState';

interface VoteScreenProps {
  view: RoomView;
  voiceState?: VoiceState;
  onVote: (targetId: string) => void;
  onCloseVote: () => void;
}

export function VoteScreen({ view, voiceState, onVote, onCloseVote }: VoteScreenProps) {
  const [selected, setSelected] = useState<string | null>(null);
  const { remainingMs, expired, lastTen, label } = useCountdown(
    view.phase.voteDeadline,
  );

  useEffect(() => {
    setSelected(null);
  }, [view.phase.round]);

  const mode = view.card?.mode ?? 'classic';
  const isInfiltrado = mode === 'infiltrado';
  const isDibujo = mode === 'dibujo';
  const maestroId = view.phase.maestroId;
  const activeIds = view.phase.order.length > 0 ? view.phase.order : view.players.map((p) => p.id);
  const targets = activeIds
    .map((id) => view.players.find((player) => player.id === id))
    .filter((player): player is PlayerView => player !== undefined)
    .filter((player) => !player.isMe)
    .filter((player) => !isInfiltrado || player.id !== maestroId);
  const selectedPlayer = targets.find((player) => player.id === selected) ?? null;
  const hasVoted = view.playerId !== null && view.votes.votedIds.includes(view.playerId);
  const confirmLabel =
    selectedPlayer === null
      ? 'Confirmar voto'
      : hasVoted
        ? `Cambiar voto a ${selectedPlayer.name}`
        : `Confirmar voto a ${selectedPlayer.name}`;
  const grid = view.phase.grid;

  const confirm = (): void => {
    if (selected !== null && !expired) onVote(selected);
  };

  // Number keys pick a player and Enter confirms, never while typing.
  useEffect(() => {
    const onKey = (event: globalThis.KeyboardEvent): void => {
      if (event.ctrlKey || event.metaKey || event.altKey || isTyping(event.target)) return;
      const target = event.target as Element | null;
      if (isDialogOpen() || expired) return;
      const picked = /^[1-9]$/.test(event.key) ? targets[Number(event.key) - 1] : undefined;
      if (picked !== undefined) {
        event.preventDefault();
        setSelected(picked.id);
        // Focus follows the pick, so Enter never lands on a card clicked before.
        document.querySelector<HTMLElement>(`.vote-card[data-target="${picked.id}"]`)?.focus();
        return;
      }
      if (event.key !== 'Enter' || event.repeat || selected === null) return;
      // Other focused controls keep their own Enter.
      const control = target?.closest?.('button, summary, a');
      if (control && control.getAttribute('data-target') !== selected) return;
      event.preventDefault();
      confirm();
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  });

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
            <h1 className="screen-title">
              {isInfiltrado ? '¿Quién es el infiltrado?' : '¿Quién es el impostor?'}
            </h1>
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
                {label}
              </p>
              {expired ? (
                <p role="status" className="vote-timer-expired">
                  Se acabó el tiempo. Esperando el resultado…
                </p>
              ) : null}
            </section>
          ) : null}

          <p className="vote-progress">
            <UsersIcon className="kicker-icon" />
            Votaron {view.votes.votedCount} de {view.votes.total}
          </p>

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
                    data-target={player.id}
                    disabled={expired}
                    onClick={() => {
                      if (!expired) setSelected(player.id);
                    }}
                  >
                    <span className="vote-key" aria-hidden="true">
                      {index + 1}
                    </span>
                    <PlayerAvatar
                      playerId={player.id}
                      index={view.players.findIndex((entry) => entry.id === player.id)}
                      expression="suspicion"
                      className="vote-avatar"
                    />
                    <span className="vote-name">{player.name}</span>
                    <VoiceChip
                      playerId={player.id}
                      voice={view.voice}
                      voiceState={voiceState}
                      myPlayerId={view.playerId}
                    />
                    {isSelected ? (
                      <span className="vote-check" aria-hidden="true">
                        <CheckIcon />
                      </span>
                    ) : null}
                  </button>
                </li>
              );
            })}
          </ul>

          {grid !== null && grid.length > 0 ? (
            <section className="panel camaleon-public vote-grid-panel">
              <p className="kicker">LAS 16 PALABRAS</p>
              {view.phase.category !== null ? (
                <p className="camaleon-category">{view.phase.category}</p>
              ) : null}
              <WordGrid words={grid} label="Las 16 palabras" />
            </section>
          ) : null}

          {isDibujo ? (
            <section className="panel vote-drawing-panel">
              <p className="kicker">EL DIBUJO</p>
              <DrawingCanvas
                strokes={view.phase.strokes}
                order={activeIds}
                players={view.players}
              />
            </section>
          ) : null}

          {hasVoted ? (
            <p className="muted center">Voto enviado. Podés cambiarlo hasta que cierren la votación.</p>
          ) : null}

          <div className="footer-actions">
            <button
              type="button"
              className="pill-btn expand"
              disabled={selected === null || expired}
              onClick={confirm}
            >
              <CheckIcon />
              {confirmLabel}
            </button>
            {view.isHost && view.phase.canCloseVote && !expired ? (
              <button
                type="button"
                className="btn ghost close-vote"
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
