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

- Leon hat keinen Mac. GitHub kann bauen und auf Apple Chips testen, aber echtes Tempo, Koppeln im WLAN und Ruhezustand zeigt nur ein echter Mac.
- Ohne bezahltes Apple-Entwicklerkonto (99 $ im Jahr) lässt sich die Mac-App nicht beglaubigen. macOS blockt sie beim ersten Start, man muss sie in den Systemeinstellungen freigeben.
- Keine Meldung "fertig" aufs iPhone, wenn die App zu ist. Dafür bräuchte es Apples Push-Dienst, also das bezahlte Konto und einen Server.
- Ein schlafender Mac ist nicht erreichbar. Die App kann den Schlaf verhindern, ein zugeklapptes MacBook schläft trotzdem.
- Gast-WLANs, Firmennetze und VPNs verhindern oft, dass sich die Geräte finden.
- Intel: macOS 26 ist das letzte System für Intel-Macs, macOS 27 läuft nur auf Apple Chips. Vorschlag: erst Apple Chips, Intel nur, wenn ein echter Intel-Mac zum Messen da ist. Ob Xcode 27 noch für Intel baut, ist zu prüfen.

### Zur Sicherheit

- Schlüssel erst beim Koppeln erzeugen, per QR-Code übergeben, auf beiden Geräten im Schlüsselbund. Damit steht nichts davon im Repo.
- Der Mac öffnet keine Ports am Router und weist Verbindungen ab, die nicht aus dem Heimnetz kommen (auch über IPv6).
- Das iPhone fragt einmal nach dem Zugriff aufs lokale Netzwerk. Zum Finden reicht Bonjour.
