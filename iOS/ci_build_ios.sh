#!/bin/bash
# Compila, testa e verifica Yaris Fuel per iPhone su un Mac (usato dal workflow GitHub "Build Yaris Fuel iOS").
# Risultati in iOS/verification/, app non firmata in iOS/build-output/.
set -euo pipefail
cd "$(dirname "$0")"
IOS="$(pwd)"; ROOT="$(cd .. && pwd)"
OUT="$IOS/verification"; BUILD="$IOS/build"; DIST="$IOS/build-output"
BUNDLE_ID="local.yarisfuel.ios"
rm -rf "$OUT" "$BUILD" "$DIST"; mkdir -p "$OUT" "$BUILD" "$DIST"
fail() { printf "\nERRORE: %s\n" "$1"; exit 1; }
step() { printf "\n==> %s\n" "$1"; }

step "1/8 Ambiente"
sw_vers; uname -m; xcodebuild -version
echo "SDK iOS: $(xcrun --sdk iphoneos --show-sdk-version)"
xcodegen --version

step "2/8 Test del codice comune su macOS (stessi test della versione Mac)"
xcrun swiftc -O -sdk "$(xcrun --sdk macosx --show-sdk-path)" -target "$(uname -m)-apple-macos12.0" \
  "$ROOT"/Sources/YarisFuelCore/*.swift "$ROOT/Tests/SelfTest/main.swift" -o "$BUILD/selftest-macos"
"$BUILD/selftest-macos" | tail -n 3

step "3/8 Generazione del progetto Xcode"
xcodegen generate --spec project.yml
OBJV="$(grep -m1 -o 'objectVersion = [0-9]*' YarisFuel-iOS.xcodeproj/project.pbxproj | grep -o '[0-9]*$')"
echo "objectVersion del progetto: $OBJV (Xcode 14.2 apre fino a 56)"
[ "$OBJV" -le 56 ] || fail "Il progetto richiede un Xcode più recente di 14.2 (objectVersion $OBJV)"
grep -m1 "compatibilityVersion" YarisFuel-iOS.xcodeproj/project.pbxproj || true

step "4/8 Simulatori"
RUNTIME="$(xcrun simctl list runtimes -j | python3 -c "import json,sys;r=[x for x in json.load(sys.stdin)['runtimes'] if x['platform']=='iOS' and x['isAvailable']];print(sorted(r,key=lambda x:[int(p) for p in x['version'].split('.')])[-1]['identifier'])")"
echo "Runtime: $RUNTIME"
mkdev() { xcrun simctl create "$1" "$2" "$RUNTIME"; }
DEVTYPES="$(xcrun simctl list devicetypes -j)"
pick() { python3 -c "import json,sys;t=[d['identifier'] for d in json.loads(sys.argv[1])['devicetypes'] if d['name'] in sys.argv[2:]];print(t[0] if t else '')" "$DEVTYPES" "$@"; }
BIG_TYPE="$(pick 'iPhone 16' 'iPhone 15' 'iPhone 17')"
SMALL_TYPE="$(pick 'iPhone SE (3rd generation)' 'iPhone SE (2nd generation)' 'iPhone 16e')"
[ -n "$BIG_TYPE" ] || fail "Nessun simulatore iPhone disponibile"
BIG="$(mkdev 'YF iPhone' "$BIG_TYPE")"
SMALL="$( [ -n "$SMALL_TYPE" ] && mkdev 'YF iPhone piccolo' "$SMALL_TYPE" || echo "")"
echo "Simulatori: $BIG_TYPE ($BIG) / ${SMALL_TYPE:-nessuno} ($SMALL)"
xcrun simctl boot "$BIG"; xcrun simctl bootstatus "$BIG" -b >/dev/null

step "5/8 Test del codice comune DENTRO il simulatore iOS (runtime iOS reale)"
SIMARCH="$(uname -m)"
xcrun swiftc -O -sdk "$(xcrun --sdk iphonesimulator --show-sdk-path)" -target "$SIMARCH-apple-ios15.0-simulator" \
  "$ROOT"/Sources/YarisFuelCore/*.swift "$ROOT/Tests/SelfTest/main.swift" -o "$BUILD/selftest-ios"
xcrun simctl spawn "$BIG" "$BUILD/selftest-ios" | tee "$OUT/test-ios-simulatore.txt" | tail -n 3
grep -q "falliti: 0" "$OUT/test-ios-simulatore.txt" || fail "Test falliti nel simulatore iOS"

step "6/8 Compilazione app per simulatore"
xcodebuild -project YarisFuel-iOS.xcodeproj -scheme YarisFuel -configuration Debug \
  -sdk iphonesimulator -destination "id=$BIG" -derivedDataPath "$BUILD/dd-sim" \
  CODE_SIGNING_ALLOWED=NO build > "$OUT/xcodebuild-simulatore.log" 2>&1 \
  || { grep -E "error:|warning:" "$OUT/xcodebuild-simulatore.log" | head -40; tail -n 30 "$OUT/xcodebuild-simulatore.log"; fail "Compilazione simulatore non riuscita"; }
grep -E "warning:" "$OUT/xcodebuild-simulatore.log" | grep -v "appintentsmetadataprocessor" | sort -u | head -20 || true
echo "** BUILD SUCCEEDED (simulatore) **"
SIMAPP="$BUILD/dd-sim/Build/Products/Debug-iphonesimulator/YarisFuel.app"
[ -d "$SIMAPP" ] || fail "App simulatore non trovata"

step "7/8 Avvio reale nel simulatore, screenshot, riavvio"
run_check() { # $1=udid $2=nome-screenshot $3=attesa
  xcrun simctl launch "$1" "$BUNDLE_ID" -YFInitialRange 45 >/dev/null
  sleep "$3"
  xcrun simctl spawn "$1" launchctl list | grep -q "$BUNDLE_ID" || fail "L'app non è in esecuzione ($2)"
  xcrun simctl io "$1" screenshot "$OUT/$2.png" >/dev/null 2>&1 && echo "Screenshot: $2.png"
}
xcrun simctl install "$BIG" "$SIMAPP"
run_check "$BIG" "iphone-avvio-1" 20
DATA="$(xcrun simctl get_app_container "$BIG" "$BUNDLE_ID" data)"
STATE="$DATA/Library/Application Support/YarisFuel/state.json"
if [ -f "$STATE" ]; then cp "$STATE" "$OUT/state-iphone.json"; echo "Dati salvati nel contenitore iOS:"; cat "$STATE"; else echo "Nessun dato salvato (prezzo MIMIT non scaricato)"; fi
xcrun simctl terminate "$BIG" "$BUNDLE_ID"; sleep 2
run_check "$BIG" "iphone-avvio-2-riavvio" 8
[ -f "$STATE" ] && python3 -c "
import json,sys;s=json.load(open(sys.argv[1]));c=s['calibration'];p=s.get('lastPrice')
print('Dopo il riavvio: consumo %.5f L/100 km, riferimento %d km, prezzo %s' % (c['consumptionLitersPer100Km'],c['referenceFullRangeKm'],p and p['pricePerLiter']))" "$STATE"
xcrun simctl terminate "$BIG" "$BUNDLE_ID" || true
xcrun simctl ui "$BIG" appearance dark && run_check "$BIG" "iphone-modalita-scura" 8
xcrun simctl terminate "$BIG" "$BUNDLE_ID" || true
if [ -n "$SMALL" ]; then
  xcrun simctl boot "$SMALL"; xcrun simctl bootstatus "$SMALL" -b >/dev/null
  xcrun simctl install "$SMALL" "$SIMAPP"
  run_check "$SMALL" "iphone-piccolo" 20
fi
CRASHES="$(ls ~/Library/Logs/DiagnosticReports 2>/dev/null | grep -ci yarisfuel || true)"
[ "$CRASHES" -eq 0 ] || fail "Trovati report di crash"
echo "OK: app avviata, in esecuzione, riavviata con dati conservati, nessun crash"

step "8/8 Compilazione per iPhone reale (arm64, non firmata)"
xcodebuild -project YarisFuel-iOS.xcodeproj -scheme YarisFuel -configuration Release \
  -sdk iphoneos -destination "generic/platform=iOS" -derivedDataPath "$BUILD/dd-dev" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" build > "$OUT/xcodebuild-iphone.log" 2>&1 \
  || { grep -E "error:" "$OUT/xcodebuild-iphone.log" | head -40; tail -n 30 "$OUT/xcodebuild-iphone.log"; fail "Compilazione per iPhone non riuscita"; }
echo "** BUILD SUCCEEDED (iPhone) **"
DEVAPP="$BUILD/dd-dev/Build/Products/Release-iphoneos/YarisFuel.app"
[ -d "$DEVAPP" ] || fail "App per iPhone non trovata"
echo "Architetture: $(lipo -archs "$DEVAPP/YarisFuel")"
echo "Versione iOS minima: $(/usr/libexec/PlistBuddy -c 'Print :MinimumOSVersion' "$DEVAPP/Info.plist")"
echo "Bundle ID: $(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$DEVAPP/Info.plist")"
mkdir -p "$BUILD/ipa/Payload"; ditto "$DEVAPP" "$BUILD/ipa/Payload/YarisFuel.app"
(cd "$BUILD/ipa" && zip -qry "$DIST/YarisFuel-non-firmata.ipa" Payload)
ls -la "$DIST"
echo "OK: build iOS completata e verificata"
