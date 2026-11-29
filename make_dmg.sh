#!/bin/bash
# Crea "Yaris Fuel.dmg" (app + collegamento ad Applicazioni) da build/Yaris Fuel.app,
# lo verifica montandolo e copia app e DMG nella cartella principale del progetto.
set -euo pipefail
cd "$(dirname "$0")"
ROOT="$(pwd)"
APP="$ROOT/build/Yaris Fuel.app"
DMG="$ROOT/build/Yaris Fuel.dmg"
STAGE="$ROOT/build/dmg-stage"
MNT="$ROOT/build/dmg-mount"

fail() { printf "\nERRORE: %s\n" "$1"; exit 1; }
[ -d "$APP" ] || fail "Manca $APP: esegui prima build.sh"

echo "==> Preparazione contenuto del DMG"
rm -rf "$STAGE" "$DMG"
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/Yaris Fuel.app"
ln -s /Applications "$STAGE/Applications"

echo "==> Creazione immagine disco"
# HFS+ e UDZO: leggibili da macOS 10.x/11/12 e successivi.
hdiutil create -volname "Yaris Fuel" -srcfolder "$STAGE" -fs HFS+ -format UDZO -imagekey zlib-level=9 -ov "$DMG"
codesign --force --sign - "$DMG" >/dev/null 2>&1 || true

echo "==> Verifica del DMG"
hdiutil verify "$DMG"
rm -rf "$MNT"; mkdir -p "$MNT"
hdiutil attach -nobrowse -readonly -noautoopen -mountpoint "$MNT" "$DMG" >/dev/null
trap 'hdiutil detach "$MNT" -force >/dev/null 2>&1 || true' EXIT
ls -la "$MNT"
[ -d "$MNT/Yaris Fuel.app" ] || fail "Il DMG non contiene Yaris Fuel.app"
[ -L "$MNT/Applications" ] || fail "Il DMG non contiene il collegamento ad Applicazioni"
[ "$(readlink "$MNT/Applications")" = "/Applications" ] || fail "Il collegamento non punta a /Applications"
[ -x "$MNT/Yaris Fuel.app/Contents/MacOS/YarisFuel" ] || fail "Eseguibile mancante nel DMG"
echo "Architetture nel DMG: $(lipo -archs "$MNT/Yaris Fuel.app/Contents/MacOS/YarisFuel")"
codesign --verify --deep --strict "$MNT/Yaris Fuel.app" && echo "Firma (ad-hoc) dell'app valida"
cmp "$MNT/Yaris Fuel.app/Contents/MacOS/YarisFuel" "$APP/Contents/MacOS/YarisFuel" && echo "Eseguibile identico a quello compilato"
hdiutil detach "$MNT" >/dev/null
trap - EXIT
echo "OK: DMG contiene Yaris Fuel.app e il collegamento ad Applicazioni"

echo "==> Copia nella cartella principale del progetto"
rm -rf "$ROOT/Yaris Fuel.app" "$ROOT/Yaris Fuel.dmg"
ditto "$APP" "$ROOT/Yaris Fuel.app"
cp "$DMG" "$ROOT/Yaris Fuel.dmg"
ls -la "$ROOT/Yaris Fuel.dmg"
shasum -a 256 "$ROOT/Yaris Fuel.dmg"
