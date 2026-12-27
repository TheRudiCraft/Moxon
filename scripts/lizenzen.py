# SPDX-FileCopyrightText: 2026 TheRudiCraft
# SPDX-License-Identifier: GPL-3.0-only
# Additional terms: LICENSE-ADDITIONAL-TERMS.md

"""Sammelt die Lizenztexte der eingebauten Bibliotheken für die Lizenzseite.

Aufruf: lizenzen.py ORDNER_MIT_PAKETEN ORDNER_VON_MLX_SWIFT, zum Beispiel nach Pruefung/bauen.sh:
lizenzen.py Pruefung/.build/checkouts Pruefung/Packages/mlx-swift. Neu laufen lassen, wenn sich
Pakete in project.yml ändern.
"""

import pathlib
import sys

pakete, mlx = map(pathlib.Path, sys.argv[1:3])
ziel = pathlib.Path(__file__).parent.parent / "App/Texte/Fremdlizenzen.txt"
cmlx = mlx / "Source/Cmlx"
# Diese beiden braucht nur der Bau, sie stecken nicht in der App.
nur_bau = {"swift-argument-parser", "swift-syntax", "mlx-swift"}

quellen = {
    "MLX Swift": [mlx / "LICENSE"],
    "MLX": [cmlx / "mlx/LICENSE"],
    "MLX C": [cmlx / "mlx-c/LICENSE"],
    "fmt": [cmlx / "fmt/LICENSE"],
    "JSON for Modern C++": [cmlx / "json/LICENSE.MIT"],
    "metal-cpp": [cmlx / "metal-cpp/LICENSE.txt"],
}
for paket in sorted(pakete.iterdir()):
    if paket.name not in nur_bau:
        texte = sorted(p for p in paket.iterdir() if p.name.upper().startswith(("LICENSE", "NOTICE", "COPYING")))
        assert texte, f"keine Lizenz in {paket}"
        quellen[paket.name] = texte
# Bringt eigene Hinweise auf KaTeX, RaTeX, mhchem und die Schriften mit.
quellen["SwaTex"] += [
    pakete / "SwaTex/THIRD_PARTY_NOTICES.md", pakete / "SwaTex/Sources/SwaTexRender/Resources/Fonts/OFL.txt"]
quellen["swift-cmark"] = [pakete / "swift-cmark/COPYING"]
# Liegen als Datei in App/Fremdes, nicht als Paket.
quellen["highlight.js"] = [pathlib.Path(__file__).parent / "lizenzen/highlight.js.txt"]
quellen["llama.cpp, ggml"] = [pathlib.Path(__file__).parent / "lizenzen/llama.cpp.txt"]
# Fremde Teile, die in MLX und llama.cpp stecken und eigene Hinweise verlangen.
quellen["Teile von MLX"] = [pathlib.Path(__file__).parent / "lizenzen/mlx-teile.txt"]
quellen["Teile von llama.cpp"] = [pathlib.Path(__file__).parent / "lizenzen/llama-teile.txt"]
# Nur für die Versuchsmodelle, wird mit Pakete/tensorfold/bauen.sh gebaut.
quellen["TensorFold, Zig"] = [pathlib.Path(__file__).parent / "lizenzen/tensorfold.txt"]
quellen["Readability"] = [ziel.parent / "Lizenz-Apache.txt"]
quellen["MLXVLM (Hinweise)"] = [pakete / "mlx-swift-lm/Libraries/MLXVLM/NOTICE_MLXVLM.md"]

gruppen = {}
for name, dateien in quellen.items():
    text = "\n\n".join(d.read_text().strip("\n") for d in dateien)
    gruppen.setdefault(text, []).append(name)
ziel.write_text("\n=====\n".join(f"{', '.join(namen)}\n{text}" for text, namen in gruppen.items()) + "\n")
print(ziel, len(gruppen), "Texte für", len(quellen), "Bibliotheken")
