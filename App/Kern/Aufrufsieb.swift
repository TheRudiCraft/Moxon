// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Manchmal fehlt vor einem Werkzeugaufruf das Anfangszeichen, dann stünde er als Text in der
/// Antwort. Solange der Anfang noch ein Aufruf sein könnte, hält das Sieb ihn zurück. Es geht
/// dabei nie etwas verloren: Ist es doch Text, kommt er vollständig heraus, spätestens am Ende.
struct Aufrufsieb {
  private let anfaenge: [String]
  private let websuche: Bool
  /// Was noch zurückgehalten wird.
  private(set) var zurueck = ""

  /// Ohne Werkzeuge hält es nichts zurück.
  var aktiv: Bool { !anfaenge.isEmpty }

  init(werkzeuge: [String]) {
    // Manche Aufrufe kommen wie Programmcode mit runden Klammern, und "pruefen" auch mit Umlaut.
    let namen = werkzeuge + (werkzeuge.contains("pruefen") ? ["prüfen"] : [])
    anfaenge = werkzeuge.isEmpty ? [] : ["call:"] + namen.flatMap { [$0 + "{", $0 + "("] }
    websuche = werkzeuge.contains("websuche")
  }

  /// Gibt zurück, was in die Antwort darf, oder den Aufruf, der sich herausgestellt hat.
  mutating func nimm(_ text: String) -> (text: String, aufruf: String?) {
    guard aktiv else { return (text, nil) }
    zurueck += text
    let kopf = String(zurueck.drop(while: \.isWhitespace))
    if let passt = anfaenge.first(where: { kopf.hasPrefix($0) }) {
      zurueck = ""
      return ("", (passt == "call:" ? "" : "call:") + kopf)
    }
    if anfaenge.contains(where: { $0.hasPrefix(kopf) })
      || websuche && kopf.trimmingCharacters(in: .whitespacesAndNewlines) == "websuche"
    {
      return ("", nil)
    }
    defer { zurueck = "" }
    return (zurueck, nil)
  }

  /// Der Text war doch etwas anderes und kommt nicht in die Antwort.
  mutating func verwerfen() { zurueck = "" }
}
