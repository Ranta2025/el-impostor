import test from 'node:test';
import assert from 'node:assert/strict';

import worker, { buildIssue, normalizeReport } from './worker.js';

class MemoryKv {
  constructor() {
    this.data = new Map();
  }

  async get(key) {
    return this.data.has(key) ? this.data.get(key) : null;
  }

  async put(key, value) {
    this.data.set(key, value);
  }
}

const report = {
  kind: 'bug',
  message: 'Se cierra la app al votar\ncon 5 jugadores',
  extra: 'Debería volver a la ronda',
  appVersion: '0.1.4',
  appCode: 5,
  platform: 'Moto G · Android 14',
};

function env() {
  return {
    GITHUB_TOKEN: 'test-token',
    REPO: 'Ranta2025/el-impostor',
    FEEDBACK_KV: new MemoryKv(),
  };
}

function post(body, headers = {}) {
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

function mockGitHub(t, handler) {
  const original = globalThis.fetch;
  const calls = [];
  globalThis.fetch = async (url, init) => {
    calls.push({ url, init });
    if (handler) return handler(url, init);
    return new Response(
      JSON.stringify({
        number: 42,
        html_url: 'https://github.com/Ranta2025/el-impostor/issues/42',
      }),
      { status: 201, headers: { 'content-type': 'application/json' } },
    );
  };
  t.after(() => {
    globalThis.fetch = original;
  });
  return calls;
}

test('normalizeReport accepts and trims a valid bug report', () => {
  const parsed = normalizeReport({ ...report, message: `  ${report.message}  ` });
  assert.equal(parsed.error, undefined);
  assert.equal(parsed.report.kind, 'bug');
  assert.equal(parsed.report.message, report.message);
});

test('normalizeReport rejects missing, short, oversized or honeypot input', () => {
  assert.equal(normalizeReport(null).error, 'invalid_body');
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
  assert.equal(
    normalizeReport({ ...report, website: 'http://spam.example' }).error,
    'invalid_body',
  );
});

test('buildIssue creates Spanish sections for bugs and improvements', () => {
  const bug = buildIssue(normalizeReport(report).report);
  assert.ok(bug.title.startsWith('[Error] Se cierra la app al votar'));
  assert.match(bug.body, /### Qué pasó/);
  assert.match(bug.body, /Debería volver a la ronda/);
  assert.match(bug.body, /- App: 0\.1\.4 \(5\)/);
  assert.match(bug.body, /- Equipo: Moto G · Android 14/);

  const improvement = buildIssue({
    ...report,
    kind: 'improvement',
    message: 'Más categorías',
    extra: '',
  });
  assert.equal(improvement.title, '[Mejora] Más categorías');
  assert.match(improvement.body, /### Qué te gustaría mejorar/);
  assert.match(improvement.body, /\(sin especificar\)/);
});

test('POST creates the issue through GitHub with the secret token', async (t) => {
  const calls = mockGitHub(t);
  const response = await worker.fetch(post(report), env());
  assert.equal(response.status, 201);
  assert.deepEqual(await response.json(), {
    number: 42,
    url: 'https://github.com/Ranta2025/el-impostor/issues/42',
  });
  assert.equal(calls.length, 1);
  assert.equal(calls[0].url, 'https://api.github.com/repos/Ranta2025/el-impostor/issues');
  assert.equal(calls[0].init.method, 'POST');
  assert.equal(calls[0].init.headers.authorization, 'Bearer test-token');
  const sent = JSON.parse(calls[0].init.body);
  assert.equal(sent.title, '[Error] Se cierra la app al votar');
  assert.match(sent.body, /Enviado desde El Impostor/);
});

test('rate limit rejects the sixth report from the same IP', async (t) => {
  mockGitHub(t);
  const shared = env();
  for (let i = 0; i < 5; i++) {
    const response = await worker.fetch(post(report), shared);
    assert.equal(response.status, 201, `attempt ${i + 1}`);
  }
  const blocked = await worker.fetch(post(report), shared);
  assert.equal(blocked.status, 429);
  assert.equal((await blocked.json()).error, 'rate_limited');
});

test('GitHub failures map to 502 and never leak the token', async (t) => {
  mockGitHub(t, () => new Response('nope', { status: 500 }));
  const response = await worker.fetch(post(report), env());
  assert.equal(response.status, 502);
  const text = await response.text();
  assert.ok(!text.includes('test-token'));
  assert.equal(JSON.parse(text).error, 'github_failed');
});

test('rejects wrong methods and missing configuration', async () => {
  const getResponse = await worker.fetch(
    new Request('https://relay.example/issue', { method: 'GET' }),
    env(),
  );
  assert.equal(getResponse.status, 405);

  const noToken = env();
  delete noToken.GITHUB_TOKEN;
  const response = await worker.fetch(post(report), noToken);
  assert.equal(response.status, 500);
  assert.equal((await response.json()).error, 'not_configured');

  const noKv = env();
  delete noKv.FEEDBACK_KV;
  const kvResponse = await worker.fetch(post(report), noKv);
  assert.equal(kvResponse.status, 500);
  assert.equal((await kvResponse.json()).error, 'not_configured');
});
