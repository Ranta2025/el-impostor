# El Impostor

Free, offline party word game for Android, played on one phone passed around the table.
Everybody gets the same secret word except the impostors, who may get a hint. Talk, vote
people out, and find every impostor before they reach parity.

- 16 categories and eight modes (Clásico, Incógnito, Caos, Dibujo, Preguntas, Camaleón, Dos palabras, Infiltrado), 3–20 players (Dibujo needs 4+); 80 question pairs for Preguntas
- Optional Contrarreloj: 90 s to vote or the impostors win
- Settings grouped as Apariencia, App and Ayuda; themes in their own screen
- "Cómo se juega" help sheet next to PARTIDA explains every mode and role
- Optional roles: Mr. White (no word, wins alone by guessing) and Bufón (wins alone if voted out), 5+ players each
- Release notes for every version in Ajustes → Novedades
- **Jugar online**: create a room or join by code from the app or the web PWA (https://importor.vercel.app) — the eight modes with private cards, secret votes, last chance, chat and open-mic voice
- Eight themes and the "Los Sospechosos" characters
- No internet, no accounts, no payments during play (the network is used only to look for updates and to send bug reports or suggestions; the local game is fully offline)

## Install

Download `el-impostor.apk` from the [latest release](https://github.com/Ranta2025/el-impostor/releases/latest)
and open it on the phone. Later versions install from **Ajustes → Actualizaciones → Buscar
actualizaciones** inside the app. On slow or unstable connections the download resumes from the
bytes already saved (HTTP Range requests) instead of starting over, retries dropped connections,
reuses an already verified APK and checks its SHA-256 before opening the installer.

**Ajustes → Ayuda** has "Reportar un error" and "Sugerir una mejora". Each opens a form where
the player writes what happened or the idea; on send, the app posts it with its version and
device to the small Cloudflare Worker in `relay/`, which validates it, limits abuse and creates
the issue in this repository. No GitHub account is needed in the app and no token lives in the
APK: `GITHUB_TOKEN` is a secret stored only in Cloudflare (use a fine-grained token restricted
to Issues: read and write on this repository). Deploy with
`cd relay && wrangler deploy` and `wrangler secret put GITHUB_TOKEN`.

## Develop

```bash
tool/check.sh             # every suite: app, server, web, relay and frontdoor
tool/check.sh server web  # only those packages
flutter build apk --debug
```

GitHub Actions runs the same checks on every pull request.

## Deploy the online part

| Piece | Where | How |
| --- | --- | --- |
| `server/` + `web/` | Cloudflare Worker | `cd web && npm run deploy` |
| `relay/` | Cloudflare Worker | `cd relay && npx wrangler deploy` |
| `frontdoor/` + `web/` | Vercel, importor.vercel.app | `tool/deploy_vercel.sh` |

Deploy the server before the front door and before releasing the app: new servers understand old
clients, not the other way around. Deploying the server disconnects open rooms for a moment.

Visitors that come through Vercel share its addresses, so the limits per visitor (rooms created,
reports sent) need a secret known to the three pieces. Without it everything works, but those
visitors share one limit. Generate it once with `openssl rand -hex 32` and store it with:

- `cd server && npx wrangler secret put FRONTDOOR_SECRET`
- `cd relay && npx wrangler secret put FRONTDOOR_SECRET`
- `vercel env add FRONTDOOR_SECRET production`, then deploy the front door again

## Release

Releases are signed with the release keystore referenced by `android/key.properties`
(never committed). Losing that keystore means installed copies can no longer update.

1. Bump `version:` in `pubspec.yaml` (for example `0.2.0+2`; the number after `+` must grow).
2. Commit and push it: the release tags that commit.
3. Run `tool/release.sh "Qué cambió"`.

The script runs every suite, builds the signed APK for ARM phones, writes `update.json` (version, APK URL and SHA-256) and
publishes both as a GitHub release. The app reads
`releases/latest/download/update.json`, downloads the APK, checks its SHA-256 and opens the
system installer.

## App icon

`flutter test tool/icon/render_icon_test.dart --update-goldens` renders the icon layers and
`tool/icon/install_icon.sh` copies them into `android/app/src/main/res`.
