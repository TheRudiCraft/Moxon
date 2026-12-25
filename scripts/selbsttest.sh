#!/bin/bash
# Startet den Selbsttest der App im Simulator $SIM, siehe App/Diagnose/Selbsttest.swift.
# Bricht nach $ZEITLIMIT Sekunden ab und zeigt dann, wo die App hängt.
set -uo pipefail
ZEITLIMIT=${ZEITLIMIT:-600}
mkdir -p bilder
: > test.log

foto() { xcrun simctl io "$SIM" screenshot "bilder/$1.png" >/dev/null 2>&1; }

xcrun simctl bootstatus "$SIM"
xcrun simctl install "$SIM" "build/Build/Products/Release-iphonesimulator/$APP_NAME.app"
echo "installiert"
# Direkt in eine Datei, damit unterwegs nichts gepuffert wird.
xcrun simctl launch --console-pty "$SIM" "$APP_BUNDLE_ID" -selbsttest ja > test.log 2>&1 &
app=$!

gelesen=0
beginn=$SECONDS
while true; do
  laeuft=ja; kill -0 $app 2>/dev/null || laeuft=nein
  zeilen=$(wc -l < test.log)
  if [ "$zeilen" -gt "$gelesen" ]; then
    while IFS= read -r zeile; do
      zeile=${zeile%$'\r'}
      echo "$((SECONDS - beginn)) s  $zeile"
      case "$zeile" in "BILD "*) foto "${zeile#BILD }" ;; esac
    done < <(sed -n "$((gelesen + 1)),${zeilen}p" test.log)
    gelesen=$zeilen
  elif [ $laeuft = nein ]; then
    break
  fi
  # Kommt nach einer Minute noch gar nichts vom Test, kommt auch später nichts mehr.
  if [ $((SECONDS - beginn)) -gt "$ZEITLIMIT" ] \
    || { [ $((SECONDS - beginn)) -gt 60 ] && ! grep -q "^BILD" test.log; }; then
    echo "::error::Zeitlimit, die App hängt"
    foto 9-haengt
    pid=$(pgrep -x "$APP_NAME" | head -1)
    [ -n "$pid" ] && sample "$pid" 2 -mayDie 2>/dev/null | head -120
    xcrun simctl terminate "$SIM" "$APP_BUNDLE_ID"
    kill $app 2>/dev/null
    break
  fi
  sleep 0.5
done

# Claude kommt aus der Cloud nicht an Artefakte heran, an dieses Protokoll schon.
for bild in bilder/*.png; do
  [ -f "$bild" ] || continue
  sips -Z 1000 -s format jpeg -s formatOptions 60 "$bild" --out bild.jpg >/dev/null
  echo "JPEG $(basename "$bild" .png) $(base64 < bild.jpg | tr -d '\n')"
done
grep -q "SELBSTTEST BESTANDEN" test.log
