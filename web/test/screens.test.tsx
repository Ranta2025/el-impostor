import { cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import { useState } from 'react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import { ChatDrawer } from '../src/components/ChatDrawer';
import { ThemePicker } from '../src/components/ThemePicker';
import { CardScreen } from '../src/screens/CardScreen';
import { CluesScreen } from '../src/screens/CluesScreen';
import { EliminationScreen } from '../src/screens/EliminationScreen';
import { FinalScreen } from '../src/screens/FinalScreen';
import { HomeScreen } from '../src/screens/HomeScreen';
import { LastChanceScreen } from '../src/screens/LastChanceScreen';
import { LobbyScreen } from '../src/screens/LobbyScreen';
import { ResultScreen } from '../src/screens/ResultScreen';
import { VoteScreen } from '../src/screens/VoteScreen';
import {
  makeCardView,
  makeCluesView,
  makeEliminationView,
  makeFinalView,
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

beforeEach(() => {
  vi.stubGlobal(
    'fetch',
    vi.fn(async () => jsonResponse(CATEGORIES)),
  );
});

afterEach(() => {
  cleanup();
  vi.unstubAllGlobals();
  vi.restoreAllMocks();
  window.localStorage.clear();
});

describe('HomeScreen (S12)', () => {
  it('shows name, create and join controls with validation and calls back', () => {
    const onCreate = vi.fn();
    const onJoin = vi.fn();
    render(
      <HomeScreen
        name=""
        code=""
        busy={false}
        error={null}
        onNameChange={() => undefined}
        onCodeChange={() => undefined}
        onCreate={onCreate}
        onJoin={onJoin}
        onOpenTheme={() => undefined}
      />,
    );

    expect(screen.getByText(/¿Quién está/)).toBeTruthy();
    expect(screen.getByLabelText('Tu nombre')).toBeTruthy();
    expect(screen.getByLabelText('Código de sala')).toBeTruthy();
    expect((screen.getByRole('button', { name: 'Crear sala' }) as HTMLButtonElement).disabled).toBe(true);
    expect(
      (screen.getByRole('button', { name: 'Unirme con código' }) as HTMLButtonElement).disabled,
    ).toBe(true);
    fireEvent.click(screen.getByRole('button', { name: 'Crear sala' }));
    expect(onCreate).not.toHaveBeenCalled();
  });

  it('uppercases the code, enables actions and reports errors', () => {
    const onCreate = vi.fn();
    const onJoin = vi.fn();
    function Harness() {
      const [name, setName] = useStateValue('');
      const [code, setCode] = useStateValue('');
      return (
        <HomeScreen
          name={name}
          code={code}
          busy={false}
          error="No existe esa sala"
          onNameChange={setName}
          onCodeChange={setCode}
          onCreate={onCreate}
          onJoin={onJoin}
          onOpenTheme={() => undefined}
        />
      );
    }
    render(<Harness />);
    expect(screen.getByRole('alert').textContent).toContain('No existe esa sala');
    fireEvent.change(screen.getByLabelText('Tu nombre'), { target: { value: 'Ana' } });
    fireEvent.change(screen.getByLabelText('Código de sala'), { target: { value: 'abc234' } });
    expect((screen.getByLabelText('Código de sala') as HTMLInputElement).value).toBe('ABC234');
    fireEvent.click(screen.getByRole('button', { name: 'Crear sala' }));
    expect(onCreate).toHaveBeenCalledTimes(1);
    fireEvent.click(screen.getByRole('button', { name: 'Unirme con código' }));
    expect(onJoin).toHaveBeenCalledTimes(1);
  });
});

function useStateValue(initial: string): [string, (value: string) => void] {
  const [value, setValue] = useState(initial);
  return [value, setValue];
}

describe('LobbyScreen (S12)', () => {
  it('shows the room code, players, copy and share links for the host', async () => {
    const writeText = vi.fn(async () => undefined);
    const share = vi.fn(async () => undefined);
    Object.defineProperty(window.navigator, 'clipboard', {
      value: { writeText },
      configurable: true,
    });
    Object.defineProperty(window.navigator, 'share', {
      value: share,
      configurable: true,
    });
    const onSettings = vi.fn();
    const onStart = vi.fn();
    render(
      <LobbyScreen
        view={makeLobbyView({ playerCount: 4 })}
        onSettings={onSettings}
        onStart={onStart}
      />,
    );

    expect(screen.getByText('ABC234')).toBeTruthy();
    expect(screen.getByText('Ana')).toBeTruthy();
    expect(screen.getByLabelText('Anfitrión')).toBeTruthy();
    expect(screen.getAllByLabelText('Conectado')).toHaveLength(3);
    expect(screen.getAllByLabelText('Desconectado')).toHaveLength(1);

    const link = `${window.location.origin}/?sala=ABC234`;
    fireEvent.click(screen.getByRole('button', { name: /Copiar enlace/ }));
    await waitFor(() => expect(writeText).toHaveBeenCalledWith(link));
    expect(screen.getByText(/Enlace copiado/)).toBeTruthy();

    fireEvent.click(screen.getByRole('button', { name: /Compartir enlace/ }));
    await waitFor(() => expect(share).toHaveBeenCalledTimes(1));
    expect(share).toHaveBeenCalledWith(expect.objectContaining({ url: link }));

    await screen.findByRole('checkbox', { name: /Comida/ });
    fireEvent.click(screen.getByRole('radio', { name: 'Incógnito' }));
    expect(onSettings).toHaveBeenCalledWith(
      expect.objectContaining({ mode: 'incognito', categories: ['comida', 'cine'] }),
    );
    fireEvent.click(screen.getByRole('checkbox', { name: /Cine/ }));
    expect(onSettings).toHaveBeenLastCalledWith(
      expect.objectContaining({ categories: ['comida'] }),
    );
    fireEvent.click(screen.getByRole('switch', { name: 'Pista al impostor' }));
    expect(onSettings).toHaveBeenLastCalledWith(expect.objectContaining({ hint: false }));

    fireEvent.click(screen.getByRole('button', { name: 'Más rondas' }));
    expect(onSettings).toHaveBeenLastCalledWith(expect.objectContaining({ rounds: 6 }));
    fireEvent.click(screen.getByRole('button', { name: 'Menos rondas' }));
    expect(onSettings).toHaveBeenLastCalledWith(expect.objectContaining({ rounds: 5 }));

    const start = screen.getByRole('button', { name: 'Empezar' }) as HTMLButtonElement;
    expect(start.disabled).toBe(false);
    fireEvent.click(start);
    expect(onStart).toHaveBeenCalledTimes(1);
  });

  it('clamps the impostor stepper to 1..max for the player count', async () => {
    const onSettings = vi.fn();
    render(
      <LobbyScreen
        view={makeLobbyView({ playerCount: 6, settings: { impostors: 1 } })}
        onSettings={onSettings}
        onStart={() => undefined}
      />,
    );
    expect(screen.getByLabelText('Impostores').textContent).toBe('1');
    expect((screen.getByRole('button', { name: 'Menos impostores' }) as HTMLButtonElement).disabled).toBe(true);
    fireEvent.click(screen.getByRole('button', { name: 'Más impostores' }));
    expect(onSettings).toHaveBeenCalledWith(expect.objectContaining({ impostors: 2 }));
    expect((screen.getByRole('button', { name: 'Más impostores' }) as HTMLButtonElement).disabled).toBe(true);

    const onSettingsFour = vi.fn();
    cleanup();
    render(
      <LobbyScreen
        view={makeLobbyView({ playerCount: 4, settings: { impostors: 1 } })}
        onSettings={onSettingsFour}
        onStart={() => undefined}
      />,
    );
    expect((screen.getByRole('button', { name: 'Más impostores' }) as HTMLButtonElement).disabled).toBe(true);
  });

  it('disables Empezar until 3 players and hides host controls from guests', async () => {
    const onStart = vi.fn();
    render(
      <LobbyScreen
        view={makeLobbyView({ playerCount: 2 })}
        onSettings={() => undefined}
        onStart={onStart}
      />,
    );
    expect((screen.getByRole('button', { name: 'Empezar' }) as HTMLButtonElement).disabled).toBe(true);
    expect(screen.getByText(/Se necesitan al menos 3 jugadores/)).toBeTruthy();
    cleanup();

    render(
      <LobbyScreen
        view={makeLobbyView({ isHost: false, playerCount: 4 })}
        onSettings={() => undefined}
        onStart={onStart}
      />,
    );
    await screen.findByText(/Comida/);
    expect(screen.queryByRole('radio')).toBeNull();
    expect(screen.queryByRole('checkbox')).toBeNull();
    expect(screen.queryByRole('switch')).toBeNull();
    expect(screen.queryByRole('button', { name: 'Empezar' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'Más impostores' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'Más rondas' })).toBeNull();
    expect(screen.getByText(/Clásico/)).toBeTruthy();
    expect(screen.getByText(/Impostores: 1/)).toBeTruthy();
    expect(screen.getByText(/Rondas: 5/)).toBeTruthy();
    expect(screen.getByText(/Esperando que el anfitrión/)).toBeTruthy();
  });
});

describe('CardScreen (S12)', () => {
  it('hides the citizen card until pressed, hides on release or blur and enables Listo after reveal', () => {
    const onReady = vi.fn();
    render(<CardScreen view={makeCardView({ word: 'Pizza' })} onReady={onReady} />);

    expect(screen.getByText('ESTA CARTA ES PARA')).toBeTruthy();
    expect(screen.getByText('Ana')).toBeTruthy();
    expect(screen.getByText('Listos 0 de 4')).toBeTruthy();
    expect(screen.queryByText('Pizza')).toBeNull();
    const ready = screen.getByRole('button', { name: 'Listo' }) as HTMLButtonElement;
    expect(ready.disabled).toBe(true);

    const hold = screen.getByRole('button', { name: 'Tocá y mantené para ver tu carta' });
    fireEvent.pointerDown(hold);
    expect(screen.getByText('Pizza')).toBeTruthy();
    expect(screen.getByText(/Comida/i)).toBeTruthy();
    expect((screen.getByRole('button', { name: 'Listo' }) as HTMLButtonElement).disabled).toBe(false);

    fireEvent.pointerUp(hold);
    expect(screen.queryByText('Pizza')).toBeNull();

    fireEvent.pointerDown(hold);
    expect(screen.getByText('Pizza')).toBeTruthy();
    fireEvent.blur(hold);
    expect(screen.queryByText('Pizza')).toBeNull();

    fireEvent.pointerDown(hold);
    fireEvent.pointerUp(hold);
    fireEvent.click(screen.getByRole('button', { name: 'Listo' }));
    expect(onReady).toHaveBeenCalledTimes(1);
  });

  it('shows the impostor label and hint on classic impostor cards', () => {
    render(
      <CardScreen
        view={makeCardView({
          role: 'impostor',
          showsImpostorLabel: true,
          hint: 'Masa',
        })}
        onReady={() => undefined}
      />,
    );
    const hold = screen.getByRole('button', { name: 'Tocá y mantené para ver tu carta' });
    expect(screen.queryByText('IMPOSTOR')).toBeNull();
    fireEvent.pointerDown(hold);
    expect(screen.getByText(/Sos el/)).toBeTruthy();
    expect(screen.getByText('IMPOSTOR')).toBeTruthy();
    expect(screen.getByText('Masa')).toBeTruthy();
  });

  it('shows the fake word in incognito without the IMPOSTOR label', () => {
    render(
      <CardScreen
        view={makeCardView({
          role: 'impostor',
          mode: 'incognito',
          showsImpostorLabel: false,
          fakeWord: 'Empanada',
        })}
        onReady={() => undefined}
      />,
    );
    const hold = screen.getByRole('button', { name: 'Tocá y mantené para ver tu carta' });
    fireEvent.pointerDown(hold);
    expect(screen.getByText('Empanada')).toBeTruthy();
    expect(screen.queryByText('IMPOSTOR')).toBeNull();
    expect(screen.queryByText(/Sos el/)).toBeNull();
  });
});

describe('CluesScreen (S12)', () => {
  it('shows the speaking order, highlights the speaker and only gives the speaker the input', () => {
    const onClue = vi.fn();
    const onSkip = vi.fn();
    render(
      <CluesScreen
        view={makeCluesView({ speakerId: 'p1' })}
        onClue={onClue}
        onSkip={onSkip}
      />,
    );
    expect(screen.getByText('AHORA HABLA')).toBeTruthy();
    const current = screen.getByText('HABLANDO').closest('li');
    expect(current?.getAttribute('aria-current')).toBe('true');
    expect(within(current as HTMLElement).getByText('Ana')).toBeTruthy();
    expect(screen.getByText('Beto')).toBeTruthy();
    expect(screen.getByText('Carla')).toBeTruthy();
    expect(screen.getByText('Dani')).toBeTruthy();

    const input = screen.getByLabelText('Tu pista') as HTMLInputElement;
    expect(input.maxLength).toBe(24);
    expect((screen.getByRole('button', { name: 'Enviar pista' }) as HTMLButtonElement).disabled).toBe(true);
    fireEvent.change(input, { target: { value: 'Masa' } });
    fireEvent.click(screen.getByRole('button', { name: 'Enviar pista' }));
    expect(onClue).toHaveBeenCalledWith('Masa');
    fireEvent.click(screen.getByRole('button', { name: 'Saltar' }));
    expect(onSkip).toHaveBeenCalledTimes(1);
  });

  it('hides input and skip from non-speaker guests and shows the clue feed', () => {
    render(
      <CluesScreen
        view={makeCluesView({
          meId: 'p2',
          meName: 'Beto',
          speakerId: 'p1',
          clues: [{ playerId: 'p2', name: 'Beto', text: 'Horno' }],
        })}
        onClue={() => undefined}
        onSkip={() => undefined}
      />,
    );
    expect(screen.queryByLabelText('Tu pista')).toBeNull();
    expect(screen.queryByRole('button', { name: 'Enviar pista' })).toBeNull();
    expect(screen.queryByRole('button', { name: 'Saltar' })).toBeNull();
    expect(screen.getByText('Horno')).toBeTruthy();
    expect(screen.getByText('Pistas')).toBeTruthy();
  });

  it('lets the host skip another player turn without showing the clue input', () => {
    const onSkip = vi.fn();
    render(
      <CluesScreen
        view={makeCluesView({ meId: 'p1', meName: 'Ana', speakerId: 'p2' })}
        onClue={() => undefined}
        onSkip={onSkip}
      />,
    );
    expect(screen.queryByLabelText('Tu pista')).toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Saltar' }));
    expect(onSkip).toHaveBeenCalledTimes(1);
  });
});

describe('VoteScreen (S12)', () => {
  it('lists players except me, confirms and changes a vote, and shows progress without targets', () => {
    const onVote = vi.fn();
    render(
      <VoteScreen
        view={makeVoteView({ isHost: true, votedIds: ['p2'] })}
        onVote={onVote}
        onCloseVote={() => undefined}
      />,
    );
    expect(screen.getByRole('button', { name: 'Votar a Beto' })).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Votar a Carla' })).toBeTruthy();
    expect(screen.getByRole('button', { name: 'Votar a Dani' })).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Votar a Ana' })).toBeNull();
    expect(screen.getByText('Votaron 1 de 4')).toBeTruthy();
    expect(screen.queryByText(/votó a/i)).toBeNull();

    fireEvent.click(screen.getByRole('button', { name: 'Votar a Beto' }));
    expect(screen.getByRole('button', { name: 'Votar a Beto' }).getAttribute('aria-pressed')).toBe('true');
    fireEvent.click(screen.getByRole('button', { name: /Confirmar voto/ }));
    expect(onVote).toHaveBeenLastCalledWith('p2');

    fireEvent.click(screen.getByRole('button', { name: 'Votar a Carla' }));
    fireEvent.click(screen.getByRole('button', { name: /Confirmar voto|Cambiar voto/ }));
    expect(onVote).toHaveBeenLastCalledWith('p3');
    expect(onVote).toHaveBeenCalledTimes(2);
  });

  it('shows host close-vote only to the host and respects canCloseVote', () => {
    const onCloseVote = vi.fn();
    render(
      <VoteScreen
        view={makeVoteView({ isHost: true, votedIds: [] })}
        onVote={() => undefined}
        onCloseVote={onCloseVote}
      />,
    );
    const close = screen.getByRole('button', { name: 'Cerrar votación' }) as HTMLButtonElement;
    expect(close.disabled).toBe(true);
    cleanup();

    render(
      <VoteScreen
        view={makeVoteView({ isHost: true, votedIds: ['p2'] })}
        onVote={() => undefined}
        onCloseVote={onCloseVote}
      />,
    );
    fireEvent.click(screen.getByRole('button', { name: 'Cerrar votación' }));
    expect(onCloseVote).toHaveBeenCalledTimes(1);
    cleanup();

    render(
      <VoteScreen
        view={makeVoteView({ isHost: false, votedIds: ['p1'] })}
        onVote={() => undefined}
        onCloseVote={onCloseVote}
      />,
    );
    expect(screen.queryByRole('button', { name: 'Cerrar votación' })).toBeNull();
  });
});

describe('EliminationScreen (S12)', () => {
  it('reveals the eliminated player, role and tie-break notice', () => {
    const onContinue = vi.fn();
    render(
      <EliminationScreen
        view={makeEliminationView({ role: 'impostor', tieBreak: true })}
        onContinue={onContinue}
      />,
    );
    expect(screen.getByText('¡ERA IMPOSTOR!')).toBeTruthy();
    expect(screen.getByText('Ana')).toBeTruthy();
    expect(screen.getByText(/Empate entre Ana y Beto/)).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Continuar' }));
    expect(onContinue).toHaveBeenCalledTimes(1);
  });

  it('shows the innocent reveal without a tie-break notice', () => {
    render(
      <EliminationScreen
        view={makeEliminationView({ role: 'citizen', tieBreak: false })}
        onContinue={() => undefined}
      />,
    );
    expect(screen.getByText('¡ERA INOCENTE!')).toBeTruthy();
    expect(screen.queryByText(/Empate/)).toBeNull();
  });
});

describe('LastChanceScreen (S12)', () => {
  it('lets the caught impostor type a guess', () => {
    const onGuess = vi.fn();
    render(<LastChanceScreen view={makeLastChanceView({ isMyGuess: true })} onGuess={onGuess} />);
    expect(screen.getByText('ÚLTIMA CHANCE')).toBeTruthy();
    expect(screen.getByText(/¡Era impostor! Si adivina la palabra/)).toBeTruthy();
    const input = screen.getByLabelText('Tu palabra') as HTMLInputElement;
    expect((screen.getByRole('button', { name: 'Adivinar' }) as HTMLButtonElement).disabled).toBe(true);
    fireEvent.change(input, { target: { value: 'Pizza' } });
    fireEvent.click(screen.getByRole('button', { name: 'Adivinar' }));
    expect(onGuess).toHaveBeenCalledWith('Pizza');
  });

  it('shows a waiting message to everyone else', () => {
    render(<LastChanceScreen view={makeLastChanceView({ isMyGuess: false })} onGuess={() => undefined} />);
    expect(screen.getByText(/Esperando a que Ana/)).toBeTruthy();
    expect(screen.queryByLabelText('Tu palabra')).toBeNull();
    expect(screen.queryByRole('button', { name: 'Adivinar' })).toBeNull();
  });
});

describe('ResultScreen (S12)', () => {
  it('shows word, roles, gains, scoreboard, tie-break and host next round', () => {
    const onNextRound = vi.fn();
    render(
      <ResultScreen
        view={makeResultView({ isHost: true, tieBreak: true })}
        onNextRound={onNextRound}
      />,
    );
    expect(screen.getByText('¡LO ATRAPARON!')).toBeTruthy();
    expect(screen.getByText('LA PALABRA ERA')).toBeTruthy();
    expect(screen.getByText('Pizza')).toBeTruthy();
    expect(screen.getByText('Marcador')).toBeTruthy();
    expect(screen.getAllByText('IMPOSTOR').length).toBeGreaterThan(0);
    expect(screen.getAllByText('INOCENTE').length).toBeGreaterThan(0);
    expect(screen.getAllByText('+1').length).toBe(3);
    expect(screen.getByText(/Empate entre Ana y Beto/)).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Siguiente ronda' }));
    expect(onNextRound).toHaveBeenCalledTimes(1);
  });

  it('uses the escaped / guessed headlines and hides next round from guests', () => {
    render(<ResultScreen view={makeResultView({ isHost: false, escapeGuessed: true })} onNextRound={() => undefined} />);
    expect(screen.getByText('¡ADIVINÓ LA PALABRA!')).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Siguiente ronda' })).toBeNull();
    expect(screen.getByText(/Esperando que el anfitrión siga/)).toBeTruthy();
    cleanup();

    render(
      <ResultScreen
        view={makeResultView({ isHost: false, multipleImpostors: true })}
        onNextRound={() => undefined}
      />,
    );
    expect(screen.getByText('¡SE ESCAPARON!')).toBeTruthy();
  });
});

describe('FinalScreen (S12)', () => {
  it('shares ranks for ties like the app and highlights my seat', () => {
    render(<FinalScreen view={makeFinalView({ meId: 'p2' })} />);
    expect(screen.getByText('Podio final')).toBeTruthy();
    expect(screen.getByText(/Beto y Carla empataron con 4 puntos/)).toBeTruthy();
    expect(screen.getAllByText('1°')).toHaveLength(2);
    expect(screen.getByText('3°')).toBeTruthy();
    expect(screen.getByText('4°')).toBeTruthy();
    expect(screen.getByText('vos')).toBeTruthy();
  });

  it('uses a singular winner sentence and pluralizes points', () => {
    const view = makeFinalView({ meId: 'p2' });
    if (view.final !== null) {
      view.final = {
        ...view.final,
        podium: [
          { id: 'p2', name: 'Beto', score: 4, place: 1 },
          { id: 'p3', name: 'Carla', score: 2, place: 2 },
          { id: 'p1', name: 'Ana', score: 1, place: 3 },
        ],
        standings: [
          { id: 'p2', name: 'Beto', score: 4, place: 1 },
          { id: 'p3', name: 'Carla', score: 2, place: 2 },
          { id: 'p1', name: 'Ana', score: 1, place: 3 },
          { id: 'p4', name: 'Dani', score: 0, place: 4 },
        ],
      };
    }
    render(<FinalScreen view={view} />);
    expect(screen.getByText(/Beto ganó con 4 puntos/)).toBeTruthy();
  });
});

describe('ChatDrawer and ThemePicker (S12)', () => {
  it('shows the unread badge, opens the drawer, lists messages and sends chat', () => {
    const onOpenChange = vi.fn();
    const onSend = vi.fn();
    const baseView = makeLobbyView();
    const view = {
      ...baseView,
      chat: {
        unread: 2,
        messages: [
          { id: 'system-1', kind: 'system' as const, playerId: null, name: null, text: 'Beto entró a la sala', at: 1, mine: false },
          { id: 'chat-1', kind: 'chat' as const, playerId: 'p2', name: 'Beto', text: 'hola', at: 2, mine: false },
        ],
      },
    };
    render(<ChatDrawer chat={view.chat} open={false} onOpenChange={onOpenChange} onSend={onSend} />);
    const open = screen.getByRole('button', { name: /Chat/ });
    expect(open.textContent).toContain('2');
    fireEvent.click(open);
    expect(onOpenChange).toHaveBeenCalledWith(true);
    cleanup();

    render(<ChatDrawer chat={view.chat} open onOpenChange={onOpenChange} onSend={onSend} />);
    expect(screen.getByRole('dialog', { name: 'Chat' })).toBeTruthy();
    expect(screen.getByText('Beto entró a la sala')).toBeTruthy();
    expect(screen.getByText('hola')).toBeTruthy();
    const input = screen.getByLabelText('Mensaje') as HTMLInputElement;
    expect(input.maxLength).toBe(200);
    fireEvent.change(input, { target: { value: 'buenas' } });
    fireEvent.click(screen.getByRole('button', { name: 'Enviar' }));
    expect(onSend).toHaveBeenCalledWith('buenas');
    fireEvent.click(screen.getByRole('button', { name: 'Cerrar chat' }));
    expect(onOpenChange).toHaveBeenCalledWith(false);
  });

  it('renders all 8 palettes and reports selection', () => {
    const onSelect = vi.fn();
    render(<ThemePicker current="aurora" onSelect={onSelect} onClose={() => undefined} />);
    expect(screen.getByRole('dialog', { name: 'Tema' })).toBeTruthy();
    for (const name of ['Aurora', 'Chicle', 'Lima', 'Sunset', 'Noche', 'Medianoche', 'Confeti', 'Mazo']) {
      expect(screen.getByRole('button', { name: new RegExp(name) })).toBeTruthy();
    }
    fireEvent.click(screen.getByRole('button', { name: /Chicle/ }));
    expect(onSelect).toHaveBeenCalledWith('chicle');
  });
});
