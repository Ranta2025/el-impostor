import { act, cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import App from '../src/App';
import { ChatDrawer } from '../src/components/ChatDrawer';
import { LeaveConfirm } from '../src/components/LeaveConfirm';
import { CardScreen } from '../src/screens/CardScreen';
import { CluesScreen } from '../src/screens/CluesScreen';
import { resultImageData } from '../src/screens/FinalScreen';
import { VoteScreen } from '../src/screens/VoteScreen';
import { saveSession } from '../src/session';
import { FakeSocket } from './fakeSocket';
import {
  makeCardView,
  makeCluesView,
  makeFinalView,
  makeResultView,
  makeVoteView,
} from './viewFixtures';

const noop = (): void => undefined;

afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
  window.localStorage.clear();
});

describe('shortcuts stay out of dialogs', () => {
  const dialog = <LeaveConfirm inGame isHost onCancel={noop} onConfirm={noop} />;

  it('neither picks nor votes behind the leave dialog', () => {
    const onVote = vi.fn();
    const view = makeVoteView({ votedIds: [] });
    render(
      <>
        <VoteScreen view={view} onVote={onVote} onCloseVote={noop} />
        {dialog}
      </>,
    );
    fireEvent.keyDown(document.body, { key: '1' });
    fireEvent.keyDown(document.body, { key: 'Enter' });
    expect(document.querySelector('.vote-card.selected')).toBeNull();
    expect(onVote).not.toHaveBeenCalled();
  });

  it('does not lift the card behind the leave dialog', () => {
    render(
      <>
        <CardScreen view={makeCardView({ word: 'Pizza' })} onReady={noop} />
        {dialog}
      </>,
    );
    fireEvent.keyDown(document.body, { key: ' ' });
    expect(screen.queryByText('Pizza')).toBeNull();
  });
});

describe('number keys in the vote', () => {
  it('confirms the number pick with Enter after clicking another player', () => {
    const onVote = vi.fn();
    render(<VoteScreen view={makeVoteView({ votedIds: [] })} onVote={onVote} onCloseVote={noop} />);
    const cards = [...document.querySelectorAll<HTMLElement>('.vote-card')];
    cards[0]!.focus();
    fireEvent.click(cards[0]!);
    fireEvent.keyDown(document.activeElement!, { key: '2' });
    expect(document.activeElement).toBe(cards[1]);
    // The browser clicks a focused button on Enter unless the key was handled.
    const focused = document.activeElement as HTMLElement;
    if (fireEvent.keyDown(focused, { key: 'Enter' })) fireEvent.click(focused);
    expect(onVote).toHaveBeenCalledExactlyOnceWith(cards[1]!.dataset.target);
  });
});

describe('docked chat', () => {
  const messages = (count: number) =>
    Array.from({ length: count }, (_, index) => ({
      id: `m${index}`,
      kind: 'chat' as const,
      name: 'Beto',
      text: `Mensaje ${index}`,
      mine: false,
    }));
  const chat = (count: number) => (
    <ChatDrawer
      docked
      open
      chat={{ messages: messages(count), unread: 0 } as never}
      onOpenChange={noop}
      onSend={noop}
    />
  );

  it('follows new messages but not while the reader is further up', () => {
    const { rerender } = render(chat(1));
    const list = document.querySelector('.chat-messages') as HTMLElement;
    Object.defineProperty(list, 'scrollHeight', { configurable: true, value: 900 });
    Object.defineProperty(list, 'clientHeight', { configurable: true, value: 300 });
    rerender(chat(2));
    expect(list.scrollTop).toBe(900);
    list.scrollTop = 100;
    fireEvent.scroll(list);
    rerender(chat(3));
    expect(list.scrollTop).toBe(100);
  });
});

describe('clues of players who left the order', () => {
  it('keeps them on the clue screen, once', () => {
    const view = makeCluesView({ speakerId: 'p1' });
    view.phase.order = ['p1', 'p2', 'p4'];
    view.clues = ['p3', 'p2'].map((playerId, index) => ({
      id: `c${index}`,
      round: view.phase.round,
      playerId,
      name: playerId === 'p3' ? 'Carla' : 'Beto',
      text: playerId === 'p3' ? 'Redondo' : 'Queso',
      isMine: false,
    }));
    render(<CluesScreen view={view} onClue={noop} onSkip={noop} />);
    expect(screen.getAllByText('Redondo')).toHaveLength(1);
    expect(screen.getByText('Carla')).toBeTruthy();
    expect(screen.getAllByText('Queso')).toHaveLength(1);
  });
});

describe('shared result', () => {
  it('names Mr. White among the liars', () => {
    const view = makeFinalView();
    const result = makeResultView().result!;
    const [impostor] = result.impostorIds;
    const other = view.players.find((player) => player.id !== impostor)!;
    view.result = { ...result, mode: 'classic', roles: { [impostor!]: 'impostor', [other.id]: 'mrWhite' } };
    expect(resultImageData(view).liars).toContain(other.name);
    expect(resultImageData(view).liars).toContain('mintieron');
  });
});

describe('reveal of the voted player in every mode', () => {
  let sockets: FakeSocket[] = [];
  const players = ['Ana', 'Beto', 'Carla', 'Dani', 'Eva'].map((name, index) => ({
    id: `p${index + 1}`,
    name,
    connected: true,
  }));

  beforeEach(() => {
    sockets = [];
    vi.stubGlobal(
      'fetch',
      vi.fn(async (input: RequestInfo | URL) => ({
        ok: true,
        status: 200,
        json: async () =>
          String(input).endsWith('/api/categories')
            ? [{ id: 'comida', name: 'Comida', wordCount: 20 }]
            : { exists: true, players: 5, started: true },
      })),
    );
    vi.stubGlobal(
      'WebSocket',
      class extends FakeSocket {
        constructor(url: string) {
          super(url);
          sockets.push(this);
        }
      },
    );
  });

  const joined = {
    type: 'joined',
    code: 'ABC234',
    playerId: 'p1',
    token: 'tok1',
    you: { id: 'p1', name: 'Ana' },
    hostId: 'p1',
    started: true,
  };
  const lobby = {
    type: 'lobby',
    code: 'ABC234',
    players,
    hostId: 'p1',
    settings: { mode: 'classic', categories: ['comida'], impostors: 1, hint: true, rounds: 5 },
    started: true,
    canStart: false,
    minPlayers: 3,
  };
  const eliminated = {
    type: 'eliminated',
    round: 1,
    playerId: 'p3',
    name: 'Carla',
    role: 'citizen',
    tieBreak: false,
    tieBreakCandidates: [],
  };
  const next = (phase: string) => ({
    type: 'phase',
    phase,
    round: 1,
    totalRounds: 5,
    order: ['p1', 'p2', 'p4', 'p5'],
    ...(phase === 'ready' ? { readyIds: [] } : { speakerId: 'p2' }),
  });

  async function mount(phase: string): Promise<(message: unknown) => void> {
    saveSession({ code: 'ABC234', playerId: 'p1', token: 'tok1', name: 'Ana' });
    render(<App />);
    await waitFor(() => expect(sockets).toHaveLength(1));
    const send = (message: unknown): void => act(() => sockets[0]!.message(message));
    act(() => sockets[0]!.open());
    for (const message of [joined, lobby, eliminated, next(phase)]) send(message);
    return send;
  }

  const reveal = (): Element | null => document.querySelector('.elimination-screen, .reveal');

  it.each(['draw', 'ready', 'clue'])('shows it before the round goes on to %s', async (phase) => {
    await mount(phase);
    expect(reveal()).not.toBeNull();
    fireEvent.click(await screen.findByRole('button', { name: /Continuar/ }, { timeout: 3000 }));
    expect(reveal()).toBeNull();
  });

  it('does not come back after a reconnection', async () => {
    const send = await mount('clue');
    fireEvent.click(await screen.findByRole('button', { name: /Continuar/ }, { timeout: 3000 }));
    for (const message of [joined, lobby, eliminated, next('clue')]) send(message);
    expect(reveal()).toBeNull();
  });
});
