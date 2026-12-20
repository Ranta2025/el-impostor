import { useEffect, useState } from 'react';
import type { PlayerView, RoomView } from '../state/roomState';

interface VoteScreenProps {
  view: RoomView;
  onVote: (targetId: string) => void;
  onCloseVote: () => void;
}

export function VoteScreen({ view, onVote, onCloseVote }: VoteScreenProps) {
  const [selected, setSelected] = useState<string | null>(null);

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

  return (
    <div className="screen vote-screen">
      <div className="section-head">
        <p className="kicker">
          RONDA {view.phase.round} DE {view.phase.totalRounds}
        </p>
        <p className="muted">Voto secreto</p>
      </div>

      <div className="two-zone vote-layout">
        <div className="zone-main">
          <div className="vote-intro">
            <h1 className="screen-title">¿Quién es el impostor?</h1>
            <p className="muted">Decidan en voz alta y marquen al más votado.</p>
          </div>

          <section className="panel progress-panel">
            <p className="progress-text">Votaron {view.votes.votedCount} de {view.votes.total}</p>
            <div className="progress-bar" aria-hidden="true">
              <span
                style={{
                  width:
                    view.votes.total > 0
                      ? `${Math.round((view.votes.votedCount / view.votes.total) * 100)}%`
                      : '0%',
                }}
              />
            </div>
          </section>

          <ul className="vote-grid">
            {targets.map((player) => {
              const isSelected = selected === player.id;
              return (
                <li key={player.id}>
                  <button
                    type="button"
                    className={`vote-card${isSelected ? ' selected' : ''}`}
                    aria-label={`Votar a ${player.name}`}
                    aria-pressed={isSelected}
                    onClick={() => setSelected(player.id)}
                  >
                    <span className="vote-avatar" aria-hidden="true">
                      {player.name.slice(0, 1).toUpperCase()}
                    </span>
                    <span className="vote-name">{player.name}</span>
                    {isSelected ? <span className="vote-selected">ELEGIDO</span> : null}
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
              disabled={selected === null}
              onClick={() => {
                if (selected !== null) onVote(selected);
              }}
            >
              {confirmLabel}
            </button>
            {view.isHost ? (
              <button
                type="button"
                className="btn ghost"
                disabled={!view.phase.canCloseVote}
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
                  <span>{player.name}</span>
                  <span aria-hidden="true">{player.voted ? '✓' : '…'}</span>
                </li>
              ))}
            </ul>
          </section>
        </aside>
      </div>
    </div>
  );
}
