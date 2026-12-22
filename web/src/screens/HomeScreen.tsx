import {
  ChevronDownIcon,
  DownloadIcon,
  EyeOffIcon,
  KeyIcon,
  PaletteIcon,
  PlusIcon,
  SmartphoneIcon,
  SparkleIcon,
  StarIcon,
  UsersIcon,
} from '../components/icons';
import { AppMark } from '../components/AppMark';
import { MAX_NAME_LENGTH, ROOM_CODE_PATTERN } from '../prefs';

export const ANDROID_APK_URL =
  'https://github.com/Ranta2025/el-impostor/releases/latest/download/el-impostor.apk';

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
      <header className="top-bar home-top">
        <div className="brand">
          <span className="brand-sticker" aria-hidden="true">
            <AppMark />
          </span>
          <span className="brand-name">El Impostor</span>
        </div>
        <div className="top-actions">
          <button type="button" className="icon-btn nav-btn theme-pill" onClick={onOpenTheme}>
            <PaletteIcon />Tema
          </button>
        </div>
      </header>

      <div className="home-bento">
        <div className="home-copy">
          <div className="home-hero">
            <p className="kicker sticker">
              <SparkleIcon className="kicker-icon" />
              ONLINE · CON AMIGOS
            </p>
            <h1 className="hero-title">
              ¿Quién está <span className="accent-text">mintiendo?</span>
            </h1>
            <p className="muted">Jugá online con amigos. Creá una sala o unite con un código.</p>
            <div className="hero-marks" aria-hidden="true">
              <span className="mark-tile">
                <AppMark />
              </span>
              <span className="mark-tile tone-b">
                <UsersIcon />
              </span>
              <span className="mark-tile tone-d">
                <EyeOffIcon />
              </span>
              <span className="mark-star tone-c">
                <StarIcon />
              </span>
            </div>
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
              <PlusIcon />
              {busy ? 'Creando…' : 'Crear sala'}
            </button>
          </div>

          <div className="or-divider" aria-hidden="true">
            <span className="or-line" />
            <span className="or-badge">
              <span className="or-word">o</span>
              <ChevronDownIcon className="or-chevron" />
            </span>
            <span className="or-line" />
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
              <KeyIcon />
              Unirme con código
            </button>
          </div>

          <a
            className="download-apk panel"
            href={ANDROID_APK_URL}
            target="_blank"
            rel="noopener noreferrer"
          >
            <span className="download-apk-icon tone-b" aria-hidden="true">
              <SmartphoneIcon />
            </span>
            <span className="download-apk-copy">
              <strong>App para Android</strong>
              <span>Descargá la última versión (APK)</span>
            </span>
            <DownloadIcon className="download-apk-arrow" />
          </a>
        </div>
      </div>
    </div>
  );
}
