import type { VoiceMember } from '../../../shared/protocol';
import type { VoiceState } from '../net/voice';

export type VoiceChipStatus = 'con voz' | 'silenciado' | 'conectando' | 'sin audio';

export function playerVoiceStatus(
  playerId: string,
  voice: readonly VoiceMember[],
  voiceState: VoiceState | undefined,
  myPlayerId: string | null,
): VoiceChipStatus | null {
  const member = voice.find((entry) => entry.playerId === playerId);
  if (member === undefined) return null;
  const isMe = playerId === myPlayerId;
  if (!isMe && voiceState?.active) {
    const peer = voiceState.peers.find((entry) => entry.playerId === playerId);
    if (peer === undefined || peer.status === 'connecting') return 'conectando';
    if (peer.status === 'failed') return 'sin audio';
  }
  const muted = isMe && voiceState?.active ? voiceState.muted : member.muted;
  return muted ? 'silenciado' : 'con voz';
}

function statusClass(status: VoiceChipStatus): string {
  switch (status) {
    case 'con voz':
      return 'in-voice';
    case 'silenciado':
      return 'muted';
    case 'conectando':
      return 'connecting';
    case 'sin audio':
      return 'failed';
  }
}

interface VoiceChipProps {
  playerId: string;
  voice: readonly VoiceMember[];
  voiceState?: VoiceState;
  myPlayerId: string | null;
}

export function VoiceChip({ playerId, voice, voiceState, myPlayerId }: VoiceChipProps) {
  const status = playerVoiceStatus(playerId, voice, voiceState, myPlayerId);
  if (status === null) return null;
  return (
    <span className={`voice-chip voice-chip-${statusClass(status)}`}>{status}</span>
  );
}
