# SPDX-FileCopyrightText: 2026 TheRudiCraft
# SPDX-License-Identifier: GPL-3.0-only
# Additional terms: LICENSE-ADDITIONAL-TERMS.md

"""Vorübergehend, nur zum Vergleichen (Leon, 29.12.2026): Holt die von Anthropic veröffentlichte
Anweisung für Claude Haiku und hängt unsere Werkzeugregeln daran. Der fremde Text liegt nie im Repo
und nie in der App, die Datei entsteht nur auf dem Prüfrechner und wird nicht ausgegeben.

Aufruf: claude_anweisung.py ZIEL
"""

import re
import sys
import urllib.request

ADRESSE = "https://platform.claude.com/docs/en/release-notes/system-prompts/claude-haiku-5-5.md"

anfrage = urllib.request.Request(ADRESSE, headers={"User-Agent": "prompt-comparison"})
seite = urllib.request.urlopen(anfrage, timeout=60).read().decode("utf-8")
# Die Seite führt die neueste Fassung zuerst.
claude = re.split(r"(?m)^## .*$", seite)[1]
# Angaben über Anthropics Produkte und Wissensstand haben mit unserer KI nichts zu tun.
for abschnitt in ("product_information", "anthropic_reminders", "knowledge_cutoff"):
    claude = re.sub(rf"(?s)<{abschnitt}>.*?</{abschnitt}>\s*", "", claude)
claude = claude.replace("Claude", "{APP_NAME}").replace("Anthropic", "TheRudiCraft").strip()
assert len(claude.split()) > 1000, "Die Seite sieht anders aus als erwartet."

unsere = open("App/Texte/Anweisung.txt", encoding="utf-8").read()
absaetze = unsere.split("\n\n")
kopf, sprache = absaetze[0], absaetze[1]
assert sprache.startswith("Du sprichst Deutsch.")
werkzeuge = unsere[unsere.index("{MIT_WERKZEUGEN}") :]

with open(sys.argv[1], "w", encoding="utf-8") as ziel:
    ziel.write("\n\n".join([kopf, claude, sprache, werkzeuge]))
print(f"Anweisung gebaut: {len(claude.split())} Wörter von Claude")
