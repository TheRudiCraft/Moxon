// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Der Schalter fürs Gedächtnis. Ein Werkzeug hat es nicht: Das kleine Modell ruft es nicht auf,
/// behauptet aber, etwas gemerkt zu haben. Stattdessen fragt `Gespraech.merken` nach der Antwort,
/// die Logik steht in App/Kern/Merkauszug.swift.
@MainActor
final class Merken: Plugin {
  static let kennung: String = "merken"
  let kennung: String = "merken"
  let name = "Gedächtnis"
  let symbol = "brain"
  let zweck = "Merkt sich Dinge über dich für spätere Chats. Ansehen und löschen kannst du sie in den Einstellungen."
  let daten = "Alles bleibt auf dem \(Geraetename.name)."
  let vonAnfangAn = true
  let werkzeuge: [Werkzeug] = []

  func ausfuehren(_ aufruf: Werkzeugaufruf, _ lage: Pluginlage) async -> Werkzeugergebnis {
    .fehler("Dafür gibt es kein Werkzeug.")
  }
}
