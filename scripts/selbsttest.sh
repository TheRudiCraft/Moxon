#!/bin/bash
# SPDX-FileCopyrightText: 2026 TheRudiCraft
# SPDX-License-Identifier: GPL-3.0-only
# Additional terms: LICENSE-ADDITIONAL-TERMS.md

# Startet einen Teil des Selbsttests im Simulator $SIM, siehe App/Diagnose/Selbsttest.swift.
# Aufruf: selbsttest.sh bilder, selbsttest.sh ruhe, selbsttest.sh download oder selbsttest.sh suche. Bricht nach $ZEITLIMIT Sekunden ab und
# zeigt dann, wo die App hängt.
set -uo pipefail
TEIL=$1
ZEITLIMIT=${ZEITLIMIT:-600}
mkdir -p bilder
log=test-$TEIL.log
: > "$log"

foto() { xcrun simctl io "$SIM" screenshot --type=jpeg "bilder/$1.jpg" >/dev/null 2>&1; }

xcrun simctl bootstatus "$SIM" >/dev/null
xcrun simctl uninstall "$SIM" "$APP_BUNDLE_ID" 2>/dev/null
xcrun simctl install "$SIM" "build/Build/Products/Release-iphonesimulator/$APP_NAME.app"
xcrun simctl privacy "$SIM" grant calendar "$APP_BUNDLE_ID"
# Sonst wartet der Teil "suche" auf eine Antwort, die niemand gibt.
[ "$TEIL" = suche ] && xcrun simctl privacy "$SIM" grant location "$APP_BUNDLE_ID"
echo "installiert"
# Direkt in eine Datei, damit unterwegs nichts gepuffert wird.
xcrun simctl launch --console-pty "$SIM" "$APP_BUNDLE_ID" -selbsttest "$TEIL" \
  -AppleLanguages "(de)" -AppleLocale de_DE > "$log" 2>&1 &
app=$!

gelesen=0
beginn=$SECONDS
while true; do
  laeuft=ja; kill -0 $app 2>/dev/null || laeuft=nein
  zeilen=$(wc -l < "$log")
  if [ "$zeilen" -gt "$gelesen" ]; then
    while IFS= read -r zeile; do
      zeile=${zeile%$'\r'}
      case "$zeile" in
        "BILD "*) read -r _ name beleg <<< "$zeile"; foto "$name"; touch "$beleg" ;;
        # Nachsehen, womit sich die App beschäftigt.
        "PROBE "*) sample "$(pgrep -x "$APP_NAME" | head -1)" 2 -mayDie > "bilder/${zeile// /-}.txt" 2>/dev/null ;;
        *) echo "$((SECONDS - beginn)) s  $zeile" ;;
      esac
    done < <(sed -n "$((gelesen + 1)),${zeilen}p" "$log")
    gelesen=$zeilen
  elif [ $laeuft = nein ]; then
    break
  fi
  # Kommt nach einer Minute noch gar nichts vom Test, kommt auch später nichts mehr.
  if [ $((SECONDS - beginn)) -gt "$ZEITLIMIT" ] \
    || { [ $((SECONDS - beginn)) -gt 60 ] && ! grep -qE "^(BILD|ok|FEHLER)" "$log"; }; then
    echo "::error::Zeitlimit, die App hängt"
    foto 99-haengt
    pid=$(pgrep -x "$APP_NAME" | head -1)
    [ -n "$pid" ] && sample "$pid" 2 -mayDie 2>/dev/null | head -120
    xcrun simctl terminate "$SIM" "$APP_BUNDLE_ID"
    kill $app 2>/dev/null
    break
  fi
  sleep 0.2
done
grep -q "SELBSTTEST BESTANDEN" "$log"
