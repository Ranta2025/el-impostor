import type { VoiceState } from '../net/voice';
import type { RoomView } from '../state/roomState';
import { useStickToEnd } from '../useStickToEnd';
import { CrownIcon } from './icons';
import { PlayerAvatar } from './PlayerAvatar';
import { VoiceChip } from './VoiceChip';

/** Left zone of the laptop layout: who is at the table and what they did. */
export function PlayersRail({ view, voiceState }: { view: RoomView; voiceState?: VoiceState }) {
  const phase = view.phase.phase;
  return (
    <ul className="rail-players">
      {view.players.map((player, index) => {
        const done =
          phase === 'vote' && player.voted ? 'votó' : player.ready ? 'listo' : null;
        return (
          <li key={player.id} className={player.connected ? undefined : 'offline'}>
            <PlayerAvatar
              playerId={player.id}
              index={index}
              expression={phase === 'vote' ? 'suspicion' : phase === 'lobby' ? 'happy' : 'normal'}
            />
            <span className="rail-name">{player.name}</span>
            {player.isHost ? (
              <span className="crown" role="img" aria-label="Anfitrión">
                <CrownIcon />
              </span>
            ) : null}
            <small>
              {[player.isMe ? 'vos' : null, done, player.connected ? null : 'sin conexión']
                .filter((part) => part !== null)
                .join(' · ')}
            </small>
            <VoiceChip
              playerId={player.id}
              voice={view.voice}
              voiceState={voiceState}
              myPlayerId={view.playerId}
            />
          </li>
        );
      })}
    </ul>
  );
}

/** This round's clues, above the always-open chat. */
export function CluesRail({ view }: { view: RoomView }) {
  const clues = view.clues.filter((clue) => clue.round === view.phase.round);
  const list = useStickToEnd<HTMLUListElement>(clues.length);
  if (view.phase.phase === 'lobby' || clues.length === 0) return null;
  return (
    <ul
      className="clue-list rail-clues"
      aria-label="Pistas"
      ref={list.ref}
      onScroll={list.onScroll}
    >
      {clues.map((clue) => (
        <li key={clue.id} className={`clue-item${clue.isMine ? ' mine' : ''}`}>
          <span className="clue-name">{clue.isMine ? 'Vos' : clue.name}</span>
          <p className="clue-text">{clue.text}</p>
        </li>
      ))}
    </ul>
  );
}
