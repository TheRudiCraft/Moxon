// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Wetterdaten von Open-Meteo, frei und ohne Anmeldung.
@MainActor
final class Wetter: Plugin {
  let kennung = "wetter"
  let name = "Wetter"
  let symbol = "cloud.sun"
  let zweck = "Kennt das Wetter jetzt und für die nächsten sieben Tage."
  let daten = "Der Ort, nach dem du fragst, geht an Open-Meteo."
  let vonAnfangAn = true
  let werkzeuge = [Werkzeugliste.wetter]

  func ausfuehren(_ aufruf: Werkzeugaufruf, _ lage: Pluginlage) async -> Werkzeugergebnis {
    guard let ort = aufruf.text("ort") else { return .fehler("Es fehlt der Ort. Frag danach.") }
    lage.melden("Schaut nach dem Wetter in \(ort)")
    do {
      let orte = try await Abruf.json(
        "https://geocoding-api.open-meteo.com/v1/search",
        ["name": Wetterbericht.suchname(ort), "count": "1", "language": "de"], als: Wetterbericht.Orte.self)
      guard let gefunden = orte.results?.first else {
        return .fehler("Den Ort \"\(ort)\" kennt der Wetterdienst nicht. Frag nach, welcher gemeint ist.")
      }
      let tage = min(7, max(1, aufruf.zahl("tage") ?? 3))
      let daten = try await Abruf.json(
        "https://api.open-meteo.com/v1/forecast", Wetterbericht.angaben(gefunden, tage: tage),
        als: Wetterbericht.Daten.self)
      lage.melden("Wetter in \(gefunden.name) geholt")
      return Werkzeugergebnis(
        text: Wetterbericht.text(daten, gefunden),
        quellen: [
          Quelle(
            titel: "Wetterdaten für \(gefunden.name)", adresse: URL(string: "https://open-meteo.com/")!,
            lizenz: "CC BY 4.0")
        ])
    } catch {
      return Abruf.gescheitert(error, "Der Wetterdienst")
    }
  }
}
