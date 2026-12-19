const MAX_MESSAGE = 1500;
const MAX_EXTRA = 600;
const MAX_PLATFORM = 120;
const PER_IP_LIMIT = 5;
const GLOBAL_LIMIT = 40;
const WINDOW_SECONDS = 3600;

function cleanText(value, max) {
  if (typeof value !== 'string') return '';
  return value
    .replace(/\r\n/g, '\n')
    .replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f]/g, '')
    .trim()
    .slice(0, max);
}

export function normalizeReport(raw) {
  if (raw === null || typeof raw !== 'object' || Array.isArray(raw)) {
    return { error: 'invalid_body' };
  }
  if (typeof raw.website === 'string' && raw.website.trim() !== '') {
    return { error: 'invalid_body' };
  }
  const kind = raw.kind;
  if (kind !== 'bug' && kind !== 'improvement') {
    return { error: 'invalid_kind' };
  }
  const message = cleanText(raw.message, MAX_MESSAGE);
  if (message.length < 5) return { error: 'message_too_short' };
  if (typeof raw.message === 'string' && raw.message.trim().length > MAX_MESSAGE) {
    return { error: 'message_too_long' };
  }
  const extra = cleanText(raw.extra, MAX_EXTRA);
  if (typeof raw.extra === 'string' && raw.extra.trim().length > MAX_EXTRA) {
    return { error: 'extra_too_long' };
  }
  const appVersion = cleanText(raw.appVersion, 30);
  if (appVersion === '') return { error: 'invalid_version' };
  if (!Number.isInteger(raw.appCode) || raw.appCode < 1 || raw.appCode > 999999999) {
    return { error: 'invalid_version' };
  }
  const platform = cleanText(raw.platform ?? '', MAX_PLATFORM).replace(/\n/g, ' ');
  return {
    report: {
      kind,
      message,
      extra,
      appVersion,
      appCode: raw.appCode,
      platform,
    },
  };
}

function summaryOf(message) {
  const firstLine = message
    .split('\n')
    .map((line) => line.trim())
    .find((line) => line !== '') ?? '';
  const collapsed = firstLine.replace(/\s+/g, ' ');
  return collapsed.length > 60 ? `${collapsed.slice(0, 60)}…` : collapsed;
}

export function buildIssue(report) {
  const bug = report.kind === 'bug';
  const title = `${bug ? '[Error]' : '[Mejora]'} ${summaryOf(report.message)}`;
  const dataLines = [
    `- App: ${report.appVersion} (${report.appCode})`,
    `- Equipo: ${report.platform === '' ? 'sin datos' : report.platform}`,
    '- Enviado desde El Impostor → Ajustes → Ayuda',
  ].join('\n');
  const body = bug
    ? [
        '### Qué pasó',
        report.message,
        '',
        '### Qué esperabas que pasara',
        report.extra === '' ? '(sin especificar)' : report.extra,
        '',
        '### Datos',
        dataLines,
        '',
      ].join('\n')
    : [
        '### Qué te gustaría mejorar',
        report.message,
        '',
        '### Por qué',
        report.extra === '' ? '(sin especificar)' : report.extra,
        '',
        '### Datos',
        dataLines,
        '',
      ].join('\n');
  return { title, body };
}

function json(data, status) {
  return new Response(JSON.stringify(data), {
    status,
    headers: {
      'content-type': 'application/json; charset=utf-8',
      'cache-control': 'no-store',
    },
  });
}

async function hitLimit(kv, key, limit, nowSeconds) {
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
  async fetch(request, env) {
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
    if (declaredLength > 12000) return json({ error: 'too_large' }, 413);

    let raw;
    try {
      raw = await request.json();
    } catch {
      return json({ error: 'invalid_body' }, 400);
    }
    const parsed = normalizeReport(raw);
    if (parsed.error) return json({ error: parsed.error }, 400);
    const report = parsed.report;

    if (typeof env.GITHUB_TOKEN !== 'string' || env.GITHUB_TOKEN === '') {
      return json({ error: 'not_configured' }, 500);
    }
    if (!env.FEEDBACK_KV) {
      return json({ error: 'not_configured' }, 500);
    }
    const ip = request.headers.get('cf-connecting-ip') || 'unknown';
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
    let githubResponse;
    try {
      githubResponse = await fetch(`https://api.github.com/repos/${repository}/issues`, {
        method: 'POST',
        headers: {
          authorization: `Bearer ${env.GITHUB_TOKEN}`,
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
    let issue;
    try {
      issue = await githubResponse.json();
    } catch {
      return json({ error: 'github_failed' }, 502);
    }
    if (
      !Number.isInteger(issue?.number) ||
      typeof issue?.html_url !== 'string' ||
      !issue.html_url.startsWith(`https://github.com/${repository}/issues/`)
    ) {
      return json({ error: 'github_failed' }, 502);
    }
    return json({ number: issue.number, url: issue.html_url }, 201);
  },
};
