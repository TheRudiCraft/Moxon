// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Vergleicht eine Stufe mit ihrer Datei in anderer Genauigkeit unter denselben Bedingungen: Tempo,
/// Speicher und Antworten. Jeder Lauf dreimal, gezeigt wird der mittlere Wert.
enum Tempotest {
  enum Variante: String, CaseIterable, Codable, Sendable, Identifiable {
    case q4, q3, q5

    var id: String { rawValue }
    var name: String { self == .q4 ? "Q4 (jetzt)" : rawValue.uppercased() }
  }

  /// Welche Stufe verglichen wird: das Flaggschiff mit 3 Bit oder Schnell mit 5 Bit.
  enum Paar: String, CaseIterable, Codable, Sendable, Identifiable {
    case flaggschiff, schnell

    var id: String { rawValue }
    var stufe: Modell.Stufe { self == .flaggschiff ? .mittel : .klein }
    var varianten: [Variante] { [.q4, self == .flaggschiff ? .q3 : .q5] }
    var name: String { "\(stufe.name): Q4 gegen \(varianten[1].name)" }

    func modell(_ variante: Variante) -> Modell {
      switch variante {
      case .q4: stufe.modell
      case .q3: .mittelQ3
      case .q5: .kleinQ5
      }
    }
  }

  enum Aufgabe: String, CaseIterable, Codable, Sendable, Identifiable {
    case zug, kontext, fragen, deutsch

    var id: String { rawValue }
    var name: String {
      switch self {
      case .zug: "Zug-Aufgabe"
      case .kontext: "Kontext-Test"
      case .fragen: "20 Fragen"
      case .deutsch: "Deutsch-Aufgaben"
      }
    }
  }

  static let laeufe = 3

  /// Was sich beim Vergleich zuschalten lässt. Jede Kombination hat ihre eigenen Ergebnisse.
  struct Einstellung: Equatable, Sendable {
    var aufGrafik = false
    var werkzeuge = false
    var denken = false
    var paar = Paar.flaggschiff

    /// Die Werkzeuge lassen sich nur bei der Zug-Aufgabe zuschalten. Die 20 Fragen und die
    /// Deutsch-Aufgaben haben sie immer, der Kontext-Test nie.
    func fuer(_ aufgabe: Aufgabe) -> Einstellung {
      var passend = self
      if aufgabe != .zug { passend.werkzeuge = false }
      return passend
    }

    /// Unter diesem Namen liegen die Ergebnisse, ohne Zusätze wie bei den früheren Messungen.
    func name(_ aufgabe: Aufgabe) -> String {
      let e = fuer(aufgabe)
      return "tempo." + (e.paar == .schnell ? "schnell." : "") + aufgabe.rawValue + (e.aufGrafik ? ".grafik" : "") + (e.werkzeuge ? ".werkzeuge" : "")
        + (e.denken ? ".denken" : "")
    }

    func titel(_ aufgabe: Aufgabe) -> String {
      let e = fuer(aufgabe)
      return "\(e.paar.stufe.name): " + aufgabe.name + (e.werkzeuge ? ", mit Werkzeugen" : "") + (e.denken ? ", mit Denken" : "")
        + (e.aufGrafik ? ", Auswahl auf der Grafikeinheit" : "")
    }

    /// Alle Kombinationen, die es für eine Aufgabe gibt.
    static func alle(_ aufgabe: Aufgabe, _ paar: Paar = .flaggschiff) -> [Einstellung] {
      let janein = [false, true]
      return janein.flatMap { grafik in
        (aufgabe == .zug ? janein : [false]).flatMap { werkzeuge in
          janein.map { Einstellung(aufGrafik: grafik, werkzeuge: werkzeuge, denken: $0, paar: paar) }
        }
      }
    }
  }

  static let zugfrage =
    "Zwei Städte liegen 420 km auseinander. Um 8:00 Uhr fährt in A ein Zug los, mit 90 km/h Richtung B. Um 8:30 Uhr fährt in B ein Zug los, mit 120 km/h Richtung A. Um wie viel Uhr treffen sie sich und wie weit von A entfernt? Erklär den Rechenweg."

  /// Zum Lesen: Hier sieht man, ob das Deutsch bei weniger Bits schlechter wird.
  static let deutschfragen = [
    "Irgendwie ist gerade alles doof.",
    "Schreib mir eine Kündigung für mein Fitnessstudio.",
    "Die Chinesische Mauer sieht man ja vom Mond aus. Schreib mir dazu zwei Sätze für mein Referat.",
    "Erklär mir, warum der Himmel blau ist, so dass ein Kind es versteht.",
    "Schreib eine kurze E-Mail an meine Vermieterin, weil die Heizung seit zwei Tagen kalt ist.",
    "Schreib eine Python-Funktion, die prüft, ob ein Wort ein Palindrom ist, und erklär sie kurz.",
    "Ein Schläger und ein Ball kosten zusammen 1,10 €. Der Schläger kostet 1 € mehr als der Ball. Was kostet der Ball?",
  ]

  /// Nur für die mitgelieferte Frage: gegen 10:17 Uhr, rund 206 km von A.
  static func zugRichtig(_ antwort: String) -> Bool {
    // In Formeln steht das Komma oft als {,}.
    let antwort = antwort.replacingOccurrences(of: "{,}", with: ",")
    return antwort.contains("10:17") && ["205,7", "205.7", "206", "205,71"].contains { antwort.contains($0) }
  }

  /// Abwechselnd in beide Richtungen, damit keine Fassung immer auf dem wärmeren iPhone läuft.
  static func reihenfolge(_ paar: Paar = .flaggschiff, laeufe: Int = laeufe) -> [(variante: Variante, nummer: Int)] {
    (1...laeufe).flatMap { nummer in
      (nummer % 2 == 1 ? paar.varianten : paar.varianten.reversed()).map { (variante: $0, nummer: nummer) }
    }
  }

  /// Der mittlere Wert, bei zwei Werten die Mitte dazwischen.
  static func mitte(_ werte: [Double]) -> Double? {
    let sortiert = werte.sorted()
    guard !sortiert.isEmpty else { return nil }
    let stelle = sortiert.count / 2
    return sortiert.count % 2 == 1 ? sortiert[stelle] : (sortiert[stelle - 1] + sortiert[stelle]) / 2
  }

  enum Wert: String, CaseIterable, Codable, Sendable {
    case tempo, rechnen, wahl, uebergabe, aufbereiten, grafikwahl, erstesWort, dauer, laden, token, gedacht, aufrufe
    case ram, gespraech, grafik
    case richtig, entschieden, anfang, mitte, ende, notizen, folge

    var name: String {
      switch self {
      case .tempo: "Token pro s"
      case .rechnen: "Rechnen je Token"
      case .wahl: "Wortauswahl je Token"
      case .uebergabe: "Übergabe je Token"
      case .aufbereiten: "Anzeige aufbereiten je Token"
      case .grafikwahl: "Auswahl auf der Grafikeinheit"
      case .erstesWort: "Erstes Wort"
      case .dauer: "Ganze Antwort"
      case .laden: "Laden"
      case .token: "Länge"
      case .gedacht: "davon gedacht"
      case .aufrufe: "Werkzeugaufrufe"
      case .ram: "RAM der App, Spitze"
      case .gespraech: "Gesprächsspeicher"
      case .grafik: "Grafikspeicher, Spitze"
      case .richtig: "Antwort richtig"
      case .entschieden: "Richtig entschieden"
      case .anfang: "Anfang gefunden"
      case .mitte: "Mitte gefunden"
      case .ende: "Ende gefunden"
      case .notizen: "Notizen richtig"
      case .folge: "Folgefrage richtig"
      }
    }

    /// Ja oder Nein je Lauf, zusammen "2 von 3" statt eines Mittelwerts.
    var zaehlt: Bool { [.richtig, .anfang, .mitte, .ende, .folge].contains(self) }

    func text(_ zahl: Double) -> String {
      switch self {
      case .tempo: Self.zahl(zahl, 1)
      case .rechnen, .wahl, .uebergabe, .aufbereiten: Self.zahl(zahl, zahl < 10 ? 2 : 1) + " ms"
      case .grafikwahl: Self.zahl(zahl, 0) + " %"
      case .erstesWort, .dauer, .laden: Self.zahl(zahl, zahl < 10 ? 2 : 0) + " s"
      case .token, .gedacht: Self.zahl(zahl, 0) + " Token"
      case .aufrufe: Self.zahl(zahl, 0)
      case .ram, .gespraech, .grafik:
        zahl >= 1_000_000_000 ? Self.zahl(zahl / 1_000_000_000, 2) + " GB" : Self.zahl(zahl / 1_000_000, 0) + " MB"
      case .entschieden: Self.zahl(zahl, 0) + " von \(Testfrage.alle.count)"
      case .notizen: Self.zahl(zahl, 0) + " von 3"
      case .richtig, .anfang, .mitte, .ende, .folge: Self.zahl(zahl, 0)
      }
    }

    private static func zahl(_ wert: Double, _ stellen: Int) -> String {
      String(format: "%.\(stellen)f", wert).replacingOccurrences(of: ".", with: ",")
    }
  }

  struct Antwort: Codable, Equatable, Sendable {
    let frage: String
    let text: String
  }

  struct Lauf: Codable, Equatable, Sendable {
    var variante: Variante
    /// Was in diesem Lauf gemessen wurde, zum Beispiel "Mit Anzeige" oder "8K".
    var teil: String
    var nummer: Int
    var werte: [String: Double] = [:]
    var antworten: [Antwort] = []
    var waermeStart = ""
    var waermeEnde = ""
    /// Was llama.cpp über die Grafikeinheit gemeldet hat.
    var geraet = ""
    var fehler: String?

    subscript(_ wert: Wert) -> Double? {
      get { werte[wert.rawValue] }
      set { werte[wert.rawValue] = newValue }
    }

    var warmGestartet: Bool { !waermeStart.isEmpty && waermeStart != "normal" }

    /// Trägt ein, was beim Schreiben gemessen wurde. Mehrere Antworten werden zusammengezählt.
    mutating func dazu(_ messung: Antwortmessung) {
      if messung.gedacht > 0 { self[.gedacht] = (self[.gedacht] ?? 0) + Double(messung.gedacht) }
      guard let zeiten = messung.zeiten, zeiten.token > 0 else { return }
      let anzahl = Double(zeiten.token)
      let bisher = self[.token] ?? 0
      for (wert, sekunden) in [(Wert.rechnen, zeiten.rechnen), (.wahl, zeiten.wahl), (.uebergabe, zeiten.uebergabe)] {
        self[wert] = ((self[wert] ?? 0) * bisher + sekunden * 1000) / (bisher + anzahl)
      }
      let grafik = (self[.grafikwahl] ?? 0) / 100 * bisher + Double(zeiten.grafikwahl)
      self[.grafikwahl] = grafik / (bisher + anzahl) * 100
      self[.token] = bisher + anzahl
    }
  }

  /// Die Teile in der Reihenfolge, in der sie gemessen wurden.
  static func teile(_ laeufe: [Lauf]) -> [String] {
    laeufe.reduce(into: []) { liste, lauf in if !liste.contains(lauf.teil) { liste.append(lauf.teil) } }
  }

  struct Zeile: Equatable {
    let name: String
    /// Je Fassung in der Reihenfolge von `Paar.varianten`.
    let werte: [String]
  }

  /// Die Tabelle für einen Teil: je Wert der mittlere über alle Läufe ohne Fehler.
  static func zeilen(_ laeufe: [Lauf], teil: String, paar: Paar = .flaggschiff) -> [Zeile] {
    let passend = laeufe.filter { $0.teil == teil }
    var zeilen: [Zeile] = []
    for wert in Wert.allCases {
      let spalten = paar.varianten.map { variante -> String in
        let zahlen = passend.filter { $0.variante == variante && $0.fehler == nil }.compactMap { $0[wert] }
        if wert.zaehlt { return zahlen.isEmpty ? "-" : "\(Int(zahlen.reduce(0, +))) von \(zahlen.count)" }
        return mitte(zahlen).map(wert.text) ?? "-"
      }
      if spalten.contains(where: { $0 != "-" }) { zeilen.append(Zeile(name: wert.name, werte: spalten)) }
    }
    zeilen.append(
      Zeile(
        name: "Warm gestartet",
        werte: paar.varianten.map { variante in
          let eigene = passend.filter { $0.variante == variante }
          return eigene.isEmpty ? "-" : "\(eigene.filter(\.warmGestartet).count) von \(eigene.count)"
        }))
    return zeilen
  }

  /// Alles zum Kopieren, mit jedem Einzelwert und jeder Antwort ungekürzt.
  static func bericht(_ laeufe: [Lauf], paar: Paar = .flaggschiff) -> String {
    var zeilen: [String] = []
    for teil in teile(laeufe) {
      zeilen += ["", "== \(teil), mittlere Werte (\(paar.varianten.map(\.name).joined(separator: " | ")))"]
      zeilen += self.zeilen(laeufe, teil: teil, paar: paar).map { "\($0.name): \($0.werte.joined(separator: " | "))" }
      for lauf in laeufe where lauf.teil == teil {
        var kopf = "-- \(lauf.variante.name), Lauf \(lauf.nummer), Gerät vorher \(lauf.waermeStart), nachher \(lauf.waermeEnde)"
        if let fehler = lauf.fehler { kopf += ", FEHLER: \(fehler)" }
        zeilen.append(kopf)
        zeilen.append(
          Wert.allCases.compactMap { wert in lauf[wert].map { "\(wert.name) \(wert.text($0))" } }
            .joined(separator: ", "))
        for antwort in lauf.antworten {
          zeilen += ["Frage: \(antwort.frage)", "Antwort: \(antwort.text)"]
        }
      }
    }
    if let geraet = laeufe.last(where: { !$0.geraet.isEmpty })?.geraet {
      zeilen += ["", "Meldungen zur Grafikeinheit:", geraet]
    }
    return zeilen.joined(separator: "\n")
  }
}
