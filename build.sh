#!/bin/bash
# Crea "Yaris Fuel.app" per macOS 12 Monterey (Intel x86_64).
#
# Requisiti: Command Line Tools di Apple (bastano quelli: `xcode-select --install`).
# Uso:
#   ./build.sh              compila, esegue i test, crea build/Yaris Fuel.app
#   ./build.sh --install    come sopra e copia l'app in /Applications
#   ./build.sh --universal  crea un'app Intel + Apple Silicon (opzionale)
set -euo pipefail

cd "$(dirname "$0")"
ROOT="$(pwd)"
BUILD="$ROOT/build"
APP="$BUILD/Yaris Fuel.app"
MIN_MACOS="12.0"
ARCHS=("x86_64")
INSTALL=0

for arg in "$@"; do
  case "$arg" in
    --install) INSTALL=1 ;;
    --universal) ARCHS=("x86_64" "arm64") ;;
    *) echo "Opzione sconosciuta: $arg"; exit 2 ;;
  esac
done

step() { printf "\n\033[1m==> %s\033[0m\n" "$1"; }
fail() { printf "\n\033[31mERRORE: %s\033[0m\n" "$1"; exit 1; }

# ---------------------------------------------------------------------------
step "1/6 Verifica dell'ambiente"
[ "$(uname)" = "Darwin" ] || fail "Questo script va eseguito su macOS."
echo "macOS:        $(sw_vers -productVersion) ($(uname -m))"
command -v xcrun >/dev/null 2>&1 || fail "Command Line Tools assenti. Esegui: xcode-select --install"
SDK="$(xcrun --sdk macosx --show-sdk-path 2>/dev/null)" || fail "SDK macOS non trovato. Esegui: xcode-select --install"
SWIFTC="$(xcrun --find swiftc 2>/dev/null)" || fail "Compilatore Swift non trovato. Esegui: xcode-select --install"
echo "SDK:          $SDK ($(xcrun --sdk macosx --show-sdk-version))"
echo "Swift:        $("$SWIFTC" --version 2>&1 | head -n 1)"
echo "Destinazione: macOS $MIN_MACOS, architetture: ${ARCHS[*]}"

CORE_SOURCES=("$ROOT"/Sources/YarisFuelCore/*.swift)
APP_SOURCES=("$ROOT"/Sources/YarisFuelApp/*.swift)
TEST_SOURCES=("$ROOT"/Tests/SelfTest/main.swift)

rm -rf "$BUILD"
mkdir -p "$BUILD"

HOST_ARCH="$(uname -m)"

# ---------------------------------------------------------------------------
step "2/6 Compilazione ed esecuzione dei test"
"$SWIFTC" -O -sdk "$SDK" -target "$HOST_ARCH-apple-macos$MIN_MACOS" \
  -module-name YarisFuelSelfTest \
  "${CORE_SOURCES[@]}" "${TEST_SOURCES[@]}" \
  -o "$BUILD/selftest" || fail "Compilazione dei test non riuscita."
"$BUILD/selftest" || fail "Alcuni test sono falliti: l'app NON è stata creata."

# ---------------------------------------------------------------------------
step "3/6 Compilazione dell'app"
BINARIES=()
for arch in "${ARCHS[@]}"; do
  echo "Compilo per ${arch}…"
  "$SWIFTC" -O -whole-module-optimization -parse-as-library \
    -sdk "$SDK" -target "$arch-apple-macos$MIN_MACOS" \
    -module-name YarisFuel \
    "${CORE_SOURCES[@]}" "${APP_SOURCES[@]}" \
    -o "$BUILD/YarisFuel-$arch" || fail "Compilazione dell'app non riuscita ($arch)."
  BINARIES+=("$BUILD/YarisFuel-$arch")
done

# ---------------------------------------------------------------------------
step "4/6 Creazione del pacchetto Yaris Fuel.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
if [ "${#BINARIES[@]}" -gt 1 ]; then
  lipo -create "${BINARIES[@]}" -output "$APP/Contents/MacOS/YarisFuel"
else
  cp "${BINARIES[0]}" "$APP/Contents/MacOS/YarisFuel"
fi
chmod +x "$APP/Contents/MacOS/YarisFuel"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
printf "APPL????" > "$APP/Contents/PkgInfo"
plutil -lint "$APP/Contents/Info.plist" >/dev/null || fail "Info.plist non valido."

# Firma ad-hoc locale (nessun account sviluppatore necessario).
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || echo "Avviso: firma ad-hoc non riuscita (l'app funziona comunque se creata su questo Mac)."

# ---------------------------------------------------------------------------
step "5/6 Verifica di compatibilità"
BIN="$APP/Contents/MacOS/YarisFuel"
echo "Architetture del binario: $(lipo -archs "$BIN")"
lipo -archs "$BIN" | grep -q "x86_64" || fail "Il binario non contiene x86_64 (Intel)."
MINOS="$(otool -l "$BIN" | awk '/LC_BUILD_VERSION/{f=1} f && /minos/{print $2; exit}')"
if [ -z "$MINOS" ]; then
  MINOS="$(otool -l "$BIN" | awk '/LC_VERSION_MIN_MACOSX/{f=1} f && /version/{print $2; exit}')"
fi
echo "Versione minima di macOS richiesta dal binario: $MINOS"
case "$MINOS" in
  12.0|12.*|11.*|10.*) echo "OK: compatibile con macOS 12.7 Monterey." ;;
  *) fail "Il binario richiede macOS $MINOS: non compatibile con Monterey." ;;
esac
echo "Info.plist LSMinimumSystemVersion: $(/usr/libexec/PlistBuddy -c 'Print :LSMinimumSystemVersion' "$APP/Contents/Info.plist")"
rm -f "$BUILD"/YarisFuel-* "$BUILD/selftest"

# ---------------------------------------------------------------------------
step "6/6 Fatto"
echo "App creata: $APP"
if [ "$INSTALL" -eq 1 ]; then
  rm -rf "/Applications/Yaris Fuel.app"
  cp -R "$APP" "/Applications/" && echo "Installata in /Applications/Yaris Fuel.app"
else
  echo "Per installarla: trascina 'Yaris Fuel.app' nella cartella Applicazioni, oppure esegui ./build.sh --install"
fi
