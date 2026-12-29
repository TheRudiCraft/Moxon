#!/bin/sh
# SPDX-FileCopyrightText: 2026 TheRudiCraft
# SPDX-License-Identifier: GPL-3.0-only
# Additional terms: LICENSE-ADDITIONAL-TERMS.md
#
# llama.cpp bringt fertig gebaut nichts für Mac Catalyst mit. Die macOS-Bibliothek daraus wird
# dafür umgekennzeichnet. Nur im Build für den Mac, das Repo bleibt wie es ist.
set -eu

url=$(sed -n 's/.*url: "\(.*\.zip\)".*/\1/p' Pakete/llama/Package.swift)
summe=$(sed -n 's/.*checksum: "\(.*\)".*/\1/p' Pakete/llama/Package.swift)
curl -sSfL -o llama.zip "$url"
echo "$summe  llama.zip" | shasum -a 256 -c -
rm -rf build-apple catalyst
unzip -q llama.zip

mkdir catalyst
cp -R build-apple/llama.xcframework/macos-arm64_x86_64/llama.framework catalyst/
datei=catalyst/llama.framework/Versions/A/llama
lipo "$datei" -thin arm64 -output llama.arm64
vtool -set-build-version maccatalyst 18.0 27.0 -replace -output "$datei" llama.arm64
codesign --force --sign - catalyst/llama.framework
vtool -show-build "$datei"
otool -L "$datei"

xcodebuild -create-xcframework \
  -framework catalyst/llama.framework \
  -framework build-apple/llama.xcframework/ios-arm64/llama.framework \
  -output Pakete/llama/llama.xcframework

# Das Paket nimmt für diesen Build die eigene Zusammenstellung.
python3 - <<'PY'
import re
pfad = "Pakete/llama/Package.swift"
text = open(pfad).read()
neu = re.sub(r'url: "[^"]*",\s*checksum: "[^"]*"', 'path: "llama.xcframework"', text)
assert neu != text
open(pfad, "w").write(neu)
PY
