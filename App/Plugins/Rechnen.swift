// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Rechnet genau, was ein kleines Modell im Kopf oft falsch macht. Die Logik steht in
/// App/Kern/Rechner.swift.
@MainActor
final class Rechnen: Plugin {
  let kennung = "rechner"
  let name = "Rechner"
  let symbol = "plus.forwardslash.minus"
  let zweck = "Rechnet genau, auch mit Prozent und Klammern."
  let daten = "Nichts verlässt \(Geraetename.den)."
  let vonAnfangAn = true
  let werkzeuge = [Werkzeugliste.rechner]

  func ausfuehren(_ aufruf: Werkzeugaufruf, _ lage: Pluginlage) async -> Werkzeugergebnis {
    let ergebnis = Rechner.antwort(aufruf)
    lage.melden(ergebnis.geklappt ? "Gerechnet: \(ergebnis.text)" : "Rechnung nicht verstanden")
    return ergebnis
  }
}
