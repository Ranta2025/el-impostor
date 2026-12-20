import { act, cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import App from '../src/App';
import { SESSION_STORAGE_KEY, loadSession, saveSession } from '../src/session';
import { FakeSocket } from './fakeSocket';

let sockets: FakeSocket[] = [];

function jsonResponse(body: unknown, status: number): Response {
  return {
    ok: status >= 200 && status < 300,
    status,
    json: async () => body,
  } as unknown as Response;
}

describe('App shell (S11)', () => {
  beforeEach(() => {
    sockets = [];
    window.localStorage.clear();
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

  afterEach(() => {
    cleanup();
    vi.unstubAllGlobals();
    window.localStorage.clear();
  });

  it('creates a room from home, saves the session and shows the RoomView debug shell', async () => {
    const fetchMock = vi.fn(async () => jsonResponse({ code: 'ABC234' }, 201));
    vi.stubGlobal('fetch', fetchMock);

    render(<App />);
    fireEvent.change(screen.getByLabelText('Tu nombre'), { target: { value: ' Ana ' } });
    fireEvent.click(screen.getByRole('button', { name: 'Crear sala' }));

    await waitFor(() => expect(sockets).toHaveLength(1));
    expect(fetchMock).toHaveBeenCalledTimes(1);
    const socket = sockets[0]!;
    expect(socket.url).toMatch(/\/api\/rooms\/ABC234\/ws$/);

    act(() => {
      socket.open();
      socket.message({
        type: 'joined',
        code: 'ABC234',
        playerId: 'p1',
        token: 'tok123',
        you: { id: 'p1', name: 'Ana' },
        hostId: 'p1',
        started: false,
      });
      socket.message({
        type: 'lobby',
        code: 'ABC234',
        hostId: 'p1',
        started: false,
        players: [{ id: 'p1', name: 'Ana', connected: true }],
        settings: { mode: 'classic', categories: ['comida'], impostors: 1, hint: true, rounds: 5 },
      });
    });

    await waitFor(() => {
      const view = screen.getByTestId('room-view').textContent ?? '';
      expect(view).toContain('"code": "ABC234"');
      expect(view).toContain('"name": "Ana"');
    });
    expect(loadSession()).toEqual({ code: 'ABC234', playerId: 'p1', token: 'tok123', name: 'Ana' });

    fireEvent.click(screen.getByRole('button', { name: 'Salir' }));
    expect(loadSession()).toBeNull();
    expect(socket.closed?.code).toBe(1000);
    expect(screen.getByLabelText('Tu nombre')).toBeTruthy();
  });

  it('auto-rejoins a stored session on load with its token after checking the room', async () => {
    saveSession({ code: 'XYZ789', playerId: 'p9', token: 'tok9', name: 'Dani' });
    const fetchMock = vi.fn(async () => jsonResponse({ exists: true, players: 0, started: false }, 200));
    vi.stubGlobal('fetch', fetchMock);

    render(<App />);
    await waitFor(() => expect(sockets).toHaveLength(1));
    expect(fetchMock).toHaveBeenCalledTimes(1);
    const socket = sockets[0]!;
    expect(socket.url).toMatch(/\/api\/rooms\/XYZ789\/ws$/);

    act(() => socket.open());
    expect(socket.sentJson()).toEqual([{ type: 'join', name: 'Dani', token: 'tok9' }]);
    expect(window.localStorage.getItem(SESSION_STORAGE_KEY)).not.toBeNull();
  });

  it('clears an expired stored session instead of reconnecting', async () => {
    saveSession({ code: 'QWE234', playerId: 'p9', token: 'tok9', name: 'Dani' });
    vi.stubGlobal(
      'fetch',
      vi.fn(async () => jsonResponse({ error: { code: 'not_found', message: 'No existe esa sala' } }, 404)),
    );

    render(<App />);
    await waitFor(() => {
      expect(screen.getByRole('alert').textContent).toContain('No existe esa sala');
    });
    expect(loadSession()).toBeNull();
    expect(sockets).toHaveLength(0);
  });
});
