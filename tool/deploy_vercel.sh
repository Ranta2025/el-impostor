#!/usr/bin/env bash
# Deploys the web app and the WebSocket/HTTP front door to Vercel at
# importor.vercel.app, keeping the game server on Cloudflare (S43).
set -euo pipefail
cd "$(dirname "$0")/.."

(cd web && npm run build)

stage_root=$(mktemp -d)
stage="$stage_root/importor"
mkdir -p "$stage"
cp -r frontdoor/api frontdoor/package.json frontdoor/tsconfig.json frontdoor/vercel.json "$stage/"
cp -r server/public "$stage/public"
rm -f "$stage/public/.gitkeep"
trap 'rm -rf "$stage_root"' EXIT

(cd "$stage" && vercel link --yes --project importor >/dev/null && vercel deploy --prod --yes)

echo "Verifying https://importor.vercel.app …"
curl -fsS https://importor.vercel.app/api/categories | grep -q '"id":"comida"'
echo "Front door live at https://importor.vercel.app"
