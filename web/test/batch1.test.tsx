import { act, cleanup, fireEvent, render, screen, within } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type { VoteBroadcastMessage } from '../../shared/protocol';
import { EliminationScreen } from '../src/screens/EliminationScreen';
import { CardScreen } from '../src/screens/CardScreen';
import { CluesScreen } from '../src/screens/CluesScreen';
import { LastChanceScreen } from '../src/screens/LastChanceScreen';
import { LobbyScreen } from '../src/screens/LobbyScreen';
import { ResultScreen } from '../src/screens/ResultScreen';
import { VoteScreen } from '../src/screens/VoteScreen';
import {
  createInitialState,
  roomReducer,
  selectRoomView,
} from '../src/state/roomState';
import {
  makeCardView,
  makeCluesView,
  makeEliminationView,
  makeLastChanceView,
  makeLobbyView,
  makeResultView,
  makeVoteView,
} from './viewFixtures';

function jsonResponse(body: unknown, status = 200): Response {
  return {
    ok: status >= 200 && status < 300,
    status,
    json: async () => body,
  } as unknown as Response;
}

const CATEGORIES = [
  { id: 'comida', name: 'Comida', wordCount: 20 },
  { id: 'cine', name: 'Cine', wordCount: 15 },
  { id: 'futbol', name: 'Fútbol', wordCount: 18 },
];

const GRID = [
  'Pizza',
  'Empanada',
  'Torta',
  'Helado',
  'Milanesa',
  'Asado',
  'Pastel',
  'Sopa',
  'Ensalada',
  'Fideos',
  'Arroz',
  'Pollo',
  'Pescado',
  'Queso',
  'Pan',
  'Dulce',
];

beforeEach(() => {
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => jsonResponse(CATEGORIES)),
  );
});

afterEach(() => {
  cleanup();
  vi.useRealTimers();
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
  window.localStorage.clear();
});

describe('Lobby settings batch 1 (S46-S49)', () => {
  it('offers Dos palabras and Camaleón, disables hint and sends boolean settings', async () => {
    const onSettings = vi.fn();
    render(
      <LobbyScreen
        view={makeLobbyView({ playerCount: 5 })}
        onSettings={onSettings}
        onStart={() => undefined}
      />,
    );
    await screen.findByRole('checkbox', { name: /Comida/ });
    expect(screen.getByRole('radio', { name: 'Dos palabras' })).toBeTruthy();
    expect(screen.getByRole('radio', { name: 'Camaleón' })).toBeTruthy();

    fireEvent.click(screen.getByRole('radio', { name: 'Dos palabras' }));
    expect(onSettings).toHaveBeenLastCalledWith(
      expect.objectContaining({
        mode: 'dosPalabras',
        mrWhite: false,
        bufon: false,
        contrarreloj: false,
      }),
    );
    const hint = screen.getByRole('switch', { name: 'Pista al impostor' }) as HTMLInputElement;
    expect(hint.disabled).toBe(true);
    expect(screen.getByText('No aplica en Dos palabras')).toBeTruthy();

    fireEvent.click(screen.getByRole('radio', { name: 'Camaleón' }));
    expect(onSettings).toHaveBeenLastCalledWith(
      expect.objectContaining({
        mode: 'camaleon',
        categories: ['comida'],
        mrWhite: false,
        bufon: false,
        contrarreloj: false,
      }),
    );
    expect(screen.getByText('No aplica en Camaleón')).toBeTruthy();
  });

  it('requires 5 players for Mr. White and Bufón and toggles them with Contrarreloj', () => {
    const onSettings = vi.fn();
    render(
      <LobbyScreen
        view={makeLobbyView({ playerCount: 4 })}
        onSettings={onSettings}
        onStart={() => undefined}
      />,
    );
    expect((screen.getByRole('switch', { name: 'Mr. White' }) as HTMLInputElement).disabled).toBe(true);
    expect((screen.getByRole('switch', { name: 'Bufón' }) as HTMLInputElement).disabled).toBe(true);
    expect(screen.getByText('Mr. White necesita al menos 5 jugadores')).toBeTruthy();
    expect(screen.getByText('Bufón necesita al menos 5 jugadores')).toBeTruthy();
    cleanup();

    const onSettingsFive = vi.fn();
    render(
      <LobbyScreen
        view={makeLobbyView({ playerCount: 5 })}
        onSettings={onSettingsFive}
        onStart={() => undefined}
      />,
    );
    fireEvent.click(screen.getByRole('switch', { name: 'Mr. White' }));
    expect(onSettingsFive).toHaveBeenLastCalledWith(
      expect.objectContaining({ mrWhite: true, bufon: false, contrarreloj: false }),
    );
    fireEvent.click(screen.getByRole('switch', { name: 'Bufón' }));
    expect(onSettingsFive).toHaveBeenLastCalledWith(
      expect.objectContaining({ mrWhite: true, bufon: true, contrarreloj: false }),
    );
    fireEvent.click(screen.getByRole('switch', { name: 'Contrarreloj' }));
    expect(onSettingsFive).toHaveBeenLastCalledWith(
      expect.objectContaining({ mrWhite: true, bufon: true, contrarreloj: true }),
    );
  });

  it('marks categories with fewer than 16 words as unusable in Camaleón', async () => {
    const onSettings = vi.fn();
    render(
      <LobbyScreen
        view={makeLobbyView({ playerCount: 5, settings: { categories: ['comida', 'cine'] } })}
        onSettings={onSettings}
        onStart={() => undefined}
      />,
    );
    await screen.findByRole('checkbox', { name: /Cine/ });
    fireEvent.click(screen.getByRole('radio', { name: 'Camaleón' }));
    const cine = screen.getByRole('checkbox', { name: /Cine/ }) as HTMLInputElement;
    expect(cine.disabled).toBe(true);
    expect(screen.getByText('Necesita 16 palabras')).toBeTruthy();
    expect(onSettings).toHaveBeenLastCalledWith(
      expect.objectContaining({ mode: 'camaleon', categories: ['comida'] }),
    );
  });

  it('shows all new settings to guests in read-only mode', async () => {
    render(
      <LobbyScreen
        view={makeLobbyView({
          isHost: false,
          playerCount: 5,
          settings: { mrWhite: true, bufon: true, contrarreloj: true },
        })}
        onSettings={() => undefined}
        onStart={() => undefined}
      />,
    );
    await screen.findByText(/Comida/);
    expect(screen.getByText(/Mr\. White: Sí/)).toBeTruthy();
    expect(screen.getByText(/Bufón: Sí/)).toBeTruthy();
    expect(screen.getByText(/Contrarreloj: Sí/)).toBeTruthy();
  });
});

describe('Card variants (S46-S49)', () => {
  it('renders the Mr. White card with no word', () => {
    render(<CardScreen view={makeCardView({ role: 'mrWhite', showsImpostorLabel: true })} onReady={() => undefined} />);
    expect(screen.queryByText('Sos MR. WHITE')).toBeNull();
    fireEvent.pointerDown(screen.getByRole('button', { name: 'Tocá y mantené para ver tu carta' }));
    expect(screen.getByText('Sos MR. WHITE')).toBeTruthy();
    expect(screen.getByText('No tenés palabra. Escuchá a los demás y disimulá.')).toBeTruthy();
  });

  it('renders the Bufón card with the citizens word and label', () => {
    render(
      <CardScreen
        view={makeCardView({ role: 'bufon', word: 'Pizza' })}
        onReady={() => undefined}
      />,
    );
    fireEvent.pointerDown(screen.getByRole('button', { name: 'Tocá y mantené para ver tu carta' }));
    expect(screen.getByText('Sos el BUFÓN')).toBeTruthy();
    expect(screen.getByText('Tenés la palabra, pero ganás si te votan para afuera.')).toBeTruthy();
    expect(screen.getByText('Pizza')).toBeTruthy();
  });

  it('renders Dos palabras for citizens (both words) and the impostor (one word)', () => {
    render(
      <CardScreen
        view={makeCardView({
          mode: 'dosPalabras',
          role: 'citizen',
          word: 'Pizza',
          secondWord: 'Empanada',
        })}
        onReady={() => undefined}
      />,
    );
    let hold = screen.getByRole('button', { name: 'Tocá y mantené para ver tu carta' });
    fireEvent.pointerDown(hold);
    expect(screen.getByText('Pizza')).toBeTruthy();
    expect(screen.getByText('Empanada')).toBeTruthy();
    expect(screen.getByText('Tu pista tiene que servir para las dos palabras.')).toBeTruthy();
    cleanup();

    render(
      <CardScreen
        view={makeCardView({
          mode: 'dosPalabras',
          role: 'impostor',
          showsImpostorLabel: true,
          word: 'Pizza',
        })}
        onReady={() => undefined}
      />,
    );
    hold = screen.getByRole('button', { name: 'Tocá y mantené para ver tu carta' });
    fireEvent.pointerDown(hold);
    expect(screen.getByText('IMPOSTOR')).toBeTruthy();
    expect(screen.getByText('Pizza')).toBeTruthy();
    expect(screen.queryByText('Empanada')).toBeNull();
    expect(
      screen.getByText('Te falta una. Tu pista tiene que servir también para la que no ves.'),
    ).toBeTruthy();
  });

  it('shows the public Camaleón grid before reveal and highlights the secret only for citizens', () => {
    render(
      <CardScreen
        view={makeCardView({
          mode: 'camaleon',
          role: 'citizen',
          word: 'Pizza',
          grid: GRID,
        })}
        onReady={() => undefined}
      />,
    );
    expect(screen.getByText('ESTAS SON LAS 16 PALABRAS')).toBeTruthy();
    expect(screen.getByText('Comida')).toBeTruthy();
    expect(screen.getByText('Torta')).toBeTruthy();
    expect(document.querySelectorAll('.word-cell.secret')).toHaveLength(0);
    fireEvent.pointerDown(screen.getByRole('button', { name: 'Tocá y mantené para ver tu carta' }));
    const secretCells = document.querySelectorAll('.word-cell.secret');
    expect(secretCells.length).toBeGreaterThan(0);
    expect(secretCells[0]?.textContent).toBe('Pizza');
    cleanup();

    render(
      <CardScreen
        view={makeCardView({
          mode: 'camaleon',
          role: 'impostor',
          showsImpostorLabel: true,
          grid: GRID,
        })}
        onReady={() => undefined}
      />,
    );
    fireEvent.pointerDown(screen.getByRole('button', { name: 'Tocá y mantené para ver tu carta' }));
    expect(screen.getByText('Sos el CAMALEÓN')).toBeTruthy();
    expect(screen.getByText('Una de estas es la secreta. Disimulá.')).toBeTruthy();
    expect(document.querySelectorAll('.word-cell.secret')).toHaveLength(0);
    cleanup();

    render(
      <CardScreen
        view={makeCardView({
          mode: 'camaleon',
          role: 'mrWhite',
          showsImpostorLabel: true,
          grid: GRID,
        })}
        onReady={() => undefined}
      />,
    );
    fireEvent.pointerDown(screen.getByRole('button', { name: 'Tocá y mantené para ver tu carta' }));
    expect(screen.getByText('Sos MR. WHITE')).toBeTruthy();
    expect(screen.getByText('No tenés palabra. Escuchá a los demás y disimulá.')).toBeTruthy();
    expect(document.querySelectorAll('.word-cell.secret')).toHaveLength(0);
  });
});

describe('Camaleón grid, last chance and Contrarreloj (S47/S49)', () => {
  it('shows the read-only Camaleón grid on the vote screen', () => {
    render(
      <VoteScreen
        view={makeVoteView({ mode: 'camaleon', grid: GRID })}
        onVote={() => undefined}
        onCloseVote={() => undefined}
      />,
    );
    expect(screen.getByText('Torta')).toBeTruthy();
    expect(document.querySelectorAll('.word-cell.secret')).toHaveLength(0);
  });

  it('shows the countdown from voteDeadline, highlights the last 10s and locks actions when expired', () => {
    vi.useFakeTimers();
    vi.setSystemTime(new Date('2030-01-01T00:00:00Z'));

    const onVote = vi.fn();
    const onCloseVote = vi.fn();
    render(
      <VoteScreen
        view={makeVoteView({ isHost: true, voteDeadline: Date.now() + 65_000 })}
        onVote={onVote}
        onCloseVote={onCloseVote}
      />,
    );
    const timer = screen.getByRole('timer');
    expect(timer.textContent).toBe('1:05');
    expect(timer.className).not.toContain('last-ten');
    act(() => {
      vi.advanceTimersByTime(2000);
    });
    expect(timer.textContent).toBe('1:03');
    cleanup();

    render(
      <VoteScreen
        view={makeVoteView({ voteDeadline: Date.now() + 9_000 })}
        onVote={() => undefined}
        onCloseVote={() => undefined}
      />,
    );
    const lastTen = screen.getByRole('timer');
    expect(lastTen.textContent).toBe('0:09');
    expect(lastTen.className).toContain('last-ten');
    cleanup();

    render(
      <VoteScreen
        view={makeVoteView({ isHost: true, voteDeadline: Date.now() - 1000 })}
        onVote={onVote}
        onCloseVote={onCloseVote}
      />,
    );
    expect(screen.getByRole('timer').textContent).toBe('0:00');
    expect(screen.getByText(/Se acabó el tiempo/)).toBeTruthy();
    const target = screen.getByRole('button', { name: 'Votar a Beto' }) as HTMLButtonElement;
    expect(target.disabled).toBe(true);
    const close = screen.getByRole('button', { name: 'Cerrar votación' }) as HTMLButtonElement;
    expect(close.disabled).toBe(true);
    fireEvent.click(target);
    expect(onVote).not.toHaveBeenCalled();
    expect(onCloseVote).not.toHaveBeenCalled();
  });

  it('shows the Dos palabras hint while giving a clue', () => {
    render(
      <CluesScreen
        view={makeCluesView({ mode: 'dosPalabras', speakerId: 'p1' })}
        onClue={() => undefined}
        onSkip={() => undefined}
      />,
    );
    expect(screen.getByText('Tu pista tiene que servir para las dos palabras.')).toBeTruthy();
  });

  it('lets the caught Camaleón player tap a grid word instead of typing', () => {
    const onGuess = vi.fn();
    render(
      <LastChanceScreen
        view={makeLastChanceView({ mode: 'camaleon', role: 'impostor', grid: GRID })}
        onGuess={onGuess}
      />,
    );
    expect(screen.getByText('¿Cuál era la palabra secreta?')).toBeTruthy();
    expect(screen.queryByLabelText('Tu palabra')).toBeNull();
    expect(screen.queryByRole('button', { name: 'Adivinar' })).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Torta' }));
    expect(onGuess).toHaveBeenCalledWith('Torta');
  });

  it('shows the Dos palabras and Mr. White prompts with typed guesses', () => {
    const onGuess = vi.fn();
    render(
      <LastChanceScreen
        view={makeLastChanceView({ mode: 'dosPalabras', role: 'impostor' })}
        onGuess={onGuess}
      />,
    );
    expect(screen.getByText('¿Adivinó la palabra que le faltaba?')).toBeTruthy();
    fireEvent.change(screen.getByLabelText('Tu palabra'), { target: { value: 'Empanada' } });
    fireEvent.click(screen.getByRole('button', { name: 'Adivinar' }));
    expect(onGuess).toHaveBeenCalledWith('Empanada');
    cleanup();

    render(
      <LastChanceScreen
        view={makeLastChanceView({ mode: 'dosPalabras', role: 'mrWhite' })}
        onGuess={() => undefined}
      />,
    );
    expect(screen.getByText('¿Adivinó alguna de las dos palabras?')).toBeTruthy();
    cleanup();

    render(
      <LastChanceScreen
        view={makeLastChanceView({ mode: 'classic', role: 'mrWhite' })}
        onGuess={() => undefined}
      />,
    );
    expect(screen.getByText('¿Adivinó la palabra?')).toBeTruthy();
    expect(screen.getByLabelText('Tu palabra')).toBeTruthy();
  });

  it('updates the public grid and deadline from vote broadcasts', () => {
    let state = createInitialState();
    state = roomReducer(state, {
      type: 'joined',
      code: 'ABC234',
      playerId: 'p1',
      token: 't',
      you: { id: 'p1', name: 'Ana' },
      hostId: 'p1',
      started: true,
    });
    state = roomReducer(state, {
      type: 'phase',
      phase: 'vote',
      round: 1,
      totalRounds: 5,
      order: ['p1', 'p2'],
      votedIds: [],
      voteDeadline: 123456,
      grid: GRID,
      category: 'Comida',
    });
    let view = selectRoomView(state);
    expect(view.phase.voteDeadline).toBe(123456);
    expect(view.phase.grid).toEqual(GRID);
    expect(view.phase.category).toBe('Comida');

    const vote: VoteBroadcastMessage = {
      type: 'vote',
      round: 1,
      voterId: 'p2',
      votedIds: ['p2'],
      total: 2,
      voteDeadline: 123900,
      grid: GRID,
    };
    state = roomReducer(state, vote);
    view = selectRoomView(state);
    expect(view.phase.voteDeadline).toBe(123900);
    expect(view.votes.votedCount).toBe(1);
  });
});

describe('Result and elimination variants (S46-S49)', () => {
  it('shows Bufón and Mr. White wins with role labels from the roles map', () => {
    render(
      <ResultScreen
        view={makeResultView({
          bufonWon: true,
          roles: { p1: 'bufon', p2: 'citizen', p3: 'citizen', p4: 'citizen' },
        })}
        onNextRound={() => undefined}
      />,
    );
    expect(screen.getByText('¡ERA EL BUFÓN!')).toBeTruthy();
    expect(screen.getByText('BUFÓN')).toBeTruthy();
    expect(screen.getByText('+3')).toBeTruthy();
    cleanup();

    render(
      <ResultScreen
        view={makeResultView({
          mrWhiteWon: true,
          roles: { p1: 'mrWhite', p2: 'impostor', p3: 'citizen', p4: 'citizen' },
        })}
        onNextRound={() => undefined}
      />,
    );
    expect(screen.getByText('¡MR. WHITE LA ADIVINÓ!')).toBeTruthy();
    expect(screen.getByText('MR. WHITE')).toBeTruthy();
    expect(screen.getByText('IMPOSTOR')).toBeTruthy();
    expect(screen.getByText('+2')).toBeTruthy();
  });

  it('shows the timeout headline, word and roles', () => {
    render(
      <ResultScreen
        view={makeResultView({
          timedOut: true,
          roles: { p1: 'impostor', p2: 'citizen', p3: 'citizen', p4: 'citizen' },
        })}
        onNextRound={() => undefined}
      />,
    );
    expect(screen.getByText('¡SE ACABÓ EL TIEMPO!')).toBeTruthy();
    expect(screen.getByText('Pizza')).toBeTruthy();
    expect(screen.getByText('IMPOSTOR')).toBeTruthy();
  });

  it('shows both Dos palabras words and the Camaleón highlighted grid', () => {
    render(
      <ResultScreen
        view={makeResultView({ mode: 'dosPalabras', word: 'Pizza', secondWord: 'Empanada' })}
        onNextRound={() => undefined}
      />,
    );
    expect(screen.getByText('LAS PALABRAS ERAN')).toBeTruthy();
    expect(screen.getByText('Pizza')).toBeTruthy();
    expect(screen.getByText('Empanada')).toBeTruthy();
    cleanup();

    render(
      <ResultScreen
        view={makeResultView({ mode: 'camaleon', word: 'Pizza', grid: GRID })}
        onNextRound={() => undefined}
      />,
    );
    expect(screen.getByText('Torta')).toBeTruthy();
    const secretCells = document.querySelectorAll('.word-cell.secret');
    expect(secretCells.length).toBeGreaterThan(0);
    expect(secretCells[0]?.textContent).toBe('Pizza');
  });

  it('reveals Mr. White and Bufón roles on elimination', () => {
    render(
      <EliminationScreen
        view={makeEliminationView({ role: 'mrWhite' })}
        onContinue={() => undefined}
      />,
    );
    expect(screen.getByText('¡ERA MR. WHITE!')).toBeTruthy();
    cleanup();

    render(
      <EliminationScreen
        view={makeEliminationView({ role: 'bufon' })}
        onContinue={() => undefined}
      />,
    );
    expect(screen.getByText('¡ERA EL BUFÓN!')).toBeTruthy();
    cleanup();

    render(
      <EliminationScreen
        view={makeEliminationView({ role: 'impostor' })}
        onContinue={() => undefined}
      />,
    );
    expect(within(screen.getByText('¡ERA IMPOSTOR!').closest('.elimination-reveal') as HTMLElement).getByText('Ana')).toBeTruthy();
  });
});
