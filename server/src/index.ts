import type { Env } from './env';
import { Room } from './room';
import {
  ROOM_CODE_ALPHABET,
  ROOM_CODE_LENGTH,
  type CategoriesResponse,
  type CreateRoomResponse,
} from '../../shared/protocol';
import { CATALOG } from './catalog';

export { Room };

const ROOM_CREATIONS_PER_HOUR = 10;
const RATE_WINDOW_SECONDS = 3600;

function jsonResponse(data: unknown, status: number): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store',
    },
  });
}

function errorResponse(status: number, code: string, message: string): Response {
  return jsonResponse({ error: { code, message } }, status);
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

function isValidCode(code: string): boolean {
  return /^[ABCDEFGHJKMNPQRSTUVWXYZ23456789]{6}$/.test(code);
}

function generateRoomCode(): string {
  const maxUnbiased = Math.floor(256 / ROOM_CODE_ALPHABET.length) * ROOM_CODE_ALPHABET.length;
  let code = '';
  const buffer = new Uint8Array(8);
  while (code.length < ROOM_CODE_LENGTH) {
    crypto.getRandomValues(buffer);
    for (const byte of buffer) {
      if (byte >= maxUnbiased) continue;
      code += ROOM_CODE_ALPHABET[byte % ROOM_CODE_ALPHABET.length];
      if (code.length === ROOM_CODE_LENGTH) break;
    }
  }
  return code;
}

/** Constant-time comparison; hashing first gives both sides the same length. */
async function sameSecret(given: string, expected: string): Promise<boolean> {
  const encoder = new TextEncoder();
  const [a, b] = await Promise.all(
    [given, expected].map((value) => crypto.subtle.digest('SHA-256', encoder.encode(value))),
  );
  return crypto.subtle.timingSafeEqual(a!, b!);
}

/** The front door's forwarded IP counts only when it proves who it is (F8). */
async function clientIp(request: Request, env: Env): Promise<string> {
  const forwarded = request.headers.get('x-impostor-client-ip');
  const given = request.headers.get('x-impostor-proxy-secret');
  if (env.FRONTDOOR_SECRET && forwarded && given !== null) {
    if (await sameSecret(given, env.FRONTDOOR_SECRET)) return forwarded;
  }
  return request.headers.get('cf-connecting-ip') ?? 'unknown';
}

async function allowRoomCreation(
  kv: KVNamespace,
  ip: string,
  nowSeconds: number,
): Promise<boolean> {
  const bucket = Math.floor(nowSeconds / RATE_WINDOW_SECONDS);
  const key = `rooms:${ip}:${bucket}`;
  const currentRaw = await kv.get(key);
  const current = currentRaw === null ? 0 : Number.parseInt(currentRaw, 10);
  if (Number.isFinite(current) && current >= ROOM_CREATIONS_PER_HOUR) return false;
  const next = (Number.isFinite(current) ? current : 0) + 1;
  await kv.put(key, String(next), { expirationTtl: RATE_WINDOW_SECONDS * 2 });
  return true;
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    const path = url.pathname;

    if (path === '/api/rooms') {
      if (request.method !== 'POST') {
        return errorResponse(405, 'method_not_allowed', 'Usá POST para crear una sala');
      }
      let raw: unknown;
      try {
        raw = await request.json();
      } catch {
        return errorResponse(400, 'invalid_body', 'El cuerpo debe ser un objeto JSON');
      }
      if (!isRecord(raw)) {
        return errorResponse(400, 'invalid_body', 'El cuerpo debe ser un objeto JSON');
      }
      const ip = await clientIp(request, env);
      const nowSeconds = Math.floor(Date.now() / 1000);
      let allowed: boolean;
      try {
        allowed = await allowRoomCreation(env.ROOMS_KV, ip, nowSeconds);
      } catch {
        return errorResponse(
          503,
          'rate_limit_unavailable',
          'No se pudo verificar el límite de creación de salas',
        );
      }
      if (!allowed) {
        return errorResponse(
          429,
          'rate_limited',
          'Demasiadas salas creadas desde esta conexión. Probá de nuevo más tarde.',
        );
      }
      for (let attempt = 0; attempt < 8; attempt++) {
        const code = generateRoomCode();
        const stub = env.ROOM.get(env.ROOM.idFromName(code));
        const response = await stub.fetch(
          new Request(`https://room.internal/create?code=${code}`, { method: 'POST' }),
        );
        if (response.status === 200) {
          const body: CreateRoomResponse = { code };
          return jsonResponse(body, 201);
        }
        if (response.status === 409) continue;
        return errorResponse(503, 'room_unavailable', 'No se pudo crear la sala');
      }
      return errorResponse(503, 'room_unavailable', 'No se pudo crear la sala');
    }

    if (path === '/api/categories') {
      if (request.method !== 'GET') {
        return errorResponse(405, 'method_not_allowed', 'Usá GET para consultar las categorías');
      }
      const categories: CategoriesResponse = CATALOG.map((category) => ({
        id: category.id,
        name: category.name,
        wordCount: category.words.length,
      }));
      return new Response(JSON.stringify(categories), {
        status: 200,
        headers: {
          'content-type': 'application/json; charset=utf-8',
          'cache-control': 'public, max-age=3600',
        },
      });
    }

    const infoMatch = /^\/api\/rooms\/([^/]+)$/.exec(path);
    if (infoMatch) {
      if (request.method !== 'GET') {
        return errorResponse(405, 'method_not_allowed', 'Usá GET para consultar una sala');
      }
      const code = infoMatch[1] ?? '';
      if (!isValidCode(code)) {
        return errorResponse(404, 'not_found', 'No existe esa sala');
      }
      const stub = env.ROOM.get(env.ROOM.idFromName(code));
      return stub.fetch(new Request('https://room.internal/info'));
    }

    const wsMatch = /^\/api\/rooms\/([^/]+)\/ws$/.exec(path);
    if (wsMatch) {
      if (request.method !== 'GET') {
        return errorResponse(405, 'method_not_allowed', 'Usá GET para abrir el WebSocket');
      }
      const code = wsMatch[1] ?? '';
      if (!isValidCode(code)) {
        return errorResponse(404, 'not_found', 'No existe esa sala');
      }
      const stub = env.ROOM.get(env.ROOM.idFromName(code));
      return stub.fetch(request);
    }

    return errorResponse(404, 'not_found', 'No existe esa ruta');
  },
} satisfies ExportedHandler<Env>;
