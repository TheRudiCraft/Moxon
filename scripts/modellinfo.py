# SPDX-FileCopyrightText: 2026 TheRudiCraft
# SPDX-License-Identifier: GPL-3.0-only
# Additional terms: LICENSE-ADDITIONAL-TERMS.md

"""Zeigt zu Modellen auf Hugging Face alles, was für App/Kern/Modelle.swift gebraucht wird.

Aufruf: modellinfo.py ABLAGE [ABLAGE ...]. Lädt keine ganzen Gewichte.
"""

import collections
import hashlib
import json
import struct
import sys
import urllib.error
import urllib.request

HF = "https://huggingface.co"


def holen(url, bereich=None):
    anfrage = urllib.request.Request(url, headers={"Range": f"bytes={bereich}"} if bereich else {})
    with urllib.request.urlopen(anfrage, timeout=60) as antwort:
        return antwort.status, antwort.read()


def gewichte(url):
    """Liest nur den Kopf der safetensors-Datei und zählt Bytes je Baustein."""
    laenge = struct.unpack("<Q", holen(url, "0-7")[1])[0]
    kopf = json.loads(holen(url, f"8-{7 + laenge}")[1])
    summe = collections.Counter()
    for name, tensor in kopf.items():
        if name == "__metadata__":
            continue
        teile = name.split(".")
        gruppe = ".".join(teile[:2]) if "embed" not in name else ".".join(teile[:4])
        von, bis = tensor["data_offsets"]
        summe[(gruppe, tensor["dtype"])] += bis - von
    print(f"  Kopf {laenge + 8} Bytes")
    for (gruppe, art), bytes_ in summe.most_common(20):
        print(f"  {bytes_ / 1e6:9.1f} MB  {art:4} {gruppe}")


for ablage in sys.argv[1:]:
    print(f"\n== {ablage}")
    try:
        info = json.loads(holen(f"{HF}/api/models/{ablage}")[1])
    except urllib.error.HTTPError as fehler:
        print("  nicht erreichbar:", fehler.code)
        continue
    print("  Commit", info["sha"], "geändert", info["lastModified"], "gesperrt", info["gated"],
          "Lizenz", info.get("cardData", {}).get("license"), "Basis", info.get("cardData", {}).get("base_model"))
    adresse = f"{HF}/{ablage}/resolve/{info['sha']}/"
    dateien = json.loads(holen(f"{HF}/api/models/{ablage}/tree/{info['sha']}?recursive=true")[1])
    for datei in dateien:
        if datei["type"] == "file":
            summe = datei.get("lfs", {}).get("oid")
            if not summe:
                # Kleine Dateien haben auf Hugging Face keine SHA-256, also selbst rechnen.
                status, inhalt = holen(adresse + datei["path"], f"0-{datei['size'] - 1}")
                summe = hashlib.sha256(inhalt).hexdigest()
                if len(inhalt) != datei["size"]:
                    summe = f"falsche Länge {len(inhalt)}"
                summe += f" ({status})"
            print(f"  {datei['size']:>11}  {summe:70}  {datei['path']}")
    for datei in dateien:
        if datei["path"].endswith(".safetensors"):
            print("  Teilstück aus der Mitte:", holen(adresse + datei["path"], "1000-1015")[0])
            gewichte(adresse + datei["path"])
    for name in ("config.json", "generation_config.json", "processor_config.json", "chat_template.jinja"):
        try:
            text = holen(adresse + name)[1].decode()
        except urllib.error.HTTPError:
            continue
        print(f"  -- {name}\n{text}")
