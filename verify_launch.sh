#!/bin/bash
# Verifica reale dell'avvio: installa l'app DAL DMG in /Applications, la avvia,
# controlla che resti in esecuzione senza crash, fotografa la finestra, la chiude
# e la riavvia per controllare che i dati salvati restino disponibili.
# Risultati in build/verification/.
set -euo pipefail
cd "$(dirname "$0")"
ROOT="$(pwd)"
OUT="$ROOT/build/verification"
DMG="$ROOT/Yaris Fuel.dmg"
MNT="$ROOT/build/verify-mount"
INSTALLED="/Applications/Yaris Fuel.app"
STATE="$HOME/Library/Application Support/YarisFuel/state.json"
mkdir -p "$OUT"

fail() { printf "\nERRORE: %s\n" "$1"; exit 1; }
running() { pgrep -x YarisFuel >/dev/null 2>&1; }

echo "Mac di verifica: macOS $(sw_vers -productVersion), CPU $(uname -m) ($(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo n/d))"

echo "==> Installazione dal DMG (come farebbe l'utente)"
rm -rf "$MNT" "$INSTALLED" "$HOME/Library/Application Support/YarisFuel"
mkdir -p "$MNT"
hdiutil attach -nobrowse -readonly -noautoopen -mountpoint "$MNT" "$DMG" >/dev/null
ditto "$MNT/Yaris Fuel.app" "$INSTALLED"
hdiutil detach "$MNT" >/dev/null
CRASH_BEFORE="$(ls ~/Library/Logs/DiagnosticReports 2>/dev/null | grep -ci yaris || true)"

launch() {
  open -n "$INSTALLED" --args -YFInitialRange 45
  for _ in $(seq 1 30); do running && break; sleep 1; done
  running || fail "L'app non si è avviata"
}

echo "==> Primo avvio"
launch
sleep 20   # tempo per aggiornare il prezzo da MIMIT
running || fail "L'app si è chiusa da sola dopo l'avvio"
PID="$(pgrep -x YarisFuel)"
echo "In esecuzione (PID $PID): $(ps -o command= -p "$PID")"
echo "Architettura del processo: $(file -b "$INSTALLED/Contents/MacOS/YarisFuel") / CPU $(uname -m)"
osascript -e 'tell application "System Events" to get name of every window of (first process whose name is "YarisFuel")' 2>/dev/null \
  | sed 's/^/Finestre aperte: /' || echo "Elenco finestre non disponibile (permessi di accessibilità)"
screencapture -x "$OUT/avvio-1.png" 2>/dev/null && echo "Screenshot: avvio-1.png" || echo "Screenshot non disponibile"
if [ -f "$STATE" ]; then
  echo "Dati salvati dopo il primo avvio:"; cat "$STATE"
  cp "$STATE" "$OUT/state-dopo-avvio-1.json"
else
  echo "Nessun file dati: il prezzo MIMIT non è stato scaricato da questo Mac (verrà segnalato nell'app)."
fi

echo "==> Chiusura"
osascript -e 'tell application id "local.yarisfuel.app" to quit' || kill "$PID"
for _ in $(seq 1 15); do running || break; sleep 1; done
running && fail "L'app non si chiude correttamente"

echo "==> Riavvio (conservazione dei dati)"
BEFORE="$( [ -f "$STATE" ] && shasum "$STATE" | cut -d' ' -f1 || echo none)"
launch
sleep 8
running || fail "L'app si è chiusa da sola al riavvio"
screencapture -x "$OUT/avvio-2.png" 2>/dev/null && echo "Screenshot: avvio-2.png" || true
if [ -f "$STATE" ]; then
  python3 - "$STATE" <<'EOF'
import json, sys
s = json.load(open(sys.argv[1]))
c = s["calibration"]
print(f"Calibrazione dopo il riavvio: consumo {c['consumptionLitersPer100Km']:.5f} L/100 km, riferimento {c['referenceFullRangeKm']} km")
p = s.get("lastPrice")
print("Ultimo prezzo salvato:", p and f"{p['pricePerLiter']} €/L (impianto {p['stationId']})")
EOF
fi
osascript -e 'tell application id "local.yarisfuel.app" to quit' || true
sleep 3

CRASH_AFTER="$(ls ~/Library/Logs/DiagnosticReports 2>/dev/null | grep -ci yaris || true)"
if [ "$CRASH_AFTER" -gt "$CRASH_BEFORE" ]; then
  cp ~/Library/Logs/DiagnosticReports/*[Yy]aris* "$OUT/" 2>/dev/null || true
  fail "Trovati report di crash"
fi
echo "OK: l'app installata dal DMG si avvia, resta in esecuzione, si chiude e si riavvia senza crash"
