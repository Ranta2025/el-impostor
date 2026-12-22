import { describe, expect, it } from 'vitest';
import type {
  CardMessage,
  ChatBroadcastMessage,
  ClueBroadcastMessage,
  EliminatedMessage,
  ErrorMessage,
  FinalMessage,
  GuessResultMessage,
  JoinedMessage,
  LobbyMessage,
  PhaseMessage,
  ReadyStateMessage,
  ResultMessage,
  RoomClosedMessage,
  SystemMessage,
  VoteBroadcastMessage,
} from '../../shared/protocol';
import {
  createInitialState,
  errorMessageEs,
  roomReducer,
  selectRoomView,
  type ClientEvent,
  type RoomState,
} from '../src/state/roomState';

const joined: JoinedMessage = {
  type: 'joined',
  code: 'ABC234',
  playerId: 'p1',
  token: 'tok1',
  you: { id: 'p1', name: 'Ana' },
  hostId: 'p1',
  started: false,
};

const lobby: LobbyMessage = {
  type: 'lobby',
  code: 'ABC234',
  hostId: 'p1',
  started: false,
  players: [
    { id: 'p1', name: 'Ana', connected: true },
    { id: 'p2', name: 'Beto', connected: true },
    { id: 'p3', name: 'Carla', connected: false },
  ],
  settings: { mode: 'classic', categories: ['comida'], impostors: 1, hint: true, rounds: 5 },
};

const citizenCard: CardMessage = {
  type: 'card',
  round: 1,
  mode: 'classic',
  role: 'citizen',
  showsImpostorLabel: false,
  category: 'Comida',
  categoryId: 'comida',
  word: 'Pizza',
};

const impostorCard: CardMessage = {
  type: 'card',
  round: 2,
  mode: 'incognito',
  role: 'impostor',
  showsImpostorLabel: false,
  category: 'Comida',
  categoryId: 'comida',
  fakeWord: 'Empanada',
};

function enterRoom(): RoomState {
  let state = createInitialState();
  state = roomReducer(state, joined);
  state = roomReducer(state, lobby);
  return state;
}

function applyAll(state: RoomState, actions: Array<Parameters<typeof roomReducer>[1]>): RoomState {
  return actions.reduce((current, action) => roomReducer(current, action), state);
}

describe('roomState reducer and selectors (S11)', () => {
  it('starts idle with an empty lobby view', () => {
    const state = createInitialState();
    const view = selectRoomView(state);
    expect(view.connection).toBe('idle');
    expect(view.code).toBeNull();
    expect(view.me).toBeNull();
    expect(view.phase.phase).toBe('lobby');
    expect(view.card).toBeNull();
    expect(view.clues).toEqual([]);
    expect(view.chat).toEqual({ messages: [], unread: 0 });
    expect(view.error).toBeNull();
    expect(view.lobby.canStart).toBe(false);
  });

  it('handles joined and lobby with UI-ready players, settings and start rules', () => {
    let state = createInitialState();
    state = roomReducer(state, joined);
    let view = selectRoomView(state);
    expect(view.code).toBe('ABC234');
    expect(view.me).toEqual({ id: 'p1', name: 'Ana' });
    expect(view.isHost).toBe(true);
    expect(view.lobby.isHost).toBe(true);

    const twoPlayers: LobbyMessage = {
      ...lobby,
      players: lobby.players.slice(0, 2),
    };
    state = roomReducer(state, twoPlayers);
    view = selectRoomView(state);
    expect(view.lobby.canStart).toBe(false);
    expect(view.lobby.isFull).toBe(false);

    state = roomReducer(state, lobby);
    view = selectRoomView(state);
    expect(view.players).toEqual([
      { id: 'p1', name: 'Ana', connected: true, isHost: true, isMe: true, isSpeaker: false, ready: false, voted: false },
      { id: 'p2', name: 'Beto', connected: true, isHost: false, isMe: false, isSpeaker: false, ready: false, voted: false },
      { id: 'p3', name: 'Carla', connected: false, isHost: false, isMe: false, isSpeaker: false, ready: false, voted: false },
    ]);
    expect(view.lobby.settings).toEqual(lobby.settings);
    expect(view.lobby.canStart).toBe(true);
  });

  it('handles card and ready state, including private fields', () => {
    const state = applyAll(enterRoom(), [
      citizenCard,
      { type: 'phase', phase: 'ready', round: 1, totalRounds: 5, order: ['p1', 'p2', 'p3'], readyIds: [] },
      { type: 'ready', round: 1, playerId: 'p1', readyIds: ['p1', 'p2'], total: 3 },
    ]);
    const view = selectRoomView(state);
    expect(view.card).toEqual({
      round: 1,
      mode: 'classic',
      role: 'citizen',
      showsImpostorLabel: false,
      category: 'Comida',
      categoryId: 'comida',
      word: 'Pizza',
      hint: null,
      fakeWord: null,
      isImpostor: false,
    });
    expect(view.phase.phase).toBe('ready');
    expect(view.phase.round).toBe(1);
    expect(view.phase.totalRounds).toBe(5);
    expect(view.phase.readyIds).toEqual(['p1', 'p2']);
    expect(view.phase.readyCount).toBe(2);
    expect(view.phase.readyTotal).toBe(3);
    expect(view.players.filter((player) => player.ready).map((player) => player.id)).toEqual(['p1', 'p2']);
  });

  it('handles clue phase and the clue feed', () => {
    const phaseClue: PhaseMessage = {
      type: 'phase',
      phase: 'clue',
      round: 1,
      totalRounds: 5,
      order: ['p1', 'p2', 'p3'],
      speakerId: 'p2',
    };
    const clue1: ClueBroadcastMessage = { type: 'clue', round: 1, playerId: 'p1', name: 'Ana', text: 'Masa' };
    const clue2: ClueBroadcastMessage = { type: 'clue', round: 1, playerId: 'p2', name: 'Beto', text: 'Horno' };
    const state = applyAll(enterRoom(), [citizenCard, phaseClue, clue1, clue2]);
    const view = selectRoomView(state);
    expect(view.phase.phase).toBe('clue');
    expect(view.phase.speakerId).toBe('p2');
    expect(view.phase.speakerName).toBe('Beto');
    expect(view.phase.isMyTurn).toBe(false);
    expect(view.phase.order).toEqual(['p1', 'p2', 'p3']);
    expect(view.clues.map((clue) => [clue.playerId, clue.name, clue.text, clue.isMine])).toEqual([
      ['p1', 'Ana', 'Masa', true],
      ['p2', 'Beto', 'Horno', false],
    ]);

    const myTurn = roomReducer(state, { ...phaseClue, speakerId: 'p1' });
    expect(selectRoomView(myTurn).phase.isMyTurn).toBe(true);
    expect(selectRoomView(myTurn).players.find((player) => player.id === 'p1')?.isSpeaker).toBe(true);
  });

  it('handles vote phase progress and host close-vote eligibility', () => {
    const phaseVote: PhaseMessage = {
      type: 'phase',
      phase: 'vote',
      round: 1,
      totalRounds: 5,
      order: ['p1', 'p2', 'p3'],
      votedIds: [],
    };
    const vote1: VoteBroadcastMessage = { type: 'vote', round: 1, voterId: 'p1', votedIds: ['p1'], total: 3 };
    const vote2: VoteBroadcastMessage = { type: 'vote', round: 1, voterId: 'p2', votedIds: ['p1', 'p2'], total: 3 };
    const vote3: VoteBroadcastMessage = { type: 'vote', round: 1, voterId: 'p3', votedIds: ['p1', 'p2', 'p3'], total: 3 };

    let state = applyAll(enterRoom(), [citizenCard, phaseVote, vote1, vote2]);
    let view = selectRoomView(state);
    expect(view.votes).toEqual({
      round: 1,
      votedIds: ['p1', 'p2'],
      votedCount: 2,
      total: 3,
      complete: false,
    });
    expect(view.phase.votedCount).toBe(2);
    expect(view.phase.votesTotal).toBe(3);
    expect(view.phase.canCloseVote).toBe(true);
    expect(view.players.filter((player) => player.voted).map((player) => player.id)).toEqual(['p1', 'p2']);

    state = roomReducer(state, vote3);
    view = selectRoomView(state);
    expect(view.votes.complete).toBe(true);

    const nonHost = applyAll(createInitialState(), [
      { ...joined, playerId: 'p2', you: { id: 'p2', name: 'Beto' } },
      lobby,
      citizenCard,
      phaseVote,
      vote1,
      vote2,
      vote3,
    ]);
    expect(selectRoomView(nonHost).phase.canCloseVote).toBe(false);
  });

  it('handles elimination reveal, last chance and guess result', () => {
    const eliminated: EliminatedMessage = {
      type: 'eliminated',
      round: 1,
      playerId: 'p1',
      name: 'Ana',
      role: 'impostor',
      tieBreak: true,
      tieBreakCandidates: ['p1', 'p2'],
    };
    const phaseLastChance: PhaseMessage = {
      type: 'phase',
      phase: 'lastChance',
      round: 1,
      totalRounds: 5,
      order: ['p2', 'p3'],
      targetId: 'p1',
    };
    const guess: GuessResultMessage = { type: 'guessResult', round: 1, playerId: 'p1', correct: false };
    let state = applyAll(enterRoom(), [citizenCard, eliminated, phaseLastChance, guess]);
    let view = selectRoomView(state);
    expect(view.elimination).toEqual({
      round: 1,
      playerId: 'p1',
      name: 'Ana',
      role: 'impostor',
      tieBreak: true,
      tieBreakCandidates: ['p1', 'p2'],
      tieBreakCandidateNames: ['Ana', 'Beto'],
    });
    expect(view.lastChance).toEqual({
      active: true,
      playerId: 'p1',
      name: 'Ana',
      role: 'impostor',
      isMyGuess: true,
      guessResult: { playerId: 'p1', correct: false },
    });

    const otherPlayer = applyAll(createInitialState(), [
      { ...joined, playerId: 'p2', you: { id: 'p2', name: 'Beto' } },
      lobby,
      citizenCard,
      eliminated,
      phaseLastChance,
      guess,
    ]);
    expect(selectRoomView(otherPlayer).lastChance?.isMyGuess).toBe(false);

    state = roomReducer(state, { ...phaseLastChance, phase: 'clue', targetId: undefined, speakerId: 'p2' });
    view = selectRoomView(state);
    expect(view.lastChance?.active).toBe(false);
  });

  it('handles round result with scoreboard and host next-round eligibility', () => {
    const result: ResultMessage = {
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
      gains: { p2: 1, p3: 1 },
      scores: { p1: 0, p2: 1, p3: 1 },
      finalRound: false,
    };
    let state = applyAll(enterRoom(), [citizenCard, result]);
    let view = selectRoomView(state);
    expect(view.phase.phase).toBe('result');
    expect(view.result).toMatchObject({
      round: 1,
      word: 'Pizza',
      accusedName: 'Ana',
      accusedRole: 'impostor',
      citizensWin: true,
      canNextRound: true,
      isHost: true,
    });
    expect(view.result?.rows).toEqual([
      { id: 'p1', name: 'Ana', score: 0, gain: 0, isImpostor: true, eliminated: true },
      { id: 'p2', name: 'Beto', score: 1, gain: 1, isImpostor: false, eliminated: false },
      { id: 'p3', name: 'Carla', score: 1, gain: 1, isImpostor: false, eliminated: false },
    ]);

    const nonHostState = applyAll(createInitialState(), [
      { ...joined, playerId: 'p2', you: { id: 'p2', name: 'Beto' } },
      lobby,
      citizenCard,
      result,
    ]);
    view = selectRoomView(nonHostState);
    expect(view.result?.canNextRound).toBe(false);
    expect(view.isHost).toBe(false);
  });

  it('handles the final podium and standings', () => {
    const final: FinalMessage = {
      type: 'final',
      podium: [
        { id: 'p2', name: 'Beto', score: 4, place: 1 },
        { id: 'p3', name: 'Carla', score: 3, place: 2 },
        { id: 'p1', name: 'Ana', score: 1, place: 3 },
      ],
      standings: [
        { id: 'p2', name: 'Beto', score: 4, place: 1 },
        { id: 'p3', name: 'Carla', score: 3, place: 2 },
        { id: 'p1', name: 'Ana', score: 1, place: 3 },
      ],
    };
    const state = applyAll(enterRoom(), [final]);
    const view = selectRoomView(state);
    expect(view.phase.phase).toBe('final');
    expect(view.final).toEqual({ podium: final.podium, standings: final.standings, myPlace: 3 });
  });

  it('handles chat unread count, own messages, system messages and visibility', () => {
    let state = enterRoom();
    const chat1: ChatBroadcastMessage = { type: 'chat', playerId: 'p2', name: 'Beto', text: 'hola', at: 1000 };
    const ownChat: ChatBroadcastMessage = { type: 'chat', playerId: 'p1', name: 'Ana', text: 'buenas', at: 2000 };
    const system: SystemMessage = { type: 'system', text: 'Beto entró a la sala', at: 500 };
    state = applyAll(state, [chat1, ownChat, system]);
    let view = selectRoomView(state);
    expect(view.chat.unread).toBe(1);
    expect(view.chat.messages.map((message) => [message.kind, message.name, message.text, message.mine])).toEqual([
      ['chat', 'Beto', 'hola', false],
      ['chat', 'Ana', 'buenas', true],
      ['system', null, 'Beto entró a la sala', false],
    ]);

    const open: ClientEvent = { type: 'chatVisibility', open: true };
    state = roomReducer(state, open);
    expect(selectRoomView(state).chat.unread).toBe(0);
    const chat2: ChatBroadcastMessage = { type: 'chat', playerId: 'p2', name: 'Beto', text: 'sigo', at: 3000 };
    state = roomReducer(state, chat2);
    expect(selectRoomView(state).chat.unread).toBe(0);

    state = roomReducer(state, { type: 'chatVisibility', open: false });
    const chat3: ChatBroadcastMessage = { type: 'chat', playerId: 'p2', name: 'Beto', text: 'che', at: 4000 };
    state = roomReducer(state, chat3);
    expect(selectRoomView(state).chat.unread).toBe(1);
  });

  it('clears the room and keeps the notice on roomClosed', () => {
    const roomClosed: RoomClosedMessage = {
      type: 'roomClosed',
      reason: 'host_left',
      message: 'El anfitrión cerró la sala.',
    };
    const state = roomReducer(enterRoom(), roomClosed);
    const view = selectRoomView(state);
    expect(view.connection).toBe('closed');
    expect(view.code).toBeNull();
    expect(view.playerId).toBeNull();
    expect(view.me).toBeNull();
    expect(view.players).toEqual([]);
    expect(view.phase.phase).toBe('lobby');
    expect(view.roomClosed).toEqual(roomClosed);
  });

  it('maps errors to Spanish messages and lets the client clear them', () => {
    const serverError: ErrorMessage = { type: 'error', code: 'name_taken', message: '' };
    let state = roomReducer(enterRoom(), serverError);
    expect(selectRoomView(state).error).toEqual({
      code: 'name_taken',
      message: errorMessageEs('name_taken', ''),
    });
    expect(selectRoomView(state).error?.message).toBe('Ya hay alguien con ese nombre en la sala');

    state = roomReducer(state, {
      type: 'error',
      code: 'rate_limited',
      message: 'Hablás demasiado rápido. Esperá unos segundos.',
    });
    expect(selectRoomView(state).error).toEqual({
      code: 'rate_limited',
      message: 'Hablás demasiado rápido. Esperá unos segundos.',
    });

    state = roomReducer(state, { type: 'clearError' });
    expect(selectRoomView(state).error).toBeNull();

    state = roomReducer(state, { type: 'protocolError', message: 'El servidor envió un mensaje inválido' });
    expect(selectRoomView(state).error).toEqual({
      code: 'protocol',
      message: 'El servidor envió un mensaje inválido',
    });
  });

  it('handles connection events and reconnect attempts', () => {
    let state = createInitialState();
    state = roomReducer(state, { type: 'connection', status: 'connecting' });
    expect(selectRoomView(state).connection).toBe('connecting');
    state = roomReducer(state, { type: 'connection', status: 'reconnecting', attempt: 2, delayMs: 4000 });
    let view = selectRoomView(state);
    expect(view.connection).toBe('reconnecting');
    expect(view.reconnecting).toBe(true);
    expect(view.reconnectAttempt).toBe(2);
    expect(view.reconnectDelayMs).toBe(4000);
    state = roomReducer(state, { type: 'connection', status: 'connected' });
    view = selectRoomView(state);
    expect(view.connection).toBe('connected');
    expect(view.reconnecting).toBe(false);
    expect(view.reconnectAttempt).toBe(0);
    expect(view.reconnectDelayMs).toBeNull();
    state = roomReducer(state, { type: 'connection', status: 'closed' });
    expect(selectRoomView(state).connection).toBe('closed');
  });

  it('deduplicates replayed chat, keeps private game state on rejoin and resets on a new room', () => {
    const chat: ChatBroadcastMessage = { type: 'chat', playerId: 'p2', name: 'Beto', text: 'hola', at: 1000 };
    let state = applyAll(enterRoom(), [citizenCard, chat]);
    expect(selectRoomView(state).chat.unread).toBe(1);

    // Rejoin of the same player: replaying the same chat must not duplicate or raise unread.
    state = roomReducer(state, { ...joined, started: true });
    state = roomReducer(state, chat);
    expect(selectRoomView(state).chat.messages).toHaveLength(1);
    expect(selectRoomView(state).chat.unread).toBe(1);
    expect(selectRoomView(state).card?.word).toBe('Pizza');
    state = roomReducer(state, { ...lobby, started: true });
    const liveChat: ChatBroadcastMessage = { type: 'chat', playerId: 'p2', name: 'Beto', text: 'en vivo', at: 2000 };
    state = roomReducer(state, liveChat);
    expect(selectRoomView(state).chat.messages).toHaveLength(2);
    expect(selectRoomView(state).chat.unread).toBe(2);

    // A different room resets everything except the connection status.
    const newJoined: JoinedMessage = {
      ...joined,
      code: 'XYZ789',
      playerId: 'p9',
      token: 'tok9',
      you: { id: 'p9', name: 'Dani' },
      hostId: 'p9',
    };
    const fresh = roomReducer(roomReducer(state, { type: 'connection', status: 'connected' }), newJoined);
    const view = selectRoomView(fresh);
    expect(view.code).toBe('XYZ789');
    expect(view.me).toEqual({ id: 'p9', name: 'Dani' });
    expect(view.card).toBeNull();
    expect(view.chat.messages).toEqual([]);
    expect(view.chat.unread).toBe(0);
    expect(view.connection).toBe('connected');
    expect(view.phase.phase).toBe('lobby');
  });

  it('handles impostor cards with fake words and resets per-round state on a new card', () => {
    let state = applyAll(enterRoom(), [
      citizenCard,
      { type: 'clue', round: 1, playerId: 'p1', name: 'Ana', text: 'Masa' },
      {
        type: 'eliminated',
        round: 1,
        playerId: 'p1',
        name: 'Ana',
        role: 'citizen',
        tieBreak: false,
        tieBreakCandidates: [],
      },
      { type: 'guessResult', round: 1, playerId: 'p1', correct: false },
    ]);
    expect(selectRoomView(state).clues).toHaveLength(1);
    expect(selectRoomView(state).elimination).not.toBeNull();

    state = roomReducer(state, impostorCard);
    let view = selectRoomView(state);
    expect(view.card).toMatchObject({
      round: 2,
      mode: 'incognito',
      role: 'impostor',
      fakeWord: 'Empanada',
      word: null,
      hint: null,
      isImpostor: true,
    });
    expect(view.clues).toEqual([]);
    expect(view.elimination).toBeNull();
    expect(view.lastChance).toBeNull();
    expect(view.votes.votedIds).toEqual([]);

    // Every ServerMessage discriminant is accepted by the reducer without throwing.
    const allTypes: Array<Parameters<typeof roomReducer>[1]> = [
      { ...joined },
      { ...lobby },
      { ...citizenCard },
      { type: 'phase', phase: 'ready', round: 1, totalRounds: 5, readyIds: [], order: [] },
      { type: 'ready', round: 1, playerId: 'p1', readyIds: [], total: 3 },
      { type: 'clue', round: 1, playerId: 'p1', name: 'Ana', text: 'Masa' },
      { type: 'vote', round: 1, voterId: 'p1', votedIds: ['p1'], total: 3 },
      {
        type: 'eliminated',
        round: 1,
        playerId: 'p1',
        name: 'Ana',
        role: 'citizen',
        tieBreak: false,
        tieBreakCandidates: [],
      },
      { type: 'guessResult', round: 1, playerId: 'p1', correct: true },
      {
        type: 'result',
        round: 1,
        totalRounds: 5,
        mode: 'classic',
        word: 'Pizza',
        category: 'Comida',
        accusedId: 'p1',
        accusedRole: 'citizen',
        eliminated: [],
        impostorIds: [],
        citizensWin: true,
        escapeGuessed: false,
        tieBreak: false,
        tieBreakCandidates: [],
        gains: {},
        scores: {},
        finalRound: true,
      },
      { type: 'final', podium: [], standings: [] },
      { type: 'chat', playerId: 'p2', name: 'Beto', text: 'hola', at: 1 },
      { type: 'system', text: 'algo', at: 2 },
      { type: 'roomClosed', reason: 'host_left', message: 'El anfitrión cerró la sala.' },
      { type: 'error', code: 'not_found', message: '' },
    ];
    const afterAll = applyAll(createInitialState(), allTypes);
    expect(afterAll.error?.message.length).toBeGreaterThan(0);
  });
});

describe('roomReducer audit fixes', () => {
  const run = (actions: Parameters<typeof roomReducer>[1][]) =>
    actions.reduce(roomReducer, createInitialState());
  const phase = (extra: Record<string, unknown>) =>
    ({ type: 'phase', phase: 'clue', round: 1, totalRounds: 5, ...extra }) as PhaseMessage;
  const stroke = (x: number) => ({ playerId: 'p1', points: [[x, x]] as Array<[number, number]> });

  it('F5: replaces the clue list when a phase carries clues and keeps it otherwise', () => {
    const state = run([
      phase({}),
      { type: 'clue', round: 1, playerId: 'p1', name: 'Ana', text: 'vieja' },
      phase({ clues: [{ playerId: 'p2', name: 'Beto', text: 'queso' }] }),
    ]);
    expect(state.clues).toEqual([
      { type: 'clue', round: 1, playerId: 'p2', name: 'Beto', text: 'queso' },
    ]);
    expect(roomReducer(state, phase({})).clues).toEqual(state.clues);
  });

  it('F18: appends newStroke by strokeCount and ignores a repeated one', () => {
    let state = run([phase({ phase: 'draw', strokes: [stroke(0.1)] })]);
    const delta = phase({ phase: 'draw', newStroke: stroke(0.2), strokeCount: 2 });
    state = roomReducer(state, delta);
    expect(state.strokes).toEqual([stroke(0.1), stroke(0.2)]);
    state = roomReducer(state, delta);
    expect(state.strokes).toHaveLength(2);
    state = roomReducer(state, { type: 'vote', round: 1, voterId: 'p1', votedIds: ['p1'], total: 3 });
    expect(state.strokes).toHaveLength(2);
    expect(
      roomReducer(state, phase({ phase: 'draw', strokes: [stroke(0.9)] })).strokes,
    ).toEqual([stroke(0.9)]);
  });

  it('F18: a vote without grid keeps the one in state', () => {
    const state = run([
      phase({ phase: 'vote', grid: ['a', 'b'] }),
      { type: 'vote', round: 1, voterId: 'p1', votedIds: ['p1'], total: 3 },
    ]);
    expect(state.publicGrid).toEqual(['a', 'b']);
  });

  const lobby = (started: boolean): LobbyMessage => ({
    type: 'lobby',
    code: 'ABC234',
    hostId: 'p1',
    started,
    players: [{ id: 'p1', name: 'Ana', connected: true }],
    settings: { mode: 'classic', categories: ['comida'], impostors: 1, hint: true, rounds: 5 },
    voice: [{ playerId: 'p1', muted: false }],
  });
  const finalMessage: FinalMessage = { type: 'final', podium: [], standings: [] };

  it('F24: a not-started lobby after final clears the game but keeps chat and voice', () => {
    const state = run([
      { type: 'system', text: 'hola', at: 1 },
      phase({ round: 3 }),
      { type: 'clue', round: 3, playerId: 'p1', name: 'Ana', text: 'x' },
      finalMessage,
      lobby(false),
    ]);
    expect(state.phase).toBe('lobby');
    expect([state.round, state.totalRounds, state.clues.length, state.final]).toEqual([0, 0, 0, null]);
    expect(state.chat).toHaveLength(1);
    expect(state.voice).toEqual([{ playerId: 'p1', muted: false }]);
    expect(state.code).toBe('ABC234');
  });

  it('F24: keeps the previous lobby behaviour outside a restart', () => {
    expect(run([finalMessage, lobby(true)]).phase).toBe('final');
    const mid = run([phase({ round: 2 }), lobby(false)]);
    expect([mid.phase, mid.round]).toEqual(['lobby', 2]);
  });

  it.each(['result', 'final'] as const)(
    'F24: rejoining after a new game was set up drops the one that ended in %s',
    (last) => {
      const joined = (started: boolean): JoinedMessage => ({
        type: 'joined',
        code: 'ABC234',
        playerId: 'p2',
        token: 't',
        you: { id: 'p2', name: 'Beto' },
        hostId: 'p1',
        started,
      });
      const firstGame = [
        joined(false),
        lobby(false),
        lobby(true),
        phase({}),
        { type: 'clue', round: 1, playerId: 'p1', name: 'Ana', text: 'vieja' },
        {
          type: 'eliminated',
          round: 1,
          playerId: 'p3',
          name: 'Caro',
          role: 'impostor',
          tieBreak: false,
          tieBreakCandidates: [],
        },
        { type: 'result', round: 1 } as ResultMessage,
        ...(last === 'final' ? [finalMessage] : []),
      ] as Parameters<typeof roomReducer>[1][];
      const card = { type: 'card', round: 1, word: 'Queso' } as CardMessage;
      const backInLobby = [joined(false), lobby(false), lobby(true)];
      const backInGame = [joined(true), lobby(true)];
      for (const rejoin of [backInLobby, backInGame]) {
        const state = run([...firstGame, ...rejoin, card, phase({ phase: 'ready' }), phase({})]);
        expect(state.clues).toEqual([]);
        expect([state.elimination, state.result, state.final]).toEqual([null, null, null]);
        expect(state.card?.word).toBe('Queso');
      }
    },
  );

  it('F24: rejoining the same game keeps its pending elimination', () => {
    const eliminated = {
      type: 'eliminated',
      round: 1,
      playerId: 'p3',
      name: 'Caro',
      role: 'citizen',
      tieBreak: false,
      tieBreakCandidates: [],
    } as Parameters<typeof roomReducer>[1];
    const state = run([phase({}), eliminated, lobby(true), phase({ clues: [] })]);
    expect(state.elimination).not.toBeNull();
  });
});
