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
- Die Technik hinter der KI bleibt austauschbar: Der Rest der App kennt nur das Protokoll `Antrieb`. Später kann ein anderes Modell oder zum Beispiel llama.cpp dazukommen.

## Plan
Ein Schritt beginnt erst, wenn der davor auf Leons iPhone läuft.
1. **Aktuell:** Chat mit Gemma 4 E2B über MLX, Text live, Download mit Fortsetzen, Import aus Dateien, Stopp, neuer Chat, Kopieren, versteckte Testseite, Freigabe für mehr RAM.
   Wenn der Chat stabil läuft: Googles MTP-Hilfsmodell `google/gemma-4-E2B-it-assistant` testen, mit Schalter auf der Testseite (Token pro Sekunde, Zeit bis zum ersten Wort, RAM). Nur behalten, wenn es auf dem iPhone wirklich schneller ist und die Antworten gleich gut bleiben. Kann mlx-swift-lm es nicht laden: github.com/VincentGourbin/gemma-4-swift-mlx ansehen.
2. Chatverlauf speichern. Formeln und Code sauber anzeigen (Hochzahlen dürfen nicht fehlen, lange Formeln seitlich scrollen).
3. Bilder an die KI schicken.
4. Gestrichen: E4B über MLX, mit 5,15 GB zu groß. Später vielleicht ein anderes Modell oder eine andere Technik.
5. Stufen Klein (E2B), Mittel (noch offen), Groß ("noch nicht verfügbar"), dazu Auto mit einfachen Regeln: kurze Fragen an Klein, Bilder, Code und Mathe an Mittel.
6. Denkstufen mit Obergrenze und Knopf "Jetzt antworten", eingebauter Taschenrechner.
7. Schönes, anpassbares Design, danach Spracheingabe.
8. Bilder erstellen und bearbeiten mit FLUX.2 Klein 4B, danach Hochskalieren. Erst bei der ersten Bildanfrage laden. Es gibt nur das normale Modell. **Pro gibt es noch nicht**, also als "noch nicht verfügbar" zeigen.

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
