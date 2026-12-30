// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Grundrechenarten, Potenzen, Prozent und Klammern, fest in Swift gerechnet. Der Text der KI wird nur
/// gelesen, nie als Code ausgeführt.
enum Rechner {
  enum Fehler: Error, Equatable {
    case unverstaendlich
    case durchNull
    case zuGross

    var text: String {
      switch self {
      case .unverstaendlich: "Die Rechnung war nicht zu verstehen. Erlaubt sind Zahlen, + - * /, ^, % und Klammern."
      case .durchNull: "Durch null kann man nicht teilen."
      case .zuGross: "Die Zahlen sind zu groß."
      }
    }
  }

  static let laengsteRechnung = 200

  /// Was die KI auf einen Aufruf zu lesen bekommt.
  static func antwort(_ aufruf: Werkzeugaufruf) -> Werkzeugergebnis {
    // Kleine Modelle nennen die Angabe nicht immer so, wie sie heißt.
    guard let rechnung = aufruf.text("rechnung") ?? aufruf.angaben.keys.sorted().compactMap(aufruf.text).first
    else { return Werkzeugergebnis(text: "Es fehlt die Rechnung.", geklappt: false) }
    do {
      return Werkzeugergebnis(text: "\(rechnung) = \(deutsch(try rechnen(rechnung)))")
    } catch {
      return Werkzeugergebnis(text: (error as? Fehler ?? .unverstaendlich).text, geklappt: false)
    }
  }

  static func rechnen(_ rechnung: String) throws -> Decimal {
    guard rechnung.count <= laengsteRechnung else { throw Fehler.unverstaendlich }
    var leser = Leser(try zerlegen(rechnung))
    let wert = try leser.summe(tiefe: 0).wert
    guard leser.fertig else { throw Fehler.unverstaendlich }
    return try pruefen(wert)
  }

  /// Wie man Zahlen auf Deutsch schreibt: 1.234,5.
  static func deutsch(_ wert: Decimal) -> String {
    var ungerundet = wert
    var gerundet = Decimal()
    NSDecimalRound(&gerundet, &ungerundet, 10, .plain)
    var text = "\(gerundet)"
    let negativ = text.hasPrefix("-")
    if negativ { text.removeFirst() }
    let teile = text.split(separator: ".", omittingEmptySubsequences: false)
    var ganz = String(teile[0])
    var stelle = ganz.count - 3
    while stelle > 0 {
      ganz.insert(".", at: ganz.index(ganz.startIndex, offsetBy: stelle))
      stelle -= 3
    }
    var nach = teile.count > 1 ? String(teile[1]) : ""
    while nach.hasSuffix("0") { nach.removeLast() }
    let zahl = nach.isEmpty ? ganz : ganz + "," + nach
    return negativ && zahl != "0" ? "-" + zahl : zahl
  }

  // MARK: Zerlegen

  private enum Zeichen: Equatable {
    case zahl(Decimal)
    case rechnen(Character)
    case prozent, auf, zu
  }

  private static func zerlegen(_ roh: String) throws -> [Zeichen] {
    var text = roh.lowercased()
    // So schreibt die KI Rechnungen auch manchmal.
    for (wort, ersatz) in [
      ("geteilt durch", "/"), ("prozent", "%"), ("plus", "+"), ("minus", "-"), ("mal", "*"), ("von", "*"),
      ("**", "^"), ("hoch", "^"), ("²", "^2"), ("³", "^3"), ("euro", ""), ("€", ""), ("$", ""), ("×", "*"), ("·", "*"), ("÷", "/"), ("−", "-"), ("–", "-"), ("x", "*"),
      (":", "/"),
    ] {
      text = text.replacingOccurrences(of: wort, with: ersatz)
    }
    text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    while text.hasSuffix("=") || text.hasSuffix("?") { text.removeLast() }

    var ergebnis: [Zeichen] = []
    var zahl = ""
    func abschliessen() throws {
      guard !zahl.isEmpty else { return }
      ergebnis.append(.zahl(try lesen(zahl)))
      zahl = ""
    }
    for zeichen in text {
      if zeichen.isASCII && zeichen.isNumber || zeichen == "." || zeichen == "," {
        zahl.append(zeichen)
        continue
      }
      try abschliessen()
      switch zeichen {
      case "+", "-", "*", "/", "^": ergebnis.append(.rechnen(zeichen))
      case "%": ergebnis.append(.prozent)
      case "(": ergebnis.append(.auf)
      case ")": ergebnis.append(.zu)
      default: guard zeichen.isWhitespace else { throw Fehler.unverstaendlich }
      }
    }
    try abschliessen()
    guard !ergebnis.isEmpty else { throw Fehler.unverstaendlich }
    return ergebnis
  }

  /// "1.234,5", "1,234.5", "3,5", "3.5" und "1.000" richtig lesen.
  private static func lesen(_ roh: String) throws -> Decimal {
    var zahl = roh
    let punkte = zahl.filter { $0 == "." }.count
    let kommas = zahl.filter { $0 == "," }.count
    if punkte > 0, kommas > 0 {
      // Das letzte Zeichen trennt die Nachkommastellen, die anderen die Tausender.
      let komma = zahl.lastIndex(of: ",")! > zahl.lastIndex(of: ".")!
      zahl = zahl.filter { $0 != (komma ? "." : ",") }.replacingOccurrences(of: ",", with: ".")
    } else if kommas > 1 {
      zahl = zahl.filter { $0 != "," }
    } else if kommas == 1 {
      zahl = zahl.replacingOccurrences(of: ",", with: ".")
    } else if punkte > 0 {
      // Deutsch: 1.000 ist tausend. 0.125 und 3.5 sind Kommazahlen.
      let gruppen = zahl.split(separator: ".", omittingEmptySubsequences: false)
      let tausender =
        gruppen.dropFirst().allSatisfy { $0.count == 3 } && (1...3).contains(gruppen[0].count) && gruppen[0] != "0"
      if tausender { zahl = gruppen.joined() } else if punkte > 1 { throw Fehler.unverstaendlich }
    }
    guard zahl.contains(where: \.isNumber), zahl.filter(\.isNumber).count <= 30,
      let wert = Decimal(string: zahl, locale: Locale(identifier: "en_US_POSIX"))
    else { throw Fehler.unverstaendlich }
    return wert
  }

  private static func pruefen(_ wert: Decimal) throws -> Decimal {
    guard wert.isFinite, abs(wert) < Decimal(sign: .plus, exponent: 30, significand: 1) else { throw Fehler.zuGross }
    return wert
  }

  // MARK: Rechnen

  /// Ganze Hochzahlen rechnet es genau, gebrochene (Wurzeln) auf etwa 15 Stellen.
  private static func hoch(_ basis: Decimal, _ exponent: Decimal) throws -> Decimal {
    guard abs(exponent) <= 1000 else { throw Fehler.zuGross }
    var ungerundet = exponent
    var ganz = Decimal()
    NSDecimalRound(&ganz, &ungerundet, 0, .plain)
    if basis == 0, exponent < 0 { throw Fehler.durchNull }
    guard ganz == exponent else {
      let wert = Foundation.pow(NSDecimalNumber(decimal: basis).doubleValue, NSDecimalNumber(decimal: exponent).doubleValue)
      guard !wert.isNaN else { throw Fehler.unverstaendlich }
      guard wert.magnitude < 1e30 else { throw Fehler.zuGross }
      return Decimal(wert)
    }
    var wert: Decimal = 1
    for _ in 0..<abs(NSDecimalNumber(decimal: ganz).intValue) { wert = try pruefen(wert * basis) }
    return exponent < 0 ? try pruefen(1 / wert) : wert
  }

  private struct Leser {
    private let zeichen: [Zeichen]
    private var stelle = 0

    init(_ zeichen: [Zeichen]) { self.zeichen = zeichen }

    var fertig: Bool { stelle == zeichen.count }
    private var naechstes: Zeichen? { fertig ? nil : zeichen[stelle] }

    private mutating func nimm(_ art: Character...) -> Character? {
      guard case .rechnen(let z) = naechstes, art.contains(z) else { return nil }
      stelle += 1
      return z
    }

    /// "200 + 15 %" heißt wie beim Taschenrechner: 15 Prozent mehr.
    mutating func summe(tiefe: Int) throws -> (wert: Decimal, prozent: Bool) {
      var links = try produkt(tiefe: tiefe)
      while let art = nimm("+", "-") {
        let rechts = try produkt(tiefe: tiefe)
        let dazu = rechts.prozent ? links.wert * rechts.wert : rechts.wert
        links = (try Rechner.pruefen(art == "+" ? links.wert + dazu : links.wert - dazu), false)
      }
      return links
    }

    private mutating func produkt(tiefe: Int) throws -> (wert: Decimal, prozent: Bool) {
      var links = try faktor(tiefe: tiefe)
      while let art = nimm("*", "/") {
        let rechts = try faktor(tiefe: tiefe)
        if art == "/" {
          guard rechts.wert != 0 else { throw Fehler.durchNull }
          links = (try Rechner.pruefen(links.wert / rechts.wert), false)
        } else {
          links = (try Rechner.pruefen(links.wert * rechts.wert), false)
        }
      }
      return links
    }

    private mutating func faktor(tiefe: Int) throws -> (wert: Decimal, prozent: Bool) {
      guard tiefe < 40 else { throw Fehler.unverstaendlich }
      if let vorzeichen = nimm("+", "-") {
        let wert = try faktor(tiefe: tiefe + 1)
        return (vorzeichen == "-" ? -wert.wert : wert.wert, wert.prozent)
      }
      var wert: Decimal
      switch naechstes {
      case .zahl(let zahl):
        stelle += 1
        wert = zahl
      case .auf:
        stelle += 1
        wert = try summe(tiefe: tiefe + 1).wert
        guard naechstes == .zu else { throw Fehler.unverstaendlich }
        stelle += 1
      default:
        throw Fehler.unverstaendlich
      }
      var prozent = false
      if naechstes == .prozent {
        stelle += 1
        wert /= 100
        prozent = true
      }
      // Rechts vor links, und das Vorzeichen davor gilt erst danach: -2^2 ist -4.
      guard nimm("^") != nil else { return (wert, prozent) }
      return (try Rechner.hoch(wert, faktor(tiefe: tiefe + 1).wert), false)
    }
  }
}
