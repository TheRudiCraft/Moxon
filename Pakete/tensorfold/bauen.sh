#!/bin/sh
# Übersetzt die TensorFold-Engine (Apache License 2.0) für das iPhone, eine feste Fassung.
# Nur auf macOS. Ergebnis: Pakete/tensorfold/bin/libtfqwen4.a und tfqwen4.h.
# Gebraucht wird sie nur für die Versuchsmodelle auf der Testseite.
set -eu
FASSUNG=015447abb6b42da6673aaf75f6d85aed617039b6
# Zig 0.17.0 als Paket von PyPI, mit Prüfsumme.
ZIGRAD=https://files.pythonhosted.org
ZIGSHA=87274af689c4128051b26c80f6f676757e0a81c2fdc137fd8b5679e928e4bc4f
hier=$(cd "$(dirname "$0")" && pwd)
ziel="$hier/bin"
[ -f "$ziel/libtfqwen4.a" ] && { echo "schon gebaut"; exit 0; }
tmp=$(mktemp -d)

url=$(curl -sfL https://pypi.org/pypi/ziglang/0.17.0/json \
  | python3 -I -c 'import json,sys; print(next(f["url"] for f in json.load(sys.stdin)["urls"] if f["digests"]["sha256"]==sys.argv[1]))' "$ZIGSHA")
case "$url" in "$ZIGRAD"/*) ;; *) echo "unerwartete Adresse: $url" >&2; exit 1 ;; esac
curl -sfL -o "$tmp/zig.whl" "$url"
echo "$ZIGSHA  $tmp/zig.whl" | shasum -a 256 -c -
mkdir "$tmp/zig" && unzip -q "$tmp/zig.whl" -d "$tmp/zig"
ZIG="$tmp/zig/ziglang/zig"
chmod +x "$ZIG"

git init -q "$tmp/tf"
git -C "$tmp/tf" fetch -q --depth 1 https://github.com/ThinkOffApp/TensorFold "$FASSUNG"
git -C "$tmp/tf" checkout -q FETCH_HEAD
cd "$tmp/tf"
lib=$("$ZIG" env | sed -n 's/.*\.lib_dir = "\(.*\)".*/\1/p')
sh tools/ios/zig_lib_ios.sh "$lib" "$tmp/zig-lib-ios"
"$ZIG" build qwen4-app-lib -Dios-zig-lib="$tmp/zig-lib-ios"

mkdir -p "$ziel"
cp zig-out/ios/libtfqwen4.a tools/ios/tfqwen4.h "$ziel/"
printf 'module CTensorFold {\n  header "tfqwen4.h"\n  export *\n}\n' > "$ziel/module.modulemap"
ls -l "$ziel"
rm -rf "$tmp"
