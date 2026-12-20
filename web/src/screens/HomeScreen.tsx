import { MAX_NAME_LENGTH, ROOM_CODE_PATTERN } from '../prefs';

interface HomeScreenProps {
  name: string;
  code: string;
  busy: boolean;
  error: string | null;
  onNameChange: (value: string) => void;
  onCodeChange: (value: string) => void;
  onCreate: () => void;
  onJoin: () => void;
  onOpenTheme: () => void;
}

export function HomeScreen({
  name,
  code,
  busy,
  error,
  onNameChange,
  onCodeChange,
  onCreate,
  onJoin,
  onOpenTheme,
}: HomeScreenProps) {
  const trimmedName = name.trim();
  const canCreate = trimmedName.length > 0 && !busy;
  const canJoin = trimmedName.length > 0 && ROOM_CODE_PATTERN.test(code) && !busy;

  return (
    <div className="home-screen">
      <div className="home-bento">
        <div className="home-copy">
          <header className="top-bar home-top">
            <div className="brand">
              <span className="brand-sticker" aria-hidden="true">
                🎭
              </span>
              <span className="brand-name">El Impostor</span>
            </div>
            <button type="button" className="icon-btn theme-pill" onClick={onOpenTheme}>
              Tema
            </button>
          </header>

          <div className="home-hero">
            <p className="kicker sticker">ONLINE · CON AMIGOS</p>
            <h1 className="hero-title">
              ¿Quién está <span className="accent-text">mintiendo?</span>
            </h1>
            <p className="muted">Jugá online con amigos. Creá una sala o unite con un código.</p>
          </div>

          {error !== null ? (
            <div className="alert" role="alert">
              {error}
            </div>
          ) : null}
        </div>

        <div className="home-actions">
          <div className="panel form-panel create-panel">
            <div className="field">
              <label htmlFor="player-name">Tu nombre</label>
              <input
                id="player-name"
                value={name}
                maxLength={MAX_NAME_LENGTH}
                autoComplete="nickname"
                onChange={(event) => onNameChange(event.target.value)}
              />
            </div>

            <button
              type="button"
              className="pill-btn expand"
              disabled={!canCreate}
              onClick={onCreate}
            >
              {busy ? 'Creando…' : 'Crear sala'}
            </button>
          </div>

          <div className="or-divider" aria-hidden="true">
            <span>o</span>
          </div>

          <div className="panel form-panel join-panel">
            <div className="field">
              <label htmlFor="room-code">Código de sala</label>
              <input
                id="room-code"
                value={code}
                maxLength={6}
                autoCapitalize="characters"
                autoComplete="off"
                spellCheck={false}
                placeholder="ABC234"
                onChange={(event) => onCodeChange(event.target.value.toUpperCase())}
              />
            </div>
            <button
              type="button"
              className="pill-btn expand ghost"
              disabled={!canJoin}
              onClick={onJoin}
            >
              Unirme con código
            </button>
          </div>
        </div>
      </div>
    </div>
  );
}
