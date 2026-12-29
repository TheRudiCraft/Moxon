# Flaggschiff auf Macs mit 8 GB: Ideenliste

Stand 29.12.2026. **Erst sammeln, noch nichts bauen** (Leon). Ziel steht in `CLAUDE.md`.

Gemessen auf dem MacBook Air M1: Flaggschiff etwa 4,7 bis 5 GB reserviert (ohne KI 1,2 bis 1,3), Speicherdruck gelb, Haken beim Tabwechsel, 13,5 Token/s. „Bringt“ ist geschätzt, nichts davon ausprobiert.

## Weniger festhalten

| Nr. | Idee | Bringt | Aufwand | Haken |
|---|---|---|---|---|
| 1 | Schichten auf Grafikeinheit und Prozessor aufteilen (`n_gpu_layers`) | viel | Build | Tempo sinkt |
| 2 | Ganz auf dem Prozessor (Testseite „Rechnen“) | viel? | sofort | langsam, llama.cpp kopiert dabei vielleicht um |
| 3 | Zu 1 und 2: in der Datei lassen, nicht umpacken (`use_extra_bufts` aus) | nötig | Build | |
| 4 | QAT-Datei E4B (4,2 statt 5,0 GB) | 0,8 GB | sofort im Testchat | Qualität testet Leon |
| 5 | Noch kleiner quantisieren (Q3) | ? | Build | Deutsch wird wohl schlechter |
| 6 | Kleinere Rechenpakete (`n_ubatch` 512 auf 128 oder 256) | wenig bis mittel | Build | Einlesen langsamer. Bilder brauchen Paket mindestens so groß wie ihre Token |
| 7 | Gesprächsspeicher 4 Bit statt 8 | etwa 80 MB | sofort | Qualität |
| 8 | Kürzerer Kontext | wenig | Build | schon klein, Regel: mindestens 16.000 |

## Schneller wieder hergeben

| Nr. | Idee | Bringt | Aufwand | Haken |
|---|---|---|---|---|
| 9 | `GGML_METAL_NO_RESIDENCY` | nur zwischen Antworten | Build | erstes Wort nach Pause etwas später |
| 10 | Nach ein paar Minuten ohne Nachricht ganz entladen | zwischen Antworten | Build | neu laden etwa 5 s |

## Grafikeinheit für die Fenster freimachen

| Nr. | Idee | Bringt | Aufwand | Haken |
|---|---|---|---|---|
| 11 | Kleine Pausen beim Rechnen | gegen Haken, ungewiss | Build | Tempo |
| 12 | Neural Engine über Core AI | Grafikeinheit ganz frei | großer Umbau | auf 8 GB und M1 unbelegt |

## Weniger warten

| Nr. | Idee | Bringt | Aufwand |
|---|---|---|---|
| 13 | Antwort gleich nach dem Schreiben nachlesen | etwa 6 s je Folgefrage | Build (auch iPhone) |
| 14 | MTP-Hilfsmodell fürs Flaggschiff laden | schnelleres Denken, braucht etwas mehr RAM | sofort |

## Für später (Moxon Code)

15. MoE-Modelle, deren Experten in der Datei bleiben (wie Bienenelfe).

## Eher nicht

- GPU-Grenze hochsetzen (`iogpu.wired_limit_mb`): lässt dem Rest noch weniger.
- MLX statt llama.cpp: kein Beleg, dass es weniger braucht.
- Eigene Grafik-Priorität: in Apples Metal keinen öffentlichen Schalter gefunden.
- Nur die Prozessor-Priorität senken: in einem fremden Test wurde die Eingabe dadurch träger.

## Quellen

- Residency-Schalter: https://github.com/ggml-org/llama.cpp/pull/11427
- Core AI: https://github.com/apple/coreai-models
- E4B mit Neural Engine (Mac, LiteRT, Mobile-Version, hält 3 GB, nur M4 Pro): https://huggingface.co/KamilPyc/gemma-4-E4B-it-coreai
- E4B normal nach Core AI (Autor: ab 12 GB, beim ersten Laden über 6 GB): https://huggingface.co/RobotoDS/gemma-4-E4B-coreai-ios-32k-vision
