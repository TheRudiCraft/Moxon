# SPDX-FileCopyrightText: 2026 TheRudiCraft
# SPDX-License-Identifier: GPL-3.0-or-later
# SPDX-FileComment: Vorübergehend. Prüft die Zerlegung in Token und stellt deutsche Fragen.
import json, subprocess, sys, time, urllib.request
from tokenizers import Tokenizer

llama, gguf_datei, ordner = sys.argv[1:4]
eigen = Tokenizer.from_file(ordner + "/tokenizer.json")
for satz in ["Erklär mir, warum der Himmel blau ist.", "Ich habe 3,50 € für's Essen – reicht's?\n\nGrüße, Jörg", "I've been there, they'll see."]:
    aus = subprocess.run([llama + "/bau/bin/llama-tokenize", "-m", gguf_datei, "--ids", "--no-bos", "-p", satz], capture_output=True, text=True).stdout
    dort = json.loads(aus.strip().splitlines()[-1])
    hier = eigen.encode(satz, add_special_tokens=False).ids
    print("Zerlegung gleich" if dort == hier else f"ZERLEGUNG ANDERS\n  llama.cpp {dort}\n  Vorlage   {hier}", "|", satz[:40].replace("\n", " "))

fragen = [
    "Erklär mir, warum der Himmel blau ist.",
    "Ich habe Eier, Tomaten und Reis. Was kann ich heute Abend kochen?",
    "Hilf mir, meinem Chef zu schreiben, dass ich morgen später komme.",
    "Was ist der Unterschied zwischen Bakterien und Viren?",
    "Gib mir drei Ideen für ein Geschenk für meinen Opa, der gern angelt.",
    "Ich kann seit Tagen schlecht einschlafen. Was hilft?",
    "Wie war dein Tag?",
    "Schreib mir eine kurze Verkaufsanzeige für mein altes Fahrrad.",
    "Zwei Städte liegen 420 km auseinander. Um 8:00 Uhr fährt in A ein Zug los, mit 90 km/h Richtung B. Um 8:30 Uhr fährt in B ein Zug los, mit 120 km/h Richtung A. Um wie viel Uhr treffen sie sich und wie weit von A entfernt?",
    "Was bedeutet das Sprichwort: Morgenstund hat Gold im Mund?",
]
kurz = "Du bist Moxon, ein Chat-Assistent. Du sprichst Deutsch, natürlich und fehlerfrei, und sprichst die Person mit du an."
for nummer, (system, frage) in enumerate([(None, f) for f in fragen] + [(kurz, fragen[1]), (kurz, fragen[6])], 1):
    nachrichten = ([{"role": "system", "content": system}] if system else []) + [{"role": "user", "content": frage}]
    daten = json.dumps({"messages": nachrichten, "temperature": 0.1, "top_p": 0.95, "presence_penalty": 0.1, "max_tokens": 1500}).encode()
    anfrage = urllib.request.Request("http://127.0.0.1:8080/v1/chat/completions", daten, {"Content-Type": "application/json"})
    antwort = json.load(urllib.request.urlopen(anfrage, timeout=1200))
    wahl = antwort["choices"][0]
    gedacht = wahl["message"].get("reasoning_content") or ""
    print("=== FRAGE %d%s | %s | %.1f Token/s, Gedanken %d Zeichen, Ende %s" % (
        nummer, " mit Anweisung" if system else "", frage[:60], antwort.get("timings", {}).get("predicted_per_second", 0), len(gedacht), wahl["finish_reason"]))
    if gedacht and nummer <= 3:
        print("[Gedanken]", gedacht[:700])
    print((wahl["message"].get("content") or "")[:1200])
    print("=== ENDE", flush=True)
