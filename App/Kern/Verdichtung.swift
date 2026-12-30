// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Fasst einen langen Chat zusammen, damit er Platz im Gesprächsspeicher behält (Leon, 30.12.2026).
/// Die geladene KI schreibt die Zusammenfassung selbst, nach einer fertigen Antwort, nie mitten in
/// einer. Danach steht sie in der Anweisung, und die Nachrichten bis dahin fallen aus dem Verlauf.
enum Verdichtung {
  /// Ab diesem Anteil des Standard-Gesprächsspeichers wird zusammengefasst.
  static let schwelle = 0.75
  /// Höchstens so viele Token für eine Zusammenfassung.
  static let token = 900

  /// `kontext` ist der Standard des Modells. Musste der Speicher für die letzte Antwort darüber
  /// hinaus wachsen, wird immer zusammengefasst.
  static func braucht(belegt: Int, kontext: Int, gewachsen: Bool = false) -> Bool {
    gewachsen || Double(belegt) >= Double(kontext) * schwelle
  }

  /// Der Stand, auf dem die Zusammenfassung aufbaut: ihr Text und die Nachrichten danach. Gilt nur,
  /// wenn die Stelle `bis` im Verlauf noch vorkommt. Sonst gibt es keine Zusammenfassung, und alle
  /// Nachrichten zählen.
  static func stand(
    _ verlauf: [Nachricht], zusammenfassung: String?, bis: UUID?
  ) -> (text: String?, offen: [Nachricht]) {
    guard let text = zusammenfassung, !text.isEmpty, let bis,
      let stelle = verlauf.firstIndex(where: { $0.id == bis })
    else { return (nil, verlauf) }
    return (text, Array(verlauf[(stelle + 1)...]))
  }

  /// Wie viel Gesprächsspeicher vor der nächsten Frage belegt ist: Anweisung, Zusammenfassung und
  /// alle Nachrichten, die noch nicht zusammengefasst sind.
  static func belegt(_ offen: [Nachricht], zusammenfassung: String?, vorspann: Int) -> Int {
    vorspann + (zusammenfassung.map { Gedaechtnis.schaetzung($0) } ?? 0)
      + offen.reduce(0) { $0 + Gedaechtnis.schaetzung($1) }
  }

  /// Die Anweisung, mit der die KI antwortet. Die bisherige Zusammenfassung steht darin.
  static func anweisung(_ grundtext: String, zusammenfassung: String?) -> String {
    guard let zusammenfassung, !zusammenfassung.isEmpty else { return grundtext }
    return grundtext
      + "\n\nBisher im Gespräch, zusammengefasst. Nutze das, ohne es zu wiederholen:\n" + zusammenfassung
  }

  /// Die Bitte an die KI, den Chat zusammenzufassen.
  static func bitte(bisher: String?) -> String {
    var text =
      "Fasse unser Gespräch bis hierher zusammen. Mit der Zusammenfassung sollst du später weiterhelfen können, ohne das Gespräch noch zu kennen. "
    if bisher != nil {
      text += "Die bisherige Zusammenfassung steht in deinen Anweisungen, nimm alles Wichtige daraus mit. "
    }
    text +=
      "Halte Namen, Zahlen, Daten, Uhrzeiten, Entscheidungen und Wünsche genau fest. Wurde etwas später geändert, nenne nur den neuen Stand. Erfinde nichts. Schreib auf Deutsch in Stichpunkten, höchstens 300 Wörter. Benutze kein Werkzeug und schreib nur die Zusammenfassung."
    return text
  }
}
