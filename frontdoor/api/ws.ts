import http from 'node:http';
import { WebSocketServer, WebSocket } from 'ws';
import type { RawData } from 'ws';

const WORKER_WS = 'wss://impostor-online.ranta2025.workers.dev';
const CODE = /^[A-Z0-9]{6}$/;

// Edge function forwarding a player's room socket to the Cloudflare room.
const server = http.createServer((_req, res) => {
  res.statusCode = 426;
  res.setHeader('content-type', 'application/json; charset=utf-8');
  res.end(JSON.stringify({ error: { code: 'upgrade_required', message: 'Se necesita una conexión WebSocket' } }));
});

const wss = new WebSocketServer({ noServer: true });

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

    const closeBoth = (code?: number, reason?: string) => {
      try {
        if (client.readyState === WebSocket.OPEN) client.close(code, reason);
      } catch {
        // already closed
      }
      try {
        if (upstream.readyState === WebSocket.OPEN) upstream.close();
      } catch {
        // already closed
      }
    };

    client.on('close', (code, reason) => closeBoth(code, reason.toString()));
    upstream.on('close', (code, reason) => closeBoth(code === 1006 ? 1000 : code, reason.toString()));
    client.on('error', () => closeBoth());
    upstream.on('error', () => closeBoth());
  });
});

export default server;
