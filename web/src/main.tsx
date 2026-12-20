import { createRoot } from 'react-dom/client';
import App from './App';
import './styles.css';
import { applyTheme, loadThemeId } from './theme';

const container = document.getElementById('root');
if (container === null) throw new Error('No se encontró el contenedor #root');

applyTheme(loadThemeId());

createRoot(container).render(<App />);
