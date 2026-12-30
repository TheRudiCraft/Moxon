// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import Observation

/// Die Merkliste samt Datei. Die Logik steht in App/Kern/Notizliste.swift.
@MainActor
@Observable
final class Merkspeicher {
  private(set) var liste: Notizliste
  @ObservationIgnored private let datei = URL.applicationSupportDirectory.appending(path: "Merkliste.json")

  init() {
    liste = Notizliste.laden(datei)
  }

  func merken(_ text: String) -> Notizliste.Ergebnis {
    let ergebnis = liste.merken(text)
    if case .gemerkt = ergebnis { sichern() }
    return ergebnis
  }

  @discardableResult
  func vergessen(_ id: Int) -> Notizliste.Eintrag? {
    let weg = liste.vergessen(id)
    if weg != nil { sichern() }
    return weg
  }

  func alleVergessen() {
    liste.alleVergessen()
    sichern()
  }

  private func sichern() {
    do {
      try FileManager.default.createDirectory(
        at: datei.deletingLastPathComponent(), withIntermediateDirectories: true)
      try liste.sichern(datei)
    } catch {
      Protokoll.gemeinsam.schreiben("Merkliste nicht gesichert: \(error)")
    }
  }
}
