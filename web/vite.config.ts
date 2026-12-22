import { writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import react from '@vitejs/plugin-react';
import type { Plugin } from 'vite';
import { VitePWA } from 'vite-plugin-pwa';
import { defineConfig } from 'vitest/config';

const projectRoot = fileURLToPath(new URL('.', import.meta.url));
const sharedRoot = fileURLToPath(new URL('../shared', import.meta.url));
const outputDir = fileURLToPath(new URL('../server/public', import.meta.url));
const gitkeepPath = fileURLToPath(new URL('../server/public/.gitkeep', import.meta.url));

function keepGitkeep(): Plugin {
  return {
    name: 'keep-server-public-gitkeep',
    apply: 'build',
    closeBundle() {
      writeFileSync(gitkeepPath, '', 'utf8');
    },
  };
}

export default defineConfig({
  plugins: [
    react(),
    VitePWA({
      registerType: 'autoUpdate',
      injectRegister: 'auto',
      filename: 'sw.js',
      manifestFilename: 'manifest.webmanifest',
      manifest: {
        name: 'El Impostor',
        short_name: 'Impostor',
        description: 'El Impostor online: salas con amigos desde el teléfono o la web.',
        lang: 'es',
        start_url: '/',
        scope: '/',
        display: 'standalone',
        orientation: 'portrait',
        theme_color: '#0D0A14',
        background_color: '#0D0A14',
        icons: [
          { src: '/icons/icon-192.png', sizes: '192x192', type: 'image/png', purpose: 'any' },
          { src: '/icons/icon-512.png', sizes: '512x512', type: 'image/png', purpose: 'any' },
          { src: '/icons/maskable-192.png', sizes: '192x192', type: 'image/png', purpose: 'maskable' },
          { src: '/icons/maskable-512.png', sizes: '512x512', type: 'image/png', purpose: 'maskable' },
        ],
      },
      workbox: {
        globPatterns: ['**/*.{html,js,css,woff2}'],
        navigateFallback: '/index.html',
        navigateFallbackDenylist: [/^\/api\//],
      },
    }),
    keepGitkeep(),
  ],
  server: {
    fs: {
      allow: [projectRoot, sharedRoot],
    },
  },
  build: {
    outDir: outputDir,
    emptyOutDir: true,
    target: 'es2022',
  },
  test: {
    environment: 'jsdom',
    include: ['test/**/*.test.{ts,tsx}'],
    setupFiles: ['./test/setup.ts'],
    restoreMocks: true,
    testTimeout: 20_000,
    hookTimeout: 20_000,
    // The build test spawns vite build; serial files keep timers reliable on loaded machines.
    maxWorkers: 1,
  },
});
