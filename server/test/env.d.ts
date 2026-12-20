import type { Env as ServerEnv } from '../src/env';

declare global {
  namespace Cloudflare {
    interface Env extends ServerEnv {}
  }
}

export {};
