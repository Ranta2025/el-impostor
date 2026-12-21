import { useEffect, useRef, useState } from 'react';
import { MIN_PLAYERS, type CategoryInfo, type GameMode, type RoomSettings } from '../../../shared/protocol';
import {
  ChevronRightIcon,
  CopyIcon,
  CrownIcon,
  EyeOffIcon,
  KeyIcon,
  MaskIcon,
  ShareIcon,
  SlidersIcon,
  SparkleIcon,
  UsersIcon,
} from '../components/icons';
import { CategoryIcon } from '../components/categoryIcons';
import { PlayerAvatar, toneClass } from '../components/PlayerAvatar';
import { VoiceChip } from '../components/VoiceChip';
import { getCategories } from '../net/api';
import type { VoiceState } from '../net/voice';
import { buildRoomLink } from '../prefs';
import {
  GAME_MODES,
  MAX_ROUNDS,
  MIN_IMPOSTORS,
  MIN_ROUNDS,
  MODE_LABELS,
  maxImpostorsFor,
} from '../rules';
import type { RoomView } from '../state/roomState';

interface LobbyScreenProps {
  view: RoomView;
  voiceState?: VoiceState;
  onSettings: (settings: RoomSettings) => void;
  onStart: () => void;
}

function ModeIcon({ mode }: { mode: GameMode }) {
  if (mode === 'classic') return <MaskIcon />;
  if (mode === 'incognito') return <EyeOffIcon />;
  return <SparkleIcon />;
}

export function LobbyScreen({ view, voiceState, onSettings, onStart }: LobbyScreenProps) {
  const settingsProp = view.lobby.settings;
  const canEdit = view.lobby.isHost;
  const playerCount = view.players.length;
  const maxImpostors = maxImpostorsFor(playerCount);

  const [draft, setDraft] = useState<RoomSettings | null>(settingsProp);
  const [categories, setCategories] = useState<CategoryInfo[] | null>(null);
  const [categoriesError, setCategoriesError] = useState<string | null>(null);
  const [loadingCategories, setLoadingCategories] = useState(true);
  const [loadNonce, setLoadNonce] = useState(0);
  const [shareStatus, setShareStatus] = useState<string | null>(null);
  const lastClampRef = useRef('');

  useEffect(() => {
    setDraft(settingsProp);
  }, [settingsProp]);

  useEffect(() => {
    let cancelled = false;
    setLoadingCategories(true);
    setCategoriesError(null);
    getCategories()
      .then((list) => {
        if (cancelled) return;
        setCategories(list);
      })
      .catch(() => {
        if (cancelled) return;
        setCategoriesError('No se pudieron cargar las categorías');
      })
      .finally(() => {
        if (!cancelled) setLoadingCategories(false);
      });
    return () => {
      cancelled = true;
    };
  }, [loadNonce]);

  useEffect(() => {
    const current = view.lobby.settings;
    if (!canEdit || current === null) return;
    if (current.impostors <= maxImpostors) {
      lastClampRef.current = '';
      return;
    }
    const key = `${current.impostors}:${maxImpostors}:${playerCount}`;
    if (lastClampRef.current === key) return;
    lastClampRef.current = key;
    onSettings({ ...current, impostors: maxImpostors });
  }, [canEdit, maxImpostors, onSettings, playerCount, view.lobby.settings]);

  const settings = draft ?? settingsProp;
  const currentImpostors =
    settings === null ? MIN_IMPOSTORS : Math.min(settings.impostors, maxImpostors);

  const update = (patch: Partial<RoomSettings>): void => {
    const base = draft ?? settingsProp;
    if (base === null) return;
    const next: RoomSettings = {
      ...base,
      ...patch,
      categories: [...(patch.categories ?? base.categories)],
      impostors: Math.min(
        maxImpostors,
        Math.max(MIN_IMPOSTORS, patch.impostors ?? base.impostors),
      ),
      rounds: Math.min(MAX_ROUNDS, Math.max(MIN_ROUNDS, patch.rounds ?? base.rounds)),
    };
    setDraft(next);
    onSettings(next);
  };

  const toggleCategory = (id: string, checked: boolean): void => {
    const base = draft ?? settingsProp;
    if (base === null) return;
    const nextCategories = checked
      ? [...new Set([...base.categories, id])]
      : base.categories.filter((categoryId) => categoryId !== id);
    if (nextCategories.length === 0) return;
    update({ categories: nextCategories });
  };

  const link = buildRoomLink(view.lobby.code);
  const shareAvailable =
    typeof navigator !== 'undefined' && typeof navigator.share === 'function';

  const copyLink = async (): Promise<void> => {
    try {
      if (typeof navigator.clipboard?.writeText !== 'function') {
        throw new Error('clipboard unavailable');
      }
      await navigator.clipboard.writeText(link);
      setShareStatus('Enlace copiado');
    } catch {
      setShareStatus('No se pudo copiar el enlace');
    }
  };

  const shareLink = async (): Promise<void> => {
    if (typeof navigator.share !== 'function') return;
    try {
      await navigator.share({
        title: 'El Impostor',
        text: `Entrá a la sala ${view.code} de El Impostor`,
        url: link,
      });
      setShareStatus('Enlace compartido');
    } catch (error) {
      if (error instanceof DOMException && error.name === 'AbortError') return;
      setShareStatus('No se pudo compartir el enlace');
    }
  };

  const selectedCategories =
    settings === null
      ? []
      : settings.categories.map((id) => {
          const info = categories?.find((category) => category.id === id);
          return {
            id,
            name: info?.name ?? id,
            wordCount: info?.wordCount ?? null,
          };
        });

  const startHint =
    playerCount < MIN_PLAYERS
      ? 'Se necesitan al menos 3 jugadores para empezar'
      : null;

  return (
    <div className="screen lobby-screen">
      <div className="lobby-grid">
        <div className="lobby-main">
          <section className="panel code-panel">
            <p className="kicker sticker">
              <KeyIcon className="kicker-icon" />
              CÓDIGO DE SALA
            </p>
            <p className="room-code">{view.code}</p>
            <p className="muted">Compartí el enlace y entran directo a la sala.</p>
            <div className="row wrap">
              <button type="button" className="btn ghost" onClick={() => void copyLink()}>
                <CopyIcon />
                Copiar enlace
              </button>
              {shareAvailable ? (
                <button type="button" className="btn ghost" onClick={() => void shareLink()}>
                  <ShareIcon />
                  Compartir enlace
                </button>
              ) : null}
            </div>
            {shareStatus !== null ? (
              <p role="status" className="status-line">
                {shareStatus}
              </p>
            ) : null}
          </section>

          <section className="panel players-panel">
            <div className="section-head">
              <p className="kicker">
                <UsersIcon className="kicker-icon" />
                JUGADORES · {playerCount}
              </p>
              {view.lobby.isFull ? <span className="tag">Sala llena</span> : null}
            </div>
            <ul className="player-list">
              {view.players.map((player, index) => (
                <li key={player.id} className="player-row">
                  <PlayerAvatar name={player.name} index={index} />
                  <span
                    className={`conn-dot ${player.connected ? 'on' : 'off'}`}
                    role="img"
                    aria-label={player.connected ? 'Conectado' : 'Desconectado'}
                  />
                  <span className="player-name">{player.name}</span>
                  <VoiceChip
                    playerId={player.id}
                    voice={view.voice}
                    voiceState={voiceState}
                    myPlayerId={view.playerId}
                  />
                  {player.isMe ? <span className="tag">vos</span> : null}
                  {player.isHost ? (
                    <span className="crown" role="img" aria-label="Anfitrión">
                      <CrownIcon />
                    </span>
                  ) : null}
                </li>
              ))}
            </ul>
          </section>
        </div>

        <div className="lobby-side">
          <section className="panel settings-panel">
            <div className="section-head">
              <p className="kicker">
                <SlidersIcon className="kicker-icon" />
                AJUSTES
              </p>
              {!canEdit ? <span className="tag">Solo el anfitrión</span> : null}
            </div>

            {settings === null ? (
              <p className="muted">Cargando ajustes…</p>
            ) : canEdit ? (
              <div className="settings-form">
                <fieldset className="field">
                  <legend>Modo</legend>
                  <div className="segmented">
                    {GAME_MODES.map((mode) => (
                      <label
                        key={mode}
                        className={`seg-option${settings.mode === mode ? ' selected' : ''}`}
                      >
                        <input
                          type="radio"
                          name="mode"
                          value={mode}
                          checked={settings.mode === mode}
                          onChange={() => update({ mode })}
                        />
                        <span className="seg-icon">
                          <ModeIcon mode={mode} />
                        </span>
                        <span>{MODE_LABELS[mode]}</span>
                      </label>
                    ))}
                  </div>
                </fieldset>

                <fieldset className="field">
                  <legend>Categorías</legend>
                  {loadingCategories ? (
                    <p className="muted">Cargando categorías…</p>
                  ) : categoriesError !== null ? (
                    <div className="inline-error">
                      <p role="alert">{categoriesError}</p>
                      <button
                        type="button"
                        className="btn ghost"
                        onClick={() => setLoadNonce((value) => value + 1)}
                      >
                        Reintentar
                      </button>
                    </div>
                  ) : (
                    <ul className="category-list">
                      {(categories ?? []).map((category, index) => {
                        const checked = settings.categories.includes(category.id);
                        const onlyOne = checked && settings.categories.length <= 1;
                        return (
                          <li key={category.id}>
                            <label className="check-item">
                              <input
                                type="checkbox"
                                checked={checked}
                                disabled={onlyOne}
                                onChange={(event) =>
                                  toggleCategory(category.id, event.target.checked)
                                }
                              />
                              <span
                                className={`cat-tile ${toneClass(index)}`}
                                aria-hidden="true"
                              >
                                <CategoryIcon id={category.id} />
                              </span>
                              <span>
                                {category.name}{' '}
                                <span className="count">({category.wordCount})</span>
                              </span>
                            </label>
                          </li>
                        );
                      })}
                    </ul>
                  )}
                </fieldset>

                <div className="field">
                  <span className="field-label" id="impostores-label">
                    Impostores
                  </span>
                  <div className="stepper">
                    <button
                      type="button"
                      className="icon-btn"
                      aria-label="Menos impostores"
                      disabled={currentImpostors <= MIN_IMPOSTORS}
                      onClick={() => update({ impostors: currentImpostors - 1 })}
                    >
                      −
                    </button>
                    <output key={currentImpostors} aria-label="Impostores">{currentImpostors}</output>
                    <button
                      type="button"
                      className="icon-btn"
                      aria-label="Más impostores"
                      disabled={currentImpostors >= maxImpostors}
                      onClick={() => update({ impostors: currentImpostors + 1 })}
                    >
                      +
                    </button>
                  </div>
                  <p className="hint">
                    1 a {maxImpostors} con {playerCount} {playerCount === 1 ? 'jugador' : 'jugadores'}
                  </p>
                </div>

                <div className="field">
                  <label className="switch-row">
                    <span>Pista al impostor</span>
                    <input
                      type="checkbox"
                      role="switch"
                      aria-label="Pista al impostor"
                      checked={settings.hint}
                      onChange={(event) => update({ hint: event.target.checked })}
                    />
                    <span className="switch-track" aria-hidden="true">
                      <span className="switch-knob" />
                    </span>
                  </label>
                </div>

                <div className="field">
                  <span className="field-label" id="rondas-label">
                    Rondas
                  </span>
                  <div className="stepper">
                    <button
                      type="button"
                      className="icon-btn"
                      aria-label="Menos rondas"
                      disabled={settings.rounds <= MIN_ROUNDS}
                      onClick={() => update({ rounds: settings.rounds - 1 })}
                    >
                      −
                    </button>
                    <output key={settings.rounds} aria-label="Rondas">{settings.rounds}</output>
                    <button
                      type="button"
                      className="icon-btn"
                      aria-label="Más rondas"
                      disabled={settings.rounds >= MAX_ROUNDS}
                      onClick={() => update({ rounds: settings.rounds + 1 })}
                    >
                      +
                    </button>
                  </div>
                </div>
              </div>
            ) : (
              <div className="readonly-settings">
                <p>
                  <ChevronRightIcon className="readonly-icon" />
                  <span className="readonly-label">Modo:</span> {MODE_LABELS[settings.mode]}
                </p>
                <p className="readonly-cats">
                  <ChevronRightIcon className="readonly-icon" />
                  <span className="readonly-label">Categorías:</span>
                  <span className="readonly-cat-list">
                    {selectedCategories.map((category, index) => (
                      <span key={category.id} className="readonly-cat">
                        <span className={`cat-tile ${toneClass(index)}`} aria-hidden="true">
                          <CategoryIcon id={category.id} />
                        </span>
                        <span>{category.name}</span>
                        {category.wordCount !== null ? (
                          <span className="count">({category.wordCount})</span>
                        ) : null}
                      </span>
                    ))}
                  </span>
                </p>
                <p>
                  <ChevronRightIcon className="readonly-icon" />Impostores: {settings.impostors}
                </p>
                <p>
                  <ChevronRightIcon className="readonly-icon" />Rondas: {settings.rounds}
                </p>
                <p>
                  <ChevronRightIcon className="readonly-icon" />Pista al impostor:{' '}
                  {settings.hint ? 'Sí' : 'No'}
                </p>
              </div>
            )}

            {canEdit ? (
              <div className="footer-actions lobby-start">
                {startHint !== null ? <p className="muted">{startHint}</p> : null}
                <button
                  type="button"
                  className="pill-btn expand"
                  disabled={!view.lobby.canStart}
                  onClick={onStart}
                >
                  <SparkleIcon />
                  Empezar
                </button>
              </div>
            ) : (
              <p className="muted waiting-line">
                Esperando que el anfitrión empiece… Hay {playerCount} de {MIN_PLAYERS} jugadores.
              </p>
            )}
          </section>
        </div>
      </div>
    </div>
  );
}
