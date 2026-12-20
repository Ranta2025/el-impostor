import { describe, expect, it } from 'vitest';
import { SELF, env } from 'cloudflare:test';
import type { CreateRoomResponse } from '../../shared/protocol';
import { createRoom, nextIp, openSocket } from './helpers';

interface ErrorBody {
  error: { code: string; message: string };
}

describe('Worker static assets hosting and SPA fallback (S6, S11)', () => {
  it('serves index.html at the root from the ASSETS binding', async () => {
    const response = await env.ASSETS.fetch(new Request('https://impostor.test/'));
    expect(response.status).toBe(200);
    expect(response.headers.get('content-type')).toContain('text/html');
    const html = await response.text();
    expect(html).toContain('id="root"');
  });

  it('unknown non-API paths fall back to the SPA shell', async () => {
    const response = await env.ASSETS.fetch(new Request('https://impostor.test/sala/ABC234'));
    expect(response.status).toBe(200);
    expect(response.headers.get('content-type')).toContain('text/html');
    expect(await response.text()).toContain('id="root"');
  });

  it('/api/* and WebSocket upgrades still reach the Worker', async () => {
    const created = await createRoom(nextIp());
    expect(created.status).toBe(201);
    const { code } = (await created.json()) as CreateRoomResponse;

    const unknown = await SELF.fetch('https://impostor.test/api/no-existe');
    expect(unknown.status).toBe(404);
    expect(unknown.headers.get('content-type')).toContain('application/json');
    const error = (await unknown.json()) as ErrorBody;
    expect(error.error.code).toBe('not_found');

    const ws = await openSocket(code);
    ws.close();
  });

  it('GET /api/categories is served by the Worker, not the SPA shell', async () => {
    const response = await SELF.fetch('https://impostor.test/api/categories');
    expect(response.status).toBe(200);
    expect(response.headers.get('content-type')).toContain('application/json');
    expect(Array.isArray(await response.json())).toBe(true);
  });
});
