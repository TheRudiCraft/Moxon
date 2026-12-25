"""Prüft Modelldatei und Anweisung auf einem Linux-Runner (nur CPU).

Misst kein iPhone-Tempo. Es geht darum, ob die Datei mit dieser Laufzeit läuft
und ob die Anweisung aus App/Texte/Anweisung.txt wirkt.
"""

import datetime
import re
import sys
import time

import litert_lm as lm

pfad = sys.argv[1]
app_name = re.search(r"^APP_NAME = (.+)$", open("Config/App.xcconfig", encoding="utf-8").read(), re.M)[1]
anweisung = open("App/Texte/Anweisung.txt", encoding="utf-8").read()
anweisung = anweisung.replace("{APP_NAME}", app_name).replace(
    "{DATUM}", datetime.date.today().strftime("%d.%m.%Y"))
system = {"role": "system", "content": [{"type": "text", "text": anweisung}]}
sampler = lm.SamplerConfig(top_k=64, top_p=0.95, temperature=1.0, seed=7)


def frage(gespraech, f, **kw):
    start = time.time()
    erstes = None
    stuecke, antwort, ende = 0, "", None
    vorher = gespraech.token_count
    for m in gespraech.send_message_stream(f, **kw):
        t = str(m.contents)
        if t:
            erstes = erstes or time.time() - start
            stuecke += 1
            antwort += t
        ende = getattr(m, "finish_reason", None) or ende
    print(f"\n> {f}\n{antwort}\n  [Stücke {stuecke}, Token im Gespräch {vorher} -> "
          f"{gespraech.token_count}, erstes Wort {erstes or 0:.1f} s, "
          f"gesamt {time.time() - start:.1f} s, Ende {ende}]", flush=True)
    return antwort


t = time.time()
with lm.Engine(pfad, backend=lm.Backend.CPU(), max_num_tokens=2048) as motor:
    print(f"Geladen in {time.time() - t:.1f} s", flush=True)

    with motor.create_conversation(sampler_config=sampler) as g:
        frage(g, "Hi", max_output_tokens=1)

    with motor.create_conversation(messages=[system], sampler_config=sampler) as g:
        frage(g, "Hey, wer bist du?")
        frage(g, "Was ist die Hauptstadt von Australien?")
        frage(g, "Und wie viele Leute wohnen da ungefähr?")
        frage(g, "Kannst du mir das umrechnen?")
        frage(g, "Welches Modell steckt in dir?")

    # So setzt die App ein Gespräch nach "Stopp" fort.
    verlauf = [
        system,
        {"role": "user", "content": [{"type": "text", "text": "Mein Hund heißt Balu. Erzähl mir was über Hunde."}]},
        {"role": "assistant", "content": [{"type": "text", "text": "Hunde sind treue Begleiter und"}]},
    ]
    with motor.create_conversation(messages=verlauf, sampler_config=sampler) as g:
        frage(g, "Stopp, andere Frage: Wie heißt mein Hund?")

    with motor.create_conversation(messages=[system], sampler_config=sampler) as g:
        frage(g, "What is the tallest mountain on earth?")
        frage(g, "Und wie hoch ist der in Metern?")
        frage(g, "Mach mir nen Plan für morgen")
        frage(g, "Was ist 3 hoch 4 und wie schreibt man das?")
