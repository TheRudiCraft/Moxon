// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Nach einer Antwort fragt die App die geladene KI in einem eigenen kleinen Schritt, was aus der
/// Nachricht gemerkt oder vergessen werden soll. Das kleine Modell ruft dafür in der Antwort selbst
/// kein Werkzeug auf, behauptet aber gern, es habe sich etwas gemerkt. So ändert sich auch nichts an
/// der Anweisung und den Entscheidungen beim Suchen und Rechnen.
enum Merkauszug {
  static let token = 80

  static let anweisung = """
    Du führst die Merkliste eines Chat-Assistenten über die Person, die ihm schreibt. Du liest eine \
    Nachricht dieser Person und antwortest nur mit Zeilen in diesem Format:
    MERKEN: ein kurzer Satz über die Person
    VERGESSEN: Nummer
    NICHTS
    Merken sollst du nur Dauerhaftes über die Person selbst, zum Beispiel Name, Beruf, Familie, \
    Haustiere, Wohnort, Essen, Allergien, Vorlieben, wie man sie anreden soll, oder was sie \
    ausdrücklich merken lassen will. Nie Fragen, Aufträge, Stimmungen, Einmaliges, Krankheiten von \
    heute, Passwörter, Zahlen von Karten oder Konten und nichts, was schon auf der Liste steht. \
    VERGESSEN nimmst du, wenn die Person etwas löschen lassen will oder etwas auf der Liste nicht mehr \
    stimmt. Steht nichts davon in der Nachricht, antworte genau mit NICHTS.
    """

  static func frage(_ nachricht: String, liste: [Notizliste.Eintrag]) -> String {
    let bisher = liste.isEmpty ? "nichts" : liste.map { "\($0.id). \($0.text)" }.joined(separator: "\n")
    return "Schon auf der Liste:\n\(bisher)\n\nNachricht:\n\(String(nachricht.prefix(1500)))"
  }

  struct Ergebnis: Equatable {
    var merken: [String] = []
    var vergessen: [Int] = []
    var istLeer: Bool { merken.isEmpty && vergessen.isEmpty }
  }

  /// Nimmt nur, was genau dem Format folgt. Alles andere zählt nicht.
  static func lesen(_ antwort: String) -> Ergebnis {
    var ergebnis = Ergebnis()
    for zeile in antwort.split(whereSeparator: \.isNewline) {
      let roh = zeile.trimmingCharacters(in: CharacterSet(charactersIn: " \t*-`"))
      if let rest = nach("MERKEN:", roh), ergebnis.merken.count < 3 {
        let satz = rest.trimmingCharacters(in: CharacterSet(charactersIn: " \t\"„“*"))
        if !satz.isEmpty, satz.uppercased() != "NICHTS" { ergebnis.merken.append(satz) }
      } else if let rest = nach("VERGESSEN:", roh) {
        ergebnis.vergessen += rest.split { !$0.isNumber }.compactMap { Int($0) }.prefix(3)
      }
    }
    return ergebnis
  }

  private static func nach(_ wort: String, _ zeile: String) -> String? {
    guard zeile.uppercased().hasPrefix(wort) else { return nil }
    return String(zeile.dropFirst(wort.count))
  }
}
