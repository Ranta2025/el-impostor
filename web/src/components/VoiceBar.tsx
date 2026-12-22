import { useEffect, useRef } from 'react';
import { MicIcon, MicOffIcon } from './icons';
import { formatVoiceDataUsage, voiceFailureMessage, type VoiceState } from '../net/voice';

interface VoiceBarProps {
  state: VoiceState;
  onJoin: () => void;
  onLeave: () => void;
  onToggleMute: () => void;
  /** Laptop layout: controls stay open in the left column. */
  inline?: boolean;
}

export function VoiceBar({ state, onJoin, onLeave, onToggleMute, inline = false }: VoiceBarProps) {
  const failedPeers = state.peers.filter((peer) => peer.status === 'failed');
  const menuRef = useRef<HTMLDetailsElement>(null);
  const problem = state.error !== null || failedPeers.length > 0;
  const status = !state.active ? 'desactivada' : state.muted ? 'silenciada' : 'activa';

  useEffect(() => {
    const close = (event: Event): void => {
      const menu = menuRef.current;
      if (menu === null || !menu.open) return;
      if (event instanceof KeyboardEvent ? event.key !== 'Escape' : menu.contains(event.target as Node)) {
        return;
      }
      menu.open = false;
    };
    document.addEventListener('pointerdown', close);
    document.addEventListener('keydown', close);
    return () => {
      document.removeEventListener('pointerdown', close);
      document.removeEventListener('keydown', close);
    };
  }, []);

  const panel = (
    <section className={`voice-bar${state.active ? ' active' : ''}`} aria-label="Voz">
      <div className="voice-controls">
        {state.active ? (
          <>
            <button type="button" className="btn ghost voice-btn" onClick={onToggleMute}>
              {state.muted ? <MicIcon /> : <MicOffIcon />}
              {state.muted ? 'Activar micrófono' : 'Silenciar'}
            </button>
            <button type="button" className="btn ghost voice-btn" onClick={onLeave}>
              Salir de la voz
            </button>
            <span className="voice-data" aria-label="Datos usados en la voz">
              {formatVoiceDataUsage(state.dataUsageBytes)}
            </span>
          </>
        ) : (
          <button type="button" className="pill-btn voice-btn" onClick={onJoin}>
            <MicIcon />
            Activar voz
          </button>
        )}
      </div>
      <p className="voice-hint">La voz usa tus datos móviles.</p>
      {state.error !== null ? (
        <p role="alert" className="voice-error">
          {state.error}
        </p>
      ) : null}
      {failedPeers.map((peer) => (
        <p key={peer.playerId} role="status" className="voice-error">
          {voiceFailureMessage(peer.name)}
        </p>
      ))}
    </section>
  );

  if (inline) return panel;
  return (
    <details ref={menuRef} className="voice-menu">
      <summary
        className={`icon-btn head-icon${state.active ? ' on' : ''}`}
        aria-label={`Voz ${status}${problem ? ', con un problema' : ''}`}
      >
        {state.active && !state.muted ? <MicIcon /> : <MicOffIcon />}
        {problem ? <span className="chat-badge" aria-hidden="true">!</span> : null}
      </summary>
      {panel}
    </details>
  );
}
