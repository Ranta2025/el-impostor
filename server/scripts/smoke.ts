/**
 * End-to-end smoke test against a deployed server: four real WebSocket
 * clients play one full Clásico round (S9). Usage:
 *   npm run smoke -- https://impostor-online.ranta2025.workers.dev
 */
import type { ClientMessage, ServerMessage } from '../../shared/protocol';

const base = (process.argv[2] ?? 'http://127.0.0.1:8787').replace(/\/$/, '');
const wsBase = base.replace(/^http/, 'ws');

class Seat {
  readonly messages: ServerMessage[] = [];
  private socket: WebSocket;
  private waiters: Array<() => void> = [];
  id = '';
  token = '';

  constructor(
    readonly name: string,
    code: string,
  ) {
    this.socket = new WebSocket(`${wsBase}/api/rooms/${code}/ws`);
    this.socket.addEventListener('message', (event) => {
      this.messages.push(JSON.parse(String(event.data)) as ServerMessage);
      for (const wake of this.waiters.splice(0)) wake();
    });
  }

  async open(): Promise<void> {
    if (this.socket.readyState === WebSocket.OPEN) return;
    await new Promise<void>((resolve, reject) => {
      this.socket.addEventListener('open', () => resolve());
      this.socket.addEventListener('error', () => reject(new Error(`${this.name}: socket error`)));
    });
  }

  send(message: ClientMessage): void {
    this.socket.send(JSON.stringify(message));
  }

  close(): void {
    this.socket.close();
  }

  async waitFor<T extends ServerMessage>(
    guard: (message: ServerMessage) => message is T,
    label: string,
    from = 0,
    timeoutMs = 20000,
  ): Promise<T> {
    const deadline = Date.now() + timeoutMs;
    for (;;) {
      const found = this.messages.slice(from).find(guard);
      if (found) return found;
      const left = deadline - Date.now();
      if (left <= 0) {
        throw new Error(`${this.name}: timeout waiting for ${label}; saw ${this.messages.map((m) => m.type).join(',')}`);
      }
      await new Promise<void>((resolve) => {
        const timer = setTimeout(resolve, left);
        this.waiters.push(() => {
          clearTimeout(timer);
          resolve();
        });
      });
    }
  }
}

function check(condition: boolean, label: string): void {
  if (!condition) throw new Error(`CHECK FAILED: ${label}`);
  console.log(`  ok  ${label}`);
}

async function main(): Promise<void> {
  const started = Date.now();
  const created = await fetch(`${base}/api/rooms`, {
    method: 'POST',
    headers: { 'content-type': 'application/json' },
    body: '{}',
  });
  check(created.status === 201, 'POST /api/rooms → 201');
  const { code } = (await created.json()) as { code: string };
  check(/^[A-HJ-KM-NP-Z2-9]{6}$/.test(code), `room code ${code}`);

  const names = ['Ana', 'Beto', 'Carla', 'Dani'];
  const seats = names.map((name) => new Seat(name, code));
  for (const seat of seats) {
    await seat.open();
    seat.send({ type: 'join', name: seat.name });
    const joined = await seat.waitFor(
      (m): m is Extract<ServerMessage, { type: 'joined' }> => m.type === 'joined',
      'joined',
    );
    seat.id = joined.playerId;
    seat.token = joined.token;
  }
  const host = seats[0]!;
  check(new Set(seats.map((s) => s.id)).size === 4, 'four distinct players joined');

  host.send({ type: 'settings', mode: 'classic', categories: ['comida'], impostors: 1, hint: true, rounds: 1 });
  host.send({ type: 'start' });
  const cards = new Map<string, Extract<ServerMessage, { type: 'card' }>>();
  for (const seat of seats) {
    cards.set(
      seat.id,
      await seat.waitFor((m): m is Extract<ServerMessage, { type: 'card' }> => m.type === 'card', 'card'),
    );
  }
  const impostors = seats.filter((s) => cards.get(s.id)!.role === 'impostor');
  check(impostors.length === 1, 'exactly one impostor');
  const citizens = seats.filter((s) => cards.get(s.id)!.role === 'citizen');
  const secretWord = cards.get(citizens[0]!.id)!.word;
  check(
    citizens.every((s) => cards.get(s.id)!.word === secretWord) && typeof secretWord === 'string',
    'every citizen got the same secret word',
  );
  check(cards.get(impostors[0]!.id)!.word === undefined, 'the impostor card has no word');

  for (const seat of seats) seat.send({ type: 'ready' });
  const clue = await host.waitFor(
    (m): m is Extract<ServerMessage, { type: 'phase' }> => m.type === 'phase' && m.phase === 'clue',
    'clue phase',
  );
  const order = clue.order ?? [];
  check(order.length === 4, 'speaking order has 4 players');
  for (const playerId of order) {
    const speaker = seats.find((s) => s.id === playerId)!;
    const mark = host.messages.length;
    speaker.send({ type: 'clue', text: `pista de ${speaker.name}` });
    await host.waitFor(
      (m): m is Extract<ServerMessage, { type: 'clue' }> => m.type === 'clue' && m.playerId === playerId,
      `clue of ${speaker.name}`,
      mark,
    );
  }
  check(true, 'all four clues were broadcast in order');

  const chatMark = seats[1]!.messages.length;
  host.send({ type: 'chat', text: 'hola desde la prueba' });
  const chat = await seats[1]!.waitFor(
    (m): m is Extract<ServerMessage, { type: 'chat' }> => m.type === 'chat' && m.text === 'hola desde la prueba',
    'chat echo',
    chatMark,
  );
  check(chat.name === 'Ana', 'chat reaches the other players');

  await host.waitFor(
    (m): m is Extract<ServerMessage, { type: 'phase' }> => m.type === 'phase' && m.phase === 'vote',
    'vote phase',
  );
  const impostor = impostors[0]!;
  for (const seat of seats) {
    const target = seat.id === impostor.id ? citizens[0]!.id : impostor.id;
    seat.send({ type: 'vote', target });
  }
  const eliminated = await host.waitFor(
    (m): m is Extract<ServerMessage, { type: 'eliminated' }> => m.type === 'eliminated',
    'eliminated',
  );
  check(eliminated.playerId === impostor.id && eliminated.role === 'impostor', 'the impostor was voted out and revealed');

  await impostor.waitFor(
    (m): m is Extract<ServerMessage, { type: 'phase' }> => m.type === 'phase' && m.phase === 'lastChance',
    'last chance',
  );
  impostor.send({ type: 'guess', word: 'esto no es la palabra' });
  const result = await host.waitFor(
    (m): m is Extract<ServerMessage, { type: 'result' }> => m.type === 'result',
    'result',
  );
  check(result.citizensWin && !result.escapeGuessed, 'wrong last-chance guess → citizens win');
  check(result.word === secretWord, 'result reveals the secret word');
  check(
    citizens.every((s) => result.gains[s.id] === 1) && result.gains[impostor.id] === undefined,
    'every citizen scored +1 and the impostor 0',
  );

  for (const owner of seats) {
    for (const observer of seats) {
      if (observer.id === owner.id) continue;
      const seen = JSON.stringify(observer.messages);
      if (seen.includes(owner.token)) throw new Error(`${observer.name} saw ${owner.name}'s token`);
    }
    const ownCards = owner.messages.filter((m) => m.type === 'card').length;
    if (ownCards !== 1) throw new Error(`${owner.name} received ${ownCards} cards`);
  }
  check(true, 'nobody saw another player’s token and each got exactly one card');

  for (const seat of seats) seat.close();
  console.log(`\nSMOKE OK in ${((Date.now() - started) / 1000).toFixed(1)} s against ${base}`);
}

main().catch((error: unknown) => {
  console.error(error instanceof Error ? error.message : error);
  process.exit(1);
});
