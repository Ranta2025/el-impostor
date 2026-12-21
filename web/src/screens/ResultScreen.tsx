import {
  ChevronRightIcon,
  ClockIcon,
  MaskIcon,
  SparkleIcon,
  TrophyIcon,
} from '../components/icons';
import { VoiceChip } from '../components/VoiceChip';
import type { VoiceState } from '../net/voice';
import { joinNames, roleLabel, sharedRank } from '../rules';
import type { RoomView } from '../state/roomState';

interface ResultScreenProps {
  view: RoomView;
  voiceState?: VoiceState;
  onNextRound: () => void;
}

export function ResultScreen({ view, voiceState, onNextRound }: ResultScreenProps) {
  const result = view.result;
  if (result === null) {
    return (
      <div className="screen result-screen">
        <p className="muted">Cerrando la ronda…</p>
      </div>
    );
  }

  const headline = result.citizensWin
    ? '¡LO ATRAPARON!'
    : result.escapeGuessed
      ? '¡ADIVINÓ LA PALABRA!'
      : result.impostorIds.length > 1
        ? '¡SE ESCAPARON!'
        : '¡SE ESCAPÓ!';

  const impostorNames = result.impostorIds.map(
    (id) => view.players.find((player) => player.id === id)?.name ?? id,
  );
  const impostorSentence =
    impostorNames.length === 0
      ? ''
      : impostorNames.length === 1
        ? `${impostorNames[0]} era el impostor`
        : `${joinNames(impostorNames)} eran los impostores`;

  const scoreboard = [...result.rows].sort(
    (a, b) => b.score - a.score || a.name.localeCompare(b.name),
  );
  const maxScore = scoreboard.length > 0 ? Math.max(...scoreboard.map((row) => row.score)) : 0;

  return (
    <div className="screen result-screen">
      <div className="section-head">
        <p className="kicker">
          <ClockIcon className="kicker-icon" />
          RONDA {result.round} DE {result.totalRounds}
        </p>
        <p className="muted">{result.category}</p>
      </div>

      <div className="two-zone result-layout">
        <div className="zone-main">
          <div className="result-hero">
            <h1 className="result-headline">{headline}</h1>
            {impostorSentence.length > 0 ? (
              <p className="result-subline">{impostorSentence}</p>
            ) : null}
            <p className="muted">
              Acusaron a {result.accusedName} ({roleLabel(result.accusedRole)})
            </p>
          </div>

          <section className="panel word-panel">
            <p className="kicker sticker">
              <SparkleIcon className="kicker-icon" />
              LA PALABRA ERA
            </p>
            <p className="result-word">{result.word}</p>
            <p className="muted">{result.category}</p>
          </section>

          {result.canNextRound ? (
            <div className="footer-actions">
              {result.finalRound ? (
                <p className="muted">Es la última ronda: al seguir se ve el podio.</p>
              ) : null}
              <button type="button" className="pill-btn expand" onClick={onNextRound}>
                <ChevronRightIcon />
                Siguiente ronda
              </button>
            </div>
          ) : (
            <p className="muted waiting-line">Esperando que el anfitrión siga…</p>
          )}
        </div>

        <aside className="zone-rail">
          {result.tieBreak ? (
            <div className="panel tie-panel">
              <p className="kicker accent-text">EMPATE</p>
              <p>
                Empate entre {joinNames(result.tieBreakCandidateNames)}; se eligió al azar.
              </p>
            </div>
          ) : null}

          <section className="panel">
            <h2 className="panel-title">
              <MaskIcon className="title-icon" />
              Roles y puntos
            </h2>
            <ul className="result-roles">
              {result.rows.map((row) => (
                <li key={row.id} className="result-role-row">
                  <span className="result-role-name">
                    {row.name}
                    <VoiceChip
                      playerId={row.id}
                      voice={view.voice}
                      voiceState={voiceState}
                      myPlayerId={view.playerId}
                    />
                  </span>
                  <span className={`role-chip${row.isImpostor ? ' impostor' : ''}`}>
                    {row.isImpostor ? <MaskIcon /> : null}
                    {roleLabel(row.isImpostor ? 'impostor' : 'citizen')}
                  </span>
                  {row.eliminated ? <span className="tag">AFUERA</span> : null}
                  {row.gain > 0 ? <span className="gain">+{row.gain}</span> : null}
                </li>
              ))}
            </ul>
          </section>

          <section className="panel">
            <h2 className="panel-title">
              <TrophyIcon className="title-icon" />
              Marcador
            </h2>
            <ul className="scoreboard">
              {scoreboard.map((row) => {
                const pct = maxScore > 0 ? row.score / maxScore : 0;
                return (
                  <li key={row.id} className="score-row">
                    <span className="score-rank">{sharedRank(row.score, scoreboard)}°</span>
                    <span className="score-name">
                      {row.name}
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
