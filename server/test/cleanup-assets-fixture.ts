/** Removes the tiny asset fixture created by fixture-assets.ts, if any. */
import { readFileSync, unlinkSync } from 'node:fs';
import { fileURLToPath } from 'node:url';

const indexUrl = new URL('../public/index.html', import.meta.url);
const markerUrl = new URL('../public/.test-fixture-created', import.meta.url);

let createdByFixture = false;
try {
  readFileSync(fileURLToPath(markerUrl), 'utf8');
  createdByFixture = true;
} catch {
  createdByFixture = false;
}

if (createdByFixture) {
  try {
    unlinkSync(fileURLToPath(indexUrl));
  } catch {
    // already gone
  }
  try {
    unlinkSync(fileURLToPath(markerUrl));
  } catch {
    // already gone
  }
}
