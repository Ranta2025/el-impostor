import { useEffect, useRef, useState } from 'react';
import {
  CAMALEON_GRID_SIZE,
  MIN_PLAYERS,
  MIN_PLAYERS_WITH_OPTIONAL_ROLE,
  type CategoryInfo,
  type GameMode,
  type RoomSettings,
} from '../../../shared/protocol';
import {
  BufonIcon,
  ChameleonIcon,
  ChevronRightIcon,
  CopyIcon,
  CrownIcon,
  EyeOffIcon,
  KeyIcon,
  MaskIcon,
  MrWhiteIcon,
  PencilIcon,
  QuestionIcon,
  ShareIcon,
  SlidersIcon,
  SparkleIcon,
  SpyIcon,
  TwoWordsIcon,
  UsersIcon,
} from '../components/icons';
import { CategoryIcon } from '../components/categoryIcons';
import { PlayerAvatar, toneClass } from '../components/PlayerAvatar';
import { VoiceChip } from '../components/VoiceChip';
import { getCategories } from '../net/api';
import type { VoiceState } from '../net/voice';
import { buildRoomLink } from '../prefs';
import { nativeShare } from '../share';
import {
  GAME_MODES,
  MAX_ROUNDS,
  MIN_IMPOSTORS,
  MIN_ROUNDS,
  MODE_LABELS,
  maxImpostorsFor,
  minPlayersForMode,
  modeAppliesContrarreloj,
  modeAppliesHint,
  modeAppliesImpostors,
  modeAppliesOptionalRoles,
  modeNeedsCategories,
} from '../rules';
import type { RoomView } from '../state/roomState';

interface LobbyScreenProps {
  view: RoomView;
  voiceState?: VoiceState;
  onSettings: (settings: RoomSettings) => void;
  onStart: () => void;
}

function normalizeSettings(settings: RoomSettings): RoomSettings {
  return {
    ...settings,
    categories: [...settings.categories],
    mrWhite: settings.mrWhite ?? false,
    bufon: settings.bufon ?? false,
    contrarreloj: settings.contrarreloj ?? false,
  };
}

function ModeIcon({ mode }: { mode: GameMode }) {
  if (mode === 'classic') return <MaskIcon />;
  if (mode === 'incognito') return <EyeOffIcon />;
  if (mode === 'chaos') return <SparkleIcon />;
  if (mode === 'dosPalabras') return <TwoWordsIcon />;
  if (mode === 'preguntas') return <QuestionIcon />;
  if (mode === 'infiltrado') return <SpyIcon />;
  if (mode === 'dibujo') return <PencilIcon />;
  return <ChameleonIcon />;
}

export function LobbyScreen({ view, voiceState, onSettings, onStart }: LobbyScreenProps) {
  const settingsProp = view.lobby.settings;
  const canEdit = view.lobby.isHost;
  const playerCount = view.players.length;

  const [draft, setDraft] = useState<RoomSettings | null>(() =>
    settingsProp === null ? null : normalizeSettings(settingsProp),
  );
  const [categories, setCategories] = useState<CategoryInfo[] | null>(null);
  const [categoriesError, setCategoriesError] = useState<string | null>(null);
  const [loadingCategories, setLoadingCategories] = useState(true);
  const [loadNonce, setLoadNonce] = useState(0);
  const [shareStatus, setShareStatus] = useState<string | null>(null);
  const lastClampRef = useRef('');
  const rememberedCategoriesRef = useRef<string[]>([]);

  useEffect(() => {
    const normalized = settingsProp === null ? null : normalizeSettings(settingsProp);
    setDraft(normalized);
    if (
      normalized !== null &&
      normalized.mode !== 'preguntas' &&
      normalized.categories.length > 0
    ) {
      rememberedCategoriesRef.current = [...normalized.categories];
    }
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

  const settings =
    draft ?? (settingsProp === null ? null : normalizeSettings(settingsProp));
  const mrWhiteOn = settings?.mrWhite === true;
  const bufonOn = settings?.bufon === true;
  const maxImpostors = Math.max(MIN_IMPOSTORS, maxImpostorsFor(playerCount, mrWhiteOn));
  const currentImpostors =
    settings === null ? MIN_IMPOSTORS : Math.min(settings.impostors, maxImpostors);

  useEffect(() => {
    const current = view.lobby.settings;
    if (!canEdit || current === null) return;
    if (
      (current.mrWhite === true || current.bufon === true) &&
      playerCount < MIN_PLAYERS_WITH_OPTIONAL_ROLE
    ) {
      return;
    }
    const currentMax = Math.max(
      MIN_IMPOSTORS,
      maxImpostorsFor(playerCount, current.mrWhite === true),
    );
    if (current.impostors <= currentMax) {
      lastClampRef.current = '';
      return;
    }
    const key = `${current.impostors}:${currentMax}:${playerCount}`;
    if (lastClampRef.current === key) return;
    lastClampRef.current = key;
    onSettings({ ...normalizeSettings(current), impostors: currentMax });
  }, [canEdit, onSettings, playerCount, view.lobby.settings]);

  const update = (patch: Partial<RoomSettings>): void => {
    const base =
      draft ?? (settingsProp === null ? null : normalizeSettings(settingsProp));
    if (base === null) return;
    const nextMode = patch.mode ?? base.mode;
    const nextMrWhite = patch.mrWhite ?? base.mrWhite ?? false;
    const nextBufon = patch.bufon ?? base.bufon ?? false;
    const nextContrarreloj = patch.contrarreloj ?? base.contrarreloj ?? false;
    const nextMax = Math.max(
      MIN_IMPOSTORS,
      maxImpostorsFor(playerCount, nextMrWhite),
    );
    let nextCategories = [...(patch.categories ?? base.categories)];
    if (nextMode === 'preguntas') {
      if (base.mode !== 'preguntas' && base.categories.length > 0) {
        rememberedCategoriesRef.current = [...base.categories];
      }
      nextCategories = [];
    } else {
      if (base.mode !== 'preguntas' && base.categories.length > 0) {
        rememberedCategoriesRef.current = [...base.categories];
      }
      if (nextCategories.length === 0) {
        const loaded = (categories ?? []).map((category) => category.id);
        const pool =
          rememberedCategoriesRef.current.length > 0
            ? rememberedCategoriesRef.current
            : loaded.length > 0
              ? loaded
              : ['comida'];
        nextCategories = [...pool];
      }
      if (nextMode === 'camaleon' && categories !== null) {
        const eligible = categories
          .filter((category) => category.wordCount >= CAMALEON_GRID_SIZE)
          .map((category) => category.id);
        if (eligible.length > 0) {
          const kept = nextCategories.filter((id) => eligible.includes(id));
          nextCategories = kept.length > 0 ? kept : [eligible[0]!];
        }
      }
    }
    const next: RoomSettings = {
      ...base,
      ...patch,
      mode: nextMode,
      categories: nextCategories,
      mrWhite: nextMrWhite,
      bufon: nextBufon,
      contrarreloj: nextContrarreloj,
      impostors:
        nextMode === 'infiltrado'
          ? base.impostors
          : Math.min(
              nextMax,
              Math.max(MIN_IMPOSTORS, patch.impostors ?? base.impostors),
            ),
      rounds: Math.min(MAX_ROUNDS, Math.max(MIN_ROUNDS, patch.rounds ?? base.rounds)),
    };
    setDraft(next);
    onSettings(next);
  };

  const toggleCategory = (id: string, checked: boolean): void => {
    const base =
      draft ?? (settingsProp === null ? null : normalizeSettings(settingsProp));
    if (base === null) return;
    if (
      base.mode === 'camaleon' &&
      categories !== null &&
      (categories.find((category) => category.id === id)?.wordCount ?? 0) <
        CAMALEON_GRID_SIZE
    ) {
      return;
    }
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
    const outcome = await nativeShare({
      title: 'El Impostor',
      text: `Entrá a la sala ${view.code} de El Impostor`,
      url: link,
    });
    if (outcome === 'shared') setShareStatus('Enlace compartido');
    else if (outcome === 'failed') setShareStatus('No se pudo compartir el enlace');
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

  const camaleonBlocked =
    settings?.mode === 'camaleon' &&
    categories !== null &&
    !categories.some(
      (category) =>
        category.wordCount >= CAMALEON_GRID_SIZE &&
        settings.categories.includes(category.id),
    );
  const mode: GameMode = settings?.mode ?? 'classic';
  const categoriesApply = modeNeedsCategories(mode);
  const impostorsApply = modeAppliesImpostors(mode);
  const optionalRolesApply = modeAppliesOptionalRoles(mode);
  const contrarrelojApplies = modeAppliesContrarreloj(mode);
  const minPlayers = minPlayersForMode(mode);
  const startHint =
    playerCount < minPlayers
      ? mode === 'dibujo'
        ? `Dibujo necesita al menos ${minPlayers} jugadores`
        : mode === 'infiltrado'
          ? `Infiltrado necesita al menos ${minPlayers} jugadores`
          : 'Se necesitan al menos 3 jugadores para empezar'
      : optionalRolesApply &&
          mrWhiteOn &&
          playerCount < MIN_PLAYERS_WITH_OPTIONAL_ROLE
        ? 'Mr. White necesita al menos 5 jugadores'
        : optionalRolesApply &&
            bufonOn &&
            playerCount < MIN_PLAYERS_WITH_OPTIONAL_ROLE
          ? 'Bufón necesita al menos 5 jugadores'
          : camaleonBlocked
            ? 'Camaleón necesita una categoría con al menos 16 palabras'
            : null;
  const canStart = view.lobby.canStart && startHint === null;

  const hintApplies = settings === null ? true : modeAppliesHint(settings.mode);
  const hintBlockedCopy =
    mode === 'infiltrado'
      ? 'No aplica en Infiltrado'
      : mode === 'preguntas'
        ? 'No aplica en Preguntas'
        : mode === 'dosPalabras'
          ? 'No aplica en Dos palabras'
          : 'No aplica en Camaleón';
  const mrWhiteNeedsPlayers = playerCount < MIN_PLAYERS_WITH_OPTIONAL_ROLE;
  const bufonNeedsPlayers = playerCount < MIN_PLAYERS_WITH_OPTIONAL_ROLE;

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
                <li key={player.id} className={`player-row${player.connected ? '' : ' offline'}`}>
                  <PlayerAvatar playerId={player.id} index={index} expression="happy" />
                  <span className="player-name">{player.name}</span>
                  <VoiceChip
                    playerId={player.id}
                    voice={view.voice}
                    voiceState={voiceState}
                    myPlayerId={view.playerId}
                  />
                  <span className="player-marks">
                    {player.isMe ? <span className="tag">vos</span> : null}
                    {player.isHost ? (
                      <span className="crown" role="img" aria-label="Anfitrión">
                        <CrownIcon />
                      </span>
                    ) : null}
                    {player.connected ? null : (
                      <span className="offline-note" role="img" aria-label="Desconectado">
                        sin señal
                      </span>
                    )}
                  </span>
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
            ) : (
              <>
                {canEdit ? (
                  <dl className="settings-summary">
                    <div>
                      <dt>Modo</dt>
                      <dd>{MODE_LABELS[settings.mode]}</dd>
                    </div>
                    {categoriesApply ? (
                      <div>
                        <dt>Categorías</dt>
                        <dd>{settings.categories.length}</dd>
                      </div>
                    ) : null}
                    {impostorsApply ? (
                      <div>
                        <dt>Impostores</dt>
                        <dd>{settings.impostors}</dd>
                      </div>
                    ) : null}
                    <div>
                      <dt>Rondas</dt>
                      <dd>{settings.rounds}</dd>
                    </div>
                  </dl>
                ) : (
                  <div className="readonly-settings">
                    <p>
                      <ChevronRightIcon className="readonly-icon" />
                      <span className="readonly-label">Modo:</span> {MODE_LABELS[settings.mode]}
                    </p>
                    <p className="readonly-cats">
                      <ChevronRightIcon className="readonly-icon" />
                      <span className="readonly-label">Categorías:</span>
                      {!categoriesApply ? (
                        <span> No aplica en Preguntas</span>
                      ) : (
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
                      )}
                    </p>
                    <p>
                      <ChevronRightIcon className="readonly-icon" />Impostores:{' '}
                      {impostorsApply ? settings.impostors : 'No aplica en Infiltrado'}
                    </p>
                    <p>
                      <ChevronRightIcon className="readonly-icon" />Rondas: {settings.rounds}
                    </p>
                    <p>
                      <ChevronRightIcon className="readonly-icon" />Pista al impostor:{' '}
                      {!hintApplies
                        ? hintBlockedCopy
                        : settings.hint
                          ? 'Sí'
                          : 'No'}
                    </p>
                    <p>
                      <ChevronRightIcon className="readonly-icon" />Mr. White:{' '}
                      {!optionalRolesApply
                        ? 'No aplica en Infiltrado'
                        : settings.mrWhite
                          ? 'Sí'
                          : 'No'}
                    </p>
                    <p>
                      <ChevronRightIcon className="readonly-icon" />Bufón:{' '}
                      {!optionalRolesApply
                        ? 'No aplica en Infiltrado'
                        : settings.bufon
                          ? 'Sí'
                          : 'No'}
                    </p>
                    <p>
                      <ChevronRightIcon className="readonly-icon" />Contrarreloj:{' '}
                      {!contrarrelojApplies
                        ? 'No aplica en Infiltrado'
                        : settings.contrarreloj
                          ? 'Sí'
                          : 'No'}
                    </p>
                  </div>
                )}
                {canEdit ? (
                  <details className="settings-more">
                    <summary className="btn ghost">
                      <SlidersIcon />
                      Cambiar ajustes
                    </summary>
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

                {categoriesApply ? (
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
                        const camaleonMode = settings.mode === 'camaleon';
                        const tooSmall =
                          camaleonMode && category.wordCount < CAMALEON_GRID_SIZE;
                        return (
                          <li key={category.id}>
                            <label
                              className={`check-item${tooSmall ? ' disabled' : ''}`}
                            >
                              <input
                                type="checkbox"
                                checked={checked}
                                disabled={onlyOne || tooSmall}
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
                                {tooSmall ? (
                                  <span className="cat-min">Necesita 16 palabras</span>
                                ) : null}
                              </span>
                            </label>
                          </li>
                        );
                      })}
                    </ul>
                  )}
                </fieldset>
                ) : null}

                <div className={`field${impostorsApply ? '' : ' disabled'}`}>
                  <span className="field-label" id="impostores-label">
                    Impostores
                  </span>
                  <div className="stepper">
                    <button
                      type="button"
                      className="icon-btn"
                      aria-label="Menos impostores"
                      disabled={!impostorsApply || currentImpostors <= MIN_IMPOSTORS}
                      onClick={() => update({ impostors: currentImpostors - 1 })}
                    >
                      −
                    </button>
                    <output key={currentImpostors} aria-label="Impostores">{currentImpostors}</output>
                    <button
                      type="button"
                      className="icon-btn"
                      aria-label="Más impostores"
                      disabled={!impostorsApply || currentImpostors >= maxImpostors}
                      onClick={() => update({ impostors: currentImpostors + 1 })}
                    >
                      +
                    </button>
                  </div>
                  {impostorsApply ? (
                    <p className="hint">
                      1 a {maxImpostors} con {playerCount} {playerCount === 1 ? 'jugador' : 'jugadores'}
                    </p>
                  ) : (
                    <p className="hint">No aplica en Infiltrado</p>
                  )}
                </div>

                <div className="field">
                  <label className={`switch-row${hintApplies ? '' : ' disabled'}`}>
                    <span>Pista al impostor</span>
                    <input
                      type="checkbox"
                      role="switch"
                      aria-label="Pista al impostor"
                      checked={settings.hint}
                      disabled={!hintApplies}
                      onChange={(event) => update({ hint: event.target.checked })}
                    />
                    <span className="switch-track" aria-hidden="true">
                      <span className="switch-knob" />
                    </span>
                  </label>
                  {!hintApplies ? <p className="hint">{hintBlockedCopy}</p> : null}
                </div>

                <div className="field">
                  <label
                    className={`switch-row${
                      !optionalRolesApply ||
                      (mrWhiteNeedsPlayers && !mrWhiteOn)
                        ? ' disabled'
                        : ''
                    }`}
                  >
                    <span className="switch-label">
                      <MrWhiteIcon className="switch-icon" />
                      Mr. White
                    </span>
                    <input
                      type="checkbox"
                      role="switch"
                      aria-label="Mr. White"
                      checked={mrWhiteOn}
                      disabled={
                        !optionalRolesApply || (mrWhiteNeedsPlayers && !mrWhiteOn)
                      }
                      onChange={(event) => update({ mrWhite: event.target.checked })}
                    />
                    <span className="switch-track" aria-hidden="true">
                      <span className="switch-knob" />
                    </span>
                  </label>
                  <p className="hint">
                    {!optionalRolesApply
                      ? 'No aplica en Infiltrado'
                      : mrWhiteNeedsPlayers
                        ? 'Mr. White necesita al menos 5 jugadores'
                        : 'Sin palabra: gana solo si adivina'}
                  </p>
                </div>

                <div className="field">
                  <label
                    className={`switch-row${
                      !optionalRolesApply || (bufonNeedsPlayers && !bufonOn)
                        ? ' disabled'
                        : ''
                    }`}
                  >
                    <span className="switch-label">
                      <BufonIcon className="switch-icon" />
                      Bufón
                    </span>
                    <input
                      type="checkbox"
                      role="switch"
                      aria-label="Bufón"
                      checked={bufonOn}
                      disabled={
                        !optionalRolesApply || (bufonNeedsPlayers && !bufonOn)
                      }
                      onChange={(event) => update({ bufon: event.target.checked })}
                    />
                    <span className="switch-track" aria-hidden="true">
                      <span className="switch-knob" />
                    </span>
                  </label>
                  <p className="hint">
                    {!optionalRolesApply
                      ? 'No aplica en Infiltrado'
                      : bufonNeedsPlayers
                        ? 'Bufón necesita al menos 5 jugadores'
                        : 'Gana si lo votan'}
                  </p>
                </div>

                <div className="field">
                  <label
                    className={`switch-row${contrarrelojApplies ? '' : ' disabled'}`}
                  >
                    <span className="switch-label">
                      <SparkleIcon className="switch-icon" />
                      Contrarreloj
                    </span>
                    <input
                      type="checkbox"
                      role="switch"
                      aria-label="Contrarreloj"
                      checked={settings.contrarreloj === true}
                      disabled={!contrarrelojApplies}
                      onChange={(event) =>
                        update({ contrarreloj: event.target.checked })
                      }
                    />
                    <span className="switch-track" aria-hidden="true">
                      <span className="switch-knob" />
                    </span>
                  </label>
                  <p className="hint">
                    {contrarrelojApplies
                      ? '90 s para debatir y votar'
                      : 'No aplica en Infiltrado'}
                  </p>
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
                  </details>
                ) : null}
              </>
            )}
          </section>
        </div>
      </div>

      {canEdit ? (
        <div className="footer-actions lobby-start">
          {startHint !== null ? <p className="muted">{startHint}</p> : null}
          <button
            type="button"
            className="pill-btn expand"
            disabled={!canStart}
            onClick={onStart}
          >
            <SparkleIcon />
            Empezar
          </button>
        </div>
      ) : (
        <p className="muted center waiting-line">
          Esperando que el anfitrión empiece… Hay {playerCount} de {MIN_PLAYERS} jugadores.
        </p>
      )}
    </div>
  );
}
