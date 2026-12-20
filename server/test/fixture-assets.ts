/**
 * Test-only fixture: if no real web build exists in server/public, write a
 * tiny SPA shell so the Workers pool asset router has an index.html to serve.
 * The marker file lets cleanup remove only the fixture we created.
 */
import { readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const indexUrl = new URL('../public/index.html', import.meta.url);
const markerUrl = new URL('../public/.test-fixture-created', import.meta.url);

function exists(url: URL): boolean {
  try {
    readFileSync(fileURLToPath(url), 'utf8');
    return true;
  } catch {
    return false;
  }
}

if (!exists(indexUrl)) {
  writeFileSync(
    fileURLToPath(indexUrl),
    '<!doctype html><html lang="es"><head><meta charset="UTF-8"><title>El Impostor</title></head><body><div id="root"></div></body></html>',
    'utf8',
  );
  writeFileSync(fileURLToPath(markerUrl), '1', 'utf8');
}
