import { act, cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import App from '../src/App';
import { RoomClient } from '../src/net/RoomClient';
import { FakeRoomHub, HubSocket } from './fakeRoomHub';

function jsonResponse(body: unknown, status = 200): Response {
  return {
    ok: status >= 200 && status < 300,
    status,
    json: async () => body,
  } as unknown as Response;
}

let hub: FakeRoomHub;
let sockets: HubSocket[] = [];
let headless: RoomClient[] = [];

beforeEach(() => {
  hub = new FakeRoomHub();
  sockets = [];
  headless = [];
  window.localStorage.clear();
  window.history.replaceState({}, '', '/');
  vi.stubGlobal(
    'fetch',
    vi.fn(async (input: RequestInfo | URL, init?: RequestInit) => {
      const url = String(input);
      if (url.endsWith('/api/categories')) {
        return jsonResponse([{ id: 'comida', name: 'Comida', wordCount: 20 }]);
      }
      if (url.endsWith('/api/rooms') && init?.method === 'POST') {
        return jsonResponse({ code: 'ABC234' }, 201);
      }
      return jsonResponse({ error: { code: 'not_found', message: 'No existe esa sala' } }, 404);
    }),
  );
  vi.stubGlobal(
    'WebSocket',
    class extends HubSocket {
      constructor(url: string) {
        super(url);
        sockets.push(this);
        hub.attach(this);
      }
    },
  );
});

afterEach(() => {
  for (const client of headless) client.close();
  cleanup();
  vi.unstubAllGlobals();
  window.localStorage.clear();
});

function connectHeadless(name: string): HubSocket {
  let socket: HubSocket | null = null;
  const client = new RoomClient({
    baseUrl: 'http://test',
    createSocket: (url: string): HubSocket => {
      const created = new HubSocket(url);
      hub.attach(created);
      socket = created;
      return created;
    },
  });
  client.subscribe(() => undefined);
  headless.push(client);
  client.connect('ABC234', name);
  const createdSocket = socket;
  if (createdSocket === null) throw new Error('No socket');
  return createdSocket;
}

describe('full 4-player online flow (S12)', () => {
  it('drives create -> lobby -> card -> clues -> vote -> elimination -> last chance -> result -> final', async () => {
    render(<App />);
    fireEvent.change(screen.getByLabelText('Tu nombre'), { target: { value: 'Ana' } });
    fireEvent.click(screen.getByRole('button', { name: 'Crear sala' }));

    await waitFor(() => expect(sockets).toHaveLength(1));
    act(() => sockets[0]!.open());
    await waitFor(() => expect(screen.getByText('ABC234')).toBeTruthy());
    await screen.findByRole('checkbox', { name: /Comida/ });

    const betoSocket = connectHeadless('Beto');
    const carlaSocket = connectHeadless('Carla');
    const daniSocket = connectHeadless('Dani');
    act(() => {
      betoSocket.open();
      carlaSocket.open();
      daniSocket.open();
    });
    await waitFor(() => {
      expect(screen.getByText('Beto')).toBeTruthy();
      expect(screen.getByText('Carla')).toBeTruthy();
      expect(screen.getByText('Dani')).toBeTruthy();
    });
    expect(headless).toHaveLength(3);
    const [beto, carla, dani] = headless;

    fireEvent.click(screen.getByRole('button', { name: 'Empezar' }));
    const hold = await screen.findByRole('button', { name: 'Tocá y mantené para ver tu carta' });

    act(() => {
      beto!.send({ type: 'ready' });
      carla!.send({ type: 'ready' });
      dani!.send({ type: 'ready' });
    });
    fireEvent.pointerDown(hold);
    expect(screen.getByText('IMPOSTOR')).toBeTruthy();
    expect(screen.getByText('Masa')).toBeTruthy();
    fireEvent.pointerUp(hold);
    fireEvent.click(screen.getByRole('button', { name: 'Listo' }));

    await waitFor(() => expect(screen.getByRole('heading', { name: /^Habla / })).toBeTruthy());
    expect(screen.getByRole('button', { name: 'Saltar' })).toBeTruthy();
    expect(screen.queryByLabelText('Tu pista')).toBeNull();

    act(() => {
      beto!.send({ type: 'clue', text: 'Italia' });
      carla!.send({ type: 'clue', text: 'Queso' });
      dani!.send({ type: 'clue', text: 'Horno' });
    });
    await waitFor(() => expect(screen.getByLabelText('Tu pista')).toBeTruthy());
    expect(screen.getByText('Italia')).toBeTruthy();
    fireEvent.change(screen.getByLabelText('Tu pista'), { target: { value: 'Masa' } });
    fireEvent.click(screen.getByRole('button', { name: 'Enviar pista' }));

    await screen.findByText('¿Quién es el impostor?');
    act(() => {
      beto!.send({ type: 'vote', target: 'p1' });
      carla!.send({ type: 'vote', target: 'p1' });
      dani!.send({ type: 'vote', target: 'p1' });
    });
    expect(screen.getByText('Votaron 3 de 4')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Votar a Beto' }));
    fireEvent.click(screen.getByRole('button', { name: /Confirmar voto/ }));

    await screen.findByText('¡Era el impostor!');
    expect(screen.getByText('Ana')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Continuar' }));

    await screen.findByText('ÚLTIMA CHANCE');
    fireEvent.change(screen.getByLabelText('Tu palabra'), { target: { value: 'Ensalada' } });
    fireEvent.click(screen.getByRole('button', { name: 'Adivinar' }));

    await screen.findByText('¡LO ATRAPARON!');
    expect(screen.getByText('LA PALABRA ERA')).toBeTruthy();
    expect(screen.getByText('Pizza')).toBeTruthy();
    fireEvent.click(screen.getByRole('button', { name: 'Ver el podio' }));

    await screen.findByText('Podio final');
    expect(screen.getAllByText('1°')).toHaveLength(3);
    expect(screen.getByText('4°')).toBeTruthy();
    expect(screen.getByText(/Beto, Carla y Dani empataron con 1 punto/)).toBeTruthy();

    const transcript = hub.log.map((entry) => ({ player: entry.player, ...entry.message }));
    expect(transcript).toEqual([
      { player: 'Ana', type: 'join', name: 'Ana', caps: ['strokeDelta'] },
      { player: 'Beto', type: 'join', name: 'Beto', caps: ['strokeDelta'] },
      { player: 'Carla', type: 'join', name: 'Carla', caps: ['strokeDelta'] },
      { player: 'Dani', type: 'join', name: 'Dani', caps: ['strokeDelta'] },
      { player: 'Ana', type: 'start' },
      { player: 'Beto', type: 'ready' },
      { player: 'Carla', type: 'ready' },
      { player: 'Dani', type: 'ready' },
      { player: 'Ana', type: 'ready' },
      { player: 'Beto', type: 'clue', text: 'Italia' },
      { player: 'Carla', type: 'clue', text: 'Queso' },
      { player: 'Dani', type: 'clue', text: 'Horno' },
      { player: 'Ana', type: 'clue', text: 'Masa' },
      { player: 'Beto', type: 'vote', target: 'p1' },
      { player: 'Carla', type: 'vote', target: 'p1' },
      { player: 'Dani', type: 'vote', target: 'p1' },
      { player: 'Ana', type: 'vote', target: 'p2' },
      { player: 'Ana', type: 'guess', word: 'Ensalada' },
      { player: 'Ana', type: 'nextRound' },
    ]);
  });
});
