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
- Die KI antwortet auf Deutsch, wenn man Deutsch schreibt, locker, und fragt bei Unklarheiten nach. Keine Anweisung, sich kurz zu fassen, auch keine versteckte. Die Anweisung steht in `App/Texte/Anweisung.txt`.
- Alles kostenlos, keine Werbung, keine Online-Modelle.
- Die Technik hinter der KI bleibt austauschbar: Der Rest der App kennt nur das Protokoll `Antrieb`. Für Mittel kommt vielleicht llama.cpp dazu.

## Modelle (Leons Vorgabe vom 25.12.2026, ersetzt alles Frühere)
- **Klein:** Gemma 4 E2B, normale 4-Bit-Version über MLX (`mlx-community/gemma-4-e2b-it-4bit`). Von Leon getestet, fest entschieden.
- **Mittel:** Gemma 4 E4B, normale 4-Bit-Version über MLX (`mlx-community/gemma-4-e4b-it-4bit`, 5,15 GB). Auf dem iPhone über MLX noch nicht getestet. Mehr RAM (siehe unten) ist Pflicht. Zuerst prüfen, ob es überhaupt stabil lädt.
- **Plan B für Mittel**, nur falls MLX nicht stabil läuft: llama.cpp mit `unsloth/gemma-4-E4B-it-GGUF`, Datei Q4_K_M. Lief bei Leon in PocketPal ohne Bildteil mit 8K Kontext und 11 bis 14 Token pro Sekunde.
- **Groß:** zeigt "Aktuell noch nicht verfügbar".
- Kein LiteRT und keine Mobile-Versionen, die machen zu viele Fehler im Deutschen.
- Immer auf der Grafikeinheit rechnen. Temperature 1.0, Top P 0.95, Top K 64. Kontext vorläufig 8K, bis der Kontext-Test einen besseren Wert zeigt.
- Kein Auto-Modus, das entscheidet Leon später.

## Plan
Ein Schritt beginnt erst, wenn der davor auf Leons iPhone läuft.

**Schritt 1, aktuell:** Chat mit dem E2B, Text live, Download mit Fortsetzen, Import aus Dateien, Stopp, neuer Chat, Kopieren, versteckte Testseite, Freigabe für mehr RAM.

Danach (Reihenfolge mit Leon abstimmen):

**Kontext-Test auf der Testseite**
- Ein Knopf startet ihn für das gewählte Modell: 4K, 8K, 16K, 32K nacheinander.
- Je Größe messen: Ladezeit, Zeit bis zum ersten Wort, Token pro Sekunde, höchster RAM. Der Kontext muss wirklich gefüllt sein, nicht nur eingestellt.
- Am Anfang, in der Mitte und am Ende eines langen deutschen Textes je eine Information verstecken und danach fragen.
- Jedes Ergebnis sofort speichern. Nach einem Absturz beim nächsten Start zeigen, bei welcher Größe das war, ohne den Rest zu verlieren.
- Anzeigen, ob das iPhone heiß ist, kurze Pause zwischen den Größen.
- Am Ende eine Tabelle mit Vorschlag für den besten Wert, mit etwas RAM-Reserve, und Knopf zum Kopieren.

**Chat**
- Chatverlauf speichern.
- Wird der Chat zu lang, ältere Nachrichten im Hintergrund zusammenfassen.
- Antworten dürfen nie mitten im Satz abbrechen, die App macht dann selbst weiter.
- Formeln richtig anzeigen, nicht als Code mit Dollarzeichen. Hochzahlen dürfen nicht fehlen, lange Formeln seitlich scrollen. Code sauber anzeigen.
- Modell schon beim Öffnen der App oder beim Auswählen im Hintergrund laden und geladen lassen, solange der Chat offen ist. Im Hintergrund gibt die App den RAM weiterhin frei.

**Bilder an die KI**
- Der Bildteil wird erst geladen, wenn er gebraucht wird, und danach wieder aus dem Speicher geworfen. Auch rückwirkend: Muss die KI ein früheres Bild noch einmal ansehen, wird er kurz wieder geladen. Die Originalbilder bleiben deshalb im Chat gespeichert, auch wenn ältere Nachrichten zusammengefasst wurden.
- Reicht der Speicher nicht, beschreibt Apples eingebautes Modell (Foundation Models) das Bild, und das gewählte Modell antwortet damit. Vorher in der App prüfen, ob Apples Modell auf dem Gerät Bilder unterstützt.

**Mittel (E4B) und Stufen** Klein, Mittel, Groß, siehe Modelle.

**Tempo:** Wenn beide Modelle stabil laufen, Googles MTP-Hilfsmodelle testen (für das E2B `google/gemma-4-E2B-it-assistant`), immer mit und ohne im Vergleich, Schalter auf der Testseite. Nur behalten, wenn es wirklich schneller wird und die Antworten gleich gut bleiben. Kann mlx-swift-lm sie nicht laden: github.com/VincentGourbin/gemma-4-swift-mlx ansehen.

**Nachdenken:** Gemma 4 kann es nur an oder aus. Die Denkstufen macht die App selbst, indem sie die Länge begrenzt. Dazu Knopf "Jetzt antworten" und ein eingebauter Taschenrechner.

**Design:** schön und anpassbar, danach Spracheingabe.

**Bilder erstellen** und bearbeiten mit FLUX.2 Klein 4B, danach Hochskalieren. Erst bei der ersten Bildanfrage laden. Es gibt nur das normale Modell. **Pro gibt es noch nicht**, also als "noch nicht verfügbar" zeigen.

## Aufbau
- `App/Kern`: Logik ohne Apple-Abhängigkeiten, auf Linux testbar mit `swift test` (Package.swift, Tests/).
- `App/Kern/Antrieb.swift`: Schnittstelle zur KI. `App/KI/MLXAntrieb.swift` ist die Umsetzung mit MLX, `App/KI/Attrappe.swift` der Ersatz für den Simulator, `App/KI/KI.swift` wählt aus.
- `App/Lager`: Dateien der KI laden, prüfen, importieren.
- `App/Diagnose`: Protokoll, Messwerte, Selbsttest.
- `Pruefung/`: lässt den echten KI-Teil auf Linux mit dem echten Modell chatten.
- `project.yml`: XcodeGen baut daraus das Xcode-Projekt, das nicht im Repo liegt. Paketfassungen dort und in `Pruefung/Package.swift` gleich halten, danach `scripts/lizenzen.py` laufen lassen.

## Bauen und testen
- `IPA bauen` läuft auf dem Runner `xcode-27`, nur bei Änderungen an der App. Sparsam mit macOS-Minuten: Änderungen sammeln, vorher lokal `swift test`, `Pruefung/bauen.sh` und `swiftc -parse`.
- `KI prüfen` läuft auf Linux, wenn sich KI-Teil, Kern oder Anweisung ändern. Rechnet auf dem Prozessor, sagt nichts über Tempo, RAM oder Metal auf dem iPhone.
- `Selbsttest im Simulator` läuft nur mit `[selbsttest]` in der Commit-Nachricht, die IPA wird dann nicht gebaut. MLX läuft nicht im Simulator, dort antwortet die Attrappe. Geprüft werden Oberfläche, Download, Import und Hintergrund.
- `Modell prüfen` fragt ab, was gerade auf Hugging Face liegt.
- Die IPA hat nur eine Platzhalter-Unterschrift und kommt per SideStore aufs iPhone (gratis Apple-ID, 7 Tage, höchstens 3 Apps). Sie wird im Chat als Datei geschickt. Jeder Build liegt als Release `build-<Nummer>` im Repo, weil Claude aus der Cloud nicht an Artefakte herankommt.

## Mehr RAM
- Ohne das Entitlement `com.apple.developer.kernel.increased-memory-limit` gibt iOS der App nur etwa 3,3 GB. Es braucht beides:
  1. Die IPA muss es in ihrer Platzhalter-Unterschrift tragen (`Config/App.entitlements`, macht `IPA bauen`). SideStore wirft sonst alles raus, was die App nicht selbst verlangt.
  2. Die App-ID bei Apple muss es freigeschaltet haben. SideStore macht das bei kostenlosen Apple-IDs nicht, deshalb einmal die App GetMoreRam. Danach Moxon mit SideStore neu installieren.
- Die Testseite zeigt die Grenze (belegt plus `os_proc_available_memory`) und ob die Freigabe im Profil steht.

## Gut zu wissen
- Dateien auf Hugging Face werden ausgetauscht. `fassung` ist deshalb ein fester Commit, jede Datei hat eine Prüfsumme.
- Das Modell wird über die Klasse für Text und Bilder geladen (`MLXVLM`). Der Bildteil kommt erst mit dem ersten Bild in den RAM, und nur diese Klasse kann das MTP-Hilfsmodell nutzen.
- `embeddingStorage: .backed` lässt die großen Worttabellen in der Datei statt im RAM.
- `interrupt()` behält Text und berechneten Verlauf. Wird die Aufgabe abgebrochen, vergisst die Sitzung die letzte Runde, `MLXAntrieb` baut dann aus dem Verlauf eine neue.
- iOS verbietet Rechnen auf der Grafikeinheit im Hintergrund. `Chat.wirdVerlassen` hält deshalb alles an, wartet kurz und gibt danach das Modell frei. Der berechnete Verlauf bleibt im RAM.
- Der Download läuft in Stücken von 16 MB über eine Hintergrund-Sitzung. Fortsetzdaten von iOS taugen hier nicht, weil Hugging Face auf Adressen umleitet, die ablaufen.
