#!/bin/zsh
set -euo pipefail

ROOT="${0:A:h}"
SRC="$ROOT/src"
BUILD="$ROOT/build"
DIST="$ROOT/dist"
NODE_SRC="${NODE_SRC:-$HOME/.nvm/versions/node/v24.22.3}"
VERSION="${VERSION:-1.0}"
APP="$BUILD/DSH.app"
RES="$APP/Contents/Resources"
DMG="$DIST/DSH-$VERSION-intel.dmg"
PB=/usr/libexec/PlistBuddy

[[ -x "$NODE_SRC/bin/node" ]] || { echo "Нет Node в $NODE_SRC (укажи NODE_SRC=…)"; exit 1; }
file "$NODE_SRC/bin/node" | grep -q x86_64 || { echo "Node в $NODE_SRC собрана не под x86_64"; exit 1; }
[[ -d "$NODE_SRC/lib/node_modules/npm" ]] || { echo "Нет npm в $NODE_SRC/lib/node_modules"; exit 1; }
echo "Node: $("$NODE_SRC/bin/node" -v), npm: $("$NODE_SRC/bin/node" "$NODE_SRC/lib/node_modules/npm/bin/npm-cli.js" -v)"

rm -rf "$BUILD"
mkdir -p "$BUILD" "$DIST"

osacompile -s -o "$APP" "$SRC/main.applescript"
cp "$SRC/applet.icns" "$RES/applet.icns"
rm -f "$RES/Assets.car"
$PB -c "Delete :CFBundleIconName" "$APP/Contents/Info.plist" 2>/dev/null || true
install -m 755 "$SRC/dsh-launcher.sh" "$RES/dsh-launcher.sh"

mkdir -p "$RES/node/bin" "$RES/node/lib/node_modules"
cp "$NODE_SRC/bin/node" "$RES/node/bin/node"
ditto "$NODE_SRC/lib/node_modules/npm" "$RES/node/lib/node_modules/npm"
ln -s ../lib/node_modules/npm/bin/npm-cli.js "$RES/node/bin/npm"
ln -s ../lib/node_modules/npm/bin/npx-cli.js "$RES/node/bin/npx"
[[ -f "$NODE_SRC/LICENSE" ]] && cp "$NODE_SRC/LICENSE" "$RES/node/LICENSE"

plist_set() {
  $PB -c "Set :$1 $2" "$APP/Contents/Info.plist" 2>/dev/null \
    || $PB -c "Add :$1 string $2" "$APP/Contents/Info.plist"
}
plist_set CFBundleIdentifier local.dsh-launcher
plist_set CFBundleName DSH
plist_set CFBundleShortVersionString "$VERSION"
plist_set CFBundleVersion "$VERSION"
plist_set LSMinimumSystemVersion 13.5

xattr -cr "$APP"
codesign --force --deep -s - "$APP"
codesign --verify --deep --strict "$APP"

STAGE="$BUILD/dmg"
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/DSH.app"
ln -s /Applications "$STAGE/Программы"
cp "$SRC/Как установить.txt" "$STAGE/"

rm -f "$DMG"
hdiutil create -quiet -volname "DSH" -srcfolder "$STAGE" -fs HFS+ -format ULFO "$DMG"
hdiutil verify -quiet "$DMG"
echo "Готово: $DMG ($(du -h "$DMG" | cut -f1))"
