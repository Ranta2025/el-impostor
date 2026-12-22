import { useState } from 'react';
import {
  CrownIcon,
  ShareIcon,
  SparkleIcon,
  TrophyIcon,
} from '../components/icons';
import { PlayerAvatar } from '../components/PlayerAvatar';
import { VoiceChip } from '../components/VoiceChip';
import type { VoiceState } from '../net/voice';
import { joinNames, pointsLabel, sharedRank } from '../rules';
import { downloadBlob, nativeShare } from '../share';
import { renderResultImage, type ResultImageData } from '../shareImage';
import { suspectFor } from '../suspects';
import type { RoomView } from '../state/roomState';

interface FinalScreenProps {
  view: RoomView;
  voiceState?: VoiceState;
  onPlayAgain?: () => void;
}

export function resultImageData(view: RoomView): ResultImageData {
  const standings = view.final?.standings ?? [];
  const best = Math.max(0, ...standings.map((row) => row.score));
  const winners = standings.filter((row) => row.score === best);
  const names = joinNames(winners.map((row) => row.name));
  const result = view.result;
  const liarIds =
    result === null
      ? []
      : result.mode === 'infiltrado'
        ? result.infiltradoId
          ? [result.infiltradoId]
          : []
        : [
            ...result.impostorIds,
            ...Object.keys(result.roles ?? {}).filter((id) => result.roles?.[id] === 'mrWhite'),
          ];
  const liarNames = liarIds.map(
    (id) => view.players.find((player) => player.id === id)?.name ?? id,
  );
  return {
    headline: winners.length === 1 ? `Ganó ${names}` : `Empate: ${names}`,
    winners: winners.map((row) =>
      suspectFor(row.id, view.players.findIndex((player) => player.id === row.id)),
    ),
    wordLabel:
      result?.mode === 'preguntas'
        ? 'La pregunta era'
        : result?.mode === 'dosPalabras'
          ? 'Las palabras eran'
          : 'La palabra era',
    word:
      result === null
        ? ''
        : result.mode === 'preguntas'
          ? (result.citizenQuestion ?? result.word)
          : [result.word, result.secondWord].filter(Boolean).join(' y '),
    liars:
      liarNames.length === 0
        ? ''
        : `${joinNames(liarNames)} ${liarNames.length === 1 ? 'mintió' : 'mintieron'} en la última ronda`,
  };
}

export function FinalScreen({ view, voiceState, onPlayAgain }: FinalScreenProps) {
  const [shareStatus, setShareStatus] = useState<string | null>(null);
  const [sharing, setSharing] = useState(false);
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
  // Everyone who shares first place is on the podium, however many they are.
  const firsts = standings.filter((row) => row.score === maxScore);
  const crowd = firsts.length > 3;
  const top = crowd ? firsts : podiumSource.slice(0, 3);
  const slots = crowd
    ? top.map((_, index) => index)
    : top.length <= 1
      ? [0]
      : top.length === 2
        ? [1, 0]
        : [1, 0, 2];

  const shareResult = async (): Promise<void> => {
    setSharing(true);
    setShareStatus(null);
    try {
      const blob = await renderResultImage(resultImageData(view));
      const file = new File([blob], 'el-impostor.png', { type: 'image/png' });
      const outcome = await nativeShare({ files: [file], title: 'El Impostor' });
      if (outcome === 'unavailable' || outcome === 'failed') {
        downloadBlob(blob, file.name);
        setShareStatus('Imagen descargada');
      }
    } catch {
      setShareStatus('No se pudo crear la imagen');
    } finally {
      setSharing(false);
    }
  };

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
            <div className={`podium${crowd ? ' crowd' : ''}`} aria-label="Podio">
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
                    <PlayerAvatar
                      playerId={row.id}
                      index={view.players.findIndex((player) => player.id === row.id)}
                      expression={rank === 1 ? 'happy' : 'normal'}
                    />
                    <span className="podium-name">{row.name}</span>
                    <span className="podium-step">{row.score}</span>
                  </div>
                );
              })}
            </div>
          </div>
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

      <div className="footer-actions">
        {shareStatus !== null ? (
          <p role="status" className="status-line">
            {shareStatus}
          </p>
        ) : null}
        <button
          type="button"
          className="btn ghost"
          disabled={sharing}
          onClick={() => void shareResult()}
        >
          <ShareIcon />
          Compartir resultado
        </button>
        {view.isHost ? (
          <button type="button" className="pill-btn expand" onClick={onPlayAgain}>
            <SparkleIcon />
            Jugar de nuevo
          </button>
        ) : (
          <p className="muted center waiting-line">Esperando al anfitrión…</p>
        )}
      </div>
    </div>
  );
}
