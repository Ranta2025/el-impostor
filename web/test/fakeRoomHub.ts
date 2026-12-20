import type {
  ClientMessage,
  FinalStanding,
  RoomSettings,
  ServerMessage,
} from '../../shared/protocol';
import { FakeSocket } from './fakeSocket';

export class HubSocket extends FakeSocket {
  onClientSend: ((raw: string) => void) | null = null;

  override send(data: string): void {
    super.send(data);
    this.onClientSend?.(data);
  }
}

interface HubPlayer {
  id: string;
  name: string;
  token: string;
  socket: HubSocket;
}

export interface ClientLogEntry {
  player: string;
  message: ClientMessage;
}

/** Minimal scripted 4-player room server for the web flow test. */
export class FakeRoomHub {
  readonly code = 'ABC234';
  readonly log: ClientLogEntry[] = [];
  readonly settings: RoomSettings = {
    mode: 'classic',
    categories: ['comida'],
    impostors: 1,
    hint: true,
    rounds: 1,
  };
  private readonly players: HubPlayer[] = [];
  private hostId: string | null = null;
  private started = false;
  private phase: 'lobby' | 'ready' | 'clue' | 'vote' | 'lastChance' | 'result' | 'final' =
    'lobby';
  private order: string[] = [];
  private readyIds: string[] = [];
  private speakerIndex = 0;
  private readonly votes = new Map<string, string>();

  attach(socket: HubSocket): void {
    socket.onClientSend = (raw) => this.handle(socket, JSON.parse(raw) as ClientMessage);
  }

  private playerFor(socket: HubSocket): HubPlayer | undefined {
    return this.players.find((player) => player.socket === socket);
  }

  private sendTo(player: HubPlayer, message: ServerMessage): void {
    player.socket.message(message);
  }

  private sendToSocket(socket: HubSocket, message: ServerMessage): void {
    socket.message(message);
  }

  private broadcast(message: ServerMessage): void {
    for (const player of this.players) this.sendTo(player, message);
  }

  private broadcastLobby(): void {
    this.broadcast({
      type: 'lobby',
      code: this.code,
      hostId: this.hostId ?? '',
      started: this.started,
      players: this.players.map((player) => ({
        id: player.id,
        name: player.name,
        connected: true,
      })),
      settings: { ...this.settings, categories: [...this.settings.categories] },
    });
  }

  private handle(socket: HubSocket, message: ClientMessage): void {
    const existing = this.playerFor(socket);
    const playerName = existing?.name ?? (message.type === 'join' ? message.name.trim() : '?');
    this.log.push({ player: playerName, message });
    switch (message.type) {
      case 'join': {
        const id = `p${this.players.length + 1}`;
        const player: HubPlayer = {
          id,
          name: message.name.trim(),
          token: `tok-${id}`,
          socket,
        };
        this.players.push(player);
        if (this.hostId === null) this.hostId = id;
        this.sendToSocket(socket, {
          type: 'joined',
          code: this.code,
          playerId: id,
          token: player.token,
          you: { id, name: player.name },
          hostId: this.hostId,
          started: this.started,
        });
        this.broadcastLobby();
        return;
      }
      case 'settings': {
        this.settings.mode = message.mode;
        this.settings.categories = [...message.categories];
        this.settings.impostors = message.impostors;
        this.settings.hint = message.hint;
        this.settings.rounds = message.rounds;
        this.broadcastLobby();
        return;
      }
      case 'start': {
        this.started = true;
        this.phase = 'ready';
        this.order = ['p2', 'p3', 'p4', 'p1'];
        this.readyIds = [];
        this.broadcastLobby();
        for (const player of this.players) {
          if (player.id === 'p1') {
            this.sendTo(player, {
              type: 'card',
              round: 1,
              mode: 'classic',
              role: 'impostor',
              showsImpostorLabel: true,
              category: 'Comida',
              categoryId: 'comida',
              hint: 'Masa',
            });
          } else {
            this.sendTo(player, {
              type: 'card',
              round: 1,
              mode: 'classic',
              role: 'citizen',
              showsImpostorLabel: false,
              category: 'Comida',
              categoryId: 'comida',
              word: 'Pizza',
            });
          }
        }
        this.broadcast({
          type: 'phase',
          phase: 'ready',
          round: 1,
          totalRounds: this.settings.rounds,
          order: [...this.order],
          readyIds: [],
        });
        return;
      }
      case 'ready': {
        const player = existing;
        if (player === undefined) return;
        if (!this.readyIds.includes(player.id)) this.readyIds.push(player.id);
        this.broadcast({
          type: 'ready',
          round: 1,
          playerId: player.id,
          readyIds: [...this.readyIds],
          total: this.players.length,
        });
        if (this.players.every((entry) => this.readyIds.includes(entry.id))) {
          this.phase = 'clue';
          this.speakerIndex = 0;
          this.broadcast({
            type: 'phase',
            phase: 'clue',
            round: 1,
            totalRounds: this.settings.rounds,
            speakerId: this.order[0],
            order: [...this.order],
          });
        }
        return;
      }
      case 'clue': {
        const player = existing;
        if (player === undefined || this.order[this.speakerIndex] !== player.id) return;
        this.broadcast({
          type: 'clue',
          round: 1,
          playerId: player.id,
          name: player.name,
          text: message.text,
        });
        this.speakerIndex += 1;
        if (this.speakerIndex < this.order.length) {
          this.broadcast({
            type: 'phase',
            phase: 'clue',
            round: 1,
            totalRounds: this.settings.rounds,
            speakerId: this.order[this.speakerIndex],
            order: [...this.order],
          });
        } else {
          this.phase = 'vote';
          this.votes.clear();
          this.broadcast({
            type: 'phase',
            phase: 'vote',
            round: 1,
            totalRounds: this.settings.rounds,
            order: [...this.order],
            votedIds: [],
          });
        }
        return;
      }
      case 'skip':
        return;
      case 'vote': {
        const player = existing;
        if (player === undefined || this.phase !== 'vote') return;
        this.votes.set(player.id, message.target);
        const votedIds = [...this.votes.keys()];
        this.broadcast({
          type: 'vote',
          round: 1,
          voterId: player.id,
          votedIds,
          total: this.order.length,
        });
        if (votedIds.length === this.order.length) this.resolveVote();
        return;
      }
      case 'closeVote':
        if (this.phase === 'vote') this.resolveVote();
        return;
      case 'guess': {
        if (this.phase !== 'lastChance') return;
        this.broadcast({
          type: 'guessResult',
          round: 1,
          playerId: 'p1',
          correct: false,
        });
        this.phase = 'result';
        this.broadcast({
          type: 'result',
          round: 1,
          totalRounds: this.settings.rounds,
          mode: 'classic',
          word: 'Pizza',
          category: 'Comida',
          accusedId: 'p1',
          accusedRole: 'impostor',
          eliminated: [{ id: 'p1', name: 'Ana', role: 'impostor' }],
          impostorIds: ['p1'],
          citizensWin: true,
          escapeGuessed: false,
          tieBreak: false,
          tieBreakCandidates: [],
          gains: { p2: 1, p3: 1, p4: 1 },
          scores: { p1: 0, p2: 1, p3: 1, p4: 1 },
          finalRound: true,
        });
        return;
      }
      case 'nextRound': {
        if (this.phase !== 'result') return;
        this.phase = 'final';
        const rows: FinalStanding[] = [
          { id: 'p2', name: 'Beto', score: 1, place: 1 },
          { id: 'p3', name: 'Carla', score: 1, place: 2 },
          { id: 'p4', name: 'Dani', score: 1, place: 3 },
          { id: 'p1', name: 'Ana', score: 0, place: 4 },
        ];
        this.broadcast({
          type: 'final',
          podium: rows.slice(0, 3),
          standings: rows,
        });
        return;
      }
      case 'chat':
      case 'leave':
        return;
    }
  }

  private resolveVote(): void {
    const tally = new Map<string, number>();
    for (const target of this.votes.values()) {
      tally.set(target, (tally.get(target) ?? 0) + 1);
    }
    let chosen = 'p1';
    let max = 0;
    for (const [target, count] of tally) {
      if (count > max) {
        max = count;
        chosen = target;
      }
    }
    const chosenPlayer = this.players.find((player) => player.id === chosen);
    if (chosenPlayer === undefined) return;
    this.broadcast({
      type: 'eliminated',
      round: 1,
      playerId: chosenPlayer.id,
      name: chosenPlayer.name,
      role: 'impostor',
      tieBreak: false,
      tieBreakCandidates: [],
    });
    this.phase = 'lastChance';
    this.broadcast({
      type: 'phase',
      phase: 'lastChance',
      round: 1,
      totalRounds: this.settings.rounds,
      order: this.order.filter((id) => id !== chosenPlayer.id),
      targetId: chosenPlayer.id,
    });
  }
}
