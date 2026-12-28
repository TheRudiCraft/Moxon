# Moxon Desktop: KI-Zentrale für zu Hause

Idee von Leon (28.12.2026). **Nur festgehalten, noch nicht bauen.**

Der Mac rechnet, das iPhone ist nur der Chat. Gedacht für Leute mit wenig Speicher oder älterem iPhone, für größere Modelle auf Macs mit mehr RAM und für längere Aufgaben.

## Vorgaben

- Keine Accounts und kein eigener Server. Die Mac-App zeigt einen QR-Code, das iPhone scannt ihn einmal und ist gekoppelt.
- Im selben WLAN finden sich beide danach automatisch.
- Verbindung verschlüsselt, nur gekoppelte Geräte dürfen zugreifen, kein offener Zugang ins Internet.
- Zugriff von unterwegs kommt erst in einem späteren Schritt.
- Ist der Mac nicht erreichbar, bietet das iPhone das lokale Modell an. Man sieht immer, ob iPhone oder Mac rechnet.
- Es bleibt dabei: immer nur ein Modell gleichzeitig geladen.
- Modelle je nach RAM des Macs vorschlagen.
- Prüfen, ob neben Apple Chips auch Intel-Macs sinnvoll sind (nur über den Prozessor, zum Beispiel mit Bienenelfe).
- Das Repo ist öffentlich: keine Schlüssel oder Passwörter in den Code.

## Ergänzung (Leon, 28.12.2026): zwei Mac-Apps

- **Moxon**: chatten wie auf dem iPhone, auf Macs mit 16 GB oder mehr auch mit größeren Modellen. Über diese App läuft auch die Verbindung zum iPhone.
- **Moxon Code**: etwas wie Claude Code, mit eigenen Code-Modellen. Wird später extra geplant.
- Offiziell unterstützt ab macOS Sequoia (15). Dass die MacBook Air von 2018 und 2019 damit wegfallen, ist in Ordnung.
- Später soll es Moxon auch für Windows-PCs geben.
- Unterwegs später vielleicht über iCloud, sonst über Tailscale (im Gespräch als "TSG" verstanden).
- Leons Geräte: Mac mini 2018 (Intel), MacBook Pro 2014 (Intel), bald MacBook Air M1.

Auch ältere iPhones sollen sich mit dem Mac verbinden können, dann rechnet nur der Mac. Später ist festzulegen, welche Modelle man auf so einem iPhone noch laden darf, oder ob gar keins.

Das ist alles eine Grundidee, noch nichts davon ist geplant.

## Erste Einschätzung (Stand 28.12.2026, am Code nachgesehen, nichts ausprobiert)

### Passt schon

- `Antrieb`: Auf dem iPhone käme ein Antrieb dazu, der den Auftrag an den Mac schickt und die Antwort stückweise zurückbekommt. Chat, Darstellung und Denken merken davon wenig.
- Werkzeuge laufen über den Rückruf `ausfuehren`. Der Mac kann also das iPhone bitten, etwas auszuführen. Kalender und Erinnerungen bleiben so auf dem iPhone.
- Die llama.cpp-Bibliothek (b13712) enthält macOS für Apple Chips und für Intel.
- `App/Kern` hängt nicht an Apple-Bibliotheken und wird in `Package.swift` schon für macOS geführt.
- `Nachricht` und `Anhang` lassen sich schon speichern und damit auch verschicken.

### Müsste sich ändern

- `Auftrag`, `Ereignis` und `Werkzeug` übertragbar machen. Bilder mitschicken, `Auftrag` kennt nur Pfade auf dem iPhone.
- Längere Aufgaben: Die Aufgabe muss auf dem Mac gehören und dort weiterlaufen, auch wenn das iPhone weg ist. Das iPhone holt das Ergebnis später ab. `antworten` setzt heute eine durchgehende Verbindung voraus. Das ist der größte Umbau und sollte von Anfang an mitgedacht werden.
- `Geraet` (RAM, Wärme) ist für iOS geschrieben und steckt auch in `LlamaAntrieb`.
- `project.yml` braucht ein Mac-Ziel, `Pakete/llama` nennt nur iOS. Die Oberfläche der Mac-App ist neu.
- `Modelle.swift` kennt nur Werte für das iPhone. Für den Mac braucht es eine Liste je RAM.
- Regeln in `CLAUDE.md`, die Leon dann neu entscheiden muss: genau zwei Sprachmodelle, alles auf dem iPhone, immer Grafikeinheit.

### Probleme

- Echtes Tempo, Koppeln im WLAN und Ruhezustand zeigt nur ein echter Mac. Dafür gibt es Leons Mac mini (Intel) und bald das MacBook Air (Apple Chip).
- Ohne bezahltes Apple-Entwicklerkonto (99 $ im Jahr) lässt sich die Mac-App nicht beglaubigen. macOS blockt sie beim ersten Start, man muss sie in den Systemeinstellungen freigeben.
- Keine Meldung "fertig" aufs iPhone, wenn die App zu ist. Dafür braucht es Apples Push-Dienst, also das bezahlte Konto. Ein eigener Server wäre nicht nötig, wenn die Meldung über iCloud (CloudKit) läuft.
- Ein schlafender Mac ist nicht erreichbar. Die App kann den Schlaf verhindern, ein zugeklapptes MacBook schläft trotzdem.
- Gast-WLANs, Firmennetze und VPNs verhindern oft, dass sich die Geräte finden.
- Intel: macOS 27 läuft nur auf Apple Chips. Intel-Macs bleiben auf Sequoia oder Tahoe, der Mac mini 2018 auf Sequoia. Ob Xcode 27 noch für Intel baut, ist zu prüfen.

### Welches macOS

- Leon (28.12.2026): ab **Sequoia (15)**. Die Formel-Bibliothek SwaTex verlangt macOS 15, für Sonoma müsste man sie ändern oder ersetzen. llama.cpp liefe schon ab 13.3.
- Gegenüber Sonoma fallen damit nur die MacBook Air von 2018 und 2019 weg.
- Das MacBook Pro 2014 kommt offiziell nur bis Big Sur (11). Leons Gerät läuft gepatcht mit macOS 26, darauf ginge die App dann wohl auch, ohne Zusage.

### Windows (später)

- Die Oberfläche aus SwiftUI gibt es dort nicht, die muss neu gebaut werden.
- llama.cpp, die Modelldateien und die Anweisung lassen sich weiter benutzen. Ob `App/Kern` mit Swift unter Windows baut, ist zu prüfen.
- Deshalb die Verbindung zum iPhone von Anfang an so festlegen, dass sie nicht an Apple hängt. Dann passt derselbe Weg später auch für den PC.

### Unterwegs

- Leon (28.12.2026): unterwegs auf dem Mac die Apple-Technik (iCloud), wenn das geht, unter Windows Tailscale. Das Entwickler-Konto holt Leon erst, wenn mindestens ein weiterer Tester feststeht.
- iCloud ist keine direkte Leitung. Ob Antworten darüber flüssig genug ankommen, muss man ausprobieren.
- iCloud (CloudKit) braucht nur beim Entwickler das bezahlte Konto, Nutzer nur ihre normale Apple-ID. Das gilt aber nur für App Store, TestFlight oder eine beglaubigte Mac-App. Über SideStore wird die App mit der kostenlosen Apple-ID des Nutzers neu unterschrieben, damit geht iCloud nicht.
- Tailscale ist für Privatleute kostenlos und braucht keinen eigenen Server. Dafür braucht man dort ein Konto, und das iPhone kann nur ein VPN gleichzeitig. Bonjour geht darüber nicht, der QR-Code sollte deshalb auch die Adresse des Macs enthalten.

### Zur Sicherheit

- Schlüssel erst beim Koppeln erzeugen, per QR-Code übergeben, auf beiden Geräten im Schlüsselbund. Damit steht nichts davon im Repo.
- Der Mac öffnet keine Ports am Router und weist Verbindungen ab, die nicht aus dem Heimnetz kommen (auch über IPv6).
- Das iPhone fragt einmal nach dem Zugriff aufs lokale Netzwerk. Zum Finden reicht Bonjour.
