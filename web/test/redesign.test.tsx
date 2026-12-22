import { act, cleanup, fireEvent, render, screen } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { ChatDrawer } from '../src/components/ChatDrawer';
import { VoiceBar } from '../src/components/VoiceBar';
import { createInitialVoiceState } from '../src/net/voice';
import { CardScreen } from '../src/screens/CardScreen';
import { EliminationScreen, SUSPENSE_MS } from '../src/screens/EliminationScreen';
import { FinalScreen } from '../src/screens/FinalScreen';
import { LobbyScreen } from '../src/screens/LobbyScreen';
import { ResultScreen } from '../src/screens/ResultScreen';
import { VoteScreen } from '../src/screens/VoteScreen';
import { SUSPECTS, suspectFor } from '../src/suspects';
import {
  makeCardView,
  makeEliminationView,
  makeFinalView,
  makeLobbyView,
  makeResultView,
  makeVoteView,
} from './viewFixtures';

vi.mock('../src/shareImage', () => ({
  renderResultImage: vi.fn(async () => new Blob(['png'], { type: 'image/png' })),
}));

function stubMotion(reduced: boolean): void {
  vi.stubGlobal('matchMedia', (query: string) => ({
    matches: reduced && query.includes('reduced-motion'),
    addEventListener: () => undefined,
    removeEventListener: () => undefined,
  }));
}

function stubNavigator(name: string, value: unknown): void {
  Object.defineProperty(window.navigator, name, { value, configurable: true });
}

beforeEach(() => {
  vi.stubGlobal('fetch', vi.fn(async () => ({ ok: true, status: 200, json: async () => [] })));
});

afterEach(() => {
  cleanup();
  vi.useRealTimers();
  vi.unstubAllGlobals();
  stubNavigator('share', undefined);
  stubNavigator('canShare', undefined);
  stubNavigator('vibrate', undefined);
});

const suspects = (root: ParentNode = document): string[] =>
  [...root.querySelectorAll('[data-expression]')].map(
    (node) => node.getAttribute('data-expression')!,
  );

describe('characters (S1)', () => {
  it('maps the numeric player id and falls back to the roster index', () => {
    expect(['p1', 'p2', 'p6', 'p7'].map((id) => suspectFor(id, 3))).toEqual([
      'bolo',
      'cubi',
      'michi',
      'bolo',
    ]);
    expect(suspectFor('abc', 2)).toBe(SUSPECTS[2]);
    expect(suspectFor('p0', 8)).toBe(SUSPECTS[2]);
    expect(suspectFor('abc', -1)).toBe('bolo');
  });

  it('draws the voters as suspicious without naming the drawings', () => {
    render(<VoteScreen view={makeVoteView()} onVote={() => undefined} onCloseVote={() => undefined} />);
    expect(suspects()).toEqual(['suspicion', 'suspicion', 'suspicion']);
    for (const svg of document.querySelectorAll('svg[data-suspect]')) {
      expect(svg.getAttribute('aria-hidden')).toBe('true');
      expect(svg.hasAttribute('aria-label')).toBe(false);
    }
  });

  it('draws the card back with closed eyes for every role', () => {
    const markup = (['citizen', 'impostor'] as const).map((role) => {
      const { container } = render(
        <CardScreen view={makeCardView({ role, word: 'Pizza' })} onReady={() => undefined} />,
      );
      const html = container.innerHTML.replace(/sg[a-zA-Z0-9]+/g, 'sg');
      expect(suspects()).toEqual(['closed']);
      cleanup();
      return html;
    });
    expect(markup[0]).toBe(markup[1]);
  });
});

describe('reveal (S2)', () => {
  it('holds the role back during the suspense, then shows it and vibrates', () => {
    stubMotion(false);
    vi.useFakeTimers();
    const vibrate = vi.fn();
    stubNavigator('vibrate', vibrate);
    const reveal = (role: 'impostor' | 'citizen') =>
      render(
        <EliminationScreen view={makeEliminationView({ role })} onContinue={() => undefined} />,
      );
    const innocent = reveal('citizen').container.innerHTML.replace(/sg[a-zA-Z0-9]+/g, 'sg');
    cleanup();
    const { container } = reveal('impostor');
    // Same DOM for both roles until the reveal.
    expect(container.innerHTML.replace(/sg[a-zA-Z0-9]+/g, 'sg')).toBe(innocent);
    expect(screen.getByText('Ana')).toBeTruthy();
    expect(screen.queryByText('¡Era el impostor!')).toBeNull();
    expect(screen.getByRole('button', { name: 'Continuar' })).toBeTruthy();
    expect(vibrate).not.toHaveBeenCalled();

    act(() => {
      vi.advanceTimersByTime(SUSPENSE_MS);
    });
    expect(screen.getByText('¡Era el impostor!')).toBeTruthy();
    expect(suspects()).toEqual(['impostor']);
    expect(container.querySelector('.reveal.danger')).toBeTruthy();
    expect(vibrate).toHaveBeenCalledTimes(1);
  });

  it('shows the final state at once, without vibrating, with reduced motion', () => {
    stubMotion(true);
    const vibrate = vi.fn();
    stubNavigator('vibrate', vibrate);
    render(
      <EliminationScreen
        view={makeEliminationView({ role: 'citizen' })}
        onContinue={() => undefined}
      />,
    );
    expect(screen.getByText('¡Era inocente!')).toBeTruthy();
    expect(suspects()).toEqual(['happy']);
    expect(vibrate).not.toHaveBeenCalled();
  });
});

describe('voice and chat icons (S3)', () => {
  it('names the voice icon after the mute state and keeps the controls behind it', () => {
    const noop = (): void => undefined;
    const bar = (active: boolean, muted: boolean) => (
      <VoiceBar
        state={{ ...createInitialVoiceState(), active, muted }}
        onJoin={noop}
        onLeave={noop}
        onToggleMute={noop}
      />
    );
    const view = render(bar(false, false));
    expect(screen.getByLabelText('Voz desactivada')).toBeTruthy();
    expect((view.container.querySelector('details') as HTMLDetailsElement).open).toBe(false);
    view.rerender(bar(true, false));
    expect(screen.getByLabelText('Voz activa')).toBeTruthy();
    view.rerender(bar(true, true));
    expect(screen.getByLabelText('Voz silenciada')).toBeTruthy();
  });

  it('names the chat icon with the unread count', () => {
    render(
      <ChatDrawer
        chat={{ messages: [], unread: 3 }}
        open={false}
        onOpenChange={() => undefined}
        onSend={() => undefined}
      />,
    );
    expect(screen.getByRole('button', { name: 'Chat (3 sin leer)' })).toBeTruthy();
  });
});

describe('lobby settings (S4)', () => {
  it('keeps the full settings closed for the host until asked', () => {
    render(<LobbyScreen view={makeLobbyView()} onSettings={() => undefined} onStart={() => undefined} />);
    const details = document.querySelector('details.settings-more') as HTMLDetailsElement;
    expect(details.open).toBe(false);
    fireEvent.click(screen.getByText('Cambiar ajustes'));
    expect(details.open).toBe(true);
  });

  it('gives guests the summary only', () => {
    render(
      <LobbyScreen
        view={makeLobbyView({ isHost: false })}
        onSettings={() => undefined}
        onStart={() => undefined}
      />,
    );
    expect(screen.queryByText('Cambiar ajustes')).toBeNull();
    expect(screen.getByText(/Rondas: 5/)).toBeTruthy();
  });
});

describe('share the result (S5)', () => {
  it('shares the image file through the system sheet', async () => {
    const share = vi.fn(async (_data: ShareData) => undefined);
    stubNavigator('share', share);
    stubNavigator('canShare', () => true);
    render(<FinalScreen view={makeFinalView()} />);
    await act(async () => {
      fireEvent.click(screen.getByRole('button', { name: 'Compartir resultado' }));
    });
    expect(share.mock.calls[0]![0].files![0]!.name).toBe('el-impostor.png');
    expect(screen.queryByRole('status')).toBeNull();
  });

  it('downloads the image when files cannot be shared', async () => {
    URL.createObjectURL = vi.fn(() => 'blob:x');
    const click = vi.spyOn(HTMLAnchorElement.prototype, 'click').mockImplementation(() => undefined);
    render(<FinalScreen view={makeFinalView()} />);
    await act(async () => {
      fireEvent.click(screen.getByRole('button', { name: 'Compartir resultado' }));
    });
    expect(click).toHaveBeenCalledTimes(1);
    expect(screen.getByRole('status').textContent).toBe('Imagen descargada');
  });
});

describe('keyboard (S6)', () => {
  it('picks with number keys and confirms with Enter', () => {
    const onVote = vi.fn();
    render(<VoteScreen view={makeVoteView()} onVote={onVote} onCloseVote={() => undefined} />);
    fireEvent.keyDown(document.body, { key: 'Enter' });
    expect(onVote).not.toHaveBeenCalled();
    fireEvent.keyDown(document.body, { key: '2' });
    expect(
      screen.getByRole('button', { name: 'Votar a Carla' }).getAttribute('aria-pressed'),
    ).toBe('true');
    fireEvent.keyDown(document.body, { key: 'Enter' });
    expect(onVote).toHaveBeenCalledWith('p3');
  });

  it('ignores shortcuts while typing', () => {
    const onVote = vi.fn();
    render(
      <>
        <input aria-label="campo" />
        <VoteScreen view={makeVoteView()} onVote={onVote} onCloseVote={() => undefined} />
      </>,
    );
    fireEvent.keyDown(screen.getByLabelText('campo'), { key: '1' });
    expect(screen.queryByText('ELEGIDO')).toBeNull();
    fireEvent.keyDown(document.body, { key: '1' });
    fireEvent.keyDown(screen.getByLabelText('campo'), { key: 'Enter' });
    expect(onVote).not.toHaveBeenCalled();
  });

  it('holds the card with the space bar, but not while typing', () => {
    render(
      <>
        <input aria-label="campo" />
        <CardScreen view={makeCardView({ word: 'Pizza' })} onReady={() => undefined} />
      </>,
    );
    fireEvent.keyDown(screen.getByLabelText('campo'), { key: ' ' });
    expect(screen.queryByText('Pizza')).toBeNull();
    fireEvent.keyDown(document.body, { key: ' ' });
    expect(screen.getByText('Pizza')).toBeTruthy();
    fireEvent.keyUp(document.body, { key: ' ' });
    expect(screen.queryByText('Pizza')).toBeNull();
  });
});

describe('copy (S7)', () => {
  it('says "Ver el podio" on the last round', () => {
    const view = makeResultView();
    view.result = { ...view.result!, finalRound: true };
    render(<ResultScreen view={view} onNextRound={() => undefined} />);
    expect(screen.getByRole('button', { name: 'Ver el podio' })).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Siguiente ronda' })).toBeNull();
  });

  it('drops the out-loud line from the online vote', () => {
    render(<VoteScreen view={makeVoteView()} onVote={() => undefined} onCloseVote={() => undefined} />);
    expect(screen.queryByText(/Decidan en voz alta/)).toBeNull();
  });
});
