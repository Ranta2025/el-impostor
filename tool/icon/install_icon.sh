#!/usr/bin/env bash
# Copies the rendered icon layers (tool/icon/out) into Android and the web.
set -euo pipefail
cd "$(dirname "$0")/../.."
res=android/app/src/main/res
out=tool/icon/out
scale() { ffmpeg -loglevel error -y -i "$1" -vf "scale=$3:$3:flags=lanczos" -frames:v 1 -update 1 "$2"; }
for pair in mdpi:48:108 hdpi:72:162 xhdpi:96:216 xxhdpi:144:324 xxxhdpi:192:432; do
  IFS=: read -r d legacy adaptive <<<"$pair"
  mkdir -p "$res/mipmap-$d"
  scale "$out/full.png" "$res/mipmap-$d/ic_launcher.png" "$legacy"
  scale "$out/foreground.png" "$res/mipmap-$d/ic_launcher_foreground.png" "$adaptive"
  scale "$out/background.png" "$res/mipmap-$d/ic_launcher_background.png" "$adaptive"
  scale "$out/monochrome.png" "$res/mipmap-$d/ic_launcher_monochrome.png" "$adaptive"
done
mkdir -p "$res/drawable-nodpi"
scale "$out/splash.png" "$res/drawable-nodpi/splash_cards.png" 768
for px in 192 512; do
  scale "$out/full.png" "web/public/icons/icon-$px.png" "$px"
  scale "$out/maskable.png" "web/public/icons/maskable-$px.png" "$px"
done
