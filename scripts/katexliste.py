#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 TheRudiCraft
# SPDX-License-Identifier: GPL-3.0-only
# Additional terms: LICENSE-ADDITIONAL-TERMS.md

"""Macht aus der offiziellen KaTeX-Liste (katex.org/docs/support_table) die Datei für die Testseite.

Aufruf: scripts/katexliste.py support_table.md > App/Texte/KaTeX-Liste.json
Die Vorlage liegt hier: https://raw.githubusercontent.com/KaTeX/KaTeX/main/docs/support_table.md
"""
import html, json, re, sys

# In der Vorlage gibt es dafür nur ein nachgebautes Bild, hier kommt die echte Schreibweise hin.
ECHT = {r"\ce": r"\ce{C6H5-CHO}", r"\pu": r"\pu{123 kJ//mol}"}

liste = []
for zeile in open(sys.argv[1], encoding="utf-8"):
    if not zeile.startswith("|"):
        continue
    spalten = [s.strip() for s in re.split(r"(?<!\\)\|", zeile.strip()[1:])]
    if len(spalten) < 2 or len(spalten[1]) < 3 or spalten[1][0] != "$" or spalten[1][-1] != "$":
        continue
    formel = html.unescape(spalten[1]).replace(r"\VERT", "|")
    gross = formel.startswith("$$")
    formel = formel.strip("$") if gross else formel[1:-1]
    name = re.sub(r"\\([!-/:-@\[-`{-~])", r"\1", html.unescape(re.sub(r"<[^>]+>", "", spalten[0])))
    liste.append({"name": name, "formel": ECHT.get(name, formel), "gross": gross})
print("[\n" + ",\n".join(json.dumps(e, ensure_ascii=False) for e in liste) + "\n]")
