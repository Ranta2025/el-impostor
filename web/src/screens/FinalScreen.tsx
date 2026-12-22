import {
  CrownIcon,
  SparkleIcon,
  TrophyIcon,
} from '../components/icons';
import { VoiceChip } from '../components/VoiceChip';
import type { VoiceState } from '../net/voice';
import { joinNames, pointsLabel, sharedRank } from '../rules';
import type { RoomView } from '../state/roomState';

interface FinalScreenProps {
  view: RoomView;
  voiceState?: VoiceState;
  onPlayAgain?: () => void;
}

export function FinalScreen({ view, voiceState, onPlayAgain }: FinalScreenProps) {
  const final = view.final;
  if (final === null) {
    return (
      <div className="screen final-screen">
        <p className="muted">Cerrando el podio…</p>
      </div>
    );
  }

  const standings = final.standings;
  const maxScore =
    standings.length > 0 ? Math.max(...standings.map((row) => row.score)) : 0;
  const winnerNames = standings
    .filter((row) => row.score === maxScore)
    .map((row) => row.name);
  const winnerSentence =
    winnerNames.length === 0
      ? ''
      : `${joinNames(winnerNames)} ${winnerNames.length === 1 ? 'ganó' : 'empataron'} con ${pointsLabel(maxScore)}`;

  const podiumSource = final.podium.length > 0 ? final.podium : standings.slice(0, 3);
  const top = [...podiumSource].slice(0, 3);
  const slots =
    top.length <= 1
      ? [0]
      : top.length === 2
        ? [1, 0]
        : [1, 0, 2];

  return (
    <div className="screen final-screen">
      <div className="two-zone final-layout">
        <div className="zone-main">
          <div className="final-head">
            <p className="kicker sticker">
              <SparkleIcon className="kicker-icon" />
              FIN DE LA PARTIDA
            </p>
            <h1 className="screen-title">
              <TrophyIcon className="title-icon" />
              Podio final
            </h1>
            <p className="kicker accent-text">¡GANADORES!</p>
            <p className="result-subline">{winnerSentence}</p>
          </div>

          <div className="podium-stage">
            <div className="podium" aria-label="Podio">
              {slots.map((slot) => {
                const row = top[slot];
                if (row === undefined) return null;
                const rank = sharedRank(row.score, standings);
                return (
                  <div
                    key={`${row.id}-${slot}`}
                    className={`podium-tile podium-rank-${Math.min(rank, 3)}`}
                  >
                    {rank === 1 ? (
                      <span role="img" aria-label="Primer puesto" className="podium-crown">
                        <CrownIcon />
                      </span>
                    ) : null}
                    <span className="podium-name">{row.name}</span>
                    <span className="podium-step">{row.score}</span>
                  </div>
                );
              })}
            </div>
          </div>

          {view.isHost ? (
            <div className="footer-actions">
              <button type="button" className="pill-btn expand" onClick={onPlayAgain}>
                <SparkleIcon />
                Jugar de nuevo
              </button>
            </div>
          ) : (
            <p className="muted center waiting-line">Esperando al anfitrión…</p>
          )}
        </div>

        <aside className="zone-rail">
          <section className="panel final-scoreboard">
            <h2 className="panel-title">
              <TrophyIcon className="title-icon" />
              Marcador
            </h2>
            <ul className="scoreboard">
              {standings.map((row) => {
                const pct = maxScore > 0 ? row.score / maxScore : 0;
                return (
                  <li key={row.id} className="score-row">
                    <span className="score-rank">{sharedRank(row.score, standings)}°</span>
                    <span className="score-name">
                      {row.name}
                      {row.id === view.me?.id ? <span className="tag">vos</span> : null}
                      <VoiceChip
                        playerId={row.id}
                        voice={view.voice}
                        voiceState={voiceState}
                        myPlayerId={view.playerId}
                      />
                    </span>
                    <span className="score-meter" aria-hidden="true">
                      <span style={{ transform: `scaleX(${pct})` }} />
                    </span>
                    <span className="score-value">{row.score}</span>
                  </li>
                );
              })}
            </ul>
          </section>
        </aside>
      </div>
    </div>
  );
}
