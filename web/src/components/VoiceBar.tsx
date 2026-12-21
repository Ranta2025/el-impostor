import { MicIcon, MicOffIcon } from './icons';
import { formatVoiceDataUsage, voiceFailureMessage, type VoiceState } from '../net/voice';

interface VoiceBarProps {
  state: VoiceState;
  onJoin: () => void;
  onLeave: () => void;
  onToggleMute: () => void;
}

export function VoiceBar({ state, onJoin, onLeave, onToggleMute }: VoiceBarProps) {
  const failedPeers = state.peers.filter((peer) => peer.status === 'failed');
  return (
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
}
