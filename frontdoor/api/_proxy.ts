/**
 * Forwards a POST to a Worker, telling it who the real visitor is. Every
 * request that goes through Vercel reaches Cloudflare from Vercel's own
 * addresses, so per-visitor limits need this header. The Worker only believes
 * it when the shared secret matches; without a secret nothing is claimed.
 */
export async function forwardPost(request: Request, target: string): Promise<Response> {
  const headers = new Headers({ 'content-type': request.headers.get('content-type') ?? 'application/json' });
  const secret = process.env.FRONTDOOR_SECRET;
  // Vercel overwrites x-forwarded-for, so visitors cannot forge it.
  const ip = (request.headers.get('x-forwarded-for') ?? '').split(',')[0]?.trim();
  if (secret && ip) {
    headers.set('x-impostor-proxy-secret', secret);
    headers.set('x-impostor-client-ip', ip);
  }
  let upstream: Response;
  try {
    upstream = await fetch(target, {
      method: 'POST',
      headers,
      body: await request.text(),
      signal: AbortSignal.timeout(20_000),
    });
  } catch {
    return Response.json(
      { error: { code: 'upstream_unreachable', message: 'No se pudo conectar con el servidor' } },
      { status: 502, headers: { 'cache-control': 'no-store' } },
    );
  }
  return new Response(await upstream.text(), {
    status: upstream.status,
    headers: {
      'content-type': upstream.headers.get('content-type') ?? 'application/json; charset=utf-8',
      'cache-control': 'no-store',
    },
  });
}
