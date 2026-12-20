import type {
  CategoriesResponse,
  CreateRoomResponse,
  HttpErrorBody,
  RoomInfoResponse,
} from '../../../shared/protocol';
import { resolveServerBaseUrl } from './RoomClient';

export class ApiError extends Error {
  readonly status: number;
  readonly code: string;

  constructor(status: number, code: string, message: string) {
    super(message);
    this.name = 'ApiError';
    this.status = status;
    this.code = code;
  }
}

function isRecord(value: unknown): value is Record<string, unknown> {
  return typeof value === 'object' && value !== null && !Array.isArray(value);
}

async function parseError(response: Response): Promise<ApiError> {
  let code = 'http_error';
  let message = `Error del servidor (${response.status})`;
  try {
    const body: unknown = await response.json();
    if (isRecord(body) && isRecord(body.error)) {
      const error = body.error as Partial<HttpErrorBody['error']>;
      if (typeof error.code === 'string') code = error.code;
      if (typeof error.message === 'string' && error.message.length > 0) message = error.message;
    }
  } catch {
    // Keep the generic Spanish message.
  }
  return new ApiError(response.status, code, message);
}

async function requestJson<T>(
  path: string,
  init: RequestInit,
  baseUrl: string,
  fetchImpl: typeof fetch,
): Promise<T> {
  const response = await fetchImpl(`${baseUrl}${path}`, init);
  if (!response.ok) throw await parseError(response);
  return (await response.json()) as T;
}

export async function createRoom(
  baseUrl: string = resolveServerBaseUrl(),
  fetchImpl: typeof fetch = fetch,
): Promise<string> {
  const body = await requestJson<CreateRoomResponse>(
    '/api/rooms',
    {
      method: 'POST',
      headers: { 'content-type': 'application/json' },
      body: '{}',
    },
    baseUrl,
    fetchImpl,
  );
  return body.code;
}

export async function getRoomInfo(
  code: string,
  baseUrl: string = resolveServerBaseUrl(),
  fetchImpl: typeof fetch = fetch,
): Promise<RoomInfoResponse> {
  return requestJson<RoomInfoResponse>(
    `/api/rooms/${encodeURIComponent(code)}`,
    { method: 'GET' },
    baseUrl,
    fetchImpl,
  );
}

export async function getCategories(
  baseUrl: string = resolveServerBaseUrl(),
  fetchImpl: typeof fetch = fetch,
): Promise<CategoriesResponse> {
  return requestJson<CategoriesResponse>(
    '/api/categories',
    { method: 'GET' },
    baseUrl,
    fetchImpl,
  );
}
