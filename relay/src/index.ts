const MAX_MESSAGE = 1500;
const MAX_EXTRA = 600;
const MAX_PLATFORM = 120;
const PER_IP_LIMIT = 5;
const GLOBAL_LIMIT = 40;
const WINDOW_SECONDS = 3600;
const MAX_CONTENT_LENGTH = 12000;

export type ReportKind = 'bug' | 'improvement';

export interface FeedbackReport {
  kind: ReportKind;
  message: string;
  extra: string;
  appVersion: string;
  appCode: number;
  platform: string;
}

export type NormalizeResult =
  | { error: string; report?: undefined }
  | { error?: undefined; report: FeedbackReport };

export interface IssueText {
  title: string;
  body: string;
}

export interface Env {
  GITHUB_TOKEN?: string;
  REPO?: string;
  FEEDBACK_KV?: KVNamespace;
  /** Shared with the Vercel front door; set with `npx wrangler secret put FRONTDOOR_SECRET`. */
  FRONTDOOR_SECRET?: string;
}

function cleanText(value: unknown, max: number): string {
  if (typeof value !== 'string') return '';
  return value
    .replace(/\r\n/g, '\n')
    .replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f]/g, '')
    .trim()
    .slice(0, max);
}

export function normalizeReport(raw: unknown): NormalizeResult {
  if (raw === null || typeof raw !== 'object' || Array.isArray(raw)) {
    return { error: 'invalid_body' };
  }
  const input = raw as Record<string, unknown>;
  if (typeof input.website === 'string' && input.website.trim() !== '') {
    return { error: 'invalid_body' };
  }
  const kind = input.kind;
  if (kind !== 'bug' && kind !== 'improvement') {
    return { error: 'invalid_kind' };
  }
  const message = cleanText(input.message, MAX_MESSAGE);
  if (message.length < 5) return { error: 'message_too_short' };
  if (typeof input.message === 'string' && input.message.trim().length > MAX_MESSAGE) {
    return { error: 'message_too_long' };
  }
  const extra = cleanText(input.extra, MAX_EXTRA);
  if (typeof input.extra === 'string' && input.extra.trim().length > MAX_EXTRA) {
    return { error: 'extra_too_long' };
  }
  const appVersion = cleanText(input.appVersion, 30);
  if (appVersion === '') return { error: 'invalid_version' };
  const appCode = input.appCode;
  if (
    typeof appCode !== 'number' ||
    !Number.isInteger(appCode) ||
    appCode < 1 ||
    appCode > 999999999
  ) {
    return { error: 'invalid_version' };
  }
  const platform = cleanText(input.platform ?? '', MAX_PLATFORM).replace(/\n/g, ' ');
  return {
    report: {
      kind,
      message,
      extra,
      appVersion,
      appCode,
      platform,
    },
  };
}

/** Keeps report text from notifying GitHub users or teams: `@name` stays readable but is no longer a mention. */
function withoutMentions(text: string): string {
  return text.replace(/@(?=[A-Za-z0-9])/g, '@\u200b');
}

function summaryOf(message: string): string {
  const firstLine = message
    .split('\n')
    .map((line) => line.trim())
    .find((line) => line !== '') ?? '';
  const collapsed = firstLine.replace(/\s+/g, ' ');
  return collapsed.length > 60 ? `${collapsed.slice(0, 60)}…` : collapsed;
}

export function buildIssue(report: FeedbackReport): IssueText {
  const message = withoutMentions(report.message);
  const extra = withoutMentions(report.extra);
  const bug = report.kind === 'bug';
  const title = `${bug ? '[Error]' : '[Mejora]'} ${withoutMentions(summaryOf(report.message))}`;
  const dataLines = [
    `- App: ${withoutMentions(report.appVersion)} (${report.appCode})`,
    `- Equipo: ${report.platform === '' ? 'sin datos' : withoutMentions(report.platform)}`,
    '- Enviado desde El Impostor → Ajustes → Ayuda',
  ].join('\n');
  const body = bug
    ? [
        '### Qué pasó',
        message,
        '',
        '### Qué esperabas que pasara',
        extra === '' ? '(sin especificar)' : extra,
        '',
        '### Datos',
        dataLines,
        '',
      ].join('\n')
    : [
        '### Qué te gustaría mejorar',
        message,
        '',
        '### Por qué',
        extra === '' ? '(sin especificar)' : extra,
        '',
        '### Datos',
        dataLines,
        '',
      ].join('\n');
  return { title, body };
}

function json(data: unknown, status: number): Response {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store',
    },
  });
}

async function sameSecret(a: string, b: string): Promise<boolean> {
  const encoder = new TextEncoder();
  const [left, right] = await Promise.all([
    crypto.subtle.digest('SHA-256', encoder.encode(a)),
    crypto.subtle.digest('SHA-256', encoder.encode(b)),
  ]);
  const x = new Uint8Array(left);
  const y = new Uint8Array(right);
  let difference = 0;
  for (let i = 0; i < x.length; i++) difference |= (x[i] ?? 0) ^ (y[i] ?? 0);
  return difference === 0;
}

/** Reports sent through Vercel all come from its addresses, so trust its header only with the secret. */
async function visitorIp(request: Request, env: Env): Promise<string> {
  const forwarded = request.headers.get('x-impostor-client-ip');
  const secret = request.headers.get('x-impostor-proxy-secret');
  if (forwarded && secret && env.FRONTDOOR_SECRET && (await sameSecret(secret, env.FRONTDOOR_SECRET))) {
    return forwarded;
  }
  return request.headers.get('cf-connecting-ip') || 'unknown';
}

async function hitLimit(
  kv: KVNamespace,
  key: string,
  limit: number,
  nowSeconds: number,
): Promise<boolean> {
  const bucket = Math.floor(nowSeconds / WINDOW_SECONDS);
  const counterKey = `${key}:${bucket}`;
  const current = Number.parseInt((await kv.get(counterKey)) ?? '0', 10);
  if (current >= limit) return false;
  await kv.put(counterKey, String(current + 1), {
    expirationTtl: WINDOW_SECONDS * 2,
  });
  return true;
}

export default {
  async fetch(request: Request, env: Env): Promise<Response> {
    const url = new URL(request.url);
    if (url.pathname !== '/' && url.pathname !== '/issue') {
      return json({ error: 'not_found' }, 404);
    }
    if (request.method !== 'POST') {
      return json({ error: 'method_not_allowed' }, 405);
    }
    const contentType = request.headers.get('content-type') ?? '';
    if (!contentType.toLowerCase().includes('application/json')) {
      return json({ error: 'invalid_body' }, 400);
    }
    const declaredLength = Number(request.headers.get('content-length') ?? '0');
    if (declaredLength > MAX_CONTENT_LENGTH) return json({ error: 'too_large' }, 413);

    let raw: unknown;
    try {
      raw = await request.json();
    } catch {
      return json({ error: 'invalid_body' }, 400);
    }
    const parsed = normalizeReport(raw);
    if (parsed.report === undefined) return json({ error: parsed.error }, 400);
    const report = parsed.report;

    const token = env.GITHUB_TOKEN;
    if (typeof token !== 'string' || token === '') {
      return json({ error: 'not_configured' }, 500);
    }
    if (!env.FEEDBACK_KV) {
      return json({ error: 'not_configured' }, 500);
    }
    const ip = await visitorIp(request, env);
    const nowSeconds = Math.floor(Date.now() / 1000);
    try {
      const allowedByIp = await hitLimit(
        env.FEEDBACK_KV,
        `ip:${ip}`,
        PER_IP_LIMIT,
        nowSeconds,
      );
      if (!allowedByIp) return json({ error: 'rate_limited' }, 429);
      const allowedGlobal = await hitLimit(
        env.FEEDBACK_KV,
        'global',
        GLOBAL_LIMIT,
        nowSeconds,
      );
      if (!allowedGlobal) return json({ error: 'rate_limited' }, 429);
    } catch {
      return json({ error: 'rate_limit_unavailable' }, 503);
    }

    const { title, body } = buildIssue(report);
    const repository = env.REPO || 'Ranta2025/el-impostor';
    let githubResponse: Response;
    try {
      githubResponse = await fetch(`https://api.github.com/repos/${repository}/issues`, {
        method: 'POST',
        headers: {
          authorization: `Bearer ${token}`,
          accept: 'application/vnd.github+json',
          'x-github-api-version': '2022-11-28',
          'user-agent': 'El-Impostor-Feedback-Relay',
          'content-type': 'application/json',
        },
        body: JSON.stringify({ title, body }),
        signal: AbortSignal.timeout(15000),
      });
    } catch {
      return json({ error: 'github_unreachable' }, 502);
    }
    if (!githubResponse.ok) {
      return json({ error: 'github_failed' }, 502);
    }
    let issue: { number?: unknown; html_url?: unknown } | null | undefined;
    try {
      issue = await githubResponse.json();
    } catch {
      return json({ error: 'github_failed' }, 502);
    }
    const number = issue?.number;
    const htmlUrl = issue?.html_url;
    if (
      typeof number !== 'number' ||
      !Number.isInteger(number) ||
      typeof htmlUrl !== 'string' ||
      !htmlUrl.startsWith(`https://github.com/${repository}/issues/`)
    ) {
      return json({ error: 'github_failed' }, 502);
    }
    return json({ number, url: htmlUrl }, 201);
  },
};
