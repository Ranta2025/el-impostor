import { afterEach, describe, test } from 'vitest';
import assert from 'node:assert/strict';

import worker, { buildIssue, normalizeReport } from './index';
import type { Env, FeedbackReport } from './index';

class MemoryKv {
  data = new Map<string, string>();

  async get(key: string): Promise<string | null> {
    return this.data.has(key) ? (this.data.get(key) as string) : null;
  }

  async put(key: string, value: string): Promise<void> {
    this.data.set(key, value);
  }
}

const report: FeedbackReport = {
  kind: 'bug',
  message: 'Se cierra la app al votar\ncon 5 jugadores',
  extra: 'Debería volver a la ronda',
  appVersion: '0.1.4',
  appCode: 5,
  platform: 'Moto G · Android 14',
};

function env(): Env {
  return {
    GITHUB_TOKEN: 'test-token',
    REPO: 'Ranta2025/el-impostor',
    FEEDBACK_KV: new MemoryKv() as unknown as KVNamespace,
  };
}

function post(body: unknown, headers: Record<string, string> = {}): Request {
  return new Request('https://relay.example/issue', {
    method: 'POST',
    headers: {
      'content-type': 'application/json',
      'cf-connecting-ip': '203.0.113.7',
      ...headers,
    },
    body: JSON.stringify(body),
  });
}

async function errorOf(response: Response): Promise<unknown> {
  const data = (await response.json()) as { error?: unknown };
  return data.error;
}

function mockGitHub(
  handler?: (url: string, init: RequestInit) => Response | Promise<Response>,
) {
  const original = globalThis.fetch;
  const calls: { url: string; init: RequestInit }[] = [];
  globalThis.fetch = (async (input: RequestInfo | URL, init?: RequestInit) => {
    const url = typeof input === 'string' ? input : input.toString();
    const safeInit = init ?? {};
    calls.push({ url, init: safeInit });
    if (handler) return handler(url, safeInit);
    return new Response(
      JSON.stringify({
        number: 42,
        html_url: 'https://github.com/Ranta2025/el-impostor/issues/42',
      }),
      { status: 201, headers: { 'content-type': 'application/json' } },
    );
  }) as typeof fetch;
  afterEach(() => {
    globalThis.fetch = original;
  });
  return calls;
}

describe('normalizeReport', () => {
  test('accepts and trims a valid bug report', () => {
    const parsed = normalizeReport({ ...report, message: `  ${report.message}  ` });
    assert.equal(parsed.error, undefined);
    assert.equal(parsed.report?.kind, 'bug');
    assert.equal(parsed.report?.message, report.message);
    assert.equal(parsed.report?.extra, report.extra);
    assert.equal(parsed.report?.appVersion, report.appVersion);
    assert.equal(parsed.report?.appCode, report.appCode);
    assert.equal(parsed.report?.platform, report.platform);
  });

  test('rejects missing, short, oversized or honeypot input', () => {
    assert.equal(normalizeReport(null).error, 'invalid_body');
    assert.equal(normalizeReport([]).error, 'invalid_body');
    assert.equal(normalizeReport('text').error, 'invalid_body');
    assert.equal(normalizeReport({ ...report, kind: 'other' }).error, 'invalid_kind');
    assert.equal(normalizeReport({ ...report, message: '  sí  ' }).error, 'message_too_short');
    assert.equal(
      normalizeReport({ ...report, message: 'x'.repeat(1501) }).error,
      'message_too_long',
    );
    assert.equal(
      normalizeReport({ ...report, extra: 'x'.repeat(601) }).error,
      'extra_too_long',
    );
    assert.equal(
      normalizeReport({ ...report, appCode: '5' }).error,
      'invalid_version',
    );
    assert.equal(normalizeReport({ ...report, appCode: 0 }).error, 'invalid_version');
    assert.equal(normalizeReport({ ...report, appCode: 1_000_000_000 }).error, 'invalid_version');
    assert.equal(normalizeReport({ ...report, appVersion: '   ' }).error, 'invalid_version');
    assert.equal(
      normalizeReport({ ...report, website: 'http://spam.example' }).error,
      'invalid_body',
    );
  });

  test('normalizes platform, defaults platform and cleans control characters', () => {
    const parsed = normalizeReport({
      ...report,
      message: 'hola\u0000 mundo\r\nlínea 2',
      platform: 'Moto\nAndroid',
    });
    assert.equal(parsed.error, undefined);
    assert.equal(parsed.report?.message, 'hola mundo\nlínea 2');
    assert.equal(parsed.report?.platform, 'Moto Android');

    const withoutPlatform = normalizeReport({ ...report, platform: undefined });
    assert.equal(withoutPlatform.error, undefined);
    assert.equal(withoutPlatform.report?.platform, '');
  });
});

describe('buildIssue', () => {
  test('creates Spanish sections for bugs and improvements', () => {
    const parsed = normalizeReport(report);
    assert.ok(parsed.report);
    const bug = buildIssue(parsed.report);
    assert.equal(bug.title, '[Error] Se cierra la app al votar');
    assert.equal(
      bug.body,
      [
        '### Qué pasó',
        report.message,
        '',
        '### Qué esperabas que pasara',
        report.extra,
        '',
        '### Datos',
        '- App: 0.1.4 (5)',
        '- Equipo: Moto G · Android 14',
        '- Enviado desde El Impostor → Ajustes → Ayuda',
        '',
      ].join('\n'),
    );

    const improvement = buildIssue({
      ...report,
      kind: 'improvement' as const,
      message: 'Más categorías',
      extra: '',
      platform: '',
    });
    assert.equal(improvement.title, '[Mejora] Más categorías');
    assert.equal(
      improvement.body,
      [
        '### Qué te gustaría mejorar',
        'Más categorías',
        '',
        '### Por qué',
        '(sin especificar)',
        '',
        '### Datos',
        '- App: 0.1.4 (5)',
        '- Equipo: sin datos',
        '- Enviado desde El Impostor → Ajustes → Ayuda',
        '',
      ].join('\n'),
    );
  });

  test('keeps report text from mentioning GitHub users (F25)', () => {
    const issue = buildIssue({
      ...report,
      message: 'cc @someone y @org/team, mail a@b.com',
      extra: '@other',
      platform: '@phone',
    });
    assert.doesNotMatch(`${issue.title}\n${issue.body}`, /@[A-Za-z0-9]/);
    assert.match(issue.title, /@\u200bsomeone/);
  });

  test('truncates long first lines with an ellipsis', () => {
    const issue = buildIssue({
      ...report,
      message: `${'a'.repeat(70)} final`,
    });
    assert.equal(issue.title, `[Error] ${'a'.repeat(60)}…`);
  });
});

describe('worker.fetch', () => {
  test('POST creates the issue through GitHub with the secret token', async () => {
    const calls = mockGitHub();
    const response = await worker.fetch(post(report), env());
    assert.equal(response.status, 201);
    assert.equal(response.headers.get('content-type'), 'application/json; charset=utf-8');
    assert.equal(response.headers.get('cache-control'), 'no-store');
    assert.deepEqual(await response.json(), {
      number: 42,
      url: 'https://github.com/Ranta2025/el-impostor/issues/42',
    });
    assert.equal(calls.length, 1);
    assert.equal(calls[0]?.url, 'https://api.github.com/repos/Ranta2025/el-impostor/issues');
    assert.equal(calls[0]?.init.method, 'POST');
    const sent = JSON.parse(String(calls[0]?.init.body));
    assert.equal(sent.title, '[Error] Se cierra la app al votar');
    assert.match(sent.body, /Enviado desde El Impostor/);
  });

  test('POST / works and falls back to the default repository', async () => {
    const calls = mockGitHub();
    const testEnv = env();
    delete testEnv.REPO;
    const req = new Request('https://relay.example/', {
      method: 'POST',
      headers: {
        'content-type': 'application/json; charset=UTF-8',
        'cf-connecting-ip': '203.0.113.7',
      },
      body: JSON.stringify(report),
    });
    const response = await worker.fetch(req, testEnv);
    assert.equal(response.status, 201);
    assert.equal(calls[0]?.url, 'https://api.github.com/repos/Ranta2025/el-impostor/issues');
    assert.equal(calls[0]?.init.headers instanceof Headers, false);
    const headers = calls[0]?.init.headers as Record<string, string>;
    assert.equal(headers.authorization, 'Bearer test-token');
    assert.equal(headers['user-agent'], 'El-Impostor-Feedback-Relay');
  });

  test('rate limit rejects the sixth report from the same IP', async () => {
    mockGitHub();
    const shared = env();
    for (let i = 0; i < 5; i++) {
      const response = await worker.fetch(post(report), shared);
      assert.equal(response.status, 201, `attempt ${i + 1}`);
    }
    const blocked = await worker.fetch(post(report), shared);
    assert.equal(blocked.status, 429);
    assert.equal(await errorOf(blocked), 'rate_limited');
  });

  test('global rate limit rejects the forty-first report from any IP', async () => {
    mockGitHub();
    const shared = env();
    for (let i = 0; i < 40; i++) {
      const ip = `203.0.113.${Math.floor(i / 5) + 1}`;
      const response = await worker.fetch(
        post(report, { 'cf-connecting-ip': ip }),
        shared,
      );
      assert.equal(response.status, 201, `attempt ${i + 1}`);
    }
    const blocked = await worker.fetch(
      post(report, { 'cf-connecting-ip': '203.0.113.9' }),
      shared,
    );
    assert.equal(blocked.status, 429);
    assert.equal(await errorOf(blocked), 'rate_limited');
  });

  test('GitHub failures map to 502 and never leak the token', async () => {
    mockGitHub(() => new Response('nope', { status: 500 }));
    const response = await worker.fetch(post(report), env());
    assert.equal(response.status, 502);
    const text = await response.text();
    assert.ok(!text.includes('test-token'));
    assert.equal(JSON.parse(text).error, 'github_failed');
  });

  test('GitHub unreachable, invalid JSON and malformed issue map to 502', async () => {
    mockGitHub(() => {
      throw new Error('network down');
    });
    const unreachable = await worker.fetch(post(report), env());
    assert.equal(unreachable.status, 502);
    assert.equal(await errorOf(unreachable), 'github_unreachable');

    mockGitHub(() => new Response('not json', { status: 201 }));
    const invalidJson = await worker.fetch(post(report), env());
    assert.equal(invalidJson.status, 502);
    assert.equal(await errorOf(invalidJson), 'github_failed');

    mockGitHub(
      () =>
        new Response(
          JSON.stringify({ number: 42, html_url: 'https://github.com/other/repo/issues/42' }),
          { status: 201 },
        ),
    );
    const wrongUrl = await worker.fetch(post(report), env());
    assert.equal(wrongUrl.status, 502);
    assert.equal(await errorOf(wrongUrl), 'github_failed');

    mockGitHub(() => new Response(JSON.stringify({ number: '42' }), { status: 201 }));
    const badShape = await worker.fetch(post(report), env());
    assert.equal(badShape.status, 502);
    assert.equal(await errorOf(badShape), 'github_failed');
  });

  test('rejects wrong methods and missing configuration', async () => {
    const getResponse = await worker.fetch(
      new Request('https://relay.example/issue', { method: 'GET' }),
      env(),
    );
    assert.equal(getResponse.status, 405);
    assert.equal(await errorOf(getResponse), 'method_not_allowed');

    const noToken = env();
    delete noToken.GITHUB_TOKEN;
    const response = await worker.fetch(post(report), noToken);
    assert.equal(response.status, 500);
    assert.equal(await errorOf(response), 'not_configured');

    const noKv = env();
    delete noKv.FEEDBACK_KV;
    const kvResponse = await worker.fetch(post(report), noKv);
    assert.equal(kvResponse.status, 500);
    assert.equal(await errorOf(kvResponse), 'not_configured');
  });

  test('rejects unknown paths with 404', async () => {
    const response = await worker.fetch(
      new Request('https://relay.example/other', { method: 'POST' }),
      env(),
    );
    assert.equal(response.status, 404);
    assert.equal(await errorOf(response), 'not_found');
  });

  test('rejects non-JSON content type, malformed JSON and oversized content-length', async () => {
    const wrongType = await worker.fetch(
      new Request('https://relay.example/issue', {
        method: 'POST',
        headers: { 'content-type': 'text/plain' },
        body: JSON.stringify(report),
      }),
      env(),
    );
    assert.equal(wrongType.status, 400);
    assert.equal(await errorOf(wrongType), 'invalid_body');

    const malformed = await worker.fetch(
      new Request('https://relay.example/issue', {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: '{oops',
      }),
      env(),
    );
    assert.equal(malformed.status, 400);
    assert.equal(await errorOf(malformed), 'invalid_body');

    const tooLarge = await worker.fetch(
      new Request('https://relay.example/issue', {
        method: 'POST',
        headers: {
          'content-type': 'application/json',
          'content-length': '12001',
        },
        body: JSON.stringify(report),
      }),
      env(),
    );
    assert.equal(tooLarge.status, 413);
    assert.equal(await errorOf(tooLarge), 'too_large');
  });

  test('maps each validation failure to its 400 code', async () => {
    const cases: [unknown, string][] = [
      [{ ...report, kind: 'other' }, 'invalid_kind'],
      [{ ...report, message: 'sí' }, 'message_too_short'],
      [{ ...report, message: 'x'.repeat(1501) }, 'message_too_long'],
      [{ ...report, extra: 'x'.repeat(601) }, 'extra_too_long'],
      [{ ...report, appCode: 0 }, 'invalid_version'],
      [{ ...report, website: 'http://spam.example' }, 'invalid_body'],
    ];
    for (const [body, code] of cases) {
      const response = await worker.fetch(post(body), env());
      assert.equal(response.status, 400, code);
      assert.equal(await errorOf(response), code);
    }
  });

  test('returns 503 when the rate limit store fails', async () => {
    const failingKv = {
      async get(): Promise<string | null> {
        throw new Error('kv down');
      },
      async put(): Promise<void> {
        throw new Error('kv down');
      },
    };
    const testEnv = env();
    testEnv.FEEDBACK_KV = failingKv as unknown as KVNamespace;
    const response = await worker.fetch(post(report), testEnv);
    assert.equal(response.status, 503);
    assert.equal(await errorOf(response), 'rate_limit_unavailable');
  });

  test('limits by the visitor behind the front door only when the secret matches (F8)', async () => {
    mockGitHub();
    const testEnv = env();
    testEnv.FRONTDOOR_SECRET = 'shh';
    const send = async (ip: string, secret: string) =>
      (
        await worker.fetch(
          post(report, { 'x-impostor-client-ip': ip, 'x-impostor-proxy-secret': secret }),
          testEnv,
        )
      ).status;
    // Six different visitors through the front door: nobody is limited.
    for (let i = 1; i <= 6; i++) assert.equal(await send(`198.51.100.${i}`, 'shh'), 201);
    // The same visitor is still limited after five reports.
    for (let i = 0; i < 4; i++) assert.equal(await send('198.51.100.1', 'shh'), 201);
    assert.equal(await send('198.51.100.1', 'shh'), 429);
    // A forged header cannot dodge the limit of the real address.
    for (let i = 1; i <= 5; i++) assert.equal(await send(`192.0.2.${i}`, 'wrong'), 201);
    assert.equal(await send('192.0.2.99', 'wrong'), 429);
  });
});
