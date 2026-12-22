import { forwardPost } from './_proxy';

const RELAY = process.env.RELAY_ORIGIN ?? 'https://impostor-feedback.ranta2025.workers.dev';

/** In-app feedback; workers.dev is not reachable everywhere (Cuba). */
export function POST(request: Request): Promise<Response> {
  return forwardPost(request, `${RELAY}/issue`);
}
