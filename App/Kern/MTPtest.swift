// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Misst, ob MTP auch auf dem heißen iPhone schneller ist. Läufe mit und ohne wechseln sich ab,
/// ohne Pause zum Abkühlen, bis beide oft genug heiß gelaufen sind.
enum MTPtest {
  /// So viele Läufe je Fassung müssen heiß begonnen haben, dann ist genug gemessen.
  static let heisseLaeufe = 4
  /// Wird das iPhone nicht heiß, ist nach so vielen Läufen Schluss.
  static let hoechstens = 32
  /// So viele Token schreibt jeder Lauf.
  static let token = 400

  /// Wie warm das iPhone beim Start eines Laufs war.
  enum Zustand: String, Codable, CaseIterable, Sendable {
    case kuehl, warm, heiss

    var name: String {
      switch self {
      case .kuehl: "kühl"
      case .warm: "leicht warm"
      case .heiss: "heiß"
      }
    }
  }

  struct Lauf: Codable, Equatable, Sendable {
    var mit: Bool
    var zustand: Zustand
    /// Token je Sekunde beim Schreiben.
    var schreiben: Double?
    /// Nur mit MTP: so viele Wörter geraten, so viele davon galten.
    var geraten = 0
    var getroffen = 0
    var waermeEnde = ""
    var fehler: String?

    var gilt: Bool { fehler == nil && schreiben != nil }
  }

  struct Zeile: Equatable {
    let zustand: Zustand
    let mit: Bool
    let schreiben: Double
    let niedrigster: Double
    let hoechster: Double
    let laeufe: Int
    /// Anteil richtig geratener Wörter, nur mit MTP.
    let richtig: Double?

    var name: String { "\(zustand.name), \(mit ? "mit" : "ohne")" }
  }

  /// Ohne, mit, mit, ohne und wieder von vorn: So läuft keine Fassung immer auf dem wärmeren iPhone.
  static func mit(_ stelle: Int) -> Bool { stelle % 4 == 1 || stelle % 4 == 2 }

  /// Ob nach diesen Läufen noch einer kommt.
  static func weiter(_ laeufe: [Lauf]) -> Bool {
    if laeufe.count >= hoechstens { return false }
    // Zweimal hintereinander gescheitert: Dann klappt es auch beim dritten Mal nicht.
    if laeufe.count >= 2, laeufe.suffix(2).allSatisfy({ !$0.gilt }) { return false }
    return [false, true].contains { fassung in
      laeufe.filter { $0.gilt && $0.zustand == .heiss && $0.mit == fassung }.count < heisseLaeufe
    }
  }

  /// Je Wärme eine Zeile ohne und eine mit MTP. Läufe ohne Messwert zählen nicht.
  static func zeilen(_ laeufe: [Lauf]) -> [Zeile] {
    Zustand.allCases.flatMap { zustand in
      [false, true].compactMap { fassung in
        let eigene = laeufe.filter { $0.gilt && $0.zustand == zustand && $0.mit == fassung }
        let werte = eigene.compactMap(\.schreiben)
        guard let mitte = Tempotest.mitte(werte), let unten = werte.min(), let oben = werte.max() else { return nil }
        let geraten = eigene.reduce(0) { $0 + $1.geraten }
        return Zeile(
          zustand: zustand, mit: fassung, schreiben: mitte, niedrigster: unten, hoechster: oben, laeufe: werte.count,
          richtig: geraten > 0 ? Double(eigene.reduce(0) { $0 + $1.getroffen }) / Double(geraten) : nil)
      }
    }
  }

  /// Gewertet wird das heiße iPhone, so läuft es im Alltag.
  static func fazit(_ laeufe: [Lauf]) -> String {
    let heiss = zeilen(laeufe).filter { $0.zustand == .heiss }
    guard let ohne = heiss.first(where: { !$0.mit }), let mit = heiss.first(where: \.mit) else {
      return "Noch keine heißen Läufe mit und ohne MTP."
    }
    let unterschied = Int(((mit.schreiben / ohne.schreiben - 1) * 100).rounded())
    var text = "Heiß schreibt es mit MTP \(zahl(mit.schreiben)) Token/s, ohne \(zahl(ohne.schreiben)). "
    text += unterschied == 0 ? "Das ist gleich schnell." : "Mit MTP also \(abs(unterschied)) % \(unterschied > 0 ? "schneller" : "langsamer")."
    if min(ohne.laeufe, mit.laeufe) < heisseLaeufe {
      text += " Es sind noch zu wenige heiße Läufe für ein sicheres Urteil."
    } else if mit.niedrigster > ohne.hoechster || ohne.niedrigster > mit.hoechster {
      text += " Das ist sicher, die Läufe überschneiden sich nicht."
    } else {
      text += " Sicher ist das nicht, die Läufe überschneiden sich."
    }
    return text
  }

  static func zahl(_ wert: Double) -> String {
    String(format: "%.1f", wert).replacingOccurrences(of: ".", with: ",")
  }

  static func prozent(_ anteil: Double) -> String { "\(Int((anteil * 100).rounded())) %" }

  static func bericht(_ laeufe: [Lauf]) -> String {
    var bericht = [fazit(laeufe), "", "Wärme beim Start: Token/s (von, bis), Läufe, richtig geraten"]
    bericht += zeilen(laeufe).map {
      "\($0.name): \(zahl($0.schreiben)) (\(zahl($0.niedrigster)), \(zahl($0.hoechster))), \($0.laeufe)"
        + ($0.richtig.map { ", \(prozent($0))" } ?? "")
    }
    bericht += ["", "Einzeln in der gemessenen Reihenfolge:"]
    bericht += laeufe.enumerated().map { stelle, lauf in
      "\(stelle + 1). \(lauf.mit ? "mit" : "ohne"): \(lauf.schreiben.map(zahl) ?? "-"), \(lauf.zustand.name), "
        + "nachher \(lauf.waermeEnde)" + (lauf.fehler.map { ", FEHLER: \($0)" } ?? "")
    }
    return bericht.joined(separator: "\n")
  }
}
