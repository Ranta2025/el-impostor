import {
  BufonIcon,
  ChevronRightIcon,
  ClockIcon,
  EyeIcon,
  MaskIcon,
  MrWhiteIcon,
  SmileIcon,
  SparkleIcon,
  TrophyIcon,
} from '../components/icons';
import { DrawingCanvas } from '../components/DrawingCanvas';
import { PlayerAvatar } from '../components/PlayerAvatar';
import { VoiceChip } from '../components/VoiceChip';
import { WordGrid } from '../components/WordGrid';
import type { VoiceState } from '../net/voice';
import { joinNames, roleLabel, sharedRank } from '../rules';
import type { Role } from '../../../shared/protocol';
import type { RoomView, RoundResultView, ScoreRowView } from '../state/roomState';

interface ResultScreenProps {
  view: RoomView;
  voiceState?: VoiceState;
  onNextRound: () => void;
}

function resolveRowRole(result: RoundResultView, row: ScoreRowView): Role {
  const known = result.roles?.[row.id];
  if (known !== undefined) return known;
  if (result.mode === 'infiltrado') {
    if (row.id === result.maestroId) return 'maestro';
    if (row.id === result.infiltradoId) return 'infiltrado';
    if (row.id === result.accusedId && result.accusedRole !== 'none') {
      return result.accusedRole;
    }
    return 'bystander';
  }
  if (row.id === result.accusedId && result.accusedRole !== 'none') {
    return result.accusedRole;
  }
  if (row.isImpostor) return 'impostor';
  return 'citizen';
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

  const isPreguntas = result.mode === 'preguntas';
  const isInfiltrado = result.mode === 'infiltrado';
  const isDibujo = result.mode === 'dibujo';
  const isDosPalabras = result.mode === 'dosPalabras';
  const isCamaleon = result.mode === 'camaleon';
  const infiltradoOutcome =
    result.outcome ??
    (result.citizensWin ? 'caught' : result.timedOut ? 'timeout' : 'escaped');

  const headline = isInfiltrado
    ? infiltradoOutcome === 'caught'
      ? '¡ATRAPARON AL INFILTRADO!'
      : infiltradoOutcome === 'timeout'
        ? '¡NADIE LA ADIVINÓ!'
        : '¡GANÓ EL INFILTRADO!'
    : result.timedOut
      ? '¡SE ACABÓ EL TIEMPO!'
      : result.bufonWon
        ? '¡ERA EL BUFÓN!'
        : result.mrWhiteWon
          ? '¡MR. WHITE LA ADIVINÓ!'
          : result.citizensWin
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
  const rawInfiltradoId = result.infiltradoId;
  const infiltradoId =
    rawInfiltradoId !== null && rawInfiltradoId.length > 0
      ? rawInfiltradoId
      : result.roles === null
        ? null
        : Object.entries(result.roles).find(([, role]) => role === 'infiltrado')?.[0] ??
          null;
  const infiltradoName =
    infiltradoId === null
      ? null
      : view.players.find((player) => player.id === infiltradoId)?.name ??
        infiltradoId;
  const subline = isInfiltrado
    ? infiltradoName === null
      ? ''
      : `El infiltrado era ${infiltradoName}`
    : result.bufonWon
      ? `${result.accusedName} era el Bufón y ganó la ronda`
      : result.mrWhiteWon
        ? `${result.accusedName} era Mr. White y adivinó la palabra`
        : impostorSentence;
  const showAccused =
    !result.timedOut &&
    !(isInfiltrado && infiltradoOutcome === 'timeout') &&
    result.accusedRole !== 'none' &&
    result.accusedId.trim().length > 0 &&
    result.accusedName.trim().length > 0;

  const scoreboard = [...result.rows].sort(
    (a, b) => b.score - a.score || a.name.localeCompare(b.name),
  );
  const maxScore = scoreboard.length > 0 ? Math.max(...scoreboard.map((row) => row.score)) : 0;
  const questionText = result.citizenQuestion ?? result.word;
  const drawingStrokes = result.strokes;

  return (
    <div className="screen result-screen">
      <div className="section-head">
        <p className="kicker">
          <ClockIcon className="kicker-icon" />
          RONDA {result.round} DE {result.totalRounds}
        </p>
        <p className="muted">Resultado de la ronda</p>
      </div>

      <div className="two-zone result-layout">
        <div className="zone-main">
          <div className="result-hero">
            {showAccused ? (
              <PlayerAvatar
                playerId={result.accusedId}
                index={view.players.findIndex((player) => player.id === result.accusedId)}
                expression={
                  result.accusedRole === 'impostor' || result.accusedRole === 'infiltrado'
                    ? 'impostor'
                    : result.accusedRole === 'citizen' || result.accusedRole === 'bystander'
                      ? 'happy'
                      : 'normal'
                }
                className="big-suspect"
              />
            ) : null}
            <h1 className="result-headline">{headline}</h1>
            {subline.length > 0 ? (
              <p className="result-subline">{subline}</p>
            ) : null}
            {showAccused ? (
              <p className="muted">
                Acusaron a {result.accusedName} ({roleLabel(result.accusedRole)})
              </p>
            ) : null}
          </div>

          {isDibujo ? (
            <section className="panel result-drawing-panel">
              <p className="kicker">
                <SparkleIcon className="kicker-icon" />
                EL DIBUJO
              </p>
              <DrawingCanvas
                strokes={drawingStrokes}
                order={view.phase.order}
                players={view.players}
              />
            </section>
          ) : null}

          <section className="panel word-panel">
            <p className="kicker sticker">
              <SparkleIcon className="kicker-icon" />
              {isPreguntas
                ? 'LA PREGUNTA ERA'
                : isDosPalabras
                  ? 'LAS PALABRAS ERAN'
                  : 'LA PALABRA ERA'}
            </p>
            {isPreguntas ? (
              <p className="result-word result-question">{questionText}</p>
            ) : isDosPalabras ? (
              <div className="result-words">
                <p className="result-word">{result.word}</p>
                {result.secondWord !== null ? (
                  <p className="result-word secondary">{result.secondWord}</p>
                ) : null}
              </div>
            ) : (
              <p className="result-word">{result.word}</p>
            )}
            {isCamaleon && result.grid !== null && result.grid.length > 0 ? (
              <WordGrid
                words={result.grid}
                secret={result.word}
                className="result-word-grid"
                label="Las 16 palabras"
              />
            ) : null}
            {(result.category ?? '').length > 0 ? (
              <p className="muted">{result.category}</p>
            ) : null}
          </section>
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
              {result.rows.map((row, index) => {
                const role = resolveRowRole(result, row);
                const chipClass =
                  role === 'impostor'
                    ? 'role-chip impostor'
                    : role === 'mrWhite'
                      ? 'role-chip mrwhite'
                      : role === 'bufon'
                        ? 'role-chip bufon'
                        : role === 'infiltrado'
                          ? 'role-chip infiltrado'
                          : role === 'maestro'
                            ? 'role-chip maestro'
                            : 'role-chip';
                const icon =
                  role === 'impostor' ? (
                    <MaskIcon />
                  ) : role === 'mrWhite' ? (
                    <MrWhiteIcon />
                  ) : role === 'bufon' ? (
                    <BufonIcon />
                  ) : role === 'infiltrado' ? (
                    <MaskIcon />
                  ) : role === 'maestro' ? (
                    <EyeIcon />
                  ) : role === 'bystander' ? (
                    <SmileIcon />
                  ) : null;
                return (
                  <li key={row.id} className="result-role-row">
                    <PlayerAvatar
                      playerId={row.id}
                      index={index}
                      expression={
                        role === 'impostor' || role === 'infiltrado'
                          ? 'impostor'
                          : role === 'citizen' || role === 'bystander'
                            ? 'happy'
                            : 'normal'
                      }
                    />
                    <span className="result-role-name">
                      {row.name}
                      <VoiceChip
                        playerId={row.id}
                        voice={view.voice}
                        voiceState={voiceState}
                        myPlayerId={view.playerId}
                      />
                    </span>
                    <span className={chipClass}>
                      {icon}
                      {roleLabel(role)}
                    </span>
                    {row.eliminated ? <span className="tag">AFUERA</span> : null}
                    {row.gain > 0 ? <span className="gain">+{row.gain}</span> : null}
                  </li>
                );
              })}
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

      {result.canNextRound ? (
        <div className="footer-actions">
          <button type="button" className="pill-btn expand" onClick={onNextRound}>
            <ChevronRightIcon />
            {result.finalRound ? 'Ver el podio' : 'Siguiente ronda'}
          </button>
        </div>
      ) : (
        <p className="muted center waiting-line">Esperando que el anfitrión siga…</p>
      )}
    </div>
  );
}
