# Moxon Code: Modellwahl (Stand 30.12.2026, erste Recherche, noch nichts gebaut)

Ein Programm wie Claude Code auf dem Mac, mit eigenen Modellen. Rahmen aus `Desktop.md`. Messziel:
läuft auf dem MacBook Air M1 mit 8 GB, ohne dass das System stark nachhakt (Leons Vorgabe).

## Die großen Code-Modelle aus dem ersten Plan

| Modell | Größe | Lizenz | 
| --- | --- | --- |
| North Mini Code (Cohere) | 30B, 3B aktiv | Apache 2.0 |
| Laguna XS 2.1 (Poolside, Nachfolger von XS.2) | 33B, 3B aktiv | OpenMDW-1.1, kommerziell frei |

Beide sind als Q4 rund 18 bis 20 GB groß, Poolside nennt 36 GB RAM. Für 8 GB taugen sie nicht: Liegen
die Experten auf der SSD, müsste je Token rund 1,5 bis 2 GB gelesen werden (geschätzt aus 3 Milliarden
aktiven Parametern, nicht gemessen). MiniCPM5 15B kam auf dem iPhone so nur auf 2,5 bis 3,8 Token/s.
Sie passen als Angebot für Macs ab 32 GB.

## Für 8 GB

Kandidaten sind kleine dichte Modelle. Verglichen wird mit ausgeführten Aufgaben
(Workflow `Codetest`, `Pruefung/code/aufgaben.py`): 9 in Python, 3 in Swift, je dreimal. Ergebnisse
Stand 31.12.2026 (GitHub-Rechner, je drei Runden): Gemma 4 E4B Python 27 von 27, Swift 6 von 9;
Qwen 3.5 4B 25 und 3; Ministral 3 8B 21 und 6; Gemma 4 E2B 16 und 6; Granite 4.2 3B 13 und 3. Eine
der Swift-Aufgaben lösten alle nicht, der Grund wird noch geprüft. Der Test misst kurze Aufgaben, nicht das Arbeiten in einem Projekt mit Werkzeugen.

## Leons Überlegungen (31.12.2026)

- Die Modelle für Moxon Code eventuell zusätzlich nur auf Code weitertrainieren. Diese Modelle gehören
  dann nicht ins Repo und nicht unter die GPL.
- Schnell hat in Moxon Code eigentlich nichts zu suchen, weil es zu schwach ist. Man soll es dort aber
  experimentell benutzen können.
- Bienenelfe wird auch ein Code-Modell. Ob und wie nachtrainiert wird, ist offen.

**Stand 31.12.2026:** Mit eigenem Nachtraining können wir nicht rechnen (Leon): teurer und
schwieriger als erwartet, kein Budget. Moxon Code wird mit den Modellen geplant, wie sie sind.

## Bienenelfe Mini: Q4, Q5 oder Q6 (31.12.2026)

Gemessen auf GitHub-Rechnern. Abweichung der Vorhersagen von einer Q8 (ggufvault, Drittanbieter,
kleiner ist besser), dazu Aufgaben in drei Runden mit niedrigem Nachdenken.

| Stufe | Datei | Abweichung | Python | Swift | Deutsche Fragen |
|---|---|---|---|---|---|
| Q4_K_M (Aleph Alpha) | 8,0 GB | 0,077 | 19 von 27 | 1 von 9 | 56 von 60 |
| Q5_K_M (Me-Daniel) | 8,5 GB | 0,034 | 24 von 27 | 4 von 9 | 53 bis 54 von 60 |
| Q6_K (Aleph Alpha) | 10,8 GB | 0,047 | 26 von 27 | 4 von 9 | 53 von 60 |

Die deutschen Zahlen sind nachträglich berichtigt: Eine Frage erwartete eine falsche Lösung.

Für Code ist Q4 deutlich schwächer, zwischen Q5 und Q6 liegt der Unterschied im Zufall. Tempo und
Speicher auf dem iPhone sind damit nicht gemessen.

## Offen (entscheidet Leon)

- Ob Moxon Code überhaupt auf 8 GB laufen soll oder erst ab 16 GB Sinn hat.
- Ob es eine eigene App ist oder ein Modus in Moxon.
