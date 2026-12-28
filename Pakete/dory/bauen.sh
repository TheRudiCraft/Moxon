#!/bin/sh
# Übersetzt ein zweites llama.cpp (MIT) nur für Nemotron Dory 2.0, aus dem noch offenen Pull Request
# https://github.com/ggml-org/llama.cpp/pull/32766, feste Fassung. Nur auf macOS.
# Ergebnis: Pakete/dory/bin/libdory.a und dory.h. Alles außer dory_* bleibt darin verborgen, damit
# es dem llama.cpp der anderen Modelle nicht in die Quere kommt.
# Sobald Dory in llama.cpp selbst ist, kommt dieser Ordner wieder weg.
set -eu
FASSUNG=98738892f86939ae07284cf42bee617f5e3fa748
IOS=18.0
hier=$(cd "$(dirname "$0")" && pwd)
ziel="$hier/bin"
[ -f "$ziel/libdory.a" ] && { echo "schon gebaut"; exit 0; }
command -v cmake >/dev/null || brew install --quiet cmake
tmp=$(mktemp -d)

git init -q "$tmp/llama"
git -C "$tmp/llama" fetch -q --depth 1 https://github.com/ggml-org/llama.cpp "$FASSUNG"
git -C "$tmp/llama" checkout -q FETCH_HEAD

# Die eine Objective-C-Klasse bekommt einen eigenen Namen, die Laufzeit kennt Klassen nur so.
klasse=-DGGMLMetalClass=DoryMetalClass
cmake -S "$tmp/llama" -B "$tmp/bau" -DCMAKE_SYSTEM_NAME=iOS -DCMAKE_OSX_SYSROOT=iphoneos \
  -DCMAKE_OSX_ARCHITECTURES=arm64 -DCMAKE_OSX_DEPLOYMENT_TARGET=$IOS -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_SHARED_LIBS=OFF -DGGML_METAL=ON -DGGML_METAL_EMBED_LIBRARY=ON -DGGML_BLAS=OFF \
  -DGGML_OPENMP=OFF -DGGML_NATIVE=OFF -DGGML_CCACHE=OFF \
  -DCMAKE_C_FLAGS=$klasse -DCMAKE_OBJC_FLAGS=$klasse \
  -DLLAMA_BUILD_COMMON=OFF -DLLAMA_BUILD_TESTS=OFF -DLLAMA_BUILD_EXAMPLES=OFF -DLLAMA_BUILD_TOOLS=OFF \
  -DLLAMA_BUILD_SERVER=OFF -DLLAMA_BUILD_APP=OFF >/dev/null
cmake --build "$tmp/bau" --config Release -j "$(sysctl -n hw.ncpu)" >"$tmp/bau.log" 2>&1 \
  || { grep -E "error" "$tmp/bau.log" | head -30; exit 1; }

sdk=$(xcrun --sdk iphoneos --show-sdk-path)
xcrun --sdk iphoneos clang++ -c "$hier/dory.cpp" -o "$tmp/dory.o" -std=c++17 -O2 \
  -target arm64-apple-ios$IOS -isysroot "$sdk" -I "$tmp/llama/include" -I "$tmp/llama/ggml/include"

# Alles zu einem Objekt binden, in dem nur noch die Namen aus dory.h von außen sichtbar sind.
laden=""
for a in $(find "$tmp/bau" -name '*.a'); do laden="$laden -force_load $a"; done
printf '_dory_*\n' > "$tmp/sichtbar.txt"
xcrun --sdk iphoneos ld -r -d -arch arm64 -platform_version ios $IOS $IOS -exported_symbols_list "$tmp/sichtbar.txt" \
  -o "$tmp/dory_alles.o" "$tmp/dory.o" $laden
# Ein Feld ohne Anfangswert lässt ld stehen, nmedit versteckt auch das.
xcrun --sdk iphoneos nm -gU "$tmp/dory_alles.o" | awk 'NF == 3 && $3 ~ /^_dory_/ { print $3 }' >"$tmp/behalten.txt"
xcrun --sdk iphoneos nmedit -s "$tmp/behalten.txt" "$tmp/dory_alles.o"

mkdir -p "$ziel"
xcrun --sdk iphoneos libtool -static -o "$ziel/libdory.a" "$tmp/dory_alles.o"
cp "$hier/dory.h" "$hier/module.modulemap" "$ziel/"
# Kein Name des zweiten llama.cpp darf nach außen dringen.
fremd=$(xcrun --sdk iphoneos nm -gU "$ziel/libdory.a" | awk 'NF == 3 && $3 !~ /^_dory_/ { print $2 " " $3 }' | head -20)
[ -z "$fremd" ] || { echo "von außen sichtbar: $fremd" >&2; rm -rf "$ziel"; exit 1; }
ls -l "$ziel"
rm -rf "$tmp"
