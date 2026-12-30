// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Die feste Anweisung an die KI. Der Text steht in App/Texte/Anweisung.txt.
enum Anweisung {
  /// So steht ein Tag in der Anweisung: „Mittwoch, 30. Dezember 2026“.
  static func datumsform(_ zeitzone: TimeZone) -> DateFormatter {
    let datum = DateFormatter()
    datum.locale = Locale(identifier: "de_DE")
    datum.timeZone = zeitzone
    datum.dateFormat = "EEEE, d. MMMM yyyy"
    return datum
  }

  static func ausfuellen(
    _ vorlage: String, appName: String, heute: Date, zeitzone: TimeZone = .current,
    werkzeuge: [Werkzeug] = [], eigene: String = "", notrufWoertlich: Bool = true,
    gemerkt: String? = nil
  ) -> String {
    let datum = datumsform(zeitzone)
    // Der Teil zwischen zwei Marken gilt nur, wenn es die Werkzeuge gibt. Von einem, das
    // ausgeschaltet ist, darf nichts dastehen, sonst ruft die KI es trotzdem auf.
    let namen = Set(werkzeuge.map(\.name))
    var text = notrufsatz(vorlage, woertlich: notrufWoertlich)
    for (marke, gilt) in [
      ("MIT_WERKZEUGEN", !namen.isEmpty), ("OHNE_WERKZEUGE", namen.isEmpty),
      ("MIT_WEBSUCHE", namen.contains("websuche")), ("MIT_WETTER", namen.contains("wetter")),
      ("MIT_RECHNER", namen.contains("rechner")), ("OHNE_RECHNER", !namen.contains("rechner")),
      ("MIT_SCHRITTE", namen.contains("pruefen")), ("MIT_MERKEN", namen.contains("merken")),
      ("MIT_RUECKBLICK", namen.contains("chats_suchen")),
    ] {
      text = abschnitt(text, marke, gilt)
    }
    text =
      text
      .replacingOccurrences(of: "{APP_NAME}", with: appName)
      .replacingOccurrences(of: "{DATUM}", with: datum.string(from: heute))
    while text.contains("\n\n\n") { text = text.replacingOccurrences(of: "\n\n\n", with: "\n\n") }
    text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    // Ganz hinten, damit sich beim Merken möglichst wenig vom Anfang ändert.
    if let gemerkt, namen.contains("merken") { text += "\n\n" + gemerkt }
    let wunsch = eigene.trimmingCharacters(in: .whitespacesAndNewlines)
    return wunsch.isEmpty ? text : text + "\n\nDas wünscht sich die Person, mit der du schreibst:\n" + wunsch
  }

  /// Lässt von den beiden Sätzen zum Notfall nur den stehen, den das Modell bekommt.
  static func notrufsatz(_ vorlage: String, woertlich: Bool) -> String {
    abschnitt(abschnitt(vorlage, "MIT_NOTRUFSATZ", woertlich), "OHNE_NOTRUFSATZ", !woertlich)
  }

  private static func abschnitt(_ vorlage: String, _ marke: String, _ gilt: Bool) -> String {
    var text = vorlage
    while !gilt, let anfang = text.range(of: "{\(marke)}"), let ende = text.range(of: "{/\(marke)}") {
      text.removeSubrange(anfang.lowerBound..<ende.upperBound)
    }
    return text.replacingOccurrences(of: "{\(marke)}", with: "").replacingOccurrences(of: "{/\(marke)}", with: "")
  }
}
