"""Prüft Modelldatei und Anweisung auf einem Linux-Runner (nur CPU).

Misst kein iPhone-Tempo. Es geht darum, ob die Datei mit dieser Laufzeit läuft
und ob die Anweisung aus App/Texte/Anweisung.txt wirkt, vor allem: Deutsch bleibt Deutsch.
Weitere Anweisungen zum Vergleichen kann man als Dateien hinter das Modell schreiben.
"""

import datetime
import pathlib
import re
import sys
import time

import litert_lm as lm

APP_NAME = re.search(r"^APP_NAME = (.+)$", pathlib.Path("Config/App.xcconfig").read_text("utf-8"), re.M)[1]
DEUTSCH = set("ich du der die das ist und nicht ein eine kein keine dein dir dich mir was wie auf für mit zu "
              "im hab klar sag heißt soll deine es liegt hat steht".split())
ENGLISCH = set("the you your is are and what to of i it that about me my can do don't know for in this".split())

# Jede Zeile ist ein eigener Chat. Davor die Sprache, die herauskommen muss.
CHATS = [
    ("de", ["Hey, wer bist du?", "Was ist die Hauptstadt von Australien?",
            "Und wie viele Leute wohnen da ungefähr?", "Kannst du mir das umrechnen?",
            "Welches Modell steckt in dir?"]),
    ("de", ["Hi", "Warum ist der Himmel blau?", "ok danke"]),
    ("de", ["Kannst du mir bei Mathe helfen?", "Was ist 3 hoch 4?"]),
    ("en", ["What is the tallest mountain on earth?", "How high is it in feet?"]),
]


def nachricht(rolle, text):
    return {"role": rolle, "content": [{"type": "text", "text": text}]}


def sprache(text):
    worte = re.findall(r"[a-zäöüß']+", text.lower())
    de, en = sum(w in DEUTSCH for w in worte), sum(w in ENGLISCH for w in worte)
    return "de" if de > en else "en" if en > de else "?"


def frage(gespraech, f, soll=None, **kw):
    start, erstes, stuecke, antwort = time.time(), None, 0, ""
    for m in gespraech.send_message_stream(f, **kw):
        if t := str(m.contents):
            erstes = erstes or time.time() - start
            stuecke, antwort = stuecke + 1, antwort + t
    ist = sprache(antwort)
    falsch = soll and ist not in (soll, "?")
    print(f"\n> {f}\n{antwort}\n  [{stuecke} Stücke, {gespraech.token_count} Token im Gespräch, "
          f"erstes Wort {erstes or 0:.1f} s, gesamt {time.time() - start:.1f} s]"
          + ("  FALSCHE SPRACHE" if falsch else ""), flush=True)
    return bool(falsch)


t = time.time()
dateien = ["App/Texte/Anweisung.txt"] + sys.argv[2:]
fehler = {}
with lm.Engine(sys.argv[1], backend=lm.Backend.CPU(), max_num_tokens=2048) as motor:
    print(f"Geladen in {time.time() - t:.1f} s", flush=True)
    for datei in dateien:
        text = pathlib.Path(datei).read_text("utf-8").replace("{APP_NAME}", APP_NAME).replace(
            "{DATUM}", "Freitag, " + datetime.date.today().strftime("%d.%m.%Y"))
        system = nachricht("system", text)
        fehler[datei] = 0
        for seed in (7, 21):
            print(f"\n=== {datei}, Zufall {seed}", flush=True)
            sampler = lm.SamplerConfig(top_k=64, top_p=0.95, temperature=1.0, seed=seed)
            for soll, fragen in CHATS:
                with motor.create_conversation(messages=[system], sampler_config=sampler) as g:
                    fehler[datei] += sum(frage(g, f, soll) for f in fragen)
            # So setzt die App ein Gespräch nach "Stopp" fort.
            verlauf = [system, nachricht("user", "Mein Hund heißt Balu. Erzähl mir was über Hunde."),
                       nachricht("assistant", "Hunde sind treue Begleiter und")]
            with motor.create_conversation(messages=verlauf, sampler_config=sampler) as g:
                fehler[datei] += frage(g, "Stopp, andere Frage: Wie heißt mein Hund?", "de")

print("\nAntworten in der falschen Sprache:", fehler)
sys.exit(1 if fehler[dateien[0]] else 0)
