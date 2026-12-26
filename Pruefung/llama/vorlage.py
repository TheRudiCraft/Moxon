# SPDX-FileCopyrightText: 2026 TheRudiCraft
# SPDX-License-Identifier: GPL-3.0-only
# Additional terms: LICENSE-ADDITIONAL-TERMS.md

"""Vergleicht den nachgebauten Gesprächsaufbau mit der echten Vorlage aus der GGUF-Datei.

Aufruf: vorlage.py MODELL.gguf faelle.json
"""

import json
import sys

import jinja2
from gguf import GGUFReader

modell, faelle = sys.argv[1], sys.argv[2]
feld = GGUFReader(modell).get_field("tokenizer.chat_template")
vorlage = str(bytes(feld.parts[feld.data[0]]), "utf-8")
print(vorlage)
umgebung = jinja2.Environment(trim_blocks=False, lstrip_blocks=False)
umgebung.filters["tojson"] = lambda w: json.dumps(w, ensure_ascii=False)
fertig = umgebung.from_string(vorlage)

fehler = 0
for nummer, fall in enumerate(json.load(open(faelle))):
    soll = fertig.render(
        messages=fall["nachrichten"], tools=fall["werkzeuge"] or None, bos_token="<bos>",
        add_generation_prompt=True, enable_thinking=fall["denken"])
    if soll == fall["text"]:
        print(f"Fall {nummer}: gleich")
    else:
        fehler += 1
        print(f"Fall {nummer}: VERSCHIEDEN\n--- Vorlage:\n{soll!r}\n--- App:\n{fall['text']!r}")
sys.exit(1 if fehler else 0)
