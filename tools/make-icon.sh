#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h:h}"
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
SET="$WORK/applet.iconset"
mkdir -p "$SET"

swift "$ROOT/tools/make-icon.swift" "$WORK/icon-1024.png"

for s in 16 32 128 256 512; do
  sips -z $s $s "$WORK/icon-1024.png" --out "$SET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) "$WORK/icon-1024.png" --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
done

iconutil -c icns "$SET" -o "$ROOT/src/applet.icns"
echo "Готово: $ROOT/src/applet.icns"
