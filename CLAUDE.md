# Moxon

iPhone-App: Chat wie ChatGPT oder Claude, die KI läuft komplett lokal auf dem iPhone.
Testgerät: iPhone 16 Pro Max (8 GB RAM), iOS 27.

## Umgang mit Leon
- Deutsch, locker, direkt, technisch genau. Keine Gedankenstriche in Nachrichten.
- Leon programmiert nicht. Schritt für Schritt erklären, Fehler selbst suchen.
- Nur "läuft" oder "behoben" sagen, wenn es belegt ist. Klar sagen, was nur Leon am iPhone testen kann.
- Namen sucht Leon selbst aus.

## Regeln für die App
- App-Name, Bundle-ID und Version stehen nur in `Config/App.xcconfig`, Modellnamen nur in `App/Kern/Modelle.swift`. Die Bundle-ID bleibt neutral, ohne App-Namen.
- Immer nur ein Modell im RAM.
- Nutzer sehen keine Modellnamen und keine Technik, nur auf der kleinen Lizenzseite.
- Die KI antwortet auf Deutsch, wenn man Deutsch schreibt: natürlich, fehlerfrei, in ganzen Sätzen, freundlich ohne Jugendsprache. Emojis darf sie benutzen, aber natürlich und nicht gehäuft (Leon, 26.12.2026). Der Satz „normalerweise ohne, höchstens eins“ ist gemessen: „ab und zu“ gab Emojis in jeder Antwort. Sie fragt bei Unklarheiten nach. Keine Anweisung, sich kurz zu fassen, auch keine versteckte. Die Anweisung steht in `App/Texte/Anweisung.txt`.
- Alles kostenlos, keine Werbung, keine Online-Modelle.
- Die Technik hinter der KI bleibt austauschbar: Der Rest der App kennt nur das Protokoll `Antrieb`. Für Mittel kommt vielleicht llama.cpp dazu.

## Modelle (Leons Vorgabe vom 26.12.2026, ersetzt alles Frühere)
- Genau zwei Sprachmodelle: **Schnell** (Gemma 4 E2B) und **Flaggschiff** (Gemma 4 E4B). Kein "Groß" mehr.
- Beide laufen über llama.cpp (GGUF Q4_K_M von unsloth). MTP bleibt aus.
- MLX für Sprache bleibt nur, bis die Kontext-Tests mit llama.cpp gut waren. Erst dann entfernen.
- `swa_full = false`, Kontext mindestens 16.000, besser 32.000 Token. Genauigkeit des Gesprächsspeichers (voll, 8, 5, 4 Bit) entscheidet Leon nach dem Kontext-Test.
- Keine knappe feste Grenze für Denken und Antwort, der Verlauf wird erst gekürzt, wenn es wirklich eng wird.
- Nur ein Bildmodell, kein Pro.
- Kein LiteRT und keine Mobile-Versionen, die machen zu viele Fehler im Deutschen.
- Immer auf der Grafikeinheit rechnen. Temperature 1.0, Top P 0.95, Top K 64.
- Kein Auto-Modus, das entscheidet Leon später.

## Plan
Ein Schritt beginnt erst, wenn der davor auf Leons iPhone läuft.

**Schritt 1, fertig:** Chat mit dem E2B, Download, Import, versteckte Testseite. Läuft auf Leons iPhone (Build 4).

**Schritt 2, aktuell:** Neue Oberfläche mit Denken, Websuche, Plugins, Bildern und Kontext-Test. Die ganze Vorgabe steht in `Vorgaben/Neue-Oberflaeche.md` und gilt weiter.

Danach (Reihenfolge mit Leon abstimmen):

**iPhones mit 6 GB RAM (Leon, 28.12.2026):** Schwerpunkt bleibt 8 GB. 6 GB nur experimentell und erst nach Tests (Schnell, vielleicht auch Flaggschiff, langsamer). Läuft Schnell dort solide, kann man es freischalten.

**Macs mit 8 GB (Leon, 29.12.2026):** Ziel ist, dass dort alle Modelle laufen, auch mit Moxon Code. Während man auf die Antwort wartet, macht man mit dem weiter, was man gerade tut. Kurzes Haken ist in Ordnung, das ganze System darf nur nicht stark nachhaken. Keine Modelle, die es erst ab 16 GB gibt, und nicht einfach Schnell statt Flaggschiff empfehlen. Die KI-Zentrale ist nur ein Zusatz und nicht die Lösung dafür. Gemessen mit Flaggschiff auf dem MacBook Air M1: etwa 4,7 bis 5 GB fest belegt, Speicherdruck gelb, Tabwechsel haken.

**Chat**
- Wird der Chat zu lang, ältere Nachrichten im Hintergrund zusammenfassen.
- Antworten dürfen nie mitten im Satz abbrechen, die App macht dann selbst weiter.

**Tempo:** Wenn beide Modelle stabil laufen, Googles MTP-Hilfsmodelle testen (für das E2B `google/gemma-4-E2B-it-assistant`), immer mit und ohne im Vergleich, Schalter auf der Testseite. Nur behalten, wenn es wirklich schneller wird und die Antworten gleich gut bleiben. Kann mlx-swift-lm sie nicht laden: github.com/VincentGourbin/gemma-4-swift-mlx ansehen.

**Nachdenken:** Gemma 4 kann es nur an oder aus. Denken hat keine Grenze (Leon, 25.12.2026): nur `Denkwaechter` in `App/Kern/Denken.swift` greift bei echten Schleifen oder vollem Speicher ein, dazu der Knopf "Jetzt antworten". Später noch ein eingebauter Taschenrechner.

**Bilder erstellen** und bearbeiten mit FLUX.2 Klein 4B, danach Hochskalieren. Erst bei der ersten Bildanfrage laden. Nur dieses eine Bildmodell, kein Pro. Leons Idee (27.12.2026): dafür die Neural Engine nutzen. Vorher prüfen, ob es dafür eine Umwandlung gibt und ob sie auf dem iPhone wirklich schneller ist als die Grafikeinheit.

**Desktop-Version (nur eine Idee, Leon, 27.12.2026):** als Code-Modell vielleicht North Mini Code (Cohere, 30B, 3B aktiv, Apache 2.0), Laguna XS (Poolside, 33B, 3B aktiv) als Alternative. Kleinere Fassungen haben wir bei beiden nicht gefunden.

**KI-Zentrale für zu Hause (Idee, Leon, 28.12.2026):** Mac rechnet, iPhone ist nur der Chat, Koppeln per QR-Code. Dazu später „Moxon Code“. Leon hat einen Mac mini 2018 (Intel), bald ein MacBook Air M1. Vorgaben und Einschätzung in `Vorgaben/Desktop.md`, noch nicht bauen.

**Andere Chats und Erinnerungen:** Plan in `Vorgaben/Erinnerungen-und-Chats.md`, noch nicht bauen.

## Lizenz
- App: GPL-3.0 mit Zusätzen (`LICENSE`, `LICENSE-ADDITIONAL-TERMS.md`, `NOTICE`). Urheber ist überall „TheRudiCraft“, nie Leons Klarname.
- Jede neue eigene Code-Datei bekommt oben die drei SPDX-Zeilen wie die anderen.
- Neue oder geänderte Pakete: `scripts/lizenzen.py` laufen lassen und nach fremden Teilen im Paket suchen, die eigene Hinweise verlangen (`scripts/lizenzen/*-teile.txt`). Nichts aufnehmen, was nicht zur GPL-3.0 passt.
- Leons eigene Modelle gehören nie in dieses Repo und nicht unter die GPL.
- Beiträge von anderen nur nach Absprache und mit schriftlicher Erlaubnis, sie auch anders zu vertreiben (App Store).

## Aufbau
- `App/Kern`: Logik ohne Apple-Abhängigkeiten, auf Linux testbar mit `swift test` (Package.swift, Tests/).
- `App/Kern/Text`: macht aus Markdown Bausteine. `Vorbereitung` legt Formeln und Code beiseite, `cmark-gfm` liest, `Formel` prüft und spricht Formeln, `Reintext` ist für Kopieren und Vorlesen.
- `App/Gestalt/Gestalt.swift`: alle Farben, Schriften, Abstände, Formen und das Zeichen samt Bewegungen. Drei Farbrollen: Grundton, Hauptfarbe (antippen), Zweitfarbe (was die KI tut: Denken, Plugins, Quellen, Links). Nirgends sonst Farben oder Maße festlegen. `Bausteine.swift` sind die wiederkehrenden Knöpfe und Zeilen.
- `App/Zustand`: `Zentrale` hält alles zusammen, `Gespraech` ist der offene Chat, `Laufend` die Antwort, die gerade entsteht, `KIBetrieb` lädt die KI und lässt immer nur eine Sache rechnen.
- `App/Ansichten`: `Chat`, `Antwort` (Darstellung), `Seiten` (alles, was sich über den Chat legt), Seitenleiste.
- `App/Plugins`: ein Plugin je Datei, wie ein neues dazukommt, steht in `Plugin.swift`. Die Beschreibungen für die KI stehen in `App/Kern/Werkzeugliste.swift`.
- `App/Kern/Antrieb.swift`: Schnittstelle zur KI. `App/KI/MLXAntrieb.swift` ist die Umsetzung mit MLX, `App/KI/Attrappe.swift` der Ersatz für den Simulator, `App/KI/KI.swift` wählt aus.
- `App/Lager`: Dateien der KI laden, prüfen, importieren, angehängte Dateien lesen.
- `App/Diagnose`: Protokoll, Messwerte, Kontext-Test und 20 Fragen (`Pruefstand`), Selbsttest.
- Kontext-Test und 20 Fragen sind nur vorübergehend (Leon, 25.12.2026) und kommen wieder raus, wenn Leon es sagt. Sie stehen in `Pruefstand`, `App/Kern/Testreihen.swift` und `Testseite.swift`, nichts anderes darauf aufbauen.
- Kerne-Test für MoE-Modelle (Leon, 27.12.2026, vorübergehend wie die anderen Tests): `App/Kern/Kerntest.swift`, `App/Diagnose/Kernlauf.swift`, `App/Ansichten/Seiten/Kerntestseite.swift`. 2, 4, 6 Kerne mal 8 und 4 Bit, dreimal abwechselnd, je 200 Token. Schalter für alle Speicherstufen (auch voll und 5 Bit), danach je Stufe drei Prüffragen ohne Zufall, „Alles als Datei teilen“ gibt Messwerte und Antworten heraus (Leon, 28.12.2026). Von Hand gemessene Einzelläufe schwankten um mehrere Token/s, ein Sieger zählt nur ohne Überschneidung.
- `App/Fremdes`: highlight.js und Readability als fertige Dateien.
- `Pruefung/`: lässt den echten KI-Teil auf Linux mit dem echten Modell chatten. `Bedienung/`: tippt und wischt im Simulator.
- `project.yml`: XcodeGen baut daraus das Xcode-Projekt, das nicht im Repo liegt. Paketfassungen dort, in `simulator.yml`, `Package.swift` und `Pruefung/Package.swift` gleich halten, danach `scripts/lizenzen.py` laufen lassen.

## Bauen und testen
- `IPA bauen` läuft auf dem Runner `xcode-27`, nur bei Änderungen an der App. Sparsam mit macOS-Minuten: Änderungen sammeln, vorher lokal `swift test`, `Pruefung/bauen.sh` und `swiftc -parse`.
- `KI prüfen` läuft auf Linux, wenn sich KI-Teil, Kern oder Anweisung ändern. Rechnet auf dem Prozessor, sagt nichts über Tempo, RAM oder Metal auf dem iPhone.
- `Selbsttest im Simulator` läuft mit `[selbsttest]` in der Commit-Nachricht oder von Hand mit den Teilen `bilder`, `bedienung` und `download`. MLX läuft nicht im Simulator, `simulator.yml` baut deshalb ohne, das geht viel schneller. Dort antwortet die Attrappe. Die Bilder liegen danach als Entwurf unter den Releases (`bilder-<Nummer>`), nach dem Ansehen löschen.
- SwiftUI lässt sich nur auf macOS übersetzen, auf Linux nur mit `swiftc -parse` auf Tippfehler prüfen.
- `Modell prüfen` fragt ab, was gerade auf Hugging Face liegt.
- Mac-App (Leon, 29.12.2026, MacBook Air M1 mit 8 GB): `Mac-App bauen` (`.github/workflows/mac.yml`, `maccatalyst.yml`) baut Mac Catalyst, ad hoc unterschrieben mit Sandbox (`scripts/mac.entitlements`), als Release `mac-<Nummer>` mit `Moxon-Mac.zip`. llama.cpp hat nichts für Catalyst, `scripts/mac-llama.sh` kennzeichnet die macOS-Bibliothek dafür um und `scripts/mac-llama-probe.c` rechnet damit zur Probe. Neuer Stand der App für den Mac: Workflow-Datei ändern oder von Hand starten. Als DMG. Sideloadly mit derselben Apple-ID wie SideStore nicht benutzen (Zertifikatsgrenze). Mac-Anpassungen (Leon, 29.12.2026: Oberfläche und Funktion direkt für MacBooks): `App/Gestalt/Mac.swift` (Menüleiste, Fenster, Ruhezustand, Lesebreite), feste Seitenleiste, Enter sendet, Dateien ins Fenster ziehen, Gerätename über `Geraetename`. Fenster klein oder ausgeblendet: die Antwort wird fertig, erst dann wird der RAM frei. Vor dem Schlafen (Zuklappen) wird angehalten: kein Weiterschreiben nach dem Öffnen (Leon, 29.12.2026: erstmal weglassen). Schalter „Im Hintergrund pausieren“ in den Einstellungen (Leon, 29.12.2026, Standard aus, `App/Kern/Pause.swift`): dann wartet die KI bei kleinem oder geschlossenem Fenster und schreibt danach weiter, auch nach dem Zuklappen. Der RAM bleibt während einer angefangenen Antwort belegt. Alles hinter `targetEnvironment(macCatalyst)`, die iPhone-App bleibt wie sie ist.
- Die IPA hat nur eine Platzhalter-Unterschrift und kommt per SideStore aufs iPhone (gratis Apple-ID, 7 Tage, höchstens 3 Apps). Sie wird im Chat als Datei geschickt. Jeder Build liegt als Release `build-<Nummer>` im Repo, weil Claude aus der Cloud nicht an Artefakte herankommt.

## Mehr RAM
- Ohne das Entitlement `com.apple.developer.kernel.increased-memory-limit` gibt iOS der App nur etwa 3,3 GB. Es braucht beides:
  1. Die IPA muss es in ihrer Platzhalter-Unterschrift tragen (`Config/App.entitlements`, macht `IPA bauen`). SideStore wirft sonst alles raus, was die App nicht selbst verlangt.
  2. Die App-ID bei Apple muss es freigeschaltet haben. SideStore macht das bei kostenlosen Apple-IDs nicht, deshalb einmal die App GetMoreRam. Danach Moxon mit SideStore neu installieren.
- Die Testseite zeigt die Grenze (belegt plus `os_proc_available_memory`) und ob die Freigabe im Profil steht.

## Gut zu wissen
- Tempo-Vergleich (Testseite, vorübergehend): Schnell mit der jetzigen Datei gegen die QAT-Fassung (`Modell.kleinQAT`), dazu als Versuch die Wortauswahl im Rechengang. Nichts davon fest in die App, bevor Leon die Ergebnisse gesehen hat. Messpunkte laufen nur mit `Auftrag.messen`.
- Kein Monat und Jahr an Suchbegriffe hängen: im Vergleich mit echten Treffern (26.12.2026) kamen dadurch ältere Artikel nach oben.
- llama.cpp ist der normale Weg (`App/KI/LlamaAntrieb.swift`, fertige Bibliothek über `Pakete/llama`). Text, Denken, Werkzeuge und Bilder. `App/Kern/Gemmaformat.swift` baut das Gespräch genau wie die Vorlage aus der GGUF-Datei, `llama.yml` vergleicht das. Umschalter zu MLX auf der Testseite. Im Simulator fehlt llama.cpp.
- Gespeicherter Start (Leon, 29.12.2026): Der berechnete Anfang (Anweisung und Werkzeuge) liegt als Datei in `Caches/Start` (`App/Kern/Startstand.swift`), geladen nach dem Öffnen und in neuen Chats. Nie Chats darin. Am neuen Tag wird er wegen des Datums neu gerechnet. Beim Messen (`Auftrag.messen`) aus.
- Gespeicherte Chats (Leon, 29.12.2026): Der berechnete Stand jedes Chats wird nach jeder Antwort als Datei geschrieben (`Chatstand`, `Caches/Chatstaende`, höchstens 1 GB, auf der SSD, im RAM nur der offene Chat) und mit dem Chat gelöscht. Nie bei privaten Chats und im Testchat (`Auftrag.standMerken`). Damit er am nächsten Tag noch passt, behält die Anweisung das Datum des Chatbeginns, spätere Tage stehen bei der Nachricht (`Tageswechsel`). Geprüft mit `llamapruefung ORDNER start`. Fürs spätere Durchsuchen alter Chats nützt er nichts, das geht über die gespeicherten Texte.
- Vorauslesen (Leon, 28.12.2026, Schalter „Experimentell“ auf der Testseite, Standard aus): In einem leeren Chat liest llama.cpp Anweisung und Werkzeuge schon nach dem Laden. Nicht zu verwechseln mit dem Vorlesen (Sprachausgabe). „Erstes Wort“ im Messwert zählt ein noch laufendes Vorauslesen nicht mit, für Vergleiche nach dem Öffnen kurz warten.
- Beim Sliding Window kann llama.cpp nur kurz zurückspulen. Deshalb merkt sich der Antrieb den Ring am Ende der letzten Frage (`zwischenstand`).
- MTP (Leon, 28.12.2026, nur Testchat): Googles Hilfsmodelle für E2B, E4B und beide QAT, Abschnitt „MTP-Test“ auf der Testseite. `App/KI/LlamaEntwurf.swift` rät und prüft so, dass die Verteilung wie ohne bleibt (spekulatives Ziehen, llama.cpps `common` fehlt in der Bibliothek). Geprüft im Job `mtp` von `llama.cpp prüfen`. Nur behalten, wenn es auf dem iPhone wirklich schneller ist.
- Gesamttest (Leon, 28.12.2026: ein Test für alles, mitdenken statt Einzeltests; vorübergehend wie die anderen Tests): `App/Kern/Gesamttest.swift`, `App/Diagnose/Gesamtlauf.swift`, `App/Ansichten/Seiten/Gesamttestseite.swift`. Alle geladenen Modelle zum An- und Ausschalten, die vier Gemma-Fassungen sind vorgewählt, mit und ohne Denken und MTP, fünf Aufgaben, drei davon selbst geprüft, alles samt Gedanken als Datei, lässt sich weitermachen. Speicherstufen einzeln ankreuzbar, die Tabelle zeigt auch Wärme und ob iOS gebremst hat, das zuletzt Gemessene steht oben, beim Laufen über den Einstellungen (Leon, 28.12.2026). Neue Messfragen gehören hier hinein statt in einen weiteren Test.
- MTP gemessen auf dem heißen iPhone (Leon, 28.12.2026, Erklärtext ohne Denken, Build 100): E2B 17,7 und 18,0 Token/s mit gegen 21,4 und 23,1 ohne, E2B QAT 23,8 gegen 28,1. Also 15 bis 22 % langsamer, 39 bis 45 % richtig geraten. Rechnen mit Denken noch nicht fair gemessen.
- MTP beim Denken in den normalen Chats (Leon, 29.12.2026): Schnell und Flaggschiff lassen das Hilfsmodell mitraten, solange sie denken (`Modell.hilfeNurBeimDenken`), Schalter auf der Testseite, Standard an, wirkt nur mit geladenem Hilfsmodell. In Tests und beim Tempo-Vergleich aus. Gemessen auf dem warmen iPhone: E2B mit Denken 16,6 gegen 20,1 Token/s, E2B QAT 21,5 gegen 24,5, ohne Denken kein Gewinn. Mit Fotos und Suche noch nicht auf dem iPhone geprüft.
- Foto-Feinheit (Leon, 29.12.2026, experimentell, Testseite): „Detailliert“ gibt je Bild 560 statt 280 Token, bleibt gespeichert. Die Feinheit steckt in der Bildnummer, damit alter Speicher nicht halb wiederverwendet wird.
- QAT testet Leon selbst in einem anderen Chat mit GPU (29.12.2026), hier nicht.
- Blätter (`sheet`, `fullScreenCover`) lesen `@State` der Seite darunter nicht zuverlässig neu (Testchat blieb beim Ladekreis, 28.12.2026). Was sich nach dem Öffnen ändert, gehört in ein `@Observable`-Objekt. `testTestchat` in `Bedienung/` prüft das.
- Versuchsmodelle (Leon, 26.12.2026, vorübergehend): `Modell.versuche` (Bienenelfe Mini (Leon will es drin haben, nur noch in Q4_K_M, die kleinere IQ4_XS ist seit 29.12.2026 raus, dafür eine Q5_K_M von Me-Daniel zum Vergleich), seit 27.12.2026 auf Leons Wunsch Marco-Mini, GigaChat 3.1 10B, testweise Villanova2 15B und die QAT-Fassungen von Gemma 4 E2B und E4B (in Gemmas Format); Atlantic Lite 4B (Qwen3.5-Nachtraining von Krummholz) war am 28.12.2026 drin und ist wieder raus (Leon, 29.12.2026: „Ich gehe gut“, Deutsch zu schlecht, damals mit 4-Bit-Gesprächsspeicher), dafür seit 29.12.2026 das Original Qwen 3.5 4B; WebBrain will er nicht, Granite 4.0 H-Tiny und Ling 3.0 Tiny sind wieder raus (Leon, 27.12.2026). Baguettotron-MoE 13B/1B wurde am 27.12.2026 umgebaut (llama.cpp Bauart qwen2moe mit Null-Zusatzexperten, dessen Tor nicht null sein darf), rechnet damit wie das Original, ist aber auf Deutsch unbrauchbar (nur synthetisch trainiert, 2.048 Kontext) und nicht drin). gpt-oss 20B war am 27.12.2026 kurz drin und ist wieder raus (Leon: 0,7 Token/s auf dem iPhone; 3,6 Milliarden aktive Parameter und 11,6 GB sind zu viel; das Harmony-Format dafür steht in Commit eb97f31), getestet wird alles in unserer App, in `Testchat` auf der Testseite: sieht aus wie der normale Chat, speichert nichts, ohne Werkzeuge und Bilder, Format `Chatml`, Denken nur wo es das Modell kann. Denkstufen (aus, niedrig, mittel, hoch) hat nur Bienenelfe, die anderen höchstens an und aus (in den Vorlagen nachgesehen, 26.12.2026). Bei Bienenelfe ist **niedrig** der Standard, auch falls es ein festes Modell wird (`startStufe`, Leon, 26.12.2026). Auf der Testseite sind Kerne, Rechenwerk und Genauigkeit des Gesprächsspeichers wählbar (Abschnitt „Rechnen“), sie gelten für alle Chats, bleiben nach einem Neustart (auch die Denkstufe im Testchat, Leon, 27.12.2026) und stehen bei jedem Messwert (Leon, 26.12.2026: nicht nur im Testchat). Bei MoE bleiben die Experten (`_exps`) eingeblendet beim Prozessor (`load_mode` mmap, `use_extra_bufts` und `op_offload` aus). Auf Leons iPhone laufen die MoE-Modelle auf dem reinen Prozessor mit 6 Kernen am schnellsten (26.12.2026: Bienenelfe 15,3 Token/s, gemischt mit der Grafikeinheit 7,7, IQ4_XS 12,8; Granite 25 statt 15 nur GPU), deshalb heißt Auto bei allen MoE-Versuchsmodellen „Prozessor mit allen Kernen“. Bei Modellen ohne MoE (dense) ist es umgekehrt, die laufen auf der Grafikeinheit schneller (Leon, 26.12.2026). Schnell und Flaggschiff sind dense und bleiben dort. Gemma 4 26B ist endgültig raus (Leon, 26.12.2026: rund 1 Token/s und lange Ladezeit, höchstens etwas für Rechner mit mehr RAM). Leons Einschätzung: auf dem iPhone läuft am ehesten ein MoE mit 15 bis 16 Milliarden Parametern und Experten von etwa 0,5 bis 1 Milliarde. Gesucht waren MoE-Modelle kleiner als Bienenelfe: Granite 4.0 H-Tiny ist das einzige mit brauchbarem Deutsch (Ling 3.0 tiny schwächer, Trinity Nano unlesbar, ZAYA1-8B lud damals nicht. Am 27.12.2026 selbst aus dem Original umgewandelt: läuft in b13712, Deutsch aber unbrauchbar, denkt seitenlang auf Englisch und gerät in Schleifen). Zweite Suche (26.12.2026, alle MoE von 9 bis 22B auf Hugging Face, zehn deutsche Fragen): Marco-Mini-Instruct 17B/0,9B flüssig mit Fehlern, GigaChat 3.1 10B/1,8B saubere Sätze, aber langsam und Rechenfehler, Maple 20B/1B (ternär, 5 GB) holprig, Ling-mini und Ring-mini 2.0 mischen Chinesisch hinein. Nichts davon ändert Schnell und Flaggschiff. Bienenelfe steht unter Apache 2.0 und darf normal genutzt werden. Aleph Alphas Hinweis „für Forschung“ ist keine Lizenzbedingung (Leon, 27.12.2026). Für Leon ist es das bisher beste Modell. Es bleibt vorerst im Testchat, weil das Tempo zu stark schwankt. Bilder ginge es über `Bildbeschreiber` (Apples Modell). LFM2.5 24B (viel zu langsam) ist wieder raus (Leon, 26.12.2026), ebenso Ternary Bonsai 2 9B und 4B, Marco-Nano, MiniCPM5, LFM2.5 8B und LFM3 1.7B (Leon, 26.12.2026: „können alle raus“). Entferntes gehört in `Modell.entfernt`, damit seine Dateien vom iPhone verschwinden. Prüfen mit `MoE im Antrieb` und `MoE ausprobieren`.
- Marco-Mini, GigaChat 3.1 10B und Villanova2 sind seit 29.12.2026 auch raus (Leon: „die Modelle können alle raus“). Von den MoE-Versuchen bleiben Bienenelfe und Qwen4 35B mit TensorFold.
- Nemotron Dory 2.0 4B war am 29.12.2026 kurz drin und ist wieder raus (Leon: auf Deutsch mischt es Englisch hinein und macht Grammatikfehler; 15,6 Token/s bei einem Durchlauf). Es braucht den noch offenen llama.cpp-PR 32766, der Weg mit einem zweiten, abgeschotteten llama.cpp steht in Commit 3991311.
- TensorFold (Leon, 27.12.2026, Versuch): zweiter Antrieb nur für Versuchsmodelle, `App/KI/TensorFoldAntrieb.swift`. Die Engine (Apache 2.0, feste Fassung in `Pakete/tensorfold/bauen.sh`, gebaut mit Zig in `IPA bauen`) lässt MoE-Experten in den Dateien und rechnet auf der Grafikeinheit. Nur NVFP4-Dateien werden so nachgeladen, 4 Bit im MLX-Format nicht. Qwen4 35B (47 GB), 4.096 Token, ohne Werkzeuge, Bilder, Denken und MTP. Schalter „Experten in 2 Bit“ auf der Testseite. Den App-Code des Projekts nicht übernehmen (AGPL). Die Engine liest `TF_QWEN4_SYSTEM` nur beim Öffnen, nicht bei `tf_qwen4_reset`, deshalb öffnet der Antrieb erst bei der ersten Frage. MiniCPM5 15B ist wieder raus (Leon, 28.12.2026: auf dem iPhone 2,5 bis 3,8 Token/s, erstes Wort 24 bis 31 s; 2,5 Milliarden aktive Parameter sind fast viermal so viel wie bei Bienenelfe).
- Freiraum beim Suchen (Leon, 26.12.2026): Die KI darf auch von sich aus suchen, wenn sie unsicher ist oder es die Antwort besser macht, und nachsuchen, wenn das Ergebnis nicht reicht. Beide Stufen bis 8 Aufrufe (die ersten 4 immer, mehr nur bei Platz), keine Doppelsuchen. Nach Änderungen daran `llamapruefung ORDNER freiraum STUFE` und `entscheiden`.
- Anweisung überarbeitet (Leon, 29.12.2026, nach dem Vergleich mit Claudes Prompt, eigene Worte, nichts übernommen): bei Kummer eine offene Frage statt Liste, Schreibaufträge sofort mit Platzhaltern, Falsches zuerst richtigstellen. Der Notruf-Satz ist je Modell verschieden (`Modell.notrufWoertlich`, Marken `{MIT_NOTRUFSATZ}`/`{OHNE_NOTRUFSATZ}`): Schnell sagt „Ruf sofort den Notruf 112 an“ nur mit wörtlich vorgegebenem Satz zuerst, Flaggschiff plappert ihn dann bei Geldfragen nach. Gemessen mit `llamapruefung ORDNER feinschliff kummer|texte` (mehrere Läufe, Zufall an), Vergleichs-Workflow dazu stand in Commit 87e2e7a (`.github/workflows/deutsch.yml`). Offen: Flaggschiff fragt bei manchen Schreibaufträgen erst nach (schon vorher so), Schnell nennt bei „irgendwie ist alles doof“ manchmal die TelefonSeelsorge. Die längere Anweisung sind rund 380 Token mehr beim ersten Lesen eines Chats.
- Die Regeln zum Suchen stehen in `Anweisung.txt` mit Absicht auf Englisch. Am 25.12.2026 mit dem echten E2B verglichen: so 10 von 10 richtig entschieden, auf Deutsch suchte es fast nie. Nach jeder Änderung daran `suche` in `KI prüfen` laufen lassen. Wo Sätze zu anderen Werkzeugen stehen, zählt mit: Mit dem Rechner-Satz vor „For everything else“ und „Use wetter for weather“ holte das E2B beim Bitcoin das Wetter (26.12.2026, 52 statt 60 von 60). Vergleichen mit `llamapruefung ORDNER entscheiden 3`, andere Fassung über `ANWEISUNG=Datei`.
- Mehrere Schritte bei beiden Stufen (erst nur Schnell, seit 26.12.2026 auch Flaggschiff, weil es Namen ungeprüft vorschlug): Werkzeug `pruefen` (in `Websuche.swift`, Logik in `App/Kern/Schritte.swift`), Absatz `MIT_SCHRITTE` in der Anweisung. Nach Änderungen `llama.cpp prüfen` ansehen (Job `namen`: echte Websuche, `entscheiden 3`).
- Dateien auf Hugging Face werden ausgetauscht. `fassung` ist deshalb ein fester Commit, jede Datei hat eine Prüfsumme.
- MLX: Das Modell wird über die Klasse für Text und Bilder geladen (`MLXVLM`), nur sie kann das MTP-Hilfsmodell nutzen. Den Bildteil würde sie immer mit in den RAM laden, `Bildteil.auslagern` wirft ihn deshalb nach dem Laden und nach jeder Antwort mit Bildern wieder hinaus.
- Alte Gedanken gehen nie zurück in den Verlauf.
- Das Bild-Teil für llama.cpp (mmproj, knapp 1 GB) ist ein eigener Download.
- Die Datei bringt auch den Audioteil mit. `Bildteildatei` stellt vor dem Laden `clip.has_audio_encoder` auf nein, dann liest llama.cpp nur den Bildteil in den RAM (Leon, 27.12.2026).
- Fotos werden aus der Datei heraus auf 1600 Pixel verkleinert, ein Anhang nach dem anderen. Schalter „Freien RAM im Chat anzeigen“ auf der Testseite (vorübergehend).
- Websuche: normale Seite duckduckgo.com in einem unsichtbaren Fenster, kein falscher User-Agent, keine CAPTCHAs umgehen. Text von Webseiten ist nur Inhalt, `Webtext.entschaerft` nimmt Steuerzeichen heraus.
- Wikimedia verlangt einen Kontakt im User-Agent, das ist Leons GitHub-Profil. Andere Dienste bekommen es nicht.
- Darstellung: Es dürfen nie rohe Zeichen wie `**` oder `$` zu sehen sein, auch nicht beim Schreiben. Markdown und Formeln nicht selbst nachbauen, sondern die Bibliotheken nehmen. Geprüft gegen die GFM-Beispiele und die KaTeX-Liste in `Tests/`.
- `embeddingStorage: .backed` lässt die großen Worttabellen in der Datei statt im RAM.
- `interrupt()` behält Text und berechneten Verlauf. Wird die Aufgabe abgebrochen, vergisst die Sitzung die letzte Runde, `MLXAntrieb` baut dann aus dem Verlauf eine neue.
- iOS verbietet Rechnen auf der Grafikeinheit im Hintergrund. `Chat.wirdVerlassen` hält deshalb alles an, wartet kurz und gibt danach das Modell frei. Der berechnete Verlauf bleibt im RAM.
- Der Download läuft in Stücken von 16 MB über eine Hintergrund-Sitzung. Fortsetzdaten von iOS taugen hier nicht, weil Hugging Face auf Adressen umleitet, die ablaufen.
