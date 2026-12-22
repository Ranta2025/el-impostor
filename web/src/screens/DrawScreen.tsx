import { useEffect, useState } from 'react';
import { DEFAULT_DRAW_LAPS } from '../../../shared/protocol';
import { CheckIcon, ChevronRightIcon, ClockIcon, PencilIcon } from '../components/icons';
import {
  DrawingCanvas,
  type PendingStroke,
} from '../components/DrawingCanvas';
import type { RoomView } from '../state/roomState';

interface DrawScreenProps {
  view: RoomView;
  onStroke: (points: Array<[number, number]>) => void;
  onSkip?: () => void;
}

export function DrawScreen({ view, onStroke, onSkip }: DrawScreenProps) {
  const [pending, setPending] = useState<Array<[number, number]> | null>(null);
  const [sending, setSending] = useState(false);
  const speakerId = view.phase.speakerId;
  const speakerName =
    view.phase.speakerName ??
    (speakerId === null
      ? null
      : view.players.find((player) => player.id === speakerId)?.name ?? speakerId) ??
    '';
  const isMyTurn = speakerId !== null && speakerId === view.playerId;
  const lap = view.phase.lap ?? 1;
  const lapTotal = view.phase.lapTotal ?? DEFAULT_DRAW_LAPS;
  const order =
    view.phase.order.length > 0
      ? view.phase.order
      : view.players.map((player) => player.id);
  const speakerIndex = speakerId === null ? -1 : order.indexOf(speakerId);
  let nextId: string | null = null;
  if (speakerIndex >= 0) {
    if (speakerIndex < order.length - 1) {
      nextId = order[speakerIndex + 1] ?? null;
    } else if (lap < lapTotal && order.length > 0) {
      nextId = order[0] ?? null;
    }
  }
  const nextName =
    nextId === null
      ? null
      : view.players.find((player) => player.id === nextId)?.name ?? nextId;
  const confirmLabel =
    nextName === null ? 'Ir a votar' : `Listo, sigue ${nextName}`;

  useEffect(() => {
    setPending(null);
    setSending(false);
  }, [
    view.phase.round,
    view.phase.speakerId,
    view.phase.lap,
    view.phase.strokes.length,
    view.error?.message,
  ]);

  const handleStrokeComplete = (points: Array<[number, number]>): void => {
    if (!isMyTurn || pending !== null || sending) return;
    if (points.length === 0) return;
    setPending(points);
  };

  const clearPending = (): void => {
    setPending(null);
  };

  const confirmStroke = (): void => {
    if (!isMyTurn || pending === null || sending) return;
    const points = pending;
    setSending(true);
    setPending(null);
    onStroke(points);
  };

  const pendingStroke: PendingStroke | null =
    pending !== null && speakerId !== null
      ? { playerId: speakerId, points: pending }
      : null;
  const hasPending = pending !== null && pending.length > 0;

  return (
    <div className="screen draw-screen">
      <div className="section-head">
        <p className="kicker">
          <ClockIcon className="kicker-icon" />
          RONDA {view.phase.round} DE {view.phase.totalRounds}
        </p>
        <p className="muted">Dibujo en equipo</p>
      </div>

      <section className="panel draw-head">
        <div className="section-head draw-meta">
          <div>
            <p className="kicker">
              <PencilIcon className="kicker-icon" />
              Vuelta {lap} de {lapTotal}
            </p>
            <h1 className="draw-speaker">Dibuja: {speakerName}</h1>
          </div>
          {isMyTurn ? <span className="tag accent-tag">TU TURNO</span> : null}
        </div>
      </section>

      <DrawingCanvas
        strokes={view.phase.strokes}
        pending={pendingStroke}
        order={order}
        players={view.players}
        canDraw={isMyTurn && !sending && !hasPending}
        activePlayerId={speakerId}
        onStrokeComplete={handleStrokeComplete}
      />

      <div className="footer-actions">
        {isMyTurn ? (
          <div className="draw-actions">
            <button
              type="button"
              className="btn ghost"
              disabled={!hasPending || sending}
              onClick={clearPending}
            >
              Borrar trazo
            </button>
            <button
              type="button"
              className="pill-btn expand"
              disabled={!hasPending || sending}
              onClick={confirmStroke}
            >
              <CheckIcon />
              {confirmLabel}
            </button>
          </div>
        ) : (
          <p className="muted center waiting-line">
            {speakerName.length > 0
              ? `Esperando a que ${speakerName} termine su trazo…`
              : 'Esperando el siguiente trazo…'}
          </p>
        )}
        {view.isHost && onSkip !== undefined ? (
          <button type="button" className="skip-btn" onClick={onSkip}>
            <ChevronRightIcon />
            Saltar
          </button>
        ) : null}
      </div>
    </div>
  );
}
