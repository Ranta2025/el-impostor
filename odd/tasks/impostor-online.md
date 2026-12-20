# impostor-online — El Impostor online rooms

Online version of El Impostor: a central server with rooms players join from the Android app or an installable web app (PWA), with chat and, later, open-mic voice.
Status: planned; implementation starts after 0.1.9 is published (L2). Research: explore task mxv7k0zt-9-rdl3 (L3).

## Specs

- **S1 — Online rooms.** "me gustaria hacer una version online, entiendeme la idea ahora todos estamos en casas separadas y podriamos conectarnos a un host ejemplo creo una sala ellos se unen" — a player creates a room and gets a short room code; the others join with that code from their own device. Each device sees only its own card; the room runs the game for everybody.
- **S2 — Chat.** "y puede haber un chat" — text chat inside the room for all its players.
- **S3 — Open-mic voice (stage 2).** "y tambien microfono abierto para que hablen el que puedea" — decided (L2): stage 2, open microphone (not push-to-talk). Known risk accepted by the user: ~85–110 MB per player per hour on mobile data; the app shows the data used in the call.
- **S4 — Central server, phone and web.** "la idea mia es un servidor central y que se pueda conectar tanto por telefono que por web, que la web puede ser una pwa que puedan descargar"; "el servicio web no tiene que ser necesariamente en flutter peude ser un proyecto en react" (L4) — one central server; clients are the existing Flutter Android app (adds "Jugar online") and a separate React + TypeScript installable web app (PWA, Vite) that is online-only. The server and the web share one TypeScript protocol module (message types); the Dart client mirrors it with contract tests.
- **S5 — First online modes.** Decided (L2): online starts with Clásico, Incógnito and Caos; the other modes come later.
- **S6 — Hosting.** Decided (L2/L3): Cloudflare free plan — Worker + SQLite Durable Object per room with the WebSocket Hibernation API; PWA served as Worker static assets; start on `*.workers.dev` with the server URL kept configurable so a custom domain can replace it later without an app rewrite. Voice (stage 2) on Cloudflare Realtime SFU + TURN. Avoid Google/Firebase and Twilio (Cuba blocking). The React PWA ships its own manifest and service worker (vite-plugin-pwa) and loads no third-party CDN assets.
- **S8 — TypeScript only.** "siempre ts nunca js para tener mejor control" (L5) — all server, relay and web code is TypeScript with strict mode; no JavaScript source files. The existing relay (relay/worker.js) is migrated to TypeScript when the online server project is created.
- **S7 — Fair hidden state.** The room is authoritative: roles and words never reach other clients; each player gets a signed per-player token; joins and chat are rate-limited inside the room; rooms expire when empty. The offline app keeps working without internet.

## Tasks

- T1 | S1,S4,S6,S7 | pending | stage 1 plan: protocol (messages), room lifecycle, server rules port strategy with shared test vectors against lib/game/game.dart
- T2 | S1,S5,S6,S7 | pending | server: Worker + room Durable Object (create/join/leave/rejoin, lobby, Clásico/Incógnito/Caos rounds, votes, scores) + tests
- T3 | S2,S7 | pending | server + client: room chat with limits
- T4 | S1,S4,S5 | pending | client: "Jugar online" (create/join by code, lobby, private card, vote, results) in the Flutter app
- T5 | S4,S6 | pending | React + TypeScript PWA (Vite, online-only: create/join, lobby, card, vote, results, chat) hosted as Worker static assets, nocturne visual system, shared protocol types
- T6 | S1–S7 | pending | stage 1 release: test from Cuban mobile data (app + PWA), publish
- T7 | S3,S6 | pending | stage 2: open-mic voice via Cloudflare Realtime SFU/TURN with data-usage indicator; early reachability test from Cuba
- T8 | S5 | pending | later: online Dibujo, Preguntas, Camaleón, Dos palabras, Infiltrado, roles, Contrarreloj

## Log

- L1 (user): "ahora me gustaria planear algo en lo que trabaja el sub agente, me gustaria hacer una version online, entiendeme la idea ahora todos estamos en casas separadas y podriamos conectarnos a un host ejemplo creo una sala ellos se unen y puede haber un chat y tambien microfono abierto para que hablen el que puedea , la idea mia es un servidor central y que se pueda conectar tanto por telefono que por web, que la web puede ser una pwa que puedan descargar, que crees de la idea vamos a montarla mientras trabaja el subagente"
- L2 (user decisions): voz "Etapa 2, micrófono abierto"; dominio "Arranco con workers.dev"; modos "Clásico, Incógnito y Caos primero"; cuándo "Después de publicar la 0.1.9".
- L3 (research, explore mxv7k0zt-9-rdl3): Durable Objects on Workers Free (SQLite, 100k req/day, 13,000 GB-s/day; incoming WS messages billed 20:1, outgoing free; hibernation avoids idle duration). Cloudflare Realtime SFU/TURN: first 1,000 GB/month egress free, then $0.05/GB; Connection API (sessions/tracks) usable from `flutter_webrtc` (Android + web). Estimated 6-player open-mic room ≈ 0.43–0.54 GB server egress per hour; 20 rooms/day × 1 h ≈ 260–324 GB/month (within free). LiveKit Cloud ≈ $83/month and RealtimeKit ≈ $103/month at that usage. Twilio stopped Cuba service on 2025-09-15; Google Cloud/Firebase reported blocking Cuban IPs. Flutter removed its default caching service worker; default web build loads CanvasKit from gstatic (use `--no-web-resources-cdn`). Unverified: Cloudflare Realtime reachability on Cuban mobile networks — test early (T7).
- L4 (user): "el servicio web no tiene que ser necesariamente en flutter peude ser un proyecto en react". Decision: React + TypeScript PWA for the web (lighter first load than Flutter web's ~4–5 MB, mature PWA tooling, shares TypeScript protocol types with the Worker); cost: two UIs (Flutter app + React web) for the online screens. Assumption stated to the user: the web is online-only (offline modes stay in the Android app).
- L5 (user): "siempre ts nunca js para tener mejor control" — S8 added; relay/worker.js to migrate to TypeScript in stage 1.
