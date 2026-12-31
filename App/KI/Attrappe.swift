// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

#if targetEnvironment(simulator)
  import Dispatch
  import Foundation

  /// llama.cpp fehlt im Simulator. Damit sich dort trotzdem alles drumherum testen lässt,
  /// antwortet hier diese Attrappe mit festen Texten. Plugins ruft sie wirklich auf. In der App
  /// fürs iPhone ist sie nicht enthalten.
  actor Attrappe: Antrieb {
    nonisolated let rechnet = DispatchGroup()
    private var geladen = false
    /// Ob das Modell mit Hilfsmodell (MTP) geladen wurde.
    private var mitHilfe = false
    /// Für Bedienung/: "laden" oder "lesen", dann dauert das erste Mal davon ewig.
    private var traege = UserDefaults.standard.string(forKey: "test.traege")

    private func bremsen(_ wo: String) async throws {
      guard traege == wo else { return }
      traege = nil
      try await Task.sleep(for: .seconds(600))
    }

    func vorauslesen(_ auftrag: Auftrag) async { try? await bremsen("lesen") }
    private var stopp = false

    /// Worauf die Attrappe reagiert. Das erste Stichwort, das in der Frage vorkommt, zählt.
    private static let rollen: [(stichwort: String, gedanken: String, aufruf: Werkzeugaufruf?, antwort: String)] = [
      (
        "Radtour", "Die Person fragt nach dem Wetter. Das weiß ich nicht auswendig, also schlage ich es nach.\n\nFür die Radtour zählen **Regen** und **Wind**, die Temperatur ist nicht so wichtig.\n\nWas ich brauche:\n\n- das Wetter für morgen, am besten Stunde für Stunde\n- den Wind am Nachmittag, denn gegen den Wind macht es keinen Spaß\n- wann es dunkel wird\n\nDie Strecke kenne ich nicht. Bei gemütlichen 18 km/h sind 40 Kilometer gut zwei Stunden, also $t = \\frac{40}{18} \\approx 2{,}2$. Das passt locker in den Vormittag. Eine kleine Tabelle macht den Vergleich leichter, und am Ende rate ich zu einer Uhrzeit.",
        Werkzeugaufruf("wetter", ["ort": "Köln", "tage": "2"]),
        """
        Morgen bleibt es in Köln trocken und mild, also ja, das lohnt sich. Am besten fährst du **vor 15 Uhr**, danach zieht Wind auf.

        | Zeit | Temperatur | Wind |
        |:--|:--|:--|
        | 9 Uhr | 8 °C | 12 km/h |
        | 12 Uhr | 13 °C | 15 km/h |
        | 16 Uhr | 12 °C | 34 km/h |

        Wie weit du bei deinem Tempo kommst, rechnest du so aus:

        ```python
        def reisezeit(km, tempo=18):
            return km / tempo  # in Stunden
        ```
        """
      ),
      (
        "Pythagoras", "", nil,
        """
        ## Satz des Pythagoras

        In jedem rechtwinkligen Dreieck gilt $a^2 + b^2 = c^2$. Dabei ist $c$ die längste Seite, die **Hypotenuse**.

        ### Beispiel

        Die kurzen Seiten sind $a = 3$ und $b = 4$:

        $$
        \\begin{aligned}
        c &= \\sqrt{a^2 + b^2} \\\\
          &= \\sqrt{3^2 + 4^2} \\\\
          &= \\sqrt{25} = 5
        \\end{aligned}
        $$

        Umgestellt geht das auch:

        1. Nach $a$: $a = \\sqrt{c^2 - b^2}$
        2. Nach $b$: $b = \\sqrt{c^2 - a^2}$

        > Klappt nur, wenn ein Winkel genau 90° hat.

        Soll ich dir zeigen, warum das stimmt?
        """
      ),
      (
        "Kölner Dom", "", Werkzeugaufruf("wikipedia", ["thema": "Kölner Dom"]),
        "Der Kölner Dom ist gut **157 Meter** hoch. Gebaut wurde ab 1248, fertig war er erst 1880, dazwischen lag die Baustelle rund 300 Jahre still."
      ),
      (
        "Bundesliga", "", Werkzeugaufruf("websuche", ["suche": "Bundesliga Tabelle"]),
        "Das hier ist nur die Attrappe, sie fasst nichts zusammen. Die Quellen darunter sind aber echt."
      ),
      (
        "Zahnarzt", "", Werkzeugaufruf("termin_anlegen", ["titel": "Zahnarzt", "beginn": "2027-01-12 09:30", "ort": "Praxis am Ring"]),
        "Alles klar, der Termin beim Zahnarzt steht im Kalender."
      ),
      (
        "Verlauf", "", nil, "Im Chat standen vorher schon ANZAHL Nachrichten. "
          + String(repeating: "Und noch ein Satz zum Scrollen. ", count: 60)
      ),
    ]

    func laden(_ modell: Modell, ordner: URL) async throws {
      try await bremsen("laden")
      try await Task.sleep(for: .seconds(0.6))
      geladen = true
      mitHilfe = modell.hilfsdatei != nil
    }

    func entladen() async { geladen = false }

    func zaehlen(_ auftrag: Auftrag) async -> Int? {
      Gedaechtnis.schaetzung(vorspann: auftrag) + Gedaechtnis.schaetzung(auftrag.frage)
    }

    func antworten(
      _ auftrag: Auftrag, ausfuehren: @escaping @Sendable (Werkzeugaufruf) async -> String,
      ereignis: @escaping @Sendable (Ereignis) -> Void
    ) async throws -> Antwortergebnis {
      guard geladen else { throw Antriebsfehler.nichtGeladen }
      rechnet.enter()
      defer { rechnet.leave() }
      stopp = false
      let rolle = Self.rollen.first { auftrag.frage.text.contains($0.stichwort) }
      if auftrag.denken, let gedanken = rolle?.gedanken {
        for wort in Self.stuecke(gedanken) where !stopp && !Task.isCancelled {
          ereignis(.gedanke(wort))
          try? await Task.sleep(for: .milliseconds(35))
        }
      }
      if let aufruf = rolle?.aufruf, auftrag.werkzeuge.contains(where: { $0.name == aufruf.werkzeug }) {
        rechnet.leave()
        let ergebnis = await ausfuehren(aufruf)
        rechnet.enter()
        print("WERKZEUG \(aufruf.werkzeug): \(ergebnis.prefix(700))")
      }
      let text =
        rolle?.antwort.replacingOccurrences(of: "ANZAHL", with: "\(auftrag.verlauf.count)")
        ?? "Das ist die Attrappe für den Simulator. Sie antwortet immer dasselbe."
      var geschrieben = 0
      for wort in Self.stuecke(text) where !stopp && !Task.isCancelled {
        ereignis(.text(wort))
        geschrieben += 1
        try? await Task.sleep(for: .milliseconds(25))
      }
      if Task.isCancelled { return Antwortergebnis(ende: .gestoppt, messung: nil) }
      var messung = Antwortmessung(
        bisErstesWort: 0.1, schreibdauer: Double(geschrieben) * 0.025, token: geschrieben,
        gelesen: auftrag.frage.text.count / 4, wiederverwendet: auftrag.verlauf.count * 10,
        ramSpitze: Geraet.ram().jetzt)
      if mitHilfe { (messung.mtpGeraten, messung.mtpGetroffen) = (10, 6) }
      return Antwortergebnis(ende: stopp ? .gestoppt : .fertig, messung: messung)
    }

    func nebenbei(_ frage: String, anweisung: String, hoechstens token: Int) async throws -> String {
      try await Task.sleep(for: .milliseconds(200))
      if !anweisung.isEmpty { return frage.contains("Vegetarier") ? "MERKEN: Ist Vegetarier" : "NICHTS" }
      return frage.contains("Radtour") ? "Wetter und Radtour in Köln" : "Unterhaltung mit der Attrappe"
    }

    nonisolated func jetztAntworten() {}

  func stoppen() async -> Bool {
      stopp = true
      return true
    }

    /// So stückweise wie bei einer echten KI, auch mitten im Wort.
    private static func stuecke(_ text: String) -> [String] {
      var ergebnis: [String] = []
      for zeichen in text {
        if ergebnis.isEmpty || zeichen == " " || zeichen == "\n" || ergebnis[ergebnis.count - 1].count >= 5 {
          ergebnis.append("")
        }
        ergebnis[ergebnis.count - 1].append(zeichen)
      }
      return ergebnis
    }
  }
#endif
