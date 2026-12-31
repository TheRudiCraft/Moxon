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

  /// Zwei getrennte Fragen: Bekäme Schnell beim Merken auch die Liste, schriebe es sie ab.
  static let merken = """
    Du liest eine Nachricht, die eine Person an einen Chat-Assistenten geschrieben hat. Steht darin \
    etwas Dauerhaftes über diese Person selbst, zum Beispiel Name, Beruf, Familie, Haustiere, \
    Wohnort, Essen, Allergien, Gewohnheiten, Vorlieben, wie man sie anreden soll, oder etwas, das sie \
    ausdrücklich gemerkt haben will, dann antworte mit einer Zeile je Sache:
    MERKEN: ein kurzer Satz über die Person
    Fragen, Aufträge, Stimmungen, Einmaliges, Beschwerden von heute, Passwörter und Karten- oder \
    Kontonummern zählen nicht. Steht nichts Dauerhaftes darin, antworte genau mit NICHTS.
    """

  static let vergessen = """
    Du führst die Merkliste eines Chat-Assistenten. Die Person will etwas davon löschen lassen oder \
    hat etwas geschrieben, das einen Eintrag ungültig macht. Antworte nur mit den Nummern der \
    betroffenen Einträge in diesem Format:
    VERGESSEN: Nummer
    Betrifft nichts davon einen Eintrag, antworte genau mit NICHTS.
    """

  /// Nur Nachrichten, in denen die Person von sich spricht oder etwas merken lassen will. So kostet
  /// die Frage nach dem Himmel nichts und kann nichts falsch merken.
  static func lohntSich(_ nachricht: String) -> Bool {
    enthaelt(nachricht, ["ich", "mein", "meine", "meinen", "meinem", "meiner", "mir", "mich", "wir", "unser", "unsere", "merk", "merke", "vergiss"])
  }

  /// Nur dann wird nach dem Vergessen gefragt.
  static func klingtNachLoeschen(_ nachricht: String) -> Bool {
    enthaelt(nachricht, ["vergiss", "vergessen", "lösch", "lösche", "streich", "streiche", "nicht", "kein", "keine", "mehr", "umgezogen", "gezogen", "getrennt", "gewechselt"])
  }

  private static func enthaelt(_ text: String, _ woerter: Set<String>) -> Bool {
    text.lowercased().split { !$0.isLetter }.contains { woerter.contains(String($0)) }
  }

  static func kurz(_ nachricht: String) -> String { String(nachricht.prefix(1500)) }

  static func loeschfrage(_ nachricht: String, liste: [Notizliste.Eintrag]) -> String {
    let bisher = liste.map { "\($0.id). \($0.text)" }.joined(separator: "\n")
    return "Liste:\n\(bisher)\n\nNachricht:\n\(kurz(nachricht))"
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
