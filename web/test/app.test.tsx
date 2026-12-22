import { act, cleanup, fireEvent, render, screen, waitFor, within } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import App from '../src/App';
import { ANDROID_APK_URL } from '../src/screens/HomeScreen';
import { NAME_STORAGE_KEY } from '../src/prefs';
import { SESSION_STORAGE_KEY, loadSession, saveSession } from '../src/session';
import { THEME_STORAGE_KEY } from '../src/theme';
import { FakeSocket } from './fakeSocket';

let sockets: FakeSocket[] = [];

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
];

function roomFetch(): ReturnType<typeof vi.fn> {
  return vi.fn(async (input: RequestInfo | URL, init?: RequestInit) => {
    const url = String(input);
    if (url.endsWith('/api/categories')) return jsonResponse(CATEGORIES);
    if (url.endsWith('/api/rooms') && init?.method === 'POST') {
      return jsonResponse({ code: 'ABC234' }, 201);
    }
    if (url.endsWith('/api/rooms/XYZ789')) {
      return jsonResponse({ exists: true, players: 0, started: false });
    }
    return jsonResponse({ error: { code: 'not_found', message: 'No existe esa sala' } }, 404);
  });
}

function joinedAndLobby(socket: FakeSocket, name = 'Ana'): void {
  socket.message({
    type: 'joined',
    code: 'ABC234',
    playerId: 'p1',
    token: 'tok123',
    you: { id: 'p1', name },
    hostId: 'p1',
    started: false,
  });
  socket.message({
    type: 'lobby',
    code: 'ABC234',
    hostId: 'p1',
    started: false,
    players: [
      { id: 'p1', name, connected: true },
      { id: 'p2', name: 'Beto', connected: true },
      { id: 'p3', name: 'Carla', connected: true },
    ],
    settings: { mode: 'classic', categories: ['comida'], impostors: 1, hint: true, rounds: 5 },
  });
}

describe('App screens and session flows (S12)', () => {
  beforeEach(() => {
    sockets = [];
    window.localStorage.clear();
    window.history.replaceState({}, '', '/');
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
    window.history.replaceState({}, '', '/');
  });

  it('creates a room from home, saves the session, shows the lobby and confirms leaving', async () => {
    const fetchMock = roomFetch();
    vi.stubGlobal('fetch', fetchMock);

    render(<App />);
    fireEvent.change(screen.getByLabelText('Tu nombre'), { target: { value: ' Ana ' } });
    await waitFor(() => expect(window.localStorage.getItem(NAME_STORAGE_KEY)).toBe('Ana'));
    fireEvent.click(screen.getByRole('button', { name: 'Crear sala' }));

    await waitFor(() => expect(sockets).toHaveLength(1));
    const socket = sockets[0]!;
    expect(socket.url).toMatch(/\/api\/rooms\/ABC234\/ws$/);

    act(() => {
      socket.open();
      joinedAndLobby(socket);
    });

    await waitFor(() => expect(screen.getByText('ABC234')).toBeTruthy());
    expect(screen.getAllByText('Ana').length).toBeGreaterThan(0);
    expect(loadSession()).toEqual({ code: 'ABC234', playerId: 'p1', token: 'tok123', name: 'Ana' });

    fireEvent.click(screen.getByRole('button', { name: 'Salir de la sala' }));
    const dialog = screen.getByRole('dialog', { name: '¿Salir de la sala?' });
    expect(within(dialog).getByText('Si salís, se cierra la sala para todos.')).toBeTruthy();
    fireEvent.click(within(dialog).getByRole('button', { name: 'Cancelar' }));
    expect(screen.queryByRole('dialog')).toBeNull();
    expect(loadSession()).not.toBeNull();
    expect(socket.closed).toBeNull();

    fireEvent.click(screen.getByRole('button', { name: 'Salir de la sala' }));
    const confirmDialog = screen.getByRole('dialog', { name: '¿Salir de la sala?' });
    fireEvent.click(within(confirmDialog).getByRole('button', { name: 'Salir' }));
    expect(socket.sentJson()).toContainEqual({ type: 'leave' });
    expect(loadSession()).toBeNull();
    expect(socket.closed?.code).toBe(1000);
    expect((screen.getByLabelText('Tu nombre') as HTMLInputElement).value).toBe('Ana');
  });

  it('keeps the existing guest leave copy and sends leave', async () => {
    vi.stubGlobal('fetch', roomFetch());
    render(<App />);
    fireEvent.change(screen.getByLabelText('Tu nombre'), { target: { value: 'Beto' } });
    fireEvent.click(screen.getByRole('button', { name: 'Crear sala' }));
    await waitFor(() => expect(sockets).toHaveLength(1));
    const socket = sockets[0]!;
    act(() => {
      socket.open();
      socket.message({
        type: 'joined',
        code: 'ABC234',
        playerId: 'p2',
        token: 'tok123',
        you: { id: 'p2', name: 'Beto' },
        hostId: 'p1',
        started: false,
      });
      socket.message({
        type: 'lobby',
        code: 'ABC234',
        hostId: 'p1',
        started: false,
        players: [
          { id: 'p1', name: 'Ana', connected: true },
          { id: 'p2', name: 'Beto', connected: true },
          { id: 'p3', name: 'Carla', connected: true },
        ],
        settings: { mode: 'classic', categories: ['comida'], impostors: 1, hint: true, rounds: 5 },
      });
    });
    await waitFor(() => expect(screen.getByText('ABC234')).toBeTruthy());
    fireEvent.click(screen.getByRole('button', { name: 'Salir de la sala' }));
    const dialog = screen.getByRole('dialog', { name: '¿Salir de la sala?' });
    expect(within(dialog).getByText('Podés volver a entrar con el código de la sala.')).toBeTruthy();
    expect(within(dialog).queryByText('Si salís, se cierra la sala para todos.')).toBeNull();
    fireEvent.click(within(dialog).getByRole('button', { name: 'Salir' }));
    expect(socket.sentJson()).toContainEqual({ type: 'leave' });
    expect(loadSession()).toBeNull();
  });

  it('returns home with a notice when the host closes the room', async () => {
    vi.stubGlobal('fetch', roomFetch());
    render(<App />);
    fireEvent.change(screen.getByLabelText('Tu nombre'), { target: { value: 'Ana' } });
    fireEvent.click(screen.getByRole('button', { name: 'Crear sala' }));
    await waitFor(() => expect(sockets).toHaveLength(1));
    const socket = sockets[0]!;
    act(() => {
      socket.open();
      joinedAndLobby(socket);
    });
    await waitFor(() => expect(screen.getByText('ABC234')).toBeTruthy());
    expect(loadSession()).not.toBeNull();

    act(() => {
      socket.message({
        type: 'roomClosed',
        reason: 'host_left',
        message: 'El anfitrión cerró la sala.',
      });
    });
    await waitFor(() => {
      expect(screen.getByRole('alert').textContent).toContain('El anfitrión cerró la sala.');
    });
    expect(screen.getByRole('button', { name: 'Crear sala' })).toBeTruthy();
    expect(loadSession()).toBeNull();
    expect(socket.closed?.code).toBe(1000);
  });

  it('updates the lobby list when players disconnect or leave', async () => {
    vi.stubGlobal('fetch', roomFetch());
    render(<App />);
    fireEvent.change(screen.getByLabelText('Tu nombre'), { target: { value: 'Ana' } });
    fireEvent.click(screen.getByRole('button', { name: 'Crear sala' }));
    await waitFor(() => expect(sockets).toHaveLength(1));
    const socket = sockets[0]!;
    act(() => {
      socket.open();
      joinedAndLobby(socket);
    });
    await waitFor(() => expect(screen.getByText('Beto')).toBeTruthy());

    act(() => {
      socket.message({
        type: 'lobby',
        code: 'ABC234',
        hostId: 'p1',
        started: false,
        players: [
          { id: 'p1', name: 'Ana', connected: true },
          { id: 'p2', name: 'Beto', connected: false },
          { id: 'p3', name: 'Carla', connected: true },
        ],
        settings: { mode: 'classic', categories: ['comida'], impostors: 1, hint: true, rounds: 5 },
      });
    });
    await waitFor(() => expect(screen.getByLabelText('Desconectado')).toBeTruthy());

    act(() => {
      socket.message({
        type: 'lobby',
        code: 'ABC234',
        hostId: 'p1',
        started: false,
        players: [
          { id: 'p1', name: 'Ana', connected: true },
          { id: 'p3', name: 'Carla', connected: true },
        ],
        settings: { mode: 'classic', categories: ['comida'], impostors: 1, hint: true, rounds: 5 },
      });
      socket.message({ type: 'system', text: 'Beto salió de la sala', at: 1000 });
    });
    await waitFor(() => expect(screen.queryByText('Beto')).toBeNull());
  });

  it('auto-rejoins a stored session on load with its token after checking the room', async () => {
    saveSession({ code: 'XYZ789', playerId: 'p9', token: 'tok9', name: 'Dani' });
    const fetchMock = roomFetch();
    vi.stubGlobal('fetch', fetchMock);

    render(<App />);
    await waitFor(() => expect(sockets).toHaveLength(1));
    expect(fetchMock).toHaveBeenCalledWith(
      expect.stringContaining('/api/rooms/XYZ789'),
      expect.anything(),
    );
    const socket = sockets[0]!;
    expect(socket.url).toMatch(/\/api\/rooms\/XYZ789\/ws$/);

    act(() => socket.open());
    expect(socket.sentJson()).toEqual([{ type: 'join', name: 'Dani', token: 'tok9', caps: ['strokeDelta'] }]);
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

  it('pre-fills the room code from ?sala= and remembers the player name', () => {
    window.localStorage.setItem(NAME_STORAGE_KEY, 'Dani');
    window.history.replaceState({}, '', '/?sala=xyz789');
    vi.stubGlobal('fetch', roomFetch());
    render(<App />);
    expect((screen.getByLabelText('Tu nombre') as HTMLInputElement).value).toBe('Dani');
    expect((screen.getByLabelText('Código de sala') as HTMLInputElement).value).toBe('XYZ789');
  });

  it('shows unread chat, sends chat, shows error toasts and the reconnecting banner', async () => {
    vi.stubGlobal('fetch', roomFetch());
    render(<App />);
    fireEvent.change(screen.getByLabelText('Tu nombre'), { target: { value: 'Ana' } });
    fireEvent.click(screen.getByRole('button', { name: 'Crear sala' }));
    await waitFor(() => expect(sockets).toHaveLength(1));
    const socket = sockets[0]!;
    act(() => {
      socket.open();
      joinedAndLobby(socket);
    });
    await waitFor(() => expect(screen.getByText('ABC234')).toBeTruthy());

    act(() => {
      socket.message({ type: 'chat', playerId: 'p2', name: 'Beto', text: 'hola', at: 1000 });
    });
    await waitFor(() => expect(screen.getByRole('button', { name: /Chat/ }).textContent).toContain('1'));
    fireEvent.click(screen.getByRole('button', { name: /Chat/ }));
    expect(screen.getByRole('dialog', { name: 'Chat' })).toBeTruthy();
    expect(screen.getByRole('button', { name: /Chat/ }).textContent).not.toContain('1');
    fireEvent.change(screen.getByLabelText('Mensaje'), { target: { value: 'buenas' } });
    fireEvent.click(screen.getByRole('button', { name: 'Enviar' }));
    expect(socket.sentJson()).toContainEqual({ type: 'chat', text: 'buenas' });
    fireEvent.click(screen.getByRole('button', { name: 'Cerrar chat' }));

    act(() => {
      socket.message({ type: 'error', code: 'rate_limited', message: '' });
    });
    expect(screen.getByRole('alert').textContent).toContain(
      'Demasiados mensajes seguidos. Esperá un momento.',
    );
    fireEvent.click(screen.getByRole('button', { name: 'Cerrar aviso' }));
    expect(screen.queryByRole('alert')).toBeNull();

    act(() => socket.serverClose());
    await waitFor(() => {
      const banner = screen.getByText(/Se perdió la conexión/);
      expect(banner.getAttribute('role')).toBe('status');
      expect(banner.textContent).toContain('reconectando');
      expect(banner.textContent).toContain('intento 1');
    });
  });

  it('switches theme from the picker and persists it in localStorage', async () => {
    vi.stubGlobal('fetch', roomFetch());
    render(<App />);
    expect(document.documentElement.getAttribute('data-theme')).toBe('aurora');
    fireEvent.click(screen.getByRole('button', { name: 'Tema' }));
    const dialog = screen.getByRole('dialog', { name: 'Tema' });
    fireEvent.click(within(dialog).getByRole('button', { name: /Chicle/ }));
    expect(document.documentElement.getAttribute('data-theme')).toBe('chicle');
    expect(window.localStorage.getItem(THEME_STORAGE_KEY)).toBe('chicle');
    fireEvent.click(within(dialog).getByRole('button', { name: 'Cerrar' }));
    expect(screen.queryByRole('dialog', { name: 'Tema' })).toBeNull();
  });
});

describe('android download', () => {
  it('offers the latest Android APK from the home screen', () => {
    render(<App />);
    const link = screen.getByRole('link', { name: /App para Android/i });
    expect(link.getAttribute('href')).toBe(ANDROID_APK_URL);
    expect(ANDROID_APK_URL).toBe(
      'https://github.com/Ranta2025/el-impostor/releases/latest/download/el-impostor.apk',
    );
    expect(screen.getByText(/Descargá la última versión/i)).toBeTruthy();
  });
});

describe('App audit fixes', () => {
  beforeEach(() => {
    sockets = [];
    window.localStorage.clear();
    window.history.replaceState({}, '', '/');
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

  async function mount(fetchMock: ReturnType<typeof vi.fn>): Promise<FakeSocket> {
    vi.stubGlobal('fetch', fetchMock);
    saveSession({ code: 'XYZ789', playerId: 'p1', token: 'tok123', name: 'Ana' });
    render(<App />);
    await waitFor(() => expect(sockets).toHaveLength(1));
    return sockets[0]!;
  }

  it('F4: shows the replaced notice, keeps the session and reconnects with Usar acá', async () => {
    const socket = await mount(roomFetch());
    act(() => {
      socket.open();
      joinedAndLobby(socket);
      socket.serverClose(4001);
    });
    expect(screen.getByText('Abriste la sala en otro lugar')).toBeTruthy();
    expect(loadSession()).not.toBeNull();
    fireEvent.click(screen.getByRole('button', { name: 'Usar acá' }));
    expect(sockets).toHaveLength(2);
    act(() => {
      sockets[1]!.open();
      joinedAndLobby(sockets[1]!);
    });
    expect(screen.queryByText('Abriste la sala en otro lugar')).toBeNull();
  });

  it('F4: returns home with the message when the room is gone', async () => {
    let gone = false;
    const socket = await mount(
      vi.fn(async () =>
        gone
          ? jsonResponse({ error: { code: 'not_found', message: 'No existe esa sala' } }, 404)
          : jsonResponse({ exists: true, players: 1, started: false }),
      ),
    );
    gone = true;
    act(() => socket.serverClose());
    await waitFor(() => expect(screen.getByText('No existe esa sala')).toBeTruthy());
    expect(screen.getByLabelText('Tu nombre')).toBeTruthy();
    expect(loadSession()).toBeNull();
  });
});
