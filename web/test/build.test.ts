// @vitest-environment node
import { execFileSync } from 'node:child_process';
import { existsSync, readFileSync, readdirSync } from 'node:fs';
import { join } from 'node:path';
import { describe, expect, it } from 'vitest';

const webRoot = process.cwd();
const serverPublic = join(webRoot, '..', 'server', 'public');

interface ManifestIcon {
  src: string;
  sizes: string;
  type: string;
  purpose?: string;
}

interface ManifestShape {
  name: string;
  short_name: string;
  lang: string;
  display: string;
  orientation: string;
  theme_color: string;
  background_color: string;
  icons: ManifestIcon[];
}

function sourceFiles(dir: string, prefix = ''): string[] {
  const files: string[] = [];
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    if (entry.name === 'node_modules' || entry.name === 'dist') continue;
    const relative = prefix === '' ? entry.name : `${prefix}/${entry.name}`;
    if (entry.isDirectory()) {
      files.push(...sourceFiles(join(dir, entry.name), relative));
    } else {
      files.push(relative);
    }
  }
  return files;
}

describe('web build and PWA output (S11)', () => {
  it(
    'npm run build produces the SPA, manifest, service worker, fonts and icons in server/public',
    () => {
      const env = { ...process.env };
      delete env.NODE_ENV;
      execFileSync('npm', ['run', 'build'], {
        cwd: webRoot,
        env,
        encoding: 'utf8',
        stdio: 'pipe',
        timeout: 120_000,
      });

      expect(existsSync(join(serverPublic, '.gitkeep'))).toBe(true);
      const indexHtml = readFileSync(join(serverPublic, 'index.html'), 'utf8');
      expect(indexHtml).toContain('<div id="root"></div>');
      expect(indexHtml).toContain('manifest.webmanifest');

      const manifest = JSON.parse(
        readFileSync(join(serverPublic, 'manifest.webmanifest'), 'utf8'),
      ) as ManifestShape;
      expect(manifest.name).toBe('El Impostor');
      expect(manifest.short_name).toBe('Impostor');
      expect(manifest.lang).toBe('es');
      expect(manifest.display).toBe('standalone');
      expect(manifest.orientation).toBe('portrait');
      expect(manifest.theme_color).toBe('#0D0A14');
      expect(manifest.background_color).toBe('#0D0A14');
      expect(manifest.icons.map((icon) => `${icon.sizes}:${icon.purpose ?? 'any'}`).sort()).toEqual([
        '192x192:any',
        '192x192:maskable',
        '512x512:any',
        '512x512:maskable',
      ]);
      for (const icon of manifest.icons) {
        expect(existsSync(join(serverPublic, icon.src))).toBe(true);
        expect(icon.type).toBe('image/png');
      }

      const serviceWorkerPath = join(serverPublic, 'sw.js');
      expect(existsSync(serviceWorkerPath)).toBe(true);
      const serviceWorker = readFileSync(serviceWorkerPath, 'utf8');
      expect(serviceWorker.length).toBeGreaterThan(500);
      expect(serviceWorker).toMatch(/precache|workbox/i);
      expect(serviceWorker).toContain('precacheAndRoute');
      expect(serviceWorker).toContain('index.html');
      expect(serviceWorker).toContain('icons/icon-192.png');
      expect(serviceWorker).toContain('denylist');
      expect(serviceWorker).toContain('api');

      for (const font of [
        'Archivo-500.woff2',
        'Archivo-600.woff2',
        'Archivo-700.woff2',
        'Archivo-800.woff2',
        'ArchivoBlack-Regular.woff2',
      ]) {
        expect(existsSync(join(serverPublic, 'fonts', font))).toBe(true);
      }

      const source = sourceFiles(join(webRoot, 'src'));
      expect(source.some((file) => /\.(js|jsx|mjs|cjs)$/.test(file))).toBe(false);
      const topLevel = readdirSync(webRoot, { withFileTypes: true })
        .filter((entry) => entry.isFile())
        .map((entry) => entry.name);
      expect(topLevel.some((file) => /\.(js|jsx|mjs|cjs)$/.test(file))).toBe(false);
    },
    120_000,
  );
});
