// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Warum das Nachdenken aufgehört hat.
enum Denkende: String, Sendable, Codable {
  case fertig, schleife, kontextVoll, vonDir

  var text: String {
    switch self {
    case .fertig: "fertig"
    case .schleife: "Schleife"
    case .kontextVoll: "Kontext voll"
    case .vonDir: "von dir beendet"
    }
  }
}

/// Entscheidet, ob beim Nachdenken eingegriffen wird. Es gibt keine Grenze für Zeit oder Länge.
struct Denkwaechter: Sendable {
  enum Eingriff: Equatable, Sendable {
    /// Gedanken auf diesen Stand zurücksetzen und mit anderen Einstellungen weiterdenken.
    case zurueck(String)
    /// Nachdenken mit diesen Gedanken abschließen und antworten.
    case antworten(String, Denkende)
  }

  /// Weiter als das kann das Modell nicht lesen.
  static let modellgrenze = 131_072
  /// In solchen Schritten wächst der Gesprächsspeicher (Leon, 30.12.2026).
  static let wachsschritt = 4096
  /// So viel RAM muss frei bleiben, damit das Gespräch weiter wachsen darf.
  static let ramReserve: Int64 = 500_000_000

  static let schlussSchleife =
    "\n\nIch drehe mich im Kreis. Ich höre auf zu überlegen und antworte mit dem, was ich habe. Dabei sage ich ehrlich, was ich nicht sicher weiß."
  static let schlussVoll =
    "\n\nDer Platz wird knapp. Ich antworte jetzt mit dem, was ich habe, und sage, was noch offen ist."

  private var ruecksprung = false

  /// Sind die Gedanken schon einmal zurückgesetzt worden?
  var anders: Bool { ruecksprung }

  mutating func pruefen(_ gedanken: String, jetzt: Bool, knapp: Bool) -> Eingriff? {
    if jetzt { return .antworten(gedanken, .vonDir) }
    if let stand = Schleife.davor(gedanken) {
      if ruecksprung { return .antworten(stand + Self.schlussSchleife, .schleife) }
      ruecksprung = true
      return .zurueck(stand)
    }
    if knapp { return .antworten(gedanken + Self.schlussVoll, .kontextVoll) }
    return nil
  }
}

/// Erkennt, ob sich Gedanken im Kreis drehen. Im Zweifel nicht.
enum Schleife {
  /// Gibt die Gedanken bis einschließlich der ersten Runde zurück, wenn sich am Ende mindestens
  /// dreimal hintereinander fast dasselbe wiederholt. Sonst `nil`.
  static func davor(_ text: String) -> String? {
    let zeichen = Array(text.suffix(12_000))
    guard let stelle = saetze(zeichen) ?? stottern(zeichen) else { return nil }
    return String(text.prefix(text.count - zeichen.count + stelle))
  }

  private struct Satz {
    let ende: Int
    let worte: Set<String>
    let zahlen: [String]
    let laenge: Int

    /// Andere Zahlen heißen: es wird nachgerechnet, das ist keine Wiederholung.
    func gleicht(_ anderer: Satz) -> Bool {
      guard zahlen == anderer.zahlen else { return false }
      let gemeinsam = worte.intersection(anderer.worte).count
      return Double(gemeinsam) >= 0.9 * Double(worte.union(anderer.worte).count)
    }
  }

  private static func saetze(_ zeichen: [Character]) -> Int? {
    var saetze: [Satz] = []
    var start = 0
    for stelle in zeichen.indices {
      let c = zeichen[stelle]
      // Ein Punkt beendet den Satz nur vor einem Abstand, sonst steckt er in einer Zahl.
      let ende =
        c.isNewline || (".!?".contains(c) && stelle + 1 < zeichen.count && zeichen[stelle + 1].isWhitespace)
      guard ende else { continue }
      let worte = String(zeichen[start...stelle]).lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init)
      if !worte.isEmpty {
        saetze.append(
          Satz(
            ende: stelle + 1, worte: Set(worte), zahlen: worte.filter { $0.contains(where: \.isNumber) },
            laenge: stelle + 1 - start))
      }
      start = stelle + 1
    }
    let n = saetze.count
    for block in stride(from: 1, through: min(30, n / 3), by: 1) {
      var runden = 1
      while (runden + 1) * block <= n,
        (0..<block).allSatisfy({ saetze[n - block + $0].gleicht(saetze[n - (runden + 1) * block + $0]) })
      {
        runden += 1
      }
      guard runden >= 3 else { continue }
      let menge = saetze.suffix(runden * block).reduce(0) { $0 + $1.laenge }
      if menge >= 240 { return saetze[n - (runden - 1) * block - 1].ende }
    }
    return nil
  }

  /// Dieselbe kurze Folge immer wieder, ohne Satzzeichen.
  private static func stottern(_ zeichen: [Character]) -> Int? {
    let n = zeichen.count
    for periode in 1...200 where periode * 3 <= n {
      var gleich = 0
      while gleich + periode < n, zeichen[n - 1 - gleich] == zeichen[n - 1 - gleich - periode] { gleich += 1 }
      let menge = gleich + periode
      if menge >= max(400, periode * 8) { return n - menge + periode }
    }
    return nil
  }
}
