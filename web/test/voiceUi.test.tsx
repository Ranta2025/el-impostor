import { act, cleanup, fireEvent, render, screen, waitFor } from '@testing-library/react';
import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import App from '../src/App';
import type { VoicePeerConfig } from '../src/net/voice';
import { FakePeerConnection, FakeStream, FakeTrack, flushPromises } from './voiceFakes';
import { FakeSocket } from './fakeSocket';

let sockets: FakeSocket[] = [];
let peers: FakePeerConnection[] = [];
let getUserMedia: ReturnType<typeof vi.fn>;
let stream: FakeStream;

function jsonResponse(body: unknown, status = 200): Response {
  return {
    ok: status >= 200 && status < 300,
    status,
    json: async () => body,
  } as unknown as Response;
}

function roomFetch(): ReturnType<typeof vi.fn> {
  return vi.fn(async (input: RequestInfo | URL, init?: RequestInit) => {
    const url = String(input);
    if (url.endsWith('/api/categories')) {
      return jsonResponse([{ id: 'comida', name: 'Comida', wordCount: 20 }]);
    }
    if (url.endsWith('/api/rooms') && init?.method === 'POST') {
      return jsonResponse({ code: 'ABC234' }, 201);
    }
    return jsonResponse({ error: { code: 'not_found', message: 'No existe esa sala' } }, 404);
  });
}

function stubMediaDevices(value: { getUserMedia: ReturnType<typeof vi.fn> }): void {
  Object.defineProperty(window.navigator, 'mediaDevices', {
    value,
    configurable: true,
  });
}

function joinedAndLobby(
  socket: FakeSocket,
  options: { voice?: Array<{ playerId: string; muted: boolean }> } = {},
): void {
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
    players: [
      { id: 'p1', name: 'Ana', connected: true },
      { id: 'p2', name: 'Beto', connected: true },
      { id: 'p3', name: 'Carla', connected: true },
    ],
    settings: { mode: 'classic', categories: ['comida'], impostors: 1, hint: true, rounds: 5 },
    ...(options.voice === undefined ? {} : { voice: options.voice }),
  });
}

async function enterRoom(): Promise<void> {
  fireEvent.change(screen.getByLabelText('Tu nombre'), { target: { value: 'Ana' } });
  fireEvent.click(screen.getByRole('button', { name: 'Crear sala' }));
  await waitFor(() => expect(sockets).toHaveLength(1));
  act(() => {
    sockets[0]!.open();
  });
  await waitFor(() => expect(screen.getByLabelText('Salir de la sala')).toBeTruthy());
}

describe('Voice UI and room wiring (S45)', () => {
  beforeEach(() => {
    sockets = [];
    peers = [];
    window.localStorage.clear();
    window.history.replaceState({}, '', '/');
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
    stream = new FakeStream([new FakeTrack()]);
    getUserMedia = vi.fn(async () => stream);
    stubMediaDevices({ getUserMedia });
    vi.stubGlobal(
      'RTCPeerConnection',
      class extends FakePeerConnection {
        constructor(config: VoicePeerConfig) {
          super(config, true);
          peers.push(this);
        }
      },
    );
  });

  afterEach(() => {
    cleanup();
    vi.unstubAllGlobals();
    Object.defineProperty(window.navigator, 'mediaDevices', {
      value: undefined,
      configurable: true,
    });
    window.localStorage.clear();
  });

  it('joins voice, shows status chips, data usage, mute, failure and leaves', async () => {
    render(<App />);
    await enterRoom();
    const socket = sockets[0]!;
    act(() => joinedAndLobby(socket));

    await waitFor(() => expect(screen.getByRole('button', { name: 'Activar voz' })).toBeTruthy());
    expect(screen.getByText(/datos móviles/i)).toBeTruthy();
    expect(screen.queryByRole('button', { name: 'Salir de la voz' })).toBeNull();

    fireEvent.click(screen.getByRole('button', { name: 'Activar voz' }));
    await waitFor(() => expect(socket.sentJson()).toContainEqual({ type: 'voiceJoin' }));
    expect(getUserMedia).toHaveBeenCalledWith({
      audio: {
        echoCancellation: true,
        noiseSuppression: true,
        autoGainControl: true,
      },
    });
    await waitFor(() => expect(screen.getByRole('button', { name: 'Silenciar' })).toBeTruthy());
    expect(screen.getByRole('button', { name: 'Salir de la voz' })).toBeTruthy();
    expect(screen.getByText(/≈ 0\.0 MB/)).toBeTruthy();

    act(() => {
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
        voice: [
          { playerId: 'p1', muted: false },
          { playerId: 'p2', muted: false },
        ],
      });
    });
    await waitFor(() => expect(screen.getByText('conectando')).toBeTruthy());
    expect(peers).toHaveLength(1);
    expect(peers[0]?.offers).toBe(0);

    act(() => {
      peers[0]?.markConnected();
    });
    await waitFor(() => expect(screen.getAllByText('con voz')).toHaveLength(2));

    const sentBefore = socket.sentJson().length;
    act(() => {
      socket.message({
        type: 'voiceSignal',
        from: 'p2',
        data: { kind: 'offer', sdp: 'remote-offer' },
      });
    });
    await flushPromises();
    await waitFor(() => {
      expect(socket.sentJson().slice(sentBefore)).toContainEqual({
        type: 'voiceSignal',
        to: 'p2',
        data: { kind: 'answer', sdp: 'fake-answer-1' },
      });
    });

    fireEvent.click(screen.getByRole('button', { name: 'Silenciar' }));
    expect(socket.sentJson()).toContainEqual({ type: 'voiceMute', muted: true });
    await waitFor(() => expect(screen.getByRole('button', { name: 'Activar micrófono' })).toBeTruthy());
    expect(stream.tracks[0]?.enabled).toBe(false);

    act(() => {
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
        voice: [
          { playerId: 'p1', muted: true },
          { playerId: 'p2', muted: false },
        ],
      });
    });
    await waitFor(() => expect(screen.getByText('silenciado')).toBeTruthy());

    fireEvent.click(screen.getByRole('button', { name: 'Activar micrófono' }));
    expect(socket.sentJson()).toContainEqual({ type: 'voiceMute', muted: false });
    await waitFor(() => expect(screen.getByRole('button', { name: 'Silenciar' })).toBeTruthy());

    // F15: the failure is shown only once the recovery window is over.
    vi.useFakeTimers();
    await act(async () => {
      peers[0]?.markIceFailed();
      await vi.advanceTimersByTimeAsync(60_000);
    });
    vi.useRealTimers();
    await waitFor(() =>
      expect(screen.getByText('No se pudo conectar el audio con Beto')).toBeTruthy(),
    );
    expect(screen.getByText('sin audio')).toBeTruthy();

    fireEvent.click(screen.getByRole('button', { name: 'Salir de la voz' }));
    expect(socket.sentJson()).toContainEqual({ type: 'voiceLeave' });
    await waitFor(() => expect(screen.getByRole('button', { name: 'Activar voz' })).toBeTruthy());
    expect(screen.queryByRole('button', { name: 'Salir de la voz' })).toBeNull();
    expect(peers[0]?.closed).toBe(true);
    expect(stream.tracks[0]?.stopped).toBe(true);
  });

  it('shows the Spanish microphone permission error when getUserMedia is denied', async () => {
    stubMediaDevices({
      getUserMedia: vi.fn(async () => {
        throw new DOMException('Permission denied', 'NotAllowedError');
      }),
    });
    render(<App />);
    await enterRoom();
    const socket = sockets[0]!;
    act(() => joinedAndLobby(socket));

    fireEvent.click(await screen.findByRole('button', { name: 'Activar voz' }));
    await waitFor(() =>
      expect(screen.getByRole('alert').textContent).toContain(
        'No pudimos usar el micrófono. Dale permiso en el navegador.',
      ),
    );
    expect(socket.sentJson()).not.toContainEqual({ type: 'voiceJoin' });
    expect(screen.getByRole('button', { name: 'Activar voz' })).toBeTruthy();
  });

  it('sends voiceLeave when the server lists me in voice but local voice is inactive', async () => {
    render(<App />);
    await enterRoom();
    const socket = sockets[0]!;
    act(() => {
      joinedAndLobby(socket, { voice: [{ playerId: 'p1', muted: false }] });
    });
    await waitFor(() => expect(socket.sentJson()).toContainEqual({ type: 'voiceLeave' }));
    expect(peers).toEqual([]);

    act(() => {
      socket.message({ type: 'error', code: 'voice_full', message: '' });
    });
    expect(screen.getByRole('alert').textContent).toContain('La voz está llena (máximo 8).');
  });
});
