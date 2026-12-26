// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Die feste Anweisung an die KI. Der Text steht in App/Texte/Anweisung.txt.
enum Anweisung {
  static func ausfuellen(
    _ vorlage: String, appName: String, heute: Date, zeitzone: TimeZone = .current,
    werkzeuge: [Werkzeug] = [], eigene: String = ""
  ) -> String {
    let datum = DateFormatter()
    datum.locale = Locale(identifier: "de_DE")
    datum.timeZone = zeitzone
    datum.dateFormat = "EEEE, d. MMMM yyyy"
    // Der Teil zwischen zwei Marken gilt nur, wenn es die Werkzeuge gibt. Von einem, das
    // ausgeschaltet ist, darf nichts dastehen, sonst ruft die KI es trotzdem auf.
    let namen = Set(werkzeuge.map(\.name))
    var text = vorlage
    for (marke, gilt) in [
      ("MIT_WERKZEUGEN", !namen.isEmpty), ("OHNE_WERKZEUGE", namen.isEmpty),
      ("MIT_WEBSUCHE", namen.contains("websuche")), ("MIT_WETTER", namen.contains("wetter")),
      ("MIT_RECHNER", namen.contains("rechner")), ("OHNE_RECHNER", !namen.contains("rechner")),
      ("MIT_SCHRITTE", namen.contains("pruefen")),
    ] {
      while !gilt, let anfang = text.range(of: "{\(marke)}"), let ende = text.range(of: "{/\(marke)}") {
        text.removeSubrange(anfang.lowerBound..<ende.upperBound)
      }
      text = text.replacingOccurrences(of: "{\(marke)}", with: "").replacingOccurrences(of: "{/\(marke)}", with: "")
    }
    text =
      text
      .replacingOccurrences(of: "{APP_NAME}", with: appName)
      .replacingOccurrences(of: "{DATUM}", with: datum.string(from: heute))
    while text.contains("\n\n\n") { text = text.replacingOccurrences(of: "\n\n\n", with: "\n\n") }
    text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    let wunsch = eigene.trimmingCharacters(in: .whitespacesAndNewlines)
    return wunsch.isEmpty ? text : text + "\n\nDas wünscht sich die Person, mit der du schreibst:\n" + wunsch
  }
}
