#!/usr/bin/env bash
# Publishes a GitHub release that the in-app updater (S14) can install.
#   1. Bump `version:` in pubspec.yaml (e.g. 0.2.0+2; the +N code must grow).
#   2. tool/release.sh "Qué cambió en esta versión"
# Needs android/key.properties (release keystore) and `gh` logged in.
set -euo pipefail
cd "$(dirname "$0")/.."
repo=Ranta2025/el-impostor
notes=${1:?Usage: tool/release.sh "release notes"}

if [[ ! -f android/key.properties ]]; then
  echo "android/key.properties is missing: refusing to publish a debug-signed APK." >&2
  exit 1
fi
version=$(sed -n 's/^version: *//p' pubspec.yaml | awk '{print $1}')
name=${version%%+*}
code=${version##*+}
if [[ -z "$name" || -z "$code" || "$name" == "$code" || ! "$code" =~ ^[0-9]+$ ]]; then
  echo "pubspec.yaml version must look like 1.2.3+4 (got '$version')." >&2
  exit 1
fi
if gh release view "v$name" --repo "$repo" >/dev/null 2>&1; then
  echo "Release v$name already exists; bump the version first." >&2
  exit 1
fi
# The app only compares versionCode (+N): it must be larger than the last
# published one or nobody will be offered the update.
# Before the first release the API answers 404 with a JSON body on stdout.
prev_url=$(gh api "repos/$repo/releases/latest" \
  --jq '.assets[]? | select(.name=="update.json") | .browser_download_url' 2>/dev/null || true)
if [[ "$prev_url" =~ ^https:// ]]; then
  prev_code=$(curl -fsSL "$prev_url" | python3 -c 'import json,sys; print(json.load(sys.stdin)["versionCode"])')
  if (( code <= prev_code )); then
    echo "versionCode $code must be greater than the published $prev_code." >&2
    exit 1
  fi
fi

flutter build apk --release
mkdir -p dist
cp build/app/outputs/flutter-apk/app-release.apk dist/el-impostor.apk
sha=$(sha256sum dist/el-impostor.apk | cut -d' ' -f1)
NAME="$name" CODE="$code" SHA="$sha" NOTES="$notes" REPO="$repo" python3 - <<'PY' > dist/update.json
import json, os
print(json.dumps({
    "versionName": os.environ["NAME"],
    "versionCode": int(os.environ["CODE"]),
    "apkUrl": f"https://github.com/{os.environ['REPO']}/releases/download/v{os.environ['NAME']}/el-impostor.apk",
    "sha256": os.environ["SHA"],
    "notes": os.environ["NOTES"],
}, ensure_ascii=False, indent=2))
PY
# Build the release as a draft: drafts are never "latest", so the app keeps
# seeing the previous update.json until both files are online. The APK goes
# first because its slow upload may need a retry:
#   gh release upload "v$name" dist/el-impostor.apk --repo "$repo" --clobber
# and only then the manifest and the publish step.
gh release create "v$name" --repo "$repo" --draft --title "El Impostor $name" --notes "$notes"
gh release upload "v$name" dist/el-impostor.apk --repo "$repo"
gh release upload "v$name" dist/update.json --repo "$repo"
gh release edit "v$name" --repo "$repo" --draft=false --latest
echo "Published v$name ($code) sha256=$sha"
