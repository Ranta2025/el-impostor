import { forwardPost } from './_proxy';

const WORKER = process.env.WORKER_ORIGIN ?? 'https://impostor-online.ranta2025.workers.dev';

/** Room creation, the only room request with a per-visitor limit. */
export function POST(request: Request): Promise<Response> {
  return forwardPost(request, `${WORKER}/api/rooms`);
}
