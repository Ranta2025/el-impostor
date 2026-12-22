import { act, cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type {
  CardMessage,
  DrawStroke,
  LobbyMessage,
  ResultMessage,
  RoomSettings,
  ServerMessage,
  VoteBroadcastMessage,
} from '../../shared/protocol';
import App from '../src/App';
import { saveSession } from '../src/session';
import { FakeSocket } from './fakeSocket';
import { AnswerScreen } from '../src/screens/AnswerScreen';
import { CardScreen } from '../src/screens/CardScreen';
import { DrawScreen } from '../src/screens/DrawScreen';
import { DrawingCanvas } from '../src/components/DrawingCanvas';
import { FinalScreen } from '../src/screens/FinalScreen';
import { LastChanceScreen } from '../src/screens/LastChanceScreen';
import { EliminationScreen } from '../src/screens/EliminationScreen';
import { LobbyScreen } from '../src/screens/LobbyScreen';
import { MaestroScreen } from '../src/screens/MaestroScreen';
import { QuestionRevealScreen } from '../src/screens/QuestionRevealScreen';
import { QuestioningScreen } from '../src/screens/QuestioningScreen';
import { ResultScreen } from '../src/screens/ResultScreen';
import { VoteScreen } from '../src/screens/VoteScreen';
import {
  createInitialState,
  errorMessageEs,
  roomReducer,
  selectRoomView,
  type RoomView,
} from '../src/state/roomState';
import {
  makeCardView,
  makeEliminationView,
  makeFinalView,
  makeLastChanceView,
  makeLobbyView,
} from './viewFixtures';

const PLAYERS = [
  { id: 'p1', name: 'Ana', connected: true },
  { id: 'p2', name: 'Beto', connected: true },
  { id: 'p3', name: 'Carla', connected: true },
  { id: 'p4', name: 'Dani', connected: true },
  { id: 'p5', name: 'Eva', connected: true },
];

const BASE_SETTINGS: RoomSettings = {
  mode: 'classic',
  categories: ['comida'],
  impostors: 1,
  hint: true,
  rounds: 5,
};

const CATEGORIES = [
  { id: 'comida', name: 'Comida', wordCount: 20 },
  { id: 'cine', name: 'Cine', wordCount: 15 },
  { id: 'futbol', name: 'Fútbol', wordCount: 18 },
];

function jsonResponse(body: unknown, status = 200): Response {
  return {
    ok: status >= 200 && status < 300,
    status,
    json: async () => body,
  } as unknown as Response;
}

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

function nameOf(id: string): string {
  return PLAYERS.find((player) => player.id === id)?.name ?? id;
}

function baseActions(options: {
  meId?: string;
  hostId?: string;
  players?: typeof PLAYERS;
  settings?: Partial<RoomSettings>;
} = {}): ServerMessage[] {
  const meId = options.meId ?? 'p1';
  const hostId = options.hostId ?? 'p1';
  const players = options.players ?? PLAYERS.slice(0, 4);
  return [
    {
      type: 'joined',
      code: 'ABC234',
      playerId: meId,
      token: `tok-${meId}`,
      you: { id: meId, name: nameOf(meId) },
      hostId,
      started: false,
    },
    {
      type: 'lobby',
      code: 'ABC234',
      hostId,
      started: false,
      players,
      settings: { ...BASE_SETTINGS, ...options.settings },
    },
  ];
}

function viewFrom(actions: ServerMessage[]): RoomView {
  let state = createInitialState();
  for (const action of actions) state = roomReducer(state, action);
  return selectRoomView(state);
}

function card(overrides: Partial<CardMessage> = {}): CardMessage {
  return {
    type: 'card',
    round: 1,
    mode: 'classic',
    role: 'citizen',
    showsImpostorLabel: false,
    category: 'Comida',
    categoryId: 'comida',
    word: 'Pizza',
    ...overrides,
  };
}

function result(overrides: Partial<ResultMessage> = {}): ResultMessage {
  return {
    type: 'result',
    round: 1,
    totalRounds: 5,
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
    finalRound: false,
    ...overrides,
  };
}

function cardView(meId: string, message: CardMessage, extra: ServerMessage[] = []): RoomView {
  return viewFrom([
    ...baseActions({ meId, settings: { mode: message.mode } }),
    message,
    {
      type: 'phase',
      phase: 'ready',
      round: message.round,
      totalRounds: 5,
      order: ['p1', 'p2', 'p3', 'p4'],
      readyIds: [],
    },
    ...extra,
  ]);
}

describe('Lobby rules for Preguntas, Infiltrado and Dibujo (S50-S52)', () => {
  it('Preguntas: hides categories, sends [], dims the hint and keeps roles and Contrarreloj', async () => {
    const onSettings = vi.fn();
    render(
      <LobbyScreen
        view={makeLobbyView({
          playerCount: 5,
          settings: { categories: ['comida'] },
        })}
        onSettings={onSettings}
        onStart={() => undefined}
      />,
    );
    await screen.findByRole('checkbox', { name: /Comida/ });
    fireEvent.click(screen.getByRole('radio', { name: 'Preguntas' }));
    expect(onSettings).toHaveBeenLastCalledWith(
      expect.objectContaining({
        mode: 'preguntas',
        categories: [],
        mrWhite: false,
        bufon: false,
        contrarreloj: false,
      }),
    );
    expect(screen.queryAllByRole('checkbox')).toHaveLength(0);
    expect(screen.getByText('No aplica en Preguntas')).toBeTruthy();
    const hint = screen.getByRole('switch', { name: 'Pista al impostor' }) as HTMLInputElement;
    expect(hint.disabled).toBe(true);
    const mrWhite = screen.getByRole('switch', { name: 'Mr. White' }) as HTMLInputElement;
    expect(mrWhite.disabled).toBe(false);
    const contrarreloj = screen.getByRole('switch', { name: 'Contrarreloj' }) as HTMLInputElement;
    expect(contrarreloj.disabled).toBe(false);
    fireEvent.click(contrarreloj);
    expect(onSettings).toHaveBeenLastCalledWith(
      expect.objectContaining({ mode: 'preguntas', contrarreloj: true }),
    );

    fireEvent.click(screen.getByRole('radio', { name: 'Clásico' }));
    expect(onSettings).toHaveBeenLastCalledWith(
      expect.objectContaining({
        mode: 'classic',
        categories: ['comida'],
      }),
    );
  });

  it('Infiltrado: needs 4 players and disables impostors, hint, roles and Contrarreloj', async () => {
    const onSettings = vi.fn();
    render(
      <LobbyScreen
        view={makeLobbyView({ playerCount: 3, settings: { mode: 'classic' } })}
        onSettings={onSettings}
        onStart={() => undefined}
      />,
    );
    await screen.findByRole('checkbox', { name: /Comida/ });
    fireEvent.click(screen.getByRole('radio', { name: 'Infiltrado' }));
    expect(onSettings).toHaveBeenLastCalledWith(
      expect.objectContaining({ mode: 'infiltrado', categories: ['comida', 'cine'] }),
    );
    expect(screen.getAllByText('No aplica en Infiltrado').length).toBeGreaterThanOrEqual(5);
    for (const name of ['Pista al impostor', 'Mr. White', 'Bufón', 'Contrarreloj']) {
      expect((screen.getByRole('switch', { name }) as HTMLInputElement).disabled).toBe(true);
    }
    expect(
      (screen.getByRole('button', { name: 'Menos impostores' }) as HTMLButtonElement).disabled,
    ).toBe(true);
    expect(
      (screen.getByRole('button', { name: 'Más impostores' }) as HTMLButtonElement).disabled,
    ).toBe(true);
    expect(screen.getByText('Infiltrado necesita al menos 4 jugadores')).toBeTruthy();
    expect((screen.getByRole('button', { name: 'Empezar' }) as HTMLButtonElement).disabled).toBe(true);
    cleanup();

    const onStart = vi.fn();
    render(
      <LobbyScreen
        view={makeLobbyView({
          playerCount: 4,
          settings: { mode: 'infiltrado', mrWhite: true, bufon: true },
        })}
        onSettings={() => undefined}
        onStart={onStart}
      />,
    );
    const start = screen.getByRole('button', { name: 'Empezar' }) as HTMLButtonElement;
    expect(start.disabled).toBe(false);
    fireEvent.click(start);
    expect(onStart).toHaveBeenCalledTimes(1);
  });

  it('Dibujo: needs 4 players and keeps classic controls', async () => {
    const onSettings = vi.fn();
    render(
      <LobbyScreen
        view={makeLobbyView({ playerCount: 3, settings: { mode: 'classic' } })}
        onSettings={onSettings}
        onStart={() => undefined}
      />,
    );
    await screen.findByRole('checkbox', { name: /Comida/ });
    fireEvent.click(screen.getByRole('radio', { name: 'Dibujo' }));
    expect(onSettings).toHaveBeenLastCalledWith(
      expect.objectContaining({ mode: 'dibujo', categories: ['comida', 'cine'] }),
    );
    expect((screen.getByRole('button', { name: 'Empezar' }) as HTMLButtonElement).disabled).toBe(true);
    expect(screen.getByText('Dibujo necesita al menos 4 jugadores')).toBeTruthy();
    expect((screen.getByRole('switch', { name: 'Pista al impostor' }) as HTMLInputElement).disabled).toBe(false);
    expect((screen.getByRole('switch', { name: 'Contrarreloj' }) as HTMLInputElement).disabled).toBe(false);
    cleanup();

    render(
      <LobbyScreen
        view={makeLobbyView({ playerCount: 4, settings: { mode: 'dibujo' } })}
        onSettings={() => undefined}
        onStart={() => undefined}
      />,
    );
    expect((screen.getByRole('button', { name: 'Empezar' }) as HTMLButtonElement).disabled).toBe(false);
  });
});

describe('New phase screens (S50-S52)', () => {
  it('Maestro: public announcement, host Repartir cartas and waiting for guests', () => {
    const onDealCards = vi.fn();
    const view = viewFrom([
      ...baseActions({ settings: { mode: 'infiltrado' } }),
      {
        type: 'phase',
        phase: 'maestro',
        round: 1,
        totalRounds: 5,
        order: ['p1', 'p2', 'p3', 'p4'],
        maestroId: 'p2',
      },
    ]);
    render(<MaestroScreen view={view} onDealCards={onDealCards} />);
    expect(screen.getByText('ESTE ES EL MAESTRO')).toBeTruthy();
    expect(screen.getByText('Beto es el MAESTRO')).toBeTruthy();
    expect(
      screen.getByText('El Maestro sabe la palabra y solo responde Sí, No o No sé.'),
    ).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Repartir cartas' }));
    expect(onDealCards).toHaveBeenCalledTimes(1);
    cleanup();

    const guestView = viewFrom([
      ...baseActions({ meId: 'p2', hostId: 'p1', settings: { mode: 'infiltrado' } }),
      {
        type: 'phase',
        phase: 'maestro',
        round: 1,
        totalRounds: 5,
        order: ['p1', 'p2', 'p3', 'p4'],
        maestroId: 'p2',
      },
    ]);
    render(<MaestroScreen view={guestView} onDealCards={onDealCards} />);
    expect(screen.queryByRole('button', { name: 'Repartir cartas' })).toBeNull();
    expect(screen.getByText(/Esperando que el anfitrión/)).toBeTruthy();
  });

  it('Answer: shows the speaker, subtitle, next name, order and host-only Siguiente', () => {
    const onNextAnswer = vi.fn();
    const view = viewFrom([
      ...baseActions({ settings: { mode: 'preguntas', categories: [] } }),
      card({
        mode: 'preguntas',
        role: 'impostor',
        word: undefined,
        category: undefined,
        categoryId: undefined,
        question: '¿Qué comida pedirías hoy?',
      }),
      {
        type: 'phase',
        phase: 'answer',
        round: 1,
        totalRounds: 5,
        order: ['p1', 'p2', 'p3', 'p4'],
        speakerId: 'p2',
      },
    ]);
    render(<AnswerScreen view={view} onNextAnswer={onNextAnswer} />);
    expect(screen.getByText('AHORA RESPONDE')).toBeTruthy();
    expect(screen.getByRole('heading', { name: 'Beto' })).toBeTruthy();
    expect(screen.getByText('Respondé en voz alta, corto.')).toBeTruthy();
    expect(screen.getByText('Siguiente: Carla')).toBeTruthy();
    const current = screen.getByText('Turno actual').closest('li');
    expect(current?.getAttribute('aria-current')).toBe('true');
    expect(within(current as HTMLElement).getByLabelText('Turno actual: Beto')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Siguiente' }));
    expect(onNextAnswer).toHaveBeenCalledTimes(1);
    cleanup();

    const guestView = viewFrom([
      ...baseActions({
        meId: 'p2',
        hostId: 'p1',
        settings: { mode: 'preguntas', categories: [] },
      }),
      card({
        mode: 'preguntas',
        role: 'impostor',
        word: undefined,
        category: undefined,
        categoryId: undefined,
        question: '¿Qué comida pedirías hoy?',
      }),
      {
        type: 'phase',
        phase: 'answer',
        round: 1,
        totalRounds: 5,
        order: ['p1', 'p2', 'p3', 'p4'],
        speakerId: 'p2',
      },
    ]);
    render(<AnswerScreen view={guestView} onNextAnswer={onNextAnswer} />);
    expect(screen.queryByRole('button', { name: 'Siguiente' })).toBeNull();
    expect(screen.getByText(/Esperando que el anfitrión/)).toBeTruthy();
  });

  it('Question reveal: shows LA PREGUNTA ERA, the citizens question and host Ir a votar', () => {
    const onNextAnswer = vi.fn();
    const view = viewFrom([
      ...baseActions({ settings: { mode: 'preguntas', categories: [] } }),
      card({ mode: 'preguntas', role: 'citizen', word: undefined }),
      {
        type: 'phase',
        phase: 'questionReveal',
        round: 1,
        totalRounds: 5,
        order: ['p1', 'p2', 'p3', 'p4'],
        citizenQuestion: '¿Cuántas horas dormís por noche?',
      },
    ]);
    render(<QuestionRevealScreen view={view} onNextAnswer={onNextAnswer} />);
    expect(screen.getByText('LA PREGUNTA ERA')).toBeTruthy();
    expect(screen.getByText('¿Cuántas horas dormís por noche?')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Ir a votar' }));
    expect(onNextAnswer).toHaveBeenCalledTimes(1);
    cleanup();

    const guestView = viewFrom([
      ...baseActions({
        meId: 'p2',
        hostId: 'p1',
        settings: { mode: 'preguntas', categories: [] },
      }),
      card({ mode: 'preguntas', role: 'citizen', word: undefined }),
      {
        type: 'phase',
        phase: 'questionReveal',
        round: 1,
        totalRounds: 5,
        order: ['p1', 'p2', 'p3', 'p4'],
        citizenQuestion: '¿Cuántas horas dormís por noche?',
      },
    ]);
    render(<QuestionRevealScreen view={guestView} onNextAnswer={onNextAnswer} />);
    expect(screen.queryByRole('button', { name: 'Ir a votar' })).toBeNull();
    expect(screen.getByText(/Esperando que el anfitrión/)).toBeTruthy();
  });

  it('Questioning: shows category, 4:00 countdown, rules, host button and waits at 0', () => {
    vi.useFakeTimers();
    vi.setSystemTime(new Date('2030-01-01T00:00:00Z'));
    const now = Date.now();
    const view = viewFrom([
      ...baseActions({ settings: { mode: 'infiltrado' } }),
      {
        type: 'phase',
        phase: 'questioning',
        round: 1,
        totalRounds: 5,
        order: ['p1', 'p2', 'p3', 'p4'],
        category: 'Comida',
        questionDeadline: now + 240_000,
      },
    ]);
    const onGuessed = vi.fn();
    render(<QuestioningScreen view={view} onGuessed={onGuessed} />);
    expect(screen.getByText('Comida')).toBeTruthy();
    const timer = screen.getByRole('timer', { name: 'Tiempo restante' });
    expect(timer.textContent).toBe('4:00');
    expect(timer.className).not.toContain('last-ten');
    expect(screen.getByText('Preguntale al Maestro cosas de sí o no.')).toBeTruthy();
    const button = screen.getByRole('button', { name: '¡La adivinaron!' }) as HTMLButtonElement;
    expect(button.disabled).toBe(false);
    act(() => {
      vi.advanceTimersByTime(231_000);
    });
    expect(timer.textContent).toBe('0:09');
    expect(timer.className).toContain('last-ten');
    act(() => {
      vi.advanceTimersByTime(10_000);
    });
    expect(timer.textContent).toBe('0:00');
    expect(button.disabled).toBe(true);
    expect(screen.getByText(/Esperando el resultado/)).toBeTruthy();
    fireEvent.click(button);
    expect(onGuessed).not.toHaveBeenCalled();
    cleanup();

    const early = viewFrom([
      ...baseActions({ meId: 'p2', hostId: 'p1', settings: { mode: 'infiltrado' } }),
      {
        type: 'phase',
        phase: 'questioning',
        round: 1,
        totalRounds: 5,
        order: ['p1', 'p2', 'p3', 'p4'],
        category: 'Comida',
        questionDeadline: now + 240_000,
      },
    ]);
    render(<QuestioningScreen view={early} onGuessed={onGuessed} />);
    expect(screen.queryByRole('button', { name: '¡La adivinaron!' })).toBeNull();
    expect(screen.getByText(/Esperando que el anfitrión/)).toBeTruthy();
  });
});

describe('Preguntas and Infiltrado cards (S50-S51)', () => {
  it('Preguntas cards show the question without any impostor label', () => {
    const citizen = cardView(
      'p1',
      card({
        mode: 'preguntas',
        role: 'citizen',
        word: undefined,
        category: undefined,
        categoryId: undefined,
        question: '¿Cuántas horas dormís por noche?',
      }),
    );
    render(<CardScreen view={citizen} onReady={() => undefined} />);
    const hold = screen.getByRole('button', { name: 'Tocá y mantené para ver tu carta' });
    fireEvent.pointerDown(hold);
    expect(screen.getByText('TU PREGUNTA')).toBeTruthy();
    expect(screen.getByText('¿Cuántas horas dormís por noche?')).toBeTruthy();
    expect(screen.queryByText('IMPOSTOR')).toBeNull();
    expect(screen.queryByText(/Sos el/)).toBeNull();
    cleanup();

    const impostor = cardView(
      'p2',
      card({
        mode: 'preguntas',
        role: 'impostor',
        showsImpostorLabel: false,
        word: undefined,
        category: undefined,
        categoryId: undefined,
        question: '¿Cuántas horas usás el celular por día?',
      }),
    );
    render(<CardScreen view={impostor} onReady={() => undefined} />);
    fireEvent.pointerDown(screen.getByRole('button', { name: 'Tocá y mantené para ver tu carta' }));
    expect(screen.getByText('TU PREGUNTA')).toBeTruthy();
    expect(screen.getByText('¿Cuántas horas usás el celular por día?')).toBeTruthy();
    expect(screen.queryByText('IMPOSTOR')).toBeNull();
    expect(screen.queryByText(/Sos el/)).toBeNull();
    cleanup();

    const mrWhite = cardView(
      'p3',
      card({
        mode: 'preguntas',
        role: 'mrWhite',
        word: undefined,
        category: undefined,
        categoryId: undefined,
        hint: undefined,
      }),
    );
    render(<CardScreen view={mrWhite} onReady={() => undefined} />);
    fireEvent.pointerDown(screen.getByRole('button', { name: 'Tocá y mantené para ver tu carta' }));
    expect(screen.queryByText('TU PREGUNTA')).toBeNull();
    expect(screen.getByText('Sos MR. WHITE')).toBeTruthy();
    expect(screen.getByText('No tenés palabra. Escuchá a los demás y disimulá.')).toBeTruthy();
  });

  it('Infiltrado cards keep the word private to Maestro and Infiltrado', () => {
    const maestro = cardView(
      'p1',
      card({ mode: 'infiltrado', role: 'maestro', word: 'Pizza' }),
    );
    render(<CardScreen view={maestro} onReady={() => undefined} />);
    fireEvent.pointerDown(screen.getByRole('button', { name: 'Tocá y mantené para ver tu carta' }));
    expect(screen.getByText('Sos el MAESTRO')).toBeTruthy();
    expect(screen.getByText('Pizza')).toBeTruthy();
    cleanup();

    const infiltrado = cardView(
      'p2',
      card({ mode: 'infiltrado', role: 'infiltrado', word: 'Pizza' }),
    );
    render(<CardScreen view={infiltrado} onReady={() => undefined} />);
    fireEvent.pointerDown(screen.getByRole('button', { name: 'Tocá y mantené para ver tu carta' }));
    expect(screen.getByText('Sos el INFILTRADO')).toBeTruthy();
    expect(screen.getByText('Pizza')).toBeTruthy();
    expect(screen.getByText('Ayudá a adivinarla sin que se note.')).toBeTruthy();
    cleanup();

    const bystander = cardView(
      'p3',
      card({
        mode: 'infiltrado',
        role: 'bystander',
        word: undefined,
        hint: undefined,
      }),
    );
    render(<CardScreen view={bystander} onReady={() => undefined} />);
    fireEvent.pointerDown(screen.getByRole('button', { name: 'Tocá y mantené para ver tu carta' }));
    expect(screen.getByText('No sabés la palabra')).toBeTruthy();
    expect(screen.getByText('Preguntale al Maestro cosas de sí o no.')).toBeTruthy();
    expect(screen.queryByText('Pizza')).toBeNull();
    expect(screen.queryByText('Sos el INFILTRADO')).toBeNull();
  });

  it('Dibujo cards use the classic impostor and citizen cards', () => {
    const impostor = cardView(
      'p1',
      card({
        mode: 'dibujo',
        role: 'impostor',
        showsImpostorLabel: true,
        hint: 'Masa',
        word: undefined,
      }),
    );
    render(<CardScreen view={impostor} onReady={() => undefined} />);
    fireEvent.pointerDown(screen.getByRole('button', { name: 'Tocá y mantené para ver tu carta' }));
    expect(screen.getByText('IMPOSTOR')).toBeTruthy();
    expect(screen.getByText('Masa')).toBeTruthy();
    cleanup();

    const citizen = cardView(
      'p2',
      card({ mode: 'dibujo', role: 'citizen', word: 'Pizza' }),
    );
    render(<CardScreen view={citizen} onReady={() => undefined} />);
    fireEvent.pointerDown(screen.getByRole('button', { name: 'Tocá y mantené para ver tu carta' }));
    expect(screen.getByText('Pizza')).toBeTruthy();
    expect(screen.getByText(/Comida/i)).toBeTruthy();
  });
});

function drawView(options: {
  meId?: string;
  speakerId?: string;
  order?: string[];
  lap?: number;
  lapTotal?: number;
  strokes?: DrawStroke[];
  mode?: 'dibujo';
} = {}): RoomView {
  return viewFrom([
    ...baseActions({
      meId: options.meId ?? 'p1',
      settings: { mode: options.mode ?? 'dibujo' },
    }),
    card({ mode: options.mode ?? 'dibujo', role: 'citizen', word: 'Pizza' }),
    {
      type: 'phase',
      phase: 'draw',
      round: 1,
      totalRounds: 5,
      order: options.order ?? ['p1', 'p2', 'p3', 'p4'],
      speakerId: options.speakerId ?? 'p1',
      lap: options.lap ?? 1,
      lapTotal: options.lapTotal ?? 2,
      strokes: options.strokes ?? [],
    },
  ]);
}

describe('Dibujo canvas and votes (S52)', () => {
  it('draws normalized points, clears locally and sends the rounded stroke only as the speaker', () => {
    const onStroke = vi.fn();
    const existing: DrawStroke[] = [{ playerId: 'p2', points: [[0.5, 0.5]] }];
    const view = drawView({ meId: 'p1', speakerId: 'p1', strokes: existing });
    const { container } = render(<DrawScreen view={view} onStroke={onStroke} />);
    expect(screen.getByText('Vuelta 1 de 2')).toBeTruthy();
    expect(screen.getByText('Dibuja: Ana')).toBeTruthy();
    expect(container.querySelectorAll('.draw-stroke').length).toBe(1);

    const clear = screen.getByRole('button', { name: 'Borrar trazo' }) as HTMLButtonElement;
    const confirm = screen.getByRole('button', { name: 'Listo, sigue Beto' }) as HTMLButtonElement;
    expect(clear.disabled).toBe(true);
    expect(confirm.disabled).toBe(true);

    const canvas = screen.getByRole('img', { name: 'Lienzo de dibujo' });
    vi.spyOn(canvas, 'getBoundingClientRect').mockReturnValue({
      x: 0,
      y: 0,
      left: 0,
      top: 0,
      right: 300,
      bottom: 300,
      width: 300,
      height: 300,
      toJSON: () => ({}),
    } as DOMRect);
    fireEvent.pointerDown(canvas, { pointerId: 1, clientX: 100, clientY: 50 });
    fireEvent.pointerMove(canvas, { pointerId: 1, clientX: 150, clientY: 150 });
    fireEvent.pointerMove(canvas, { pointerId: 1, clientX: 300, clientY: 300 });
    fireEvent.pointerUp(canvas, { pointerId: 1, clientX: 300, clientY: 300 });
    expect(clear.disabled).toBe(false);
    expect(confirm.disabled).toBe(false);
    expect(container.querySelectorAll('.draw-stroke').length).toBe(2);

    fireEvent.click(clear);
    expect(clear.disabled).toBe(true);
    expect(confirm.disabled).toBe(true);
    expect(container.querySelectorAll('.draw-stroke').length).toBe(1);
    expect(onStroke).not.toHaveBeenCalled();

    fireEvent.pointerDown(canvas, { pointerId: 2, clientX: 0, clientY: 0 });
    fireEvent.pointerMove(canvas, { pointerId: 2, clientX: 100, clientY: 100 });
    fireEvent.pointerUp(canvas, { pointerId: 2, clientX: 100, clientY: 100 });
    fireEvent.click(confirm);
    expect(onStroke).toHaveBeenCalledWith([
      [0, 0],
      [0.3333, 0.3333],
    ]);
  });

  it('shows read-only canvas to non-drawers, ignores pointers and labels the last turn', () => {
    const onStroke = vi.fn();
    const view = drawView({ meId: 'p2', speakerId: 'p1', strokes: [] });
    render(<DrawScreen view={view} onStroke={onStroke} />);
    expect(screen.getByText('Dibuja: Ana')).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Borrar trazo' })).toBeNull();
    expect(screen.queryByRole('button', { name: /Listo, sigue|Ir a votar/ })).toBeNull();
    const canvas = screen.getByRole('img', { name: 'Lienzo de dibujo' });
    fireEvent.pointerDown(canvas, { pointerId: 1, clientX: 10, clientY: 10 });
    fireEvent.pointerMove(canvas, { pointerId: 1, clientX: 50, clientY: 50 });
    fireEvent.pointerUp(canvas, { pointerId: 1, clientX: 50, clientY: 50 });
    expect(onStroke).not.toHaveBeenCalled();
    cleanup();

    const endOfLap = drawView({ meId: 'p4', speakerId: 'p4', lap: 1, lapTotal: 2 });
    render(<DrawScreen view={endOfLap} onStroke={onStroke} />);
    expect(screen.getByRole('button', { name: 'Listo, sigue Ana' })).toBeTruthy();
    cleanup();

    const lastTurn = drawView({ meId: 'p4', speakerId: 'p4', lap: 2, lapTotal: 2 });
    render(<DrawScreen view={lastTurn} onStroke={onStroke} />);
    expect(screen.getByRole('button', { name: 'Ir a votar' })).toBeTruthy();
  });

  it('Infiltrado vote excludes the Maestro but lets the Maestro vote', () => {
    const voteView = viewFrom([
      ...baseActions({ settings: { mode: 'infiltrado' } }),
      card({ mode: 'infiltrado', role: 'bystander', word: undefined }),
      {
        type: 'phase',
        phase: 'maestro',
        round: 1,
        totalRounds: 5,
        order: ['p1', 'p2', 'p3', 'p4'],
        maestroId: 'p2',
      },
      {
        type: 'phase',
        phase: 'vote',
        round: 1,
        totalRounds: 5,
        order: ['p1', 'p2', 'p3', 'p4'],
        votedIds: [],
      },
    ]);
    render(<VoteScreen view={voteView} onVote={() => undefined} onCloseVote={() => undefined} />);
    expect(screen.getByRole('heading', { name: '¿Quién es el infiltrado?' })).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Votar a Beto' })).toBeNull();
    expect(screen.getByRole('button', { name: 'Votar a Carla' })).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Votar a Dani' })).toBeTruthy();
    cleanup();

    const maestroView = viewFrom([
      ...baseActions({ meId: 'p2', settings: { mode: 'infiltrado' } }),
      card({ mode: 'infiltrado', role: 'maestro', word: 'Pizza' }),
      {
        type: 'phase',
        phase: 'maestro',
        round: 1,
        totalRounds: 5,
        order: ['p1', 'p2', 'p3', 'p4'],
        maestroId: 'p2',
      },
      {
        type: 'phase',
        phase: 'vote',
        round: 1,
        totalRounds: 5,
        order: ['p1', 'p2', 'p3', 'p4'],
        votedIds: [],
      },
    ]);
    render(<VoteScreen view={maestroView} onVote={() => undefined} onCloseVote={() => undefined} />);
    expect(screen.getByRole('button', { name: 'Votar a Ana' })).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Votar a Carla' })).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Votar a Beto' })).toBeNull();
  });

  it('Dibujo vote shows the read-only drawing with the strokes from the server', () => {
    const strokes: DrawStroke[] = [
      { playerId: 'p2', points: [[0.1, 0.2], [0.4, 0.5]] },
      { playerId: 'p3', points: [[0.7, 0.8]] },
    ];
    const voteView = viewFrom([
      ...baseActions({ settings: { mode: 'dibujo' } }),
      card({ mode: 'dibujo', role: 'citizen', word: 'Pizza' }),
      {
        type: 'phase',
        phase: 'vote',
        round: 1,
        totalRounds: 5,
        order: ['p1', 'p2', 'p3', 'p4'],
        votedIds: [],
        strokes,
      },
    ]);
    const { container } = render(
      <VoteScreen view={voteView} onVote={() => undefined} onCloseVote={() => undefined} />,
    );
    expect(screen.getByRole('heading', { name: '¿Quién es el impostor?' })).toBeTruthy();
    expect(screen.getByRole('img', { name: 'Lienzo de dibujo' })).toBeTruthy();
    expect(container.querySelectorAll('.draw-stroke').length).toBe(2);
  });
});

describe('Result variants and elimination roles (S50-S52)', () => {
  it('Preguntas result shows LA PREGUNTA ERA and the citizens question', () => {
    const view = viewFrom([
      ...baseActions({ settings: { mode: 'preguntas', categories: [] } }),
      card({ mode: 'preguntas', role: 'citizen', word: undefined }),
      result({
        mode: 'preguntas',
        word: '¿Qué comida pedirías hoy?',
        citizenQuestion: '¿Qué comida pedirías hoy?',
        category: '',
      }),
    ]);
    render(<ResultScreen view={view} onNextRound={() => undefined} />);
    expect(screen.getByText('LA PREGUNTA ERA')).toBeTruthy();
    expect(screen.getByText('¿Qué comida pedirías hoy?')).toBeTruthy();
    expect(screen.queryByText('LA PALABRA ERA')).toBeNull();
    expect(screen.getByText('Marcador')).toBeTruthy();
  });

  it('Infiltrado results show caught, escaped and timeout headlines with the infiltrated name', () => {
    const roles = { p1: 'maestro', p2: 'infiltrado', p3: 'bystander', p4: 'bystander' } as const;
    const caught = viewFrom([
      ...baseActions({ settings: { mode: 'infiltrado' } }),
      card({ mode: 'infiltrado', role: 'bystander', word: undefined }),
      result({
        mode: 'infiltrado',
        outcome: 'caught',
        word: 'Pizza',
        category: 'Comida',
        accusedId: 'p2',
        accusedRole: 'infiltrado',
        eliminated: [{ id: 'p2', name: 'Beto', role: 'infiltrado' }],
        impostorIds: [],
        citizensWin: true,
        maestroId: 'p1',
        infiltradoId: 'p2',
        roles,
        gains: { p1: 1, p3: 1, p4: 1 },
        scores: { p1: 1, p2: 0, p3: 1, p4: 1 },
      }),
    ]);
    render(<ResultScreen view={caught} onNextRound={() => undefined} />);
    expect(screen.getByText('¡ATRAPARON AL INFILTRADO!')).toBeTruthy();
    expect(screen.getByText('El infiltrado era Beto')).toBeTruthy();
    expect(screen.getByText('Pizza')).toBeTruthy();
    expect(screen.getByText('Comida')).toBeTruthy();
    expect(screen.getAllByText('MAESTRO').length).toBeGreaterThan(0);
    expect(screen.getAllByText('INFILTRADO').length).toBeGreaterThan(0);
    cleanup();

    const escaped = viewFrom([
      ...baseActions({ settings: { mode: 'infiltrado' } }),
      card({ mode: 'infiltrado', role: 'bystander', word: undefined }),
      result({
        mode: 'infiltrado',
        outcome: 'escaped',
        word: 'Pizza',
        category: 'Comida',
        accusedId: 'p3',
        accusedRole: 'bystander',
        eliminated: [{ id: 'p3', name: 'Carla', role: 'bystander' }],
        impostorIds: [],
        citizensWin: false,
        maestroId: 'p1',
        infiltradoId: 'p2',
        roles,
        gains: { p2: 2 },
        scores: { p1: 0, p2: 2, p3: 0, p4: 0 },
      }),
    ]);
    render(<ResultScreen view={escaped} onNextRound={() => undefined} />);
    expect(screen.getByText('¡GANÓ EL INFILTRADO!')).toBeTruthy();
    expect(screen.getByText('El infiltrado era Beto')).toBeTruthy();
    cleanup();

    const timeout = viewFrom([
      ...baseActions({ settings: { mode: 'infiltrado' } }),
      card({ mode: 'infiltrado', role: 'bystander', word: undefined }),
      result({
        mode: 'infiltrado',
        outcome: 'timeout',
        timedOut: true,
        word: 'Pizza',
        category: 'Comida',
        accusedId: '',
        accusedRole: 'none',
        eliminated: [],
        impostorIds: [],
        citizensWin: false,
        maestroId: 'p1',
        infiltradoId: 'p2',
        roles,
        gains: {},
        scores: { p1: 0, p2: 0, p3: 0, p4: 0 },
      }),
    ]);
    render(<ResultScreen view={timeout} onNextRound={() => undefined} />);
    expect(screen.getByText('¡NADIE LA ADIVINÓ!')).toBeTruthy();
    expect(screen.getByText('El infiltrado era Beto')).toBeTruthy();
    expect(screen.getByText('Pizza')).toBeTruthy();
    expect(screen.queryByText(/Acusaron a/)).toBeNull();
  });

  it('Dibujo result shows the final drawing and the secret word', () => {
    const strokes: DrawStroke[] = [
      { playerId: 'p1', points: [[0.1, 0.1], [0.9, 0.9]] },
      { playerId: 'p2', points: [[0.2, 0.8]] },
    ];
    const view = viewFrom([
      ...baseActions({ settings: { mode: 'dibujo' } }),
      card({ mode: 'dibujo', role: 'citizen', word: 'Pizza' }),
      result({ mode: 'dibujo', word: 'Pizza', strokes }),
    ]);
    const { container } = render(<ResultScreen view={view} onNextRound={() => undefined} />);
    expect(screen.getByRole('img', { name: 'Lienzo de dibujo' })).toBeTruthy();
    expect(container.querySelectorAll('.draw-stroke').length).toBe(2);
    expect(screen.getByText('Pizza')).toBeTruthy();
    expect(screen.getByText('Comida')).toBeTruthy();
  });

  it('Elimination handles the new roles without crashing', () => {
    render(
      <EliminationScreen
        view={makeEliminationView({ role: 'infiltrado' })}
        onContinue={() => undefined}
      />,
    );
    expect(screen.getByText('¡ERA EL INFILTRADO!')).toBeTruthy();
    cleanup();

    render(
      <EliminationScreen
        view={makeEliminationView({ role: 'bystander' })}
        onContinue={() => undefined}
      />,
    );
    expect(screen.getByText('¡ERA INOCENTE!')).toBeTruthy();
    cleanup();

    render(
      <EliminationScreen
        view={makeEliminationView({ role: 'maestro' })}
        onContinue={() => undefined}
      />,
    );
    expect(screen.getByText('¡ERA EL MAESTRO!')).toBeTruthy();
  });
});

describe('Room state contract for batch 2 (S50-S52)', () => {
  it('keeps Maestro and question deadline across phases, then clears stale timer fields on vote', () => {
    const actions: ServerMessage[] = [
      ...baseActions({ settings: { mode: 'infiltrado' } }),
      {
        type: 'phase',
        phase: 'maestro',
        round: 1,
        totalRounds: 5,
        order: ['p1', 'p2', 'p3', 'p4'],
        maestroId: 'p2',
      },
      {
        type: 'phase',
        phase: 'ready',
        round: 1,
        totalRounds: 5,
        order: ['p1', 'p2', 'p3', 'p4'],
        readyIds: [],
      },
      {
        type: 'phase',
        phase: 'questioning',
        round: 1,
        totalRounds: 5,
        order: ['p1', 'p2', 'p3', 'p4'],
        category: 'Comida',
        questionDeadline: 999999,
      },
    ];
    let state = createInitialState();
    for (const action of actions) state = roomReducer(state, action);
    let view = selectRoomView(state);
    expect(view.phase.maestroId).toBe('p2');
    expect(view.phase.maestroName).toBe('Beto');
    expect(view.phase.questionDeadline).toBe(999999);
    expect(view.phase.category).toBe('Comida');

    state = roomReducer(state, {
      type: 'phase',
      phase: 'vote',
      round: 1,
      totalRounds: 5,
      order: ['p1', 'p2', 'p3', 'p4'],
      votedIds: [],
    });
    view = selectRoomView(state);
    expect(view.phase.questionDeadline).toBeNull();
    expect(view.phase.maestroId).toBe('p2');
  });

  it('stores Preguntas question and reveal, and resets citizen question on a new card', () => {
    let state = createInitialState();
    const actions: ServerMessage[] = [
      ...baseActions({ settings: { mode: 'preguntas', categories: [] } }),
      card({
        mode: 'preguntas',
        role: 'citizen',
        word: undefined,
        question: '¿Qué comida pedirías hoy?',
      }),
      {
        type: 'phase',
        phase: 'questionReveal',
        round: 1,
        totalRounds: 5,
        order: ['p1', 'p2', 'p3', 'p4'],
        citizenQuestion: '¿Qué comida pedirías hoy?',
      },
    ];
    for (const action of actions) state = roomReducer(state, action);
    let view = selectRoomView(state);
    expect(view.card?.question).toBe('¿Qué comida pedirías hoy?');
    expect(view.phase.citizenQuestion).toBe('¿Qué comida pedirías hoy?');

    state = roomReducer(state, {
      type: 'card',
      round: 2,
      mode: 'preguntas',
      role: 'citizen',
      showsImpostorLabel: false,
      question: '¿Qué comida odiabas de chico?',
    });
    view = selectRoomView(state);
    expect(view.card?.question).toBe('¿Qué comida odiabas de chico?');
    expect(view.phase.citizenQuestion).toBeNull();
  });

  it('stores Dibujo strokes across continuation, updates from vote broadcasts and resets on a new round', () => {
    const first: DrawStroke[] = [{ playerId: 'p1', points: [[0.1, 0.2]] }];
    const second: DrawStroke[] = [
      { playerId: 'p1', points: [[0.1, 0.2]] },
      { playerId: 'p2', points: [[0.3, 0.4], [0.5, 0.6]] },
    ];
    let state = createInitialState();
    const actions: ServerMessage[] = [
      ...baseActions({ settings: { mode: 'dibujo' } }),
      card({ mode: 'dibujo', role: 'citizen', word: 'Pizza' }),
      {
        type: 'phase',
        phase: 'draw',
        round: 1,
        totalRounds: 5,
        order: ['p1', 'p2', 'p3', 'p4'],
        speakerId: 'p1',
        lap: 1,
        lapTotal: 2,
        strokes: first,
      },
      {
        type: 'phase',
        phase: 'draw',
        round: 1,
        totalRounds: 5,
        order: ['p1', 'p2', 'p3', 'p4'],
        speakerId: 'p2',
        lap: 1,
        lapTotal: 2,
        strokes: second,
      },
    ];
    for (const action of actions) state = roomReducer(state, action);
    let view = selectRoomView(state);
    expect(view.phase.lap).toBe(1);
    expect(view.phase.lapTotal).toBe(2);
    expect(view.phase.strokes).toEqual(second);

    const vote: VoteBroadcastMessage = {
      type: 'vote',
      round: 1,
      voterId: 'p1',
      votedIds: ['p1'],
      total: 4,
      strokes: second,
    };
    state = roomReducer(state, vote);
    view = selectRoomView(state);
    expect(view.phase.strokes).toEqual(second);

    // Continuation keeps the same round and its strokes.
    state = roomReducer(state, {
      type: 'phase',
      phase: 'draw',
      round: 1,
      totalRounds: 5,
      order: ['p1', 'p2', 'p3', 'p4'],
      speakerId: 'p1',
      lap: 3,
      lapTotal: 3,
      strokes: second,
    });
    view = selectRoomView(state);
    expect(view.phase.strokes).toEqual(second);
    expect(view.phase.lap).toBe(3);
    expect(view.phase.lapTotal).toBe(3);

    state = roomReducer(state, result({ mode: 'dibujo', strokes: second }));
    view = selectRoomView(state);
    expect(view.result?.strokes).toEqual(second);
    expect(view.phase.strokes).toEqual(second);

    // A new round card resets the drawing.
    state = roomReducer(state, {
      type: 'card',
      round: 2,
      mode: 'dibujo',
      role: 'citizen',
      showsImpostorLabel: false,
      category: 'Comida',
      categoryId: 'comida',
      word: 'Empanada',
    });
    view = selectRoomView(state);
    expect(view.phase.strokes).toEqual([]);
    expect(view.phase.lap).toBeNull();
    expect(view.phase.lapTotal).toBeNull();
  });

  it('maps invalid_stroke to a Spanish message', () => {
    expect(errorMessageEs('invalid_stroke', '')).toBe('El trazo no es válido');
  });
});



describe('App routing for batch 2 phases (S50-S52)', () => {
  function roomFetch(): ReturnType<typeof vi.fn> {
    return vi.fn(async (input: RequestInfo | URL) => {
      const url = String(input);
      if (url.endsWith('/api/rooms/ABC234')) {
        return jsonResponse({ exists: true, players: 1, started: false });
      }
      if (url.endsWith('/api/categories')) return jsonResponse(CATEGORIES);
      return jsonResponse({ error: { code: 'not_found', message: 'No existe esa sala' } }, 404);
    });
  }

  function roomLobby(settings: RoomSettings): LobbyMessage {
    return {
      type: 'lobby',
      code: 'ABC234',
      hostId: 'p1',
      started: false,
      players: PLAYERS.slice(0, 4),
      settings,
    };
  }

  async function mountRoom(settings: Partial<RoomSettings>): Promise<{
    socket: FakeSocket;
    send: (message: ServerMessage) => void;
  }> {
    const sockets: FakeSocket[] = [];
    vi.stubGlobal('fetch', roomFetch());
    vi.stubGlobal(
      'WebSocket',
      class extends FakeSocket {
        constructor(url: string) {
          super(url);
          sockets.push(this);
        }
      },
    );
    saveSession({ code: 'ABC234', playerId: 'p1', token: 'tok1', name: 'Ana' });
    render(<App />);
    await waitFor(() => expect(sockets).toHaveLength(1));
    const socket = sockets[0]!;
    act(() => {
      socket.open();
      socket.message({
        type: 'joined',
        code: 'ABC234',
        playerId: 'p1',
        token: 'tok1',
        you: { id: 'p1', name: 'Ana' },
        hostId: 'p1',
        started: false,
      });
      socket.message(roomLobby({ ...BASE_SETTINGS, ...settings }));
    });
    return { socket, send: (message) => act(() => socket.message(message)) };
  }

  it('wires Preguntas answer, reveal and vote actions through the app', async () => {
    const { socket, send } = await mountRoom({ mode: 'preguntas', categories: [] });
    await waitFor(() => expect(screen.getByText('ABC234')).toBeTruthy());
    send(
      card({
        mode: 'preguntas',
        role: 'impostor',
        word: undefined,
        category: undefined,
        categoryId: undefined,
        question: '¿Qué comida pedirías hoy?',
      }),
    );
    send({
      type: 'phase',
      phase: 'ready',
      round: 1,
      totalRounds: 5,
      order: ['p1', 'p2', 'p3', 'p4'],
      readyIds: [],
    });
    const hold = await screen.findByRole('button', { name: 'Tocá y mantené para ver tu carta' });
    fireEvent.pointerDown(hold);
    expect(screen.getByText('TU PREGUNTA')).toBeTruthy();
    expect(screen.getByText('¿Qué comida pedirías hoy?')).toBeTruthy();
    expect(screen.queryByText('IMPOSTOR')).toBeNull();
    fireEvent.pointerUp(hold);
    fireEvent.click(screen.getByRole('button', { name: 'Listo' }));
    expect(socket.sentJson()).toContainEqual({ type: 'ready' });

    send({
      type: 'phase',
      phase: 'answer',
      round: 1,
      totalRounds: 5,
      order: ['p1', 'p2', 'p3', 'p4'],
      speakerId: 'p2',
    });
    await waitFor(() => expect(screen.getByText('AHORA RESPONDE')).toBeTruthy());
    fireEvent.click(screen.getByRole('button', { name: 'Siguiente' }));
    expect(socket.sentJson()).toContainEqual({ type: 'nextAnswer' });

    send({
      type: 'phase',
      phase: 'questionReveal',
      round: 1,
      totalRounds: 5,
      order: ['p1', 'p2', 'p3', 'p4'],
      citizenQuestion: '¿Cuántas horas dormís por noche?',
    });
    await waitFor(() => expect(screen.getByText('LA PREGUNTA ERA')).toBeTruthy());
    expect(screen.getByText('¿Cuántas horas dormís por noche?')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Ir a votar' }));
    expect(
      socket.sentJson().filter((message) => (message as { type: string }).type === 'nextAnswer'),
    ).toHaveLength(2);
  });

  it('wires Infiltrado Maestro, questioning and Maestro-free voting', async () => {
    const { socket, send } = await mountRoom({ mode: 'infiltrado' });
    await waitFor(() => expect(screen.getByText('ABC234')).toBeTruthy());
    send({
      type: 'phase',
      phase: 'maestro',
      round: 1,
      totalRounds: 5,
      order: ['p1', 'p2', 'p3', 'p4'],
      maestroId: 'p2',
    });
    await waitFor(() => expect(screen.getByText('ESTE ES EL MAESTRO')).toBeTruthy());
    expect(screen.getByText('Beto es el MAESTRO')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Repartir cartas' }));
    expect(socket.sentJson()).toContainEqual({ type: 'dealCards' });

    send(card({ mode: 'infiltrado', role: 'bystander', word: undefined }));
    send({
      type: 'phase',
      phase: 'ready',
      round: 1,
      totalRounds: 5,
      order: ['p1', 'p2', 'p3', 'p4'],
      readyIds: [],
    });
    const hold = await screen.findByRole('button', { name: 'Tocá y mantené para ver tu carta' });
    fireEvent.pointerDown(hold);
    expect(screen.getByText('No sabés la palabra')).toBeTruthy();
    expect(screen.queryByText('Pizza')).toBeNull();
    fireEvent.pointerUp(hold);

    send({
      type: 'phase',
      phase: 'questioning',
      round: 1,
      totalRounds: 5,
      order: ['p1', 'p2', 'p3', 'p4'],
      category: 'Comida',
      questionDeadline: Date.now() + 240_000,
    });
    await waitFor(() => expect(screen.getByText('Preguntale al Maestro cosas de sí o no.')).toBeTruthy());
    expect(screen.getByRole('timer', { name: 'Tiempo restante' }).textContent).toBe('4:00');
    fireEvent.click(screen.getByRole('button', { name: '¡La adivinaron!' }));
    expect(socket.sentJson()).toContainEqual({ type: 'infiltradoGuessed' });

    send({
      type: 'phase',
      phase: 'vote',
      round: 1,
      totalRounds: 5,
      order: ['p1', 'p2', 'p3', 'p4'],
      votedIds: [],
    });
    await waitFor(() => expect(screen.getByRole('heading', { name: '¿Quién es el infiltrado?' })).toBeTruthy());
    expect(screen.queryByRole('button', { name: 'Votar a Beto' })).toBeNull();
    expect(screen.getByRole('button', { name: 'Votar a Carla' })).toBeTruthy();
  });

  it('wires Dibujo stroke confirmation into drawStroke and shows the drawing on vote', async () => {
    const { socket, send } = await mountRoom({ mode: 'dibujo' });
    await waitFor(() => expect(screen.getByText('ABC234')).toBeTruthy());
    send(card({ mode: 'dibujo', role: 'citizen', word: 'Pizza' }));
    send({
      type: 'phase',
      phase: 'ready',
      round: 1,
      totalRounds: 5,
      order: ['p1', 'p2', 'p3', 'p4'],
      readyIds: [],
    });
    await screen.findByRole('button', { name: 'Tocá y mantené para ver tu carta' });
    send({
      type: 'phase',
      phase: 'draw',
      round: 1,
      totalRounds: 5,
      order: ['p1', 'p2', 'p3', 'p4'],
      speakerId: 'p1',
      lap: 1,
      lapTotal: 2,
      strokes: [],
    });
    await waitFor(() => expect(screen.getByText('Dibuja: Ana')).toBeTruthy());
    const canvas = screen.getByRole('img', { name: 'Lienzo de dibujo' });
    vi.spyOn(canvas, 'getBoundingClientRect').mockReturnValue({
      x: 0,
      y: 0,
      left: 0,
      top: 0,
      right: 100,
      bottom: 100,
      width: 100,
      height: 100,
      toJSON: () => ({}),
    } as DOMRect);
    fireEvent.pointerDown(canvas, { pointerId: 1, clientX: 10, clientY: 20 });
    fireEvent.pointerMove(canvas, { pointerId: 1, clientX: 60, clientY: 70 });
    fireEvent.pointerUp(canvas, { pointerId: 1, clientX: 60, clientY: 70 });
    fireEvent.click(screen.getByRole('button', { name: 'Listo, sigue Beto' }));
    expect(socket.sentJson()).toContainEqual({
      type: 'drawStroke',
      points: [
        [0.1, 0.2],
        [0.6, 0.7],
      ],
    });

    send({
      type: 'phase',
      phase: 'vote',
      round: 1,
      totalRounds: 5,
      order: ['p1', 'p2', 'p3', 'p4'],
      votedIds: [],
      strokes: [{ playerId: 'p1', points: [[0.1, 0.2], [0.6, 0.7]] }],
    });
    await waitFor(() => expect(screen.getByRole('heading', { name: '¿Quién es el impostor?' })).toBeTruthy());
    expect(screen.getByRole('img', { name: 'Lienzo de dibujo' })).toBeTruthy();
    expect(document.querySelectorAll('.draw-stroke').length).toBe(1);
  });
});

describe('Audit fixes: screens', () => {
  it('F1: keeps at most MAX_STROKE_POINTS sampled over the whole stroke', () => {
    const onStrokeComplete = vi.fn();
    render(<DrawingCanvas canDraw onStrokeComplete={onStrokeComplete} />);
    const canvas = screen.getByRole('img', { name: 'Lienzo de dibujo' });
    vi.spyOn(canvas, 'getBoundingClientRect').mockReturnValue({
      left: 0, top: 0, width: 1000, height: 1000,
    } as DOMRect);
    fireEvent.pointerDown(canvas, { pointerId: 1, clientX: 0, clientY: 0 });
    for (let x = 1; x <= 700; x += 1) {
      fireEvent.pointerMove(canvas, { pointerId: 1, clientX: x, clientY: x });
    }
    fireEvent.pointerUp(canvas, { pointerId: 1, clientX: 700, clientY: 700 });
    const points = onStrokeComplete.mock.calls[0]![0] as Array<[number, number]>;
    expect(points).toHaveLength(500);
    expect(points[0]).toEqual([0, 0]);
    expect(points[499]).toEqual([0.7, 0.7]);
    expect(points[250]![0]).toBeCloseTo(0.35, 2);
  }, 30_000);

  it('F14: offers Saltar to the host only in ready and draw', () => {
    const onSkip = vi.fn();
    render(<CardScreen view={makeCardView()} onReady={vi.fn()} onSkip={onSkip} />);
    fireEvent.click(screen.getByRole('button', { name: 'Saltar' }));
    cleanup();
    render(<DrawScreen view={drawView({ speakerId: 'p2' })} onStroke={vi.fn()} onSkip={onSkip} />);
    fireEvent.click(screen.getByRole('button', { name: 'Saltar' }));
    expect(onSkip).toHaveBeenCalledTimes(2);
    cleanup();
    render(<CardScreen view={makeCardView({ meId: 'p2', meName: 'Beto' })} onReady={vi.fn()} onSkip={onSkip} />);
    expect(screen.queryByRole('button', { name: 'Saltar' })).toBeNull();
    cleanup();
    render(<DrawScreen view={drawView({ meId: 'p2' })} onStroke={vi.fn()} onSkip={onSkip} />);
    expect(screen.queryByRole('button', { name: 'Saltar' })).toBeNull();
  });

  it('F14: confirms before skipping the last chance', () => {
    const onSkip = vi.fn();
    render(
      <LastChanceScreen view={makeLastChanceView()} onGuess={vi.fn()} onSkip={onSkip} />,
    );
    fireEvent.click(screen.getByRole('button', { name: 'Saltar' }));
    expect(onSkip).not.toHaveBeenCalled();
    let dialog = screen.getByRole('dialog', { name: '¿Saltar la última chance?' });
    expect(within(dialog).getByText('Cuenta como si no hubiera acertado.')).toBeTruthy();
    fireEvent.click(within(dialog).getByRole('button', { name: 'Cancelar' }));
    expect(screen.queryByRole('dialog')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Saltar' }));
    dialog = screen.getByRole('dialog');
    fireEvent.click(within(dialog).getByRole('button', { name: 'Saltar' }));
    expect(onSkip).toHaveBeenCalledTimes(1);
    cleanup();
    render(
      <LastChanceScreen view={makeLastChanceView({ isMyGuess: false })} onGuess={vi.fn()} onSkip={onSkip} />,
    );
    expect(screen.queryByRole('button', { name: 'Saltar' })).toBeNull();
  });

  it('F24: the host can play again and the others wait', () => {
    const onPlayAgain = vi.fn();
    render(<FinalScreen view={makeFinalView({ meId: 'p1' })} onPlayAgain={onPlayAgain} />);
    fireEvent.click(screen.getByRole('button', { name: 'Jugar de nuevo' }));
    expect(onPlayAgain).toHaveBeenCalledTimes(1);
    cleanup();
    render(<FinalScreen view={makeFinalView({ meId: 'p2' })} onPlayAgain={onPlayAgain} />);
    expect(screen.queryByRole('button', { name: 'Jugar de nuevo' })).toBeNull();
    expect(screen.getByText('Esperando al anfitrión…')).toBeTruthy();
  });
});
