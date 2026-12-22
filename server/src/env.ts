export interface Env {
  ROOM: DurableObjectNamespace;
  ROOMS_KV: KVNamespace;
  ASSETS: Fetcher;
  /** Shared with the front door so its forwarded client IP is trusted (F8). */
  FRONTDOOR_SECRET?: string;
}
