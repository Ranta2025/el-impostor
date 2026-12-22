import { useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import type { ClientMessage, RoomSettings } from '../../shared/protocol';
import { AppMark } from './components/AppMark';
import { ChatDrawer } from './components/ChatDrawer';
import { ErrorToast } from './components/ErrorToast';
import {
  LogoutIcon,
  PaletteIcon,
  SparkleIcon,
  StarIcon,
} from './components/icons';
import { LeaveConfirm } from './components/LeaveConfirm';
import { CluesRail, PlayersRail } from './components/TableRails';
import { ThemePicker } from './components/ThemePicker';
import { VoiceBar } from './components/VoiceBar';
import { ApiError, createRoom, getRoomInfo } from './net/api';
import { RoomClient, type ConnectionStatus } from './net/RoomClient';
import { useMediaQuery } from './media';
import { VoiceController, createInitialVoiceState, type VoiceState } from './net/voice';
import {
  ROOM_CODE_PATTERN,
  loadPlayerName,
  roomCodeFromSearch,
  savePlayerName,
} from './prefs';
import { AnswerScreen } from './screens/AnswerScreen';
import { CardScreen } from './screens/CardScreen';
import { CluesScreen } from './screens/CluesScreen';
import { DrawScreen } from './screens/DrawScreen';
import { EliminationScreen } from './screens/EliminationScreen';
import { FinalScreen } from './screens/FinalScreen';
import { HomeScreen } from './screens/HomeScreen';
import { LastChanceScreen } from './screens/LastChanceScreen';
import { LobbyScreen } from './screens/LobbyScreen';
import { MaestroScreen } from './screens/MaestroScreen';
import { QuestionRevealScreen } from './screens/QuestionRevealScreen';
import { QuestioningScreen } from './screens/QuestioningScreen';
import { ResultScreen } from './screens/ResultScreen';
import { VoteScreen } from './screens/VoteScreen';
import { clearSession, clearSessionOnServerError, loadSession, saveSession } from './session';
import {
  createInitialState,
  errorMessageEs,
  roomReducer,
  selectRoomView,
  type RoomState,
} from './state/roomState';
import { applyTheme, loadThemeId, saveThemeId } from './theme';

function connectionLabel(connection: ConnectionStatus): string {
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

function initialCodeFromUrl(): string {
  try {
    return typeof location !== 'undefined' ? roomCodeFromSearch(location.search) : '';
  } catch {
    return '';
  }
}

export default function App() {
  const [roomState, setRoomState] = useState<RoomState>(() => createInitialState());
  const [active, setActive] = useState(false);
  const [name, setName] = useState(() => loadPlayerName());
  const [code, setCode] = useState(() => initialCodeFromUrl());
  const [homeError, setHomeError] = useState<string | null>(null);
  const [busy, setBusy] = useState(false);
  const [themeId, setThemeId] = useState(() => loadThemeId());
  const [themeOpen, setThemeOpen] = useState(false);
  const [leaveOpen, setLeaveOpen] = useState(false);
  const [dismissedRevealKey, setDismissedRevealKey] = useState<string | null>(null);
  const [voiceState, setVoiceState] = useState<VoiceState>(() => createInitialVoiceState());
  const clientRef = useRef<RoomClient | null>(null);
  const voiceRef = useRef<VoiceController | null>(null);
  const voiceUnsubRef = useRef<(() => void) | null>(null);
  const view = useMemo(() => selectRoomView(roomState), [roomState]);
  const wide = useMediaQuery('(min-width: 1000px)');

  useEffect(() => {
    applyTheme(themeId);
  }, [themeId]);

  useEffect(() => {
    savePlayerName(name);
  }, [name]);

  useEffect(() => {
    if (view.error === null) return;
    const timer = setTimeout(() => {
      setRoomState((previous) => roomReducer(previous, { type: 'clearError' }));
    }, 6000);
    return () => clearTimeout(timer);
  }, [view.error]);

  const teardownVoice = (): void => {
    voiceUnsubRef.current?.();
    voiceUnsubRef.current = null;
    voiceRef.current?.dispose();
    voiceRef.current = null;
  };

  const resetVoice = (): void => {
    teardownVoice();
    setVoiceState(createInitialVoiceState());
  };

  const connectToRoom = (roomCode: string, playerName: string, token?: string): void => {
    setName(playerName);
    resetVoice();
    clientRef.current?.close();
    const client = new RoomClient();
    clientRef.current = client;
    const voice = new VoiceController({
      send: (message) => client.send(message),
    });
    voiceRef.current = voice;
    voiceUnsubRef.current = voice.subscribe((next) => setVoiceState(next));
    client.subscribe((event) => {
      if (event.type === 'voiceSignal') {
        voice.handleSignal(event.from, event.data);
        return;
      }
      if (event.type === 'joined') {
        saveSession({
          code: event.code,
          playerId: event.playerId,
          token: event.token,
          name: event.you.name,
        });
        setDismissedRevealKey(null);
      }
      if (event.type === 'roomClosed') {
        resetVoice();
        clearSession();
        client.close();
        if (clientRef.current === client) clientRef.current = null;
        setRoomState((previous) => roomReducer(previous, event));
        setActive(false);
        setLeaveOpen(false);
        setDismissedRevealKey(null);
        setCode('');
        setHomeError(
          event.message.trim().length > 0 ? event.message : 'El anfitrión cerró la sala.',
        );
        return;
      }
      if (event.type === 'replaced') {
        voice.leave();
      }
      if (event.type === 'roomNotFound') {
        resetVoice();
        clearSessionOnServerError({ code: 'not_found' });
        setHomeError(errorMessageEs('not_found'));
        client.close();
        if (clientRef.current === client) clientRef.current = null;
        setRoomState(createInitialState());
        setActive(false);
        setLeaveOpen(false);
        return;
      }
      if (event.type === 'error') {
        const sessionInvalid = clearSessionOnServerError(event);
        if (sessionInvalid || client.playerId === null) {
          resetVoice();
          setHomeError(errorMessageEs(event.code, event.message));
          client.close();
          if (clientRef.current === client) clientRef.current = null;
          setRoomState(createInitialState());
          setActive(false);
          setLeaveOpen(false);
          return;
        }
      }
      setRoomState((previous) => roomReducer(previous, event));
    });
    setRoomState(createInitialState());
    setActive(true);
    setLeaveOpen(false);
    setDismissedRevealKey(null);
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
      const fromUrl = initialCodeFromUrl();
      if (fromUrl.length > 0) setCode(fromUrl);
    };
    void restore();
    return () => {
      cancelled = true;
      teardownVoice();
      clientRef.current?.close();
      clientRef.current = null;
    };
  }, []);

  // A new game in the same room repeats round numbers, so forget old reveals.
  useEffect(() => {
    if (roomState.phase === 'lobby') setDismissedRevealKey(null);
  }, [roomState.phase]);

  useEffect(() => {
    if (!active) return;
    const voice = voiceRef.current;
    if (voice === null) return;
    voice.syncMembers(roomState.voice, roomState.playerId, roomState.players);
  }, [active, roomState.voice, roomState.playerId, roomState.players]);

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

  const send = (message: ClientMessage): void => {
    clientRef.current?.send(message);
  };

  const handleLeaveConfirmed = (): void => {
    send({ type: 'leave' });
    resetVoice();
    // A replaced tab leaves only itself: the session belongs to the other one.
    if (!roomState.replaced) clearSession();
    clientRef.current?.close();
    clientRef.current = null;
    setRoomState(createInitialState());
    setActive(false);
    setLeaveOpen(false);
    setHomeError(null);
    setDismissedRevealKey(null);
    setCode('');
  };

  const selectTheme = (id: string): void => {
    setThemeId(id);
    saveThemeId(id);
    applyTheme(id);
  };

  const updateChatOpen = (open: boolean): void => {
    setRoomState((previous) => roomReducer(previous, { type: 'chatVisibility', open }));
  };

  const clearRoomError = (): void => {
    setRoomState((previous) => roomReducer(previous, { type: 'clearError' }));
  };

  const skipStep = (): void => {
    const { phase, speakerId } = view.phase;
    send({ type: 'skip', phase, ...(speakerId ? { speakerId } : {}) });
  };

  const renderActiveScreen = (): ReactNode => {
    const phase = view.phase.phase;
    const eliminationKey =
      view.elimination === null
        ? null
        : `${view.elimination.round}:${view.elimination.playerId}`;
    const revealPhase =
      phase === 'lastChance' ||
      phase === 'clue' ||
      phase === 'ready' ||
      phase === 'draw' ||
      phase === 'answer' ||
      phase === 'questionReveal' ||
      phase === 'questioning' ||
      phase === 'maestro';
    const showReveal =
      eliminationKey !== null &&
      dismissedRevealKey !== eliminationKey &&
      revealPhase;

    if (phase === 'final' && view.final !== null) {
      return (
        <FinalScreen
          view={view}
          voiceState={voiceState}
          onPlayAgain={() => send({ type: 'playAgain' })}
        />
      );
    }
    if (phase === 'result' && view.result !== null) {
      return <ResultScreen view={view} voiceState={voiceState} onNextRound={() => send({ type: 'nextRound' })} />;
    }
    if (phase === 'lastChance') {
      if (showReveal) {
        return (
          <EliminationScreen
            view={view}
            onContinue={() => setDismissedRevealKey(eliminationKey)}
          />
        );
      }
      return (
        <LastChanceScreen
          view={view}
          onGuess={(word) => send({ type: 'guess', word })}
          onSkip={skipStep}
        />
      );
    }
    if (phase === 'maestro') {
      return (
        <MaestroScreen
          view={view}
          onDealCards={() => send({ type: 'dealCards' })}
        />
      );
    }
    if (phase === 'ready') {
      return (
        <CardScreen
          view={view}
          onReady={() => send({ type: 'ready' })}
          onSkip={skipStep}
        />
      );
    }
    if (phase === 'answer') {
      return (
        <AnswerScreen
          view={view}
          voiceState={voiceState}
          onNextAnswer={() => send({ type: 'nextAnswer' })}
        />
      );
    }
    if (phase === 'questionReveal') {
      return (
        <QuestionRevealScreen
          view={view}
          onNextAnswer={() => send({ type: 'nextAnswer' })}
        />
      );
    }
    if (phase === 'questioning') {
      return (
        <QuestioningScreen
          view={view}
          onGuessed={() => send({ type: 'infiltradoGuessed' })}
        />
      );
    }
    if (phase === 'draw') {
      return (
        <DrawScreen
          view={view}
          onStroke={(points) => send({ type: 'drawStroke', points })}
          onSkip={skipStep}
        />
      );
    }
    if (phase === 'clue') {
      if (showReveal) {
        return (
          <EliminationScreen
            view={view}
            onContinue={() => setDismissedRevealKey(eliminationKey)}
          />
        );
      }
      return (
        <CluesScreen
          view={view}
          voiceState={voiceState}
          onClue={(text) => send({ type: 'clue', text })}
          onSkip={skipStep}
        />
      );
    }
    if (phase === 'vote') {
      return (
        <VoteScreen
          view={view}
          voiceState={voiceState}
          onVote={(target) => send({ type: 'vote', target })}
          onCloseVote={() => send({ type: 'closeVote' })}
        />
      );
    }
    return (
      <LobbyScreen
        view={view}
        voiceState={voiceState}
        onSettings={(settings: RoomSettings) => send({ type: 'settings', ...settings })}
        onStart={() => send({ type: 'start' })}
      />
    );
  };

  const inGame = view.phase.phase !== 'lobby';

  const voiceControls = (inline: boolean): ReactNode => (
    <VoiceBar
      inline={inline}
      state={voiceState}
      onJoin={() => {
        void voiceRef.current?.join();
      }}
      onLeave={() => voiceRef.current?.leave()}
      onToggleMute={() => voiceRef.current?.setMuted(!voiceState.muted)}
    />
  );
  const chat = (
    <ChatDrawer
      docked={wide}
      chat={view.chat}
      open={roomState.chatOpen}
      onOpenChange={updateChatOpen}
      onSend={(text) => send({ type: 'chat', text })}
    />
  );
  const screenContent = roomState.replaced ? (
    <div className="panel waiting-panel" role="status">
      <p>Abriste la sala en otro lugar</p>
      <button type="button" className="pill-btn" onClick={() => clientRef.current?.resume()}>
        Usar acá
      </button>
    </div>
  ) : active ? (
    renderActiveScreen()
  ) : null;

  return (
    <div className="app">
      <div className="page-backdrop" aria-hidden="true">
        <span className="bg-grid" />
        <span className="bg-blob blob-a" />
        <span className="bg-blob blob-b" />
        <span className="bg-ring" />
        <span className="bg-star bg-star-a">
          <SparkleIcon />
        </span>
        <span className="bg-star bg-star-b">
          <StarIcon />
        </span>
        <span className="bg-star bg-star-c">
          <StarIcon />
        </span>
      </div>
      <main
        className={`shell${active ? ' room-shell' : ' home-shell'}${active && wide ? ' table-shell' : ''}`}
      >
        {active ? (
          <>
            <header className="top-bar room-top">
              <div className="brand">
                <span className="brand-mark" aria-hidden="true">
                  <AppMark />
                </span>
                <span className="brand-name">El Impostor</span>
              </div>
              <div className="top-actions">
                <span className="code-chip">Sala {view.code ?? '…'}</span>
                <span
                  className={`conn-dot ${view.connection === 'connected' ? 'on' : 'off'}`}
                  role="img"
                  aria-label={connectionLabel(view.connection)}
                />
                {wide ? null : voiceControls(false)}
                {wide ? null : chat}
                <button
                  type="button"
                  className="icon-btn nav-btn head-icon"
                  onClick={() => setThemeOpen(true)}
                >
                  <PaletteIcon />
                  <span className="nav-label">Tema</span>
                </button>
                <button
                  type="button"
                  className="icon-btn nav-btn head-icon"
                  aria-label="Salir de la sala"
                  onClick={() => setLeaveOpen(true)}
                >
                  <LogoutIcon />
                  <span className="nav-label">Salir</span>
                </button>
              </div>
            </header>

            {view.reconnecting ? (
              <p role="status" className="banner reconnecting-banner">
                Se perdió la conexión; reconectando (intento {view.reconnectAttempt})…
              </p>
            ) : null}

            {/* One tree for both layouts, so resizing never remounts the screen. */}
            <div className={wide ? 'table' : 'table-flat'}>
              {wide ? (
                <aside className="table-side" aria-label="Jugadores">
                  <PlayersRail view={view} voiceState={voiceState} />
                  {voiceControls(true)}
                </aside>
              ) : null}
              <div className="table-main">{screenContent}</div>
              {wide ? (
                <aside className="table-side" aria-label="Pistas y chat">
                  <h2 className="panel-title">Pistas y chat</h2>
                  <CluesRail view={view} />
                  {chat}
                </aside>
              ) : null}
            </div>

            {view.error !== null ? (
              <ErrorToast message={view.error.message} onDismiss={clearRoomError} />
            ) : null}
          </>
        ) : (
          <HomeScreen
            name={name}
            code={code}
            busy={busy}
            error={homeError}
            onNameChange={setName}
            onCodeChange={setCode}
            onCreate={() => void handleCreate()}
            onJoin={handleJoin}
            onOpenTheme={() => setThemeOpen(true)}
          />
        )}
      </main>

      {themeOpen ? (
        <ThemePicker
          current={themeId}
          onSelect={selectTheme}
          onClose={() => setThemeOpen(false)}
        />
      ) : null}

      {active && leaveOpen ? (
        <LeaveConfirm
          inGame={inGame}
          isHost={view.isHost}
          onCancel={() => setLeaveOpen(false)}
          onConfirm={handleLeaveConfirmed}
        />
      ) : null}
    </div>
  );
}
