# El Impostor

Free, offline party word game for Android, played on one phone passed around the table.
Everybody gets the same secret word except the impostors, who may get a hint. Talk, vote
people out, and find every impostor before they reach parity.

- 16 categories, three modes (Clásico, Incógnito, Caos), 3–20 players
- Eight themes and the "Los Sospechosos" characters
- No internet, no accounts, no payments during play (the app only uses the network to look for updates; bug reports and suggestions open a prefilled GitHub issue in the browser)

## Install

Download `el-impostor.apk` from the [latest release](https://github.com/Ranta2025/el-impostor/releases/latest)
and open it on the phone. Later versions install from **Ajustes → Actualizaciones → Buscar
actualizaciones** inside the app. On slow or unstable connections the download resumes from the
bytes already saved (HTTP Range requests) instead of starting over, retries dropped connections,
reuses an already verified APK and checks its SHA-256 before opening the installer.

**Ajustes → Ayuda** has "Reportar un error" and "Sugerir una mejora": each opens GitHub's
new-issue page in the browser with the app version and device already filled in, ready to publish
as an issue in this repository. It needs a GitHub account and no token lives in the app.

## Develop

```bash
flutter test          # unit and widget tests
flutter analyze
flutter build apk --debug
```

## Release

Releases are signed with the release keystore referenced by `android/key.properties`
(never committed). Losing that keystore means installed copies can no longer update.

1. Bump `version:` in `pubspec.yaml` (for example `0.2.0+2`; the number after `+` must grow).
2. Run `tool/release.sh "Qué cambió"`.

The script builds the signed APK, writes `update.json` (version, APK URL and SHA-256) and
publishes both as a GitHub release. The app reads
`releases/latest/download/update.json`, downloads the APK, checks its SHA-256 and opens the
system installer.

## App icon

`flutter test tool/icon/render_icon_test.dart --update-goldens` renders the icon layers and
`tool/icon/install_icon.sh` copies them into `android/app/src/main/res`.
