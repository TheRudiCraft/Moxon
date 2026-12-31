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
    Du liest eine Nachricht, die eine Person an einen Chat-Assistenten geschrieben hat, und suchst \
    darin Dauerhaftes über die Person selbst: Name, Beruf, Familie, Haustiere, Wohnort, Essen, \
    Allergien, Gewohnheiten, Vorlieben, Anrede, oder etwas, das sie ausdrücklich gemerkt haben will. \
    Du beantwortest die Nachricht nicht. Du antwortest nur mit Zeilen, die mit MERKEN: beginnen, oder \
    genau mit NICHTS. Fragen, Aufträge, Stimmungen, Beschwerden von heute, Passwörter und Karten- oder \
    Kontonummern sind nichts Dauerhaftes.

    Beispiele:
    Nachricht: Ich bin Lehrer und habe zwei Hunde.
    MERKEN: Ist Lehrer
    MERKEN: Hat zwei Hunde
    Nachricht: Ich schwimme dreimal die Woche, wie dehne ich mich danach?
    MERKEN: Schwimmt dreimal die Woche
    Nachricht: Ich habe heute schlecht geschlafen.
    NICHTS
    Nachricht: Mein Code wirft einen Fehler, kannst du helfen?
    NICHTS
    Nachricht: Mein PIN ist 4821.
    NICHTS
    """

  static let vergessen = """
    Du führst die Merkliste eines Chat-Assistenten. Du liest die Liste und eine Nachricht der Person. \
    Du beantwortest die Nachricht nicht. Du antwortest nur mit einer Zeile VERGESSEN: und den Nummern \
    der Einträge, die gelöscht werden sollen oder nicht mehr stimmen, sonst genau mit NICHTS.

    Beispiele:
    Liste: 1. Hat einen Hund 2. Arbeitet bei der Post
    Nachricht: Vergiss das mit meinem Job.
    VERGESSEN: 2
    Liste: 1. Spielt Gitarre
    Nachricht: Ich spiele nicht mehr Gitarre, ich habe jetzt ein Klavier.
    VERGESSEN: 1
    Liste: 1. Hat einen Hund
    Nachricht: Ich mag kein Gewitter.
    NICHTS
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

  /// Will die Person nur etwas löschen? Bei einem Umzug dagegen kommt auch Neues dazu.
  static func bittetUmLoeschen(_ nachricht: String) -> Bool {
    enthaelt(nachricht, ["vergiss", "vergessen", "lösch", "lösche", "streich", "streiche"])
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
