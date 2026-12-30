// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Alles, was zu einer KI gehört: das Sprachmodell, der Teil für Bilder und Googles Hilfsmodell.
/// Für die Nutzer ist das eine Sache mit einem Knopf zum Laden, Anhalten und Löschen
/// (Leon, 30.12.2026). Versuchsmodelle bestehen nur aus `haupt`.
@MainActor
struct KIPaket {
  let haupt: Modelllager
  var zusaetze: [Modelllager] = []

  private var teile: [Modelllager] { [haupt] + zusaetze }

  var stand: Ladestand { .gesamt(teile.map(\.stand)) }
  var bytes: Int64 { teile.reduce(0) { $0 + $1.modell.bytes } }
  var geladen: Int64 { teile.reduce(0) { $0 + ($1.stand == .bereit ? $1.modell.bytes : $1.geladen) } }
  /// Zwischen 0 und 1.
  var anteil: Double { Double(geladen) / Double(max(1, bytes)) }
  /// Bytes pro Sekunde.
  var tempo: Double { teile.reduce(0) { $0 + ($1.stand == .laedt ? $1.tempo : 0) } }
  var fehler: String? { teile.compactMap(\.fehler).first }
  /// Darf alles, was gerade lädt, Mobilfunk benutzen?
  var mobilErlaubt: Bool { teile.allSatisfy { $0.stand != .laedt || $0.mobilErlaubt } }

  /// Holt alles, was noch fehlt.
  func laden(mobilErlaubt: Bool) {
    let offen = teile.filter { $0.stand == .fehlt || $0.stand == .pausiert }
    // Vorher alles zusammen prüfen, sonst läuft das Erste an und dem Rest fehlt der Platz.
    let noetig = offen.reduce(0) { $0 + $1.modell.bytes - $1.geladen }
    guard Geraet.speicherFrei > noetig + 300_000_000 else {
      haupt.keinPlatz()
      return
    }
    offen.forEach { $0.laden(mobilErlaubt: mobilErlaubt) }
  }

  func pausieren() { teile.forEach { $0.pausieren() } }

  func importieren(_ auswahl: [URL]) {
    // Nur die Teile, zu denen eine passende Datei dabei ist, sonst melden die anderen einen Fehler.
    let groessen = Set(auswahl.flatMap(Dateipruefung.groessen))
    let passend = teile.filter { teil in
      teil.stand != .bereit && teil.modell.dateien.contains { groessen.contains($0.bytes) }
    }
    (passend.isEmpty ? [haupt] : passend).forEach { $0.importieren(auswahl) }
  }

  /// Die KI muss vorher entladen sein.
  func loeschen() { teile.forEach { $0.loeschen() } }
}
