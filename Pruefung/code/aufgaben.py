# SPDX-FileCopyrightText: 2026 TheRudiCraft
# SPDX-License-Identifier: GPL-3.0-only
# Additional terms: LICENSE-ADDITIONAL-TERMS.md
"""Stellt einem laufenden llama-server kleine Programmieraufgaben und prüft die Antworten durch Ausführen.

Nur für den vorübergehenden Vergleich der Code-Modelle. Führt Code aus, den das Modell geschrieben
hat: nur in einem Wegwerf-Container ohne Geheimnisse laufen lassen.
"""

import json
import os
import re
import subprocess
import sys
import tempfile
import time
import urllib.request

PYTHON = [
    ("roemisch", "Schreib eine Python-Funktion roman_to_int(s), die eine römische Zahl in eine ganze Zahl umwandelt.",
     "assert roman_to_int('XIV')==14\nassert roman_to_int('MCMXCIV')==1994\nassert roman_to_int('III')==3"),
    ("intervalle", "Schreib eine Python-Funktion merge(intervals), die überlappende oder sich berührende Intervalle [start, ende] zusammenfasst und sortiert zurückgibt.",
     "assert merge([[1,3],[2,6],[8,10],[15,18]])==[[1,6],[8,10],[15,18]]\nassert merge([[1,4],[4,5]])==[[1,5]]\nassert merge([])==[]\nassert merge([[5,6],[1,2]])==[[1,2],[5,6]]"),
    ("lru", "Schreib eine Python-Klasse LRUCache mit __init__(capacity), get(key) (gibt -1, wenn nicht da) und put(key, value). Beide in O(1).",
     "c=LRUCache(2)\nc.put(1,1); c.put(2,2)\nassert c.get(1)==1\nc.put(3,3)\nassert c.get(2)==-1\nc.put(4,4)\nassert c.get(1)==-1 and c.get(3)==3 and c.get(4)==4\nc.put(3,30)\nassert c.get(3)==30"),
    ("dauer", "Schreib eine Python-Funktion seconds(text), die Angaben wie '1h30m', '45s', '2d 3h' oder '10m 5s' in Sekunden umrechnet. Ungültiges wirft ValueError.",
     "assert seconds('1h30m')==5400\nassert seconds('45s')==45\nassert seconds('2d 3h')==183600\nassert seconds('10m 5s')==605\ntry:\n  seconds('abc'); raise AssertionError('kein Fehler')\nexcept ValueError: pass"),
    ("klammern", "Schreib eine Python-Funktion is_valid(s), die prüft, ob die Klammern ()[]{} korrekt geschachtelt sind. Andere Zeichen werden ignoriert.",
     "assert is_valid('a(b[c]{d})')\nassert not is_valid('(]')\nassert not is_valid('((')\nassert not is_valid(')(')\nassert is_valid('')"),
    ("fehler", "Diese Python-Funktion soll den Median liefern, ist aber falsch. Gib die korrigierte Funktion median(werte) zurück:\n\ndef median(werte):\n    n = len(werte)\n    return werte[n // 2]",
     "assert median([3,1,2])==2\nassert median([4,1,3,2])==2.5\nx=[3,1,2]; median(x); assert x==[3,1,2]"),
    ("flach", "Schreib eine Python-Funktion flatten(d), die ein verschachteltes dict zu {'a.b.c': wert} flach macht. Listen bleiben als Wert erhalten.",
     "assert flatten({'a':{'b':{'c':1}},'d':[1,2]})=={'a.b.c':1,'d':[1,2]}\nassert flatten({})=={}"),
    ("primzahlen", "Schreib eine Python-Funktion primes(n), die alle Primzahlen kleiner als n als Liste liefert, schnell auch für n = 2.000.000.",
     "assert primes(20)==[2,3,5,7,11,13,17,19]\nassert primes(2)==[]\nassert len(primes(2_000_000))==148933"),
    ("csv", "Schreib eine Python-Funktion parse_csv_line(line), die eine CSV-Zeile mit Anführungszeichen (auch doppelte \"\" darin) in eine Liste von Strings zerlegt, ohne das Modul csv.",
     "assert parse_csv_line('a,b,c')==['a','b','c']\nassert parse_csv_line('\"a,b\",c')==['a,b','c']\nassert parse_csv_line('\"er sagte \"\"hi\"\"\",x')==['er sagte \"hi\"','x']\nassert parse_csv_line('a,,b')==['a','','b']"),
]

SWIFT = [
    ("swift-anagramm", "Schreib eine Swift-Funktion func isAnagram(_ a: String, _ b: String) -> Bool, die Groß- und Kleinschreibung und Leerzeichen ignoriert.",
     'precondition(isAnagram("Listen", "Silent"))\nprecondition(!isAnagram("ab", "abb"))\nprecondition(isAnagram("a b c", "cab"))'),
    ("swift-gruppen", "Schreib eine Swift-Funktion func gruppiert(_ woerter: [String]) -> [Character: [String]], die Wörter nach ihrem ersten Buchstaben (kleingeschrieben) sortiert gruppiert. Leere Strings werden übersprungen.",
     'let g = gruppiert(["Birne", "apfel", "Banane", ""])\nprecondition(g["b"] == ["Banane", "Birne"])\nprecondition(g["a"] == ["apfel"])\nprecondition(g.count == 2)'),
    ("swift-stack", "Schreib eine generische Swift-Struktur Stack<Element> mit mutating func push(_:), mutating func pop() -> Element?, var peek: Element? und var isEmpty: Bool.",
     'var s = Stack<Int>()\nprecondition(s.isEmpty && s.pop() == nil)\ns.push(1); s.push(2)\nprecondition(s.peek == 2 && s.pop() == 2 && s.pop() == 1 && s.isEmpty)'),
]


def fragen(url, frage):
    daten = json.dumps({
        "messages": [{"role": "user", "content": frage + "\n\nAntworte mit genau einem Codeblock."}],
        "temperature": 0.2, "max_tokens": 1200,
        "chat_template_kwargs": {"enable_thinking": False},
    }).encode()
    beginn = time.time()
    with urllib.request.urlopen(urllib.request.Request(url, daten, {"Content-Type": "application/json"}), timeout=900) as r:
        antwort = json.load(r)
    text = antwort["choices"][0]["message"].get("content") or ""
    return text, time.time() - beginn, antwort.get("usage", {}).get("completion_tokens", 0)


def code_aus(text):
    bloecke = re.findall(r"```[a-zA-Z]*\n(.*?)```", text, re.S)
    return max(bloecke, key=len) if bloecke else text


def ausfuehren(code, probe, swift):
    with tempfile.TemporaryDirectory() as ordner:
        datei = os.path.join(ordner, "main.swift" if swift else "main.py")
        with open(datei, "w") as f:
            f.write(("import Foundation\n" if swift else "") + code + "\n\n" + probe + "\n")
        befehl = ["swiftc", "-o", os.path.join(ordner, "p"), datei] if swift else [sys.executable, datei]
        try:
            r = subprocess.run(befehl, capture_output=True, text=True, timeout=120 if swift else 30, cwd=ordner, env={"PATH": os.environ["PATH"]})
            if r.returncode == 0 and swift:
                r = subprocess.run([os.path.join(ordner, "p")], capture_output=True, text=True, timeout=30)
        except subprocess.TimeoutExpired:
            return "Zeit abgelaufen"
        if r.returncode == 0:
            return ""
        zeilen = (r.stderr or r.stdout).strip().splitlines()
        return next((z for z in zeilen if "error" in z.lower()), zeilen[-1])[-200:]


def main():
    url, runden = sys.argv[1], int(sys.argv[2])
    ok, gesamt, token, sekunden = {False: 0, True: 0}, {False: 0, True: 0}, 0, 0.0
    for runde in range(runden):
        for swift, liste in ((False, PYTHON), (True, SWIFT)):
            for name, frage, probe in liste:
                text, dauer, anzahl = fragen(url, frage)
                token, sekunden = token + anzahl, sekunden + dauer
                fehler = ausfuehren(code_aus(text), probe, swift)
                gesamt[swift] += 1
                ok[swift] += not fehler
                print(f"Runde {runde + 1} {name}: {'OK' if not fehler else 'FALSCH ' + fehler}", flush=True)
    print(f"ERGEBNIS Python {ok[False]} von {gesamt[False]}, Swift {ok[True]} von {gesamt[True]}, "
          f"{token / max(sekunden, 1):.1f} Token/s (GitHub-Rechner, nicht Leons Mac)")


if __name__ == "__main__":
    main()
