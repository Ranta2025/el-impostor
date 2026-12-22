import http from 'node:http';
import { WebSocketServer, WebSocket } from 'ws';
import type { RawData } from 'ws';

const WORKER_WS = (process.env.WORKER_ORIGIN ?? 'https://impostor-online.ranta2025.workers.dev').replace(/^http/, 'ws');
/** Same value as CLOSE_ROOM_NOT_FOUND in shared/protocol.ts. */
const CLOSE_ROOM_NOT_FOUND = 4404;
const CODE = /^[A-Z0-9]{6}$/;

// Edge function forwarding a player's room socket to the Cloudflare room.
const server = http.createServer((_req, res) => {
  res.statusCode = 426;
  res.setHeader('content-type', 'application/json; charset=utf-8');
  res.end(JSON.stringify({ error: { code: 'upgrade_required', message: 'Se necesita una conexión WebSocket' } }));
});

const wss = new WebSocketServer({ noServer: true });

/** Codes a peer reports but nobody may send in a close frame become 1000. */
function sendableCode(code: number): number {
  return code === 1005 || code === 1006 || code === 1015 ? 1000 : code;
}

server.on('upgrade', (req, socket, head) => {
  const url = new URL(req.url ?? '/', 'http://localhost');
  const code = (url.searchParams.get('code') ?? '').toUpperCase();
  if (!CODE.test(code)) {
    socket.destroy();
    return;
  }
  wss.handleUpgrade(req, socket, head, (client) => {
    const upstream = new WebSocket(`${WORKER_WS}/api/rooms/${code}/ws`);
    const pending: Array<{ data: RawData; binary: boolean }> = [];
    let upstreamOpen = false;

    client.on('message', (data, isBinary) => {
      if (upstreamOpen) {
        upstream.send(data, { binary: isBinary });
      } else {
        pending.push({ data, binary: isBinary });
      }
    });

    upstream.on('open', () => {
      upstreamOpen = true;
      for (const item of pending.splice(0)) {
        upstream.send(item.data, { binary: item.binary });
      }
    });

    upstream.on('message', (data, isBinary) => {
      if (client.readyState === WebSocket.OPEN) {
        client.send(data, { binary: isBinary });
      }
    });

    const closeClient = (closeCode: number, reason = '') => {
      if (client.readyState === WebSocket.OPEN) client.close(sendableCode(closeCode), reason);
    };

    // The room only learns that the player left when its socket closes, so a
    // client that goes away must never leave an upstream behind, not even one
    // that is still connecting.
    const closeUpstream = () => {
      pending.length = 0;
      if (upstream.readyState === WebSocket.CONNECTING) upstream.terminate();
      else if (upstream.readyState === WebSocket.OPEN) upstream.close();
    };

    client.on('close', closeUpstream);
    client.on('error', closeUpstream);
    upstream.on('close', (closeCode, reason) => closeClient(closeCode, reason.toString()));
    upstream.on('error', () => closeClient(1000));
    upstream.on('unexpected-response', (_request, response) => {
      const missing = response.statusCode === 404;
      response.resume();
      closeClient(missing ? CLOSE_ROOM_NOT_FOUND : 1000, missing ? 'No existe esa sala' : '');
      upstream.terminate();
    });
  });
});

export default server;
