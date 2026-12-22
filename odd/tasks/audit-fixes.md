# audit-fixes — fixes for the v0.3.0 audit

Fix everything the 2026-12-22 audit found in the server, web, Android app, front door, relay and release tooling.
Branch: feat/app-core. Delivery: ask-on-risk; deploying, pushing and releasing need separate user permission.
Tests: `cd server && npm test`, `cd web && npm test`, `cd relay && npm test`, `flutter analyze && flutter test`, `cd frontdoor && npm test`.

## Specs

Compatibility rule for every spec: the installed Android 0.3.0 app and cached 0.3.0 web clients must keep working against the new server. New wire fields are optional; unknown message types are ignored by old clients. The wire contract is `shared/protocol.ts` (comments marked F#). UI copy is Spanish and matches the tone of the screens around it.

- **F1 — Long strokes.** Server accepts `drawStroke` up to MAX_STROKE_MESSAGE_BYTES (other types keep 4096, voiceSignal its own cap) and rounds stored coordinates to STROKE_DECIMALS. An unmodified 0.3.0 client sending 500 full-precision points must work. Web and Android round to 4 decimals and downsample to at most MAX_STROKE_POINTS, keeping first and last point.
- **F2 — Last chance after reload.** The private view sent on (re)join during `lastChance` includes the `eliminated` message (before `phase`), with the same fields as the original, so the caught player can guess. Not resent in other phases.
- **F3 — Final podium.** A player leaving or timing out during `final` keeps everybody in `final`; the others only get the system notice and lobby update.
- **F4 — Endless reconnects.** Web and Android stop on CLOSE_REPLACED and on a room that does not exist. When a socket ends before `joined` (or with CLOSE_ROOM_NOT_FOUND) the client asks GET /api/rooms/:code; 404 means stop, clear the session and show "No existe esa sala"; any other failure keeps the backoff. Replaced: stop, keep the session, show "Abriste la sala en otro lugar" and a "Usar acá" button that reconnects. The front door closes with CLOSE_ROOM_NOT_FOUND when the upstream upgrade answers 404.
- **F5 — Clues after reload.** Server stores the clues of the current clue round and sends them as `clues` in the private `phase` on (re)join in clue and vote. Clients replace their list with it. Never sent as repeated `clue` messages (old clients would duplicate them).
- **F6 — Ghost sockets.** `frontdoor/api/ws.ts` closes the upstream when the client goes away while it is still connecting, forwards nothing afterwards, and maps codes that cannot be sent (1005, 1006, 1015) to 1000.
- **F7 — Too few players.** `nextRound` with fewer active players than the mode minimum goes to `final` with the system message "No quedan jugadores suficientes para otra ronda". If only an optional role lost its minimum, that role is turned off for the rest of the game, with a system message, and the round starts.
- **F8 — Room creation limit.** The Worker uses `x-impostor-client-ip` only when `x-impostor-proxy-secret` matches env FRONTDOOR_SECRET (constant-time); otherwise cf-connecting-ip as today. The front door gets a Node function for POST /api/rooms adding both. Without the secret configured on both sides everything works as before.
- **F9 — Turn grace.** A speaker who disconnects in clue, draw or answer keeps the turn TURN_GRACE_MS; the alarm then skips it if they are still away and it is still that same turn. Reconnecting in time keeps the turn.
- **F10 — Parity.** If someone leaves while a last-chance guess is pending, a wrong guess must still end the round when parity was reached.
- **F11 — Clock.** `phase` and `vote` carry `serverNow` whenever they carry a deadline; clients count down with the offset serverNow − local now. Missing serverNow means offset 0.
- **F12 — Feedback in Cuba.** A front door function forwards POST `/api/feedback` to the feedback relay `/issue`, with the same visitor headers as F8 so the relay's per-visitor limit keeps working; the app posts to `https://importor.vercel.app/api/feedback`.
- **F13 — Heartbeat.** Server registers a WebSocket auto-response for PING_FRAME/PONG_FRAME. Clients send it every 25 s while connected and treat 10 s without any frame after a ping as a dead socket (reconnect with backoff), but only once that connection has seen a pong.
- **F14 — Stalled players.** Host `skip` also works in `ready` (deals the round on as if everyone was ready), `draw` (skips the turn with no stroke) and `lastChance` (counts as a wrong guess). Host UI offers it with a confirmation in lastChance.
- **F15 — Voice.** A transient `disconnected` gets 5 s before it counts as a failure. On failure the original offerer sends a new offer with ICE restart on the same connection, at most 3 times with backoff; the other side answers on its existing connection. Only then is the peer dropped.
- **F16 — Hidden role.** In Incógnito and Preguntas the impostor's own `card` is indistinguishable from a citizen's: role `citizen`, Incógnito's word in `word`, no `fakeWord`.
- **F17 — Counter.** The `ready` total counts only players still in the round.
- **F18 — Stroke traffic.** For sockets that joined with caps `strokeDelta`: a phase caused by a new stroke carries `newStroke`+`strokeCount` instead of `strokes`; `vote` messages carry neither strokes nor grid. (Re)join views always carry everything. Other sockets get today's messages.
- **F19 — Unknown rooms.** GET or upgrade for a code that does not exist creates no table; deleting a room leaves no storage behind.
- **F20 — `?server=`** is honoured only in development builds of the web app.
- **F21 — Background battery.** AuroraBackground repaints only a few times per second, does not rebuild its child, and stops when the app is not visible or animations are off.
- **F22 — Size.** Web fonts ship as WOFF2. The release APK has no x86_64 libraries.
- **F23 — Process.** GitHub Actions runs every suite; tool/release.sh requires a clean tree, runs the tests and tags the released commit. Dev-dependency advisories are fixed where a compatible version exists.
- **F24 — Play again.** After the final podium the host can send `playAgain`: same room, players still present, settings kept, scores reset, `lobby` with started false. Clients in `final` that receive such a lobby show the lobby.
- **F25 — Small ones.** Relay neutralises @mentions in issue text; the updater deletes older downloaded APKs; Android clears stale elimination/result/votes when a new round's phase arrives.
- **F26 — File size.** `server/src/room.ts` and `lib/screens/play_screen.dart` are split into cohesive files with no behaviour change.

## Tasks

- T1 | contract | F* | inline | 46f27b1 ✅
- T2 | server | F1-F3,F5,F7-F11,F13,F14,F16-F19,F24 | delegated (parallel unit), diff reviewed by the parent | 46f27b1 ✅ (192 tests; 20 new ones seen failing first)
- T3 | web | F1,F4,F5,F11,F13-F15,F18,F20,F24 | delegated (parallel unit), diff reviewed by the parent | d02ce90 ✅ (145 tests)
- T4 | Android | F1,F4,F5,F11-F15,F18,F21,F24,F25 | delegated (parallel unit) | in progress
- T5 | front door + relay | F4,F6,F8,F12,F25 | inline | 3bf8a02, 5200acf ✅ (7 new front door tests, relay 18)
- T6a | web fonts and dependencies | F22,F23 | inline | 7963bbb, 46f27b1, 5200acf ✅ (0 advisories in the four packages)
- T6b | APK, CI, release script | F22,F23 | inline | needs T4 for the APK build
- T7 | split big files | F26 | inline (moved by script, token comparison) | c7364d0, 15c6a8b ✅
- T8 | end-to-end check and independent verification (items 3 and 4: wire contract, async ordering) | all | end-to-end ✅ (L4); verification pending

## Log

- L1 (user, 2026-12-22): "si arregla todo lo que encontraste" — answering the audit report and its closing proposal "Yo empezaría por los 4 críticos, cada uno con su test, y después el APK. ¿Arranco con eso?". Original audit request: "busca conexto en engram de lo que es la aplicacion y hazle una auditoria completo a todo buscando errores, optimizaciones mejoras de rendimiento todo dale una auditoria completa".
- L2 (design): F9 narrows the 0.2.1 behaviour that skipped a disconnected speaker at once, because Vercel cuts every socket at about 300 s (S43) and players were losing turns to it. S42's 30 s removal is unchanged.
- L3 (route): T2, T3 and T4 are independent packages meeting only at the contract, each several hundred lines, so they run as parallel writers; the parent owns git and shared/protocol.ts.
- L4 (evidence, 2026-12-22): `wrangler dev` behind the compiled front door, two 0.3.0-style and two new clients in one Dibujo room: 8 strokes of 500 points without a disconnect, same drawing for everyone, new clients received 66 KB against 285 KB. Also observed: visitor limit through the front door, 4404 for a missing room, pong through the bridge, podium after a leave, play again, turn kept on a short cut and skipped after 10.0 s. `scripts/smoke.ts` passes through the front door.
- L5 (user, 2026-12-22): "cuando termines todo vamos a pasar a tema diseno que crees que se puede mejorar ya que es un juego para jovenes tanto el diseno mobile como el de la web" — design comes after these fixes, as its own feature.
- L6 (user, 2026-12-22): "cuando termines todo que este bien me refiero a todo lo que vamos a hacer subes la nueva release para que se pueda actualizar desde el telefono" — one release at the very end, after the fixes and the design work. It needs, in order: push of the branch, server on Cloudflare, front door on Vercel, version bump with its entry in lib/content/changelog.dart, then tool/release.sh.
- L7 (2026-12-22): the independent verification passed every spec except F4 (Android gave up after a cut TLS handshake), F14 (a late host skip took the next player's turn) and F24 (rejoining after "Jugar de nuevo" showed the previous game). All three were reproduced by a failing test and fixed: `skip` names the step it targets, clients drop the old game on rejoin, and any lookup error keeps retrying. Suites after the fix: app 394, server 193, web 148, relay 18, front door 7. Not verified: real WebRTC recovery between two phones, the Vercel runtime, CI on GitHub.
- L8 (user, 2026-12-22), answering the five web design proposals: "si lo que me sugieres para la web me parece mucho mejor pero si la web la abren en una laptop como seria el diseno? y para mobile que me sugieres" — the five web proposals are accepted; laptop and app proposals were added to the same page and wait for confirmation.
