import { LogoutIcon } from './icons';

interface LeaveConfirmProps {
  inGame: boolean;
  isHost: boolean;
  onCancel: () => void;
  onConfirm: () => void;
}

export function LeaveConfirm({ inGame, isHost, onCancel, onConfirm }: LeaveConfirmProps) {
  const title = inGame ? '¿Salir de la partida?' : '¿Salir de la sala?';
  const body = isHost
    ? 'Si salís, se cierra la sala para todos.'
    : inGame
      ? 'Se pierde la ronda actual.'
      : 'Podés volver a entrar con el código de la sala.';
  return (
    <div className="modal-backdrop" role="presentation">
      <div
        className="modal-card"
        role="dialog"
        aria-modal="true"
        aria-labelledby="leave-title"
      >
        <h2 id="leave-title">{title}</h2>
        <p className="muted">{body}</p>
        <div className="modal-actions">
          <button type="button" className="btn ghost" onClick={onCancel}>
            Cancelar
          </button>
          <button type="button" className="pill-btn" onClick={onConfirm}>
            <LogoutIcon />
            Salir
          </button>
        </div>
      </div>
    </div>
  );
}
