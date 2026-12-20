import { PALETTES } from '../theme';
import { CheckIcon, PaletteIcon, XIcon } from './icons';

interface ThemePickerProps {
  current: string;
  onSelect: (id: string) => void;
  onClose: () => void;
}

export function ThemePicker({ current, onSelect, onClose }: ThemePickerProps) {
  return (
    <div className="modal-backdrop" role="presentation" onClick={onClose}>
      <div
        className="sheet theme-sheet"
        role="dialog"
        aria-modal="true"
        aria-labelledby="theme-title"
        onClick={(event) => event.stopPropagation()}
      >
        <div className="sheet-head">
          <div>
            <p className="kicker sticker">
              <PaletteIcon className="kicker-icon" />
              APARIENCIA
            </p>
            <h2 id="theme-title">Tema</h2>
          </div>
          <button type="button" className="icon-btn" aria-label="Cerrar" onClick={onClose}>
            <XIcon />
          </button>
        </div>
        <p className="muted">Elegí la paleta del cartel. Se guarda en este dispositivo.</p>
        <ul className="theme-grid">
          {PALETTES.map((palette) => {
            const selected = palette.id === current;
            return (
              <li key={palette.id}>
                <button
                  type="button"
                  className={`theme-tile${selected ? ' selected' : ''}`}
                  data-theme={palette.id}
                  aria-pressed={selected}
                  aria-label={`${palette.name} · ${palette.tagline}`}
                  onClick={() => onSelect(palette.id)}
                >
                  <span className="theme-tile-name">{palette.name}</span>
                  <span className="theme-tile-tagline">{palette.tagline}</span>
                  <span className="theme-tile-preview" aria-hidden="true">
                    <span className="theme-mini-card">?</span>
                    <span className="theme-mini-pill">Jugar</span>
                    <span className="theme-swatches">
                      <span />
                      <span />
                      <span />
                      <span />
                    </span>
                  </span>
                  {selected ? (
                    <span className="theme-check">
                      <CheckIcon />
                      Elegido
                    </span>
                  ) : null}
                </button>
              </li>
            );
          })}
        </ul>
      </div>
    </div>
  );
}
