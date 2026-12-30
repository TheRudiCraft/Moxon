#!/bin/bash
# SPDX-FileCopyrightText: 2026 TheRudiCraft
# SPDX-License-Identifier: GPL-3.0-only
# Additional terms: LICENSE-ADDITIONAL-TERMS.md
#
# Vergleicht FLUX.2 klein 4B und LLaDA-Image Turbo: gleiche Bildwünsche, Zeit und Speicher.
# Aufruf: bash bildtest.sh        (beide)
#         bash bildtest.sh FLUX   (oder LLADA)
# Braucht daneben das Programm sd-cli. Alles landet im Ordner Moxon-Bildtest im Benutzerordner.

set -u
HIER="$(cd "$(dirname "$0")" && pwd)"
SD="${SD:-$HIER/sd-cli}"
ORDNER="${ORDNER:-$HOME/Moxon-Bildtest}"
GROESSE="${GROESSE:-512}"
KURZ="${KURZ:-}"
WELCHE="${1:-FLUX LLADA}"
mkdir -p "$ORDNER/dateien" "$ORDNER/bilder"
ERGEBNIS="$ORDNER/ergebnis.txt"

[ "$(uname)" = Darwin ] && xattr -d com.apple.quarantine "$SD" 2>/dev/null
chmod +x "$SD" || exit 1

# BILDTEIL=q8 nimmt für LLaDA die normale 8-Bit-Datei statt der gepackten.
BILDTEIL="${BILDTEIL:-nvfp4}"

liste() {
  [ "$1" = LLADA ] && [ "$BILDTEIL" = q8 ] && { roh LLADA | sed "s|^llada.gguf .*|llada-q8.gguf 6951851424 101d85567805858b12583a1b9647568c163aa843140cee68c31c2d4d893a434f https://huggingface.co/fszontagh/LLaDA-Image-Turbo-GGUF/resolve/73e2e2adecb76bcf1f89fc37a636912c551349a9/llada-image-turbo-q8_0.gguf|"; return; }
  roh "$1"
}

roh() {
  case "$1" in
    FLUX) cat <<'LISTE'
flux.gguf 2604311104 0b25d143c8469b342bc5af3bce92b783bf6b0636d285f7b2f75e38af63af9a15 https://huggingface.co/unsloth/FLUX.2-klein-4B-GGUF/resolve/a09d5bb51ac4000ccd9643d10e9db3ed14200508/flux-2-klein-4b-Q4_K_M.gguf
flux-text.gguf 2497281312 f6f851777709861056efcdad3af01da38b31223a3ba26e61a4f8bf3a2195813a https://huggingface.co/unsloth/Qwen3-4B-GGUF/resolve/22c9fc8a8c7700b76a1789366280a6a5a1ad1120/Qwen3-4B-Q4_K_M.gguf
flux-vae.safetensors 168120878 ca70d2202afe6415bdbcb8793ba8cd99fd159cfe6192381504d6c4d3036e0f04 https://huggingface.co/black-forest-labs/FLUX.2-klein-4B/resolve/e7b7dc27f91deacad38e78976d1f2b499d76a294/vae/diffusion_pytorch_model.safetensors
LISTE
    ;;
    LLADA) cat <<'LISTE'
llada.gguf 3680664032 829ed0d3cef261941baa13fd70122e6dd6f37569af0cf7aac4b96558113a5c4b https://huggingface.co/gguf-org/llada-image-gguf/resolve/5c403876b4fc1f654198c44aa174d7d278a31183/LLaDA-image-turbo-nvfp4.gguf
llada-text.gguf 9692566528 3efd1f42856ab18f2e2d4a0ac277943801336e5641b21905c2131a04e96b8a40 https://huggingface.co/fszontagh/LLaDA-Image-Turbo-GGUF/resolve/73e2e2adecb76bcf1f89fc37a636912c551349a9/llada-image-turbo-text_encoder-q4_K.gguf
llada-conn.safetensors 754208344 c367d9409e34ac7fbd6224055cb39821823f6d3e449962137127a2f0c4a46660 https://huggingface.co/fszontagh/LLaDA-Image-Turbo-GGUF/resolve/73e2e2adecb76bcf1f89fc37a636912c551349a9/llada-image-turbo-connectors.safetensors
llada-conn-edit.safetensors 3348225976 e0e88841b1a9eb7b11f813f3f139507438b541a585fc6aa4a7bf842e732304ca https://huggingface.co/fszontagh/LLaDA-Image-Turbo-GGUF/resolve/73e2e2adecb76bcf1f89fc37a636912c551349a9/llada-image-turbo-connectors-edit.safetensors
llada-vae.safetensors 168120872 19874383f29bd4a716be716520647261e38aeaa50dcc29559e5f8d8186cf8f43 https://huggingface.co/inclusionAI/LLaDA-Image-Turbo/resolve/f4afc52d925bbac4e22a1c947111fc1f127e37e5/vae/diffusion_pytorch_model.safetensors
llada-tokenizer.json 15297062 2197aeddaf09785316673451ca6fb86dcfcfdb108972a3145d106b8fa4c927e6 https://huggingface.co/inclusionAI/LLaDA-Image-Turbo/resolve/f4afc52d925bbac4e22a1c947111fc1f127e37e5/tokenizer/tokenizer.json
LISTE
    ;;
    *) echo "Unbekannt: $1 (FLUX oder LLADA)" >&2; exit 1 ;;
  esac
}

pruefsumme() {
  if command -v sha256sum >/dev/null; then sha256sum "$1" | cut -d' ' -f1; else shasum -a 256 "$1" | cut -d' ' -f1; fi
}

holen() {
  liste "$1" | while read -r name bytes sha url; do
    ziel="$ORDNER/dateien/$name"
    [ -f "$ziel" ] && continue
    echo "Lade $name ($((bytes / 1000000)) MB)"
    curl -L --fail --retry 5 -C - --progress-bar -o "$ziel.teil" "$url" || { echo "Download abgebrochen. Einfach noch einmal starten."; exit 1; }
    if [ "$sha" != "-" ] && [ "$(pruefsumme "$ziel.teil")" != "$sha" ]; then
      rm -f "$ziel.teil"; echo "Datei $name ist beschädigt. Noch einmal starten."; exit 1
    fi
    mv "$ziel.teil" "$ziel"
  done || exit 1
}

fehlt() {
  liste "$1" | { summe=0; while read -r name bytes sha url; do
    [ -f "$ORDNER/dateien/$name" ] || summe=$((summe + bytes / 1000000))
  done; echo "$summe"; }
}

# lauf MODELL NAME WUNSCH [VORLAGE]
lauf() {
  modell=$1; name=$2; wunsch=$3; vorlage=${4:-}
  D="$ORDNER/dateien"
  bild="$ORDNER/bilder/$modell-$name.png"
  args=(--cfg-scale 1.0 --steps 4 --seed 42 -W "$GROESSE" -H "$GROESSE" --params-backend disk --mmap --vae-tiling -v)
  if [ "$modell" = FLUX ]; then
    args+=(--diffusion-model "$D/flux.gguf" --llm "$D/flux-text.gguf" --vae "$D/flux-vae.safetensors")
  else
    conn=llada-conn.safetensors; [ -n "$vorlage" ] && conn=llada-conn-edit.safetensors
    datei=llada.gguf; [ "$BILDTEIL" = q8 ] && datei=llada-q8.gguf
    args+=(--diffusion-model "$D/$datei" --llm "$D/llada-text.gguf" --vae "$D/llada-vae.safetensors"
      --tokenizer "$D/llada-tokenizer.json" --embeddings-connectors "$D/$conn" --max-vram "${MAXVRAM:-4}")
  fi
  [ -n "$vorlage" ] && args+=(-r "$vorlage")
  rm -f "$bild"
  echo "--- $modell: $name"
  log="$ORDNER/bilder/$modell-$name.log"
  if [ "$(uname)" = Darwin ]; then zeit=(/usr/bin/time -l); else zeit=(/usr/bin/time -v); fi
  start=$(date +%s)
  "${zeit[@]}" "$SD" "${args[@]}" -p "$wunsch" -o "$bild" >"$log" 2>&1
  code=$?
  sekunden=$(($(date +%s) - start))
  if [ "$(uname)" = Darwin ]; then
    ram=$(awk '/peak memory footprint/ {printf "%.1f", $1/1073741824}' "$log")
    rss=$(awk '/maximum resident set size/ {printf "%.1f", $1/1073741824}' "$log")
  else
    ram="?"
    rss=$(awk -F': ' '/Maximum resident set size/ {printf "%.1f", $2/1048576}' "$log")
  fi
  stand=ok; { [ $code -eq 0 ] && [ -s "$bild" ]; } || { stand="FEHLER $code"; grep -vE "^[[:space:]]" "$log" | grep -vE "Command terminated" | tail -40; }
  echo "$modell $name: $stand, $sekunden s, Speicher $ram GB (mit eingeblendeten Dateien $rss GB)" | tee -a "$ERGEBNIS"
}

echo "Test vom $(date), ${GROESSE} Pixel" >>"$ERGEBNIS"
[ "$(uname)" = Darwin ] && echo "$(sysctl -n machdep.cpu.brand_string), $(($(sysctl -n hw.memsize) / 1073741824)) GB" >>"$ERGEBNIS"

for m in $WELCHE; do
  liste "$m" >/dev/null
  brauche=$(fehlt "$m")
  frei=$(($(df -Pk "$ORDNER" | awk 'NR==2 {print $4}') / 1000))
  if [ "$brauche" -gt 0 ] && [ $((brauche + 3000)) -gt "$frei" ]; then
    echo "$m: zu wenig Platz. Es fehlen $((brauche / 1000)) GB, frei sind $((frei / 1000)) GB." | tee -a "$ERGEBNIS"
    continue
  fi
  holen "$m"
  lauf "$m" 1-hund "A golden retriever puppy sitting on a wet cobblestone street in the evening, warm light from shop windows, photo"
  [ -n "$KURZ" ] && continue
  lauf "$m" 2-schild "A cosy German bakery storefront with a wooden sign that says 'Bäckerei Sonnenschein', morning light, photo"
  lauf "$m" 3-zeichnung "A friendly robot watering sunflowers on a balcony, children's book illustration"
  # Beide bearbeiten dasselbe Ausgangsbild, das erste von FLUX, sonst das eigene.
  vorlage="$ORDNER/bilder/FLUX-1-hund.png"; [ -s "$vorlage" ] || vorlage="$ORDNER/bilder/$m-1-hund.png"
  lauf "$m" 4-bearbeitet "Put a red knitted scarf on the dog, keep everything else the same" "$vorlage"
done

echo
cat "$ERGEBNIS"
[ "$(uname)" = Darwin ] && [ -z "$KURZ" ] && open "$ORDNER"
! grep -q FEHLER "$ERGEBNIS"
