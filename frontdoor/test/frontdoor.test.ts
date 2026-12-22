import assert from 'node:assert/strict';
import http from 'node:http';
import { createRequire } from 'node:module';
import type { AddressInfo } from 'node:net';
import { after, before, beforeEach, test } from 'node:test';
import { WebSocketServer, WebSocket } from 'ws';

// A fake Cloudflare: slow upgrades on demand, 404 for unknown rooms.
const upstream = http.createServer((req, res) => {
  let body = '';
  req.on('data', (chunk) => (body += chunk));
  req.on('end', () => {
    requests.push({ url: req.url ?? '', headers: req.headers, body });
    res.writeHead(429, { 'content-type': 'application/json' });
    res.end('{"error":{"code":"rate_limited","message":"x"}}');
  });
});
const rooms = new WebSocketServer({ noServer: true });
let requests: Array<{ url: string; headers: http.IncomingHttpHeaders; body: string }> = [];
let upgradeDelay = 0;
let received: string[] = [];
let front: http.Server;
let handlers: { rooms: (r: Request) => Promise<Response>; feedback: (r: Request) => Promise<Response> };
let origin = '';

const sleep = (ms: number) => new Promise((resolve) => setTimeout(resolve, ms));
const connect = (code: string) => new WebSocket(`${origin}/api/ws?code=${code}`);
const closed = (ws: WebSocket) =>
  new Promise<{ code: number; reason: string }>((resolve) =>
    ws.on('close', (code, reason) => resolve({ code, reason: reason.toString() })),
  );

before(async () => {
  upstream.on('upgrade', (req, socket, head) => {
    if (req.url?.includes('ZZZZZZ')) {
      socket.end('HTTP/1.1 404 Not Found\r\ncontent-length: 0\r\nconnection: close\r\n\r\n');
      return;
    }
    setTimeout(() => {
      if (socket.destroyed) return;
      rooms.handleUpgrade(req, socket, head, (ws) => {
        ws.on('message', (data) => {
          received.push(data.toString());
          if (data.toString() === 'replace-me') ws.close(4001, 'Reconectado');
          else ws.send(`echo:${data.toString()}`);
        });
      });
    }, upgradeDelay);
  });
  await new Promise<void>((resolve) => upstream.listen(0, '127.0.0.1', resolve));
  const target = `http://127.0.0.1:${(upstream.address() as AddressInfo).port}`;
  process.env.WORKER_ORIGIN = target;
  process.env.RELAY_ORIGIN = target;
  const load = createRequire(import.meta.url);
  front = load('../node_modules/.cache/frontdoor/ws.js').default;
  handlers = { rooms: load('../node_modules/.cache/frontdoor/rooms.js').POST, feedback: load('../node_modules/.cache/frontdoor/feedback.js').POST };
  await new Promise<void>((resolve) => front.listen(0, '127.0.0.1', resolve));
  origin = `ws://127.0.0.1:${(front.address() as AddressInfo).port}`;
});

beforeEach(() => {
  requests = [];
  received = [];
  upgradeDelay = 0;
  delete process.env.FRONTDOOR_SECRET;
});

after(() => {
  for (const ws of rooms.clients) ws.terminate();
  front.closeAllConnections();
  front.close();
  upstream.closeAllConnections();
  upstream.close();
});

test('bridges messages both ways, including those sent before the room answers', async () => {
  upgradeDelay = 100;
  const client = connect('ABCDEF');
  const reply = new Promise<string>((resolve) => client.on('message', (data) => resolve(data.toString())));
  client.on('open', () => client.send('hola'));
  assert.equal(await reply, 'echo:hola');
  client.close();
});

test('a client that leaves while the room is still connecting leaves no ghost behind (F6)', async () => {
  upgradeDelay = 300;
  const client = connect('ABCDEF');
  client.on('open', () => {
    client.send('{"type":"join"}');
    setTimeout(() => client.close(), 50);
  });
  await closed(client);
  await sleep(600);
  assert.deepEqual(received, []);
  assert.equal([...rooms.clients].filter((ws) => ws.readyState === WebSocket.OPEN).length, 0);
});

test('closing without a code closes the room socket too (F6)', async () => {
  const client = connect('ABCDEF');
  await new Promise((resolve) => client.on('open', resolve));
  await sleep(100);
  client.close();
  await sleep(150);
  assert.equal([...rooms.clients].filter((ws) => ws.readyState === WebSocket.OPEN).length, 0);
});

test('passes the close code of the room to the client (F4)', async () => {
  const client = connect('ABCDEF');
  client.on('open', () => client.send('replace-me'));
  assert.deepEqual(await closed(client), { code: 4001, reason: 'Reconectado' });
});

test('reports a room that does not exist (F4)', async () => {
  assert.deepEqual(await closed(connect('ZZZZZZ')), { code: 4404, reason: 'No existe esa sala' });
});

const post = (headers: Record<string, string> = {}) =>
  new Request('https://importor.vercel.app/api/x', {
    method: 'POST',
    headers: { 'content-type': 'application/json', 'x-forwarded-for': '203.0.113.7', ...headers },
    body: '{"a":1}',
  });

test('forwards creation and feedback with the visitor address and the secret (F8, F12)', async () => {
  process.env.FRONTDOOR_SECRET = 'shh';
  const response = await handlers.rooms(post());
  assert.equal(response.status, 429);
  assert.equal(((await response.json()) as { error: { code: string } }).error.code, 'rate_limited');
  await handlers.feedback(post());
  assert.deepEqual(requests.map((r) => [r.url, r.body]), [['/api/rooms', '{"a":1}'], ['/issue', '{"a":1}']]);
  for (const { headers } of requests) {
    assert.equal(headers['x-impostor-client-ip'], '203.0.113.7');
    assert.equal(headers['x-impostor-proxy-secret'], 'shh');
  }
});

test('claims nothing without a secret, even if the visitor sends the headers (F8)', async () => {
  await handlers.rooms(post({ 'x-impostor-client-ip': '1.2.3.4', 'x-impostor-proxy-secret': 'guess' }));
  assert.equal(requests[0]?.headers['x-impostor-client-ip'], undefined);
  assert.equal(requests[0]?.headers['x-impostor-proxy-secret'], undefined);
});
