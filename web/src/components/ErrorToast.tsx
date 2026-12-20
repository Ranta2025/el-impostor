import { XIcon } from './icons';

interface ErrorToastProps {
  message: string;
  onDismiss: () => void;
}

export function ErrorToast({ message, onDismiss }: ErrorToastProps) {
  return (
    <div className="toast" role="alert">
      <span>{message}</span>
      <button type="button" className="icon-btn" aria-label="Cerrar aviso" onClick={onDismiss}>
        <XIcon />
      </button>
    </div>
  );
}
