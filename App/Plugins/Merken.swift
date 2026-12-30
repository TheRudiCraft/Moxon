// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Die KI merkt sich Dauerhaftes über die Person. Was gemerkt wird, steht sichtbar im Chat und in
/// den Einstellungen unter „Gedächtnis“. In privaten Chats gibt es das Plugin nicht.
@MainActor
final class Merken: Plugin {
  static let kennung: String = "merken"
  let kennung: String = "merken"
  let name = "Gedächtnis"
  let symbol = "brain"
  let zweck = "Merkt sich Dinge über dich für spätere Chats. Ansehen und löschen kannst du sie in den Einstellungen."
  let daten = "Alles bleibt auf dem \(Geraetename.name)."
  let vonAnfangAn = true
  let werkzeuge = [Werkzeugliste.merken, Werkzeugliste.vergessen]

  private let speicher: Merkspeicher

  init(_ speicher: Merkspeicher) { self.speicher = speicher }

  func ausfuehren(_ aufruf: Werkzeugaufruf, _ lage: Pluginlage) async -> Werkzeugergebnis {
    guard lage.darfMerken else { return .fehler("In diesem Chat wird nichts gemerkt.") }
    if aufruf.werkzeug == Werkzeugliste.vergessen.name {
      guard let nummer = aufruf.zahl("nummer"), let weg = speicher.vergessen(nummer) else {
        return .fehler("Diese Nummer gibt es nicht.")
      }
      lage.melden("Vergessen: \(weg.text)")
      return Werkzeugergebnis(text: "Gelöscht: \(weg.text)")
    }
    switch speicher.merken(aufruf.text("text") ?? "") {
    case .gemerkt(let neu):
      lage.melden("Gemerkt: \(neu.text)")
      return Werkzeugergebnis(text: "Gemerkt als Nummer \(neu.id): \(neu.text)")
    case .schonBekannt(let da):
      return Werkzeugergebnis(text: "Das ist schon gemerkt, Nummer \(da.id).")
    case .voll:
      lage.melden("Gedächtnis ist voll")
      return .fehler("Das Gedächtnis ist voll. Sag der Person, sie kann in den Einstellungen Platz schaffen.")
    case .leer:
      return .fehler("Es fehlt, was gemerkt werden soll.")
    }
  }
}
