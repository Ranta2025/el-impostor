import { useEffect, useMemo, useRef, useState } from 'react';
import { ApiError, createRoom, getRoomInfo } from './net/api';
import { RoomClient } from './net/RoomClient';
import { clearSession, clearSessionOnServerError, loadSession, saveSession } from './session';
import {
  createInitialState,
  errorMessageEs,
  roomReducer,
  selectRoomView,
  type RoomState,
} from './state/roomState';

const ROOM_CODE_PATTERN = /^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$/;

function connectionLabel(connection: RoomState['connection']): string {
  switch (connection) {
    case 'idle':
      return 'Sin conectar';
    case 'connecting':
      return 'Conectando…';
    case 'connected':
      return 'Conectado';
    case 'reconnecting':
      return 'Reconectando…';
    case 'closed':
      return 'Desconectado';
  }
}

export default function App() {
  const [roomState, setRoomState] = useState<RoomState>(() => createInitialState());
  const [active, setActive] = useState(false);
  const [name, setName] = useState('');
  const [code, setCode] = useState('');
  const [homeError, setHomeError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const clientRef = useRef<RoomClient | null>(null);
  const view = useMemo(() => selectRoomView(roomState), [roomState]);

  const connectToRoom = (roomCode: string, playerName: string, token?: string): void => {
    clientRef.current?.close();
    const client = new RoomClient();
    clientRef.current = client;
    client.subscribe((event) => {
      if (event.type === 'joined') {
        saveSession({
          code: event.code,
          playerId: event.playerId,
          token: event.token,
          name: event.you.name,
        });
      }
      if (event.type === 'error' && clearSessionOnServerError(event)) {
        setHomeError(errorMessageEs(event.code, event.message));
        client.close();
        if (clientRef.current === client) clientRef.current = null;
        setRoomState(createInitialState());
        setActive(false);
        return;
      }
      setRoomState((previous) => roomReducer(previous, event));
    });
    setRoomState(createInitialState());
    setActive(true);
    client.connect(roomCode, playerName, token);
  };

  useEffect(() => {
    let cancelled = false;
    const restore = async (): Promise<void> => {
      const session = loadSession();
      if (session !== null) {
        setName(session.name);
        setCode(session.code);
        try {
          const info = await getRoomInfo(session.code);
          if (cancelled) return;
          if (!info.exists) {
            clearSession();
            setHomeError(errorMessageEs('not_found'));
            return;
          }
        } catch (error) {
          if (cancelled) return;
          if (error instanceof ApiError && (error.status === 404 || error.code === 'not_found')) {
            clearSession();
            setHomeError(errorMessageEs('not_found', error.message));
            return;
          }
          // Network failure: let the socket reconnect flow recover.
        }
        if (cancelled) return;
        connectToRoom(session.code, session.name, session.token);
        return;
      }
      if (typeof location !== 'undefined') {
        const fromUrl = new URLSearchParams(location.search).get('sala');
        if (fromUrl !== null && fromUrl.length > 0) setCode(fromUrl.trim().toUpperCase());
      }
    };
    void restore();
    return () => {
      cancelled = true;
      clientRef.current?.close();
      clientRef.current = null;
    };
  }, []);

  const trimmedName = name.trim();
  const trimmedCode = code.trim().toUpperCase();

  const handleCreate = async (): Promise<void> => {
    if (trimmedName.length === 0 || busy) return;
    setBusy(true);
    setHomeError(null);
    try {
      const roomCode = await createRoom();
      setCode(roomCode);
      connectToRoom(roomCode, trimmedName);
    } catch (error) {
      setHomeError(error instanceof Error ? error.message : 'No se pudo crear la sala');
    } finally {
      setBusy(false);
    }
  };

  const handleJoin = (): void => {
    if (trimmedName.length === 0 || !ROOM_CODE_PATTERN.test(trimmedCode)) return;
    setHomeError(null);
    connectToRoom(trimmedCode, trimmedName);
  };

  const handleLeave = (): void => {
    clearSession();
    clientRef.current?.close();
    clientRef.current = null;
    setRoomState(createInitialState());
    setActive(false);
    setHomeError(null);
  };

  if (active) {
    return (
      <main className="shell">
        <header className="shell-header">
          <h1>Sala {view.code ?? '…'}</h1>
          <span className={`status status-${view.connection}`}>
            {connectionLabel(view.connection)}
          </span>
        </header>
        {view.reconnecting ? (
          <p role="status" className="banner">
            Se perdió la conexión; reconectando (intento {view.reconnectAttempt})…
          </p>
        ) : null}
        {view.error !== null ? (
          <p role="alert" className="error">
            {view.error.message}
          </p>
        ) : null}
        <button type="button" onClick={handleLeave}>
          Salir
        </button>
        <pre data-testid="room-view">{JSON.stringify(view, null, 2)}</pre>
      </main>
    );
  }

  return (
    <main className="shell">
      <h1>El Impostor</h1>
      <p>Jugá online con amigos. Creá una sala o unite con un código.</p>
      {homeError !== null ? (
        <p role="alert" className="error">
          {homeError}
        </p>
      ) : null}
      <div className="field">
        <label htmlFor="player-name">Tu nombre</label>
        <input
          id="player-name"
          value={name}
          maxLength={16}
          autoComplete="nickname"
          onChange={(event) => setName(event.target.value)}
        />
      </div>
      <div className="field">
        <button type="button" onClick={() => void handleCreate()} disabled={trimmedName.length === 0 || busy}>
          Crear sala
        </button>
      </div>
      <div className="field">
        <label htmlFor="room-code">Código de sala</label>
        <input
          id="room-code"
          value={code}
          maxLength={6}
          autoCapitalize="characters"
          autoComplete="off"
          onChange={(event) => setCode(event.target.value.toUpperCase())}
        />
        <button
          type="button"
          onClick={handleJoin}
          disabled={trimmedName.length === 0 || !ROOM_CODE_PATTERN.test(trimmedCode)}
        >
          Unirme con código
        </button>
      </div>
    </main>
  );
}
