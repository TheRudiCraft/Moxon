// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Misst für ein MoE-Modell, mit wie vielen Kernen und welchem Gesprächsspeicher es am schnellsten
/// ist. Jede Einstellung mehrmals und abwechselnd, weil das iPhone beim Messen warm wird und dann
/// drosselt: Ein einzelner Lauf sagt deshalb wenig.
enum Kerntest {
  struct Einstellung: Codable, Hashable, Sendable {
    let kerne: Int
    let genauigkeit: Modell.Genauigkeit

    var name: String { "\(kerne) Kerne, \(genauigkeit.name)" }
  }

  static let runden = 3
  /// So viele Token schreibt jeder Lauf, damit alle gleich viel zu tun haben.
  static let token = 200

  /// Der Gesprächsspeicher im normalen Test, und mit dem Schalter alle Stufen.
  static func stufen(alle: Bool) -> [Modell.Genauigkeit] { alle ? [.voll, .acht, .fuenf, .vier] : [.acht, .vier] }

  static func einstellungen(alle: Bool) -> [Einstellung] {
    stufen(alle: alle).flatMap { genauigkeit in [2, 4, 6].map { Einstellung(kerne: $0, genauigkeit: genauigkeit) } }
  }

  /// Ob die Läufe aus dem großen Test stammen. Er beginnt mit voller Genauigkeit.
  static func alleStufen(_ laeufe: [Lauf]) -> Bool {
    laeufe.contains { !stufen(alle: false).contains($0.einstellung.genauigkeit) }
  }

  static let frage =
    "Erklär mir ausführlich, wie ein Viertaktmotor funktioniert. Schreib zu jedem der vier Takte einen eigenen Absatz mit mindestens fünf Sätzen. Danach erklär in zwei weiteren Absätzen die Unterschiede zwischen Benzin- und Dieselmotor."

  /// Jede Runde in anderer Folge: vorwärts, rückwärts und ab der Mitte. So läuft keine
  /// Einstellung immer auf dem kühlen oder immer auf dem warmen iPhone.
  static func reihenfolge(alle: Bool) -> [(einstellung: Einstellung, runde: Int)] {
    let einstellungen = einstellungen(alle: alle)
    let halb = einstellungen.count / 2
    let folgen = [einstellungen, einstellungen.reversed(), Array(einstellungen[halb...] + einstellungen[..<halb])]
    return (0..<runden).flatMap { runde in folgen[runde % folgen.count].map { (einstellung: $0, runde: runde + 1) } }
  }

  struct Lauf: Codable, Equatable, Sendable {
    var einstellung: Einstellung
    var runde: Int
    /// Token je Sekunde beim Schreiben.
    var schreiben: Double?
    /// Token je Sekunde beim Lesen der Frage, ohne Denken.
    var lesen: Double?
    var waermeStart = ""
    var waermeEnde = ""
    var fehler: String?
    /// Was geschrieben wurde, abgeschnitten nach `token` Token.
    var antwort: String?
    /// Alle Messwerte in einer Zeile.
    var messung: String?
  }

  /// Eine Prüffrage je Stufe des Gesprächsspeichers, damit man die Qualität sieht.
  struct Pruefung: Codable, Equatable, Sendable {
    var genauigkeit: Modell.Genauigkeit
    var name: String
    var frage: String
    var antwort = ""
    var messung: String?
    var fehler: String?

    /// Ob die Antwort stimmt. `nil`, wenn man das nicht selbst prüfen kann.
    var richtig: Bool? {
      guard fehler == nil else { return nil }
      switch name {
      case "Rechnen": return Tempotest.zugRichtig(antwort)
      // Zugnummer, Platz und die Summe der Tickets.
      case "Zahlen merken": return ["4827", "61", "81"].allSatisfy { antwort.contains($0) }
      default: return nil
      }
    }
  }

  /// Je Stufe des Gesprächsspeichers, wie viele prüfbare Fragen richtig waren.
  static func qualitaet(_ pruefungen: [Pruefung]) -> String? {
    let teile = stufen(alle: true).compactMap { genauigkeit -> String? in
      let urteile = pruefungen.filter { $0.genauigkeit == genauigkeit }.compactMap(\.richtig)
      guard !urteile.isEmpty else { return nil }
      return "\(genauigkeit.name) \(urteile.filter { $0 }.count) von \(urteile.count)"
    }
    return teile.isEmpty ? nil : "Prüffragen richtig: " + teile.joined(separator: ", ") + "."
  }

  static let pruefToken = 700
  static let prueffragen: [(name: String, frage: String)] = [
    ("Rechnen", Tempotest.zugfrage),
    (
      "Zahlen merken",
      "Merk dir: Am 14. März fuhr Anna um 16:45 Uhr mit dem Zug 4827 nach Freiburg. Sie saß in Wagen 7 auf Platz 61, das Ticket kostete 38,90 €. Ihr Bruder Tom kam erst um 19:12 Uhr mit dem Zug 4872 an und zahlte 42,10 €. Nenne mir Annas Zugnummer, Wagen und Platz, und rechne aus, was beide Tickets zusammen gekostet haben."
    ),
    (
      "Deutsch",
      "Schreib eine freundliche, aber bestimmte E-Mail an meinen Vermieter: Die Heizung ist seit drei Tagen ausgefallen, und ich möchte, dass bis Freitag jemand kommt."
    ),
  ]

  struct Zeile: Equatable {
    let einstellung: Einstellung
    /// Der mittlere Wert über alle Läufe.
    let schreiben: Double
    let niedrigster: Double
    let hoechster: Double
    let lesen: Double?
    let laeufe: Int
  }

  /// Je Einstellung eine Zeile, in fester Reihenfolge. Läufe ohne Messwert zählen nicht.
  static func zeilen(_ laeufe: [Lauf]) -> [Zeile] {
    einstellungen(alle: true).compactMap { einstellung in
      let eigene = laeufe.filter { $0.einstellung == einstellung && $0.fehler == nil }
      let werte = eigene.compactMap(\.schreiben)
      guard let mitte = Tempotest.mitte(werte), let unten = werte.min(), let oben = werte.max() else { return nil }
      return Zeile(
        einstellung: einstellung, schreiben: mitte, niedrigster: unten, hoechster: oben,
        lesen: Tempotest.mitte(eigene.compactMap(\.lesen)), laeufe: werte.count)
    }
  }

  /// Nur wenn selbst der schlechteste Lauf der besten Einstellung schneller war als der beste Lauf
  /// jeder anderen, ist es ein Sieg. Sonst liegt der Abstand in der Schwankung.
  static func fazit(_ laeufe: [Lauf]) -> String {
    let zeilen = zeilen(laeufe)
    guard zeilen.count == einstellungen(alle: alleStufen(laeufe)).count, zeilen.allSatisfy({ $0.laeufe >= runden }),
      let beste = zeilen.max(by: { $0.schreiben < $1.schreiben })
    else { return "Noch nicht alle Läufe fertig." }
    let gleichauf = zeilen.filter { $0.einstellung != beste.einstellung && $0.hoechster >= beste.niedrigster }
    let kopf = "Beim Schreiben im Mittel am schnellsten: \(beste.einstellung.name) mit \(zahl(beste.schreiben)) Token/s."
    if gleichauf.isEmpty { return kopf + " Klar vorn, jeder Lauf war schneller als alle anderen Einstellungen." }
    return kopf + " Kein klarer Sieger, in den Läufen gleichauf: "
      + gleichauf.map(\.einstellung.name).joined(separator: "; ") + "."
  }

  static func zahl(_ wert: Double) -> String {
    String(format: "%.1f", wert).replacingOccurrences(of: ".", with: ",")
  }

  static func bericht(_ laeufe: [Lauf]) -> String {
    var bericht = [fazit(laeufe), "", "Einstellung: Schreiben (von, bis), Lesen, Läufe"]
    bericht += zeilen(laeufe).map {
      "\($0.einstellung.name): \(zahl($0.schreiben)) (\(zahl($0.niedrigster)), \(zahl($0.hoechster))), "
        + "\($0.lesen.map(zahl) ?? "-"), \($0.laeufe)"
    }
    bericht += ["", "Einzeln in der gemessenen Reihenfolge:"]
    bericht += laeufe.map { lauf in
      "\(lauf.einstellung.name), Runde \(lauf.runde): Schreiben \(lauf.schreiben.map(zahl) ?? "-"), "
        + "Lesen \(lauf.lesen.map(zahl) ?? "-"), iPhone vorher \(lauf.waermeStart), nachher \(lauf.waermeEnde)"
        + (lauf.fehler.map { ", FEHLER: \($0)" } ?? "")
    }
    return bericht.joined(separator: "\n")
  }

  /// Alles zum Weitergeben: die Messwerte, die Antworten auf die Prüffragen nebeneinander und jede
  /// Antwort aus dem Tempotest.
  static func datei(kopf: String, _ laeufe: [Lauf], _ pruefungen: [Pruefung]) -> String {
    var teile = [kopf, bericht(laeufe)] + [qualitaet(pruefungen)].compactMap { $0 } + ["", "===== Prüffragen ====="]
    for frage in prueffragen {
      teile += ["", "--- \(frage.name) ---", frage.frage]
      for pruefung in pruefungen where pruefung.name == frage.name {
        let urteil = pruefung.richtig.map { $0 ? "richtig" : "FALSCH" } ?? "selbst ansehen"
        teile += ["", "[\(pruefung.genauigkeit.name), \(urteil)] \(pruefung.messung ?? "")"]
        if let fehler = pruefung.fehler { teile.append("FEHLER: \(fehler)") }
        teile.append(pruefung.antwort)
      }
    }
    teile += ["", "===== Antworten aus dem Tempotest =====", "Frage: \(frage)"]
    for lauf in laeufe {
      teile += ["", "--- \(lauf.einstellung.name), Runde \(lauf.runde) ---", lauf.messung ?? "", lauf.antwort ?? ""]
    }
    return teile.joined(separator: "\n")
  }
}
