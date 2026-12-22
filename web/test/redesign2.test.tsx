import { cleanup, fireEvent, render, screen, within } from '@testing-library/react';
import { afterEach, describe, expect, it } from 'vitest';
import { VoiceBar } from '../src/components/VoiceBar';
import { CardScreen } from '../src/screens/CardScreen';
import { CluesScreen } from '../src/screens/CluesScreen';
import { FinalScreen } from '../src/screens/FinalScreen';
import { VoteScreen } from '../src/screens/VoteScreen';
import { resultImageData } from '../src/screens/FinalScreen';
import type { RoomView } from '../src/state/roomState';
import {
  makeCardView,
  makeCluesView,
  makeFinalView,
  makeResultView,
  makeVoteView,
} from './viewFixtures';

afterEach(cleanup);

const noop = (): void => undefined;

function finalView(scores: number[]): RoomView {
  const view = makeFinalView();
  const names = ['Ana', 'Beto', 'Carla', 'Dani', 'Eva', 'Fede'];
  const standings = scores.map((score, index) => ({
    id: `p${index + 1}`,
    name: names[index]!,
    score,
    place: 1 + scores.filter((other) => other > score).length,
  }));
  view.final = { ...view.final!, standings, podium: standings.slice(0, 3) };
  return view;
}

const podiumNames = (): string[] =>
  [...document.querySelectorAll('.podium-name')].map((node) => node.textContent!);

describe('holding the card (point 2)', () => {
  it('lifts the cover and writes the card under it only while held', () => {
    render(<CardScreen view={makeCardView({ word: 'Pizza' })} onReady={noop} />);
    const cover = document.querySelector('.lift-cover') as HTMLElement;
    expect(cover.querySelector('[data-expression="closed"]')).toBeTruthy();
    const card = document.querySelector('.lift-card') as HTMLElement;
    expect(card.classList.contains('lifted')).toBe(false);
    expect(screen.queryByText('Pizza')).toBeNull();

    const hold = screen.getByRole('button', { name: 'Tocá y mantené para ver tu carta' });
    fireEvent.pointerDown(hold);
    expect(card.classList.contains('lifted')).toBe(true);
    expect(within(card).getByText('Pizza')).toBeTruthy();
    expect(cover.querySelector('[data-expression="closed"]')).toBeTruthy();

    fireEvent.pointerUp(hold);
    expect(card.classList.contains('lifted')).toBe(false);
    expect(screen.queryByText('Pizza')).toBeNull();
  });
});

describe('clues (point 4)', () => {
  it('writes each clue next to its author and pins the field after the list', () => {
    const view = makeCluesView({ speakerId: 'p1' });
    view.clues = [
      { id: 'c1', round: view.phase.round, playerId: 'p2', name: 'Beto', text: 'Redondo', isMine: false },
    ];
    render(<CluesScreen view={view} onClue={noop} onSkip={noop} />);
    const clue = screen.getByText('Redondo');
    expect(clue.closest('li')!.textContent).toContain('Beto');
    expect(screen.queryByText('Pistas')).toBeNull();
    const input = screen.getByLabelText('Tu pista');
    expect(input.closest('.footer-actions')).toBeTruthy();
    expect(clue.compareDocumentPosition(input) & Node.DOCUMENT_POSITION_FOLLOWING).toBeTruthy();
    expect(screen.getByRole('heading', { name: 'Habla Ana' })).toBeTruthy();
  });
});

describe('compact vote (point 5)', () => {
  it('marks the pick without adding a label and offers closing only when usable', () => {
    render(<VoteScreen view={makeVoteView({ votedIds: [] })} onVote={noop} onCloseVote={noop} />);
    expect(screen.queryByRole('button', { name: 'Cerrar votación' })).toBeNull();
    expect(document.querySelector('.progress-bar')).toBeNull();
    const tile = screen.getByRole('button', { name: 'Votar a Beto' });
    fireEvent.click(tile);
    expect(tile.getAttribute('aria-pressed')).toBe('true');
    expect(tile.querySelector('.vote-check')).toBeTruthy();
    expect(screen.queryByText('ELEGIDO')).toBeNull();
  });
});

describe('podium steps (point 7)', () => {
  it('centres first place and gives each rank its own step', () => {
    render(<FinalScreen view={finalView([5, 3, 1, 0])} />);
    expect(podiumNames()).toEqual(['Beto', 'Ana', 'Carla']);
    expect(
      [...document.querySelectorAll('.podium-tile')].map((node) => node.className.match(/rank-\d/)![0]),
    ).toEqual(['rank-2', 'rank-1', 'rank-3']);
  });

  it('shows everyone who shares first place', () => {
    render(<FinalScreen view={finalView([2, 2, 2, 2, 1])} />);
    expect(podiumNames()).toEqual(['Ana', 'Beto', 'Carla', 'Dani']);
    expect(document.querySelectorAll('.podium-rank-1')).toHaveLength(4);
  });
});

describe('share image text (point 10)', () => {
  it('names every impostor without a leading "y"', () => {
    const view = finalView([2, 1]);
    view.result = makeResultView({ multipleImpostors: true }).result;
    view.players = makeResultView({ multipleImpostors: true }).players;
    expect(resultImageData(view).liars).toBe('Ana y Beto mintieron en la última ronda');
  });
});

describe('voice problems', () => {
  it('flags the icon without opening a panel over the game', () => {
    const state = { active: true, muted: false, peers: [], error: null, dataUsageBytes: 0 };
    const props = { onJoin: noop, onLeave: noop, onToggleMute: noop };
    const { rerender } = render(<VoiceBar state={state} {...props} />);
    rerender(
      <VoiceBar
        state={{ ...state, peers: [{ playerId: 'p2', name: 'Beto', status: 'failed' }] }}
        {...props}
      />,
    );
    expect(document.querySelector('.voice-menu summary')?.getAttribute('aria-label')).toBe(
      'Voz activa, con un problema',
    );
    expect((document.querySelector('.voice-menu') as HTMLDetailsElement).open).toBe(false);
  });
});
