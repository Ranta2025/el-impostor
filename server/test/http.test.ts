import { describe, expect, it } from 'vitest';
import { SELF } from 'cloudflare:test';
import { CATALOG } from '../src/catalog';
import {
  CODE_PATTERN,
  createRoom,
  createRoomCode,
  nextIp,
  openSocketRaw,
  roomInfo,
  seatPlayers,
} from './helpers';

interface ErrorBody {
  error: { code: string; message: string };
}

interface InfoBody {
  exists: boolean;
  players: number;
  started: boolean;
}

describe('HTTP API (S9)', () => {
  it('POST /api/rooms returns a 6-char code from the alphabet and codes are unique', async () => {
    const codes = new Set<string>();
    for (let i = 0; i < 6; i++) {
      const code = await createRoomCode();
      expect(code).toMatch(CODE_PATTERN);
      expect(code.length).toBe(6);
      expect(codes.has(code)).toBe(false);
      codes.add(code);
    }
  });

  it('POST /api/rooms rejects bodies that are not a JSON object', async () => {
    const ip = nextIp();
    const invalid = await SELF.fetch('https://impostor.test/api/rooms', {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'cf-connecting-ip': ip },
      body: 'not json',
    });
    expect(invalid.status).toBe(400);
    const body = (await invalid.json()) as ErrorBody;
    expect(body.error.code).toBe('invalid_body');
    expect(body.error.message.length).toBeGreaterThan(0);

    const array = await SELF.fetch('https://impostor.test/api/rooms', {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'cf-connecting-ip': nextIp() },
      body: '[]',
    });
    expect(array.status).toBe(400);
    expect(((await array.json()) as ErrorBody).error.code).toBe('invalid_body');
  });

  it('POST /api/rooms allows 10 creations per hour per IP, then returns 429', async () => {
    const ip = '203.0.113.44';
    const codes = new Set<string>();
    for (let i = 0; i < 10; i++) {
      const response = await createRoom(ip);
      expect(response.status, `creation ${i + 1}`).toBe(201);
      const body = (await response.json()) as { code: string };
      expect(body.code).toMatch(CODE_PATTERN);
      codes.add(body.code);
    }
    expect(codes.size).toBe(10);

    const blocked = await createRoom(ip);
    expect(blocked.status).toBe(429);
    const body = (await blocked.json()) as ErrorBody;
    expect(body.error.code).toBe('rate_limited');
    expect(body.error.message.length).toBeGreaterThan(0);

    const otherIp = await createRoom('203.0.113.45');
    expect(otherIp.status).toBe(201);
  });

  it('GET /api/rooms/:code reports existence, player count and started flag', async () => {
    const code = await createRoomCode();
    const fresh = await roomInfo(code);
    expect(fresh.status).toBe(200);
    expect((await fresh.json()) as InfoBody).toEqual({
      exists: true,
      players: 0,
      started: false,
    });

    const seats = await seatPlayers(code, ['Ana', 'Beto', 'Carla']);
    const joined = await roomInfo(code);
    expect(joined.status).toBe(200);
    expect((await joined.json()) as InfoBody).toEqual({
      exists: true,
      players: 3,
      started: false,
    });

    const host = seats[0]!;
    host.client.send({
      type: 'settings',
      mode: 'classic',
      categories: ['comida'],
      impostors: 1,
      hint: true,
      rounds: 1,
    });
    host.client.send({ type: 'start' });
    await host.client.waitForType('card');
    const started = await roomInfo(code);
    expect(started.status).toBe(200);
    expect((await started.json()) as InfoBody).toEqual({
      exists: true,
      players: 3,
      started: true,
    });
  });


  it('GET /api/categories returns the public catalog with word counts, cacheable 1 h', async () => {
    const response = await SELF.fetch('https://impostor.test/api/categories');
    expect(response.status).toBe(200);
    expect(response.headers.get('content-type')).toContain('application/json');
    expect(response.headers.get('cache-control')).toBe('public, max-age=3600');
    const body = (await response.json()) as Array<{ id: string; name: string; wordCount: number }>;
    expect(body).toEqual(
      CATALOG.map((category) => ({
        id: category.id,
        name: category.name,
        wordCount: category.words.length,
      })),
    );
    expect(body.length).toBeGreaterThanOrEqual(16);
    for (const entry of body) {
      expect(Object.keys(entry).sort()).toEqual(['id', 'name', 'wordCount']);
      expect(entry.id.length).toBeGreaterThan(0);
      expect(entry.name.length).toBeGreaterThan(0);
      expect(entry.wordCount).toBeGreaterThanOrEqual(20);
    }
  });

  it('GET /api/categories rejects other methods', async () => {
    const response = await SELF.fetch('https://impostor.test/api/categories', { method: 'POST' });
    expect(response.status).toBe(405);
    expect(((await response.json()) as ErrorBody).error.code).toBe('method_not_allowed');
  });

  it('GET and WebSocket upgrade return 404 for unknown or malformed codes', async () => {
    for (const code of ['ZZZZZZ', 'abc', 'AAAAAA1']) {
      const info = await roomInfo(code);
      expect(info.status, code).toBe(404);
      const body = (await info.json()) as ErrorBody;
      expect(body.error.code).toBe('not_found');
      expect(body.error.message.length).toBeGreaterThan(0);
      const ws = await openSocketRaw(code);
      expect(ws.status, code).toBe(404);
    }
  });
});
