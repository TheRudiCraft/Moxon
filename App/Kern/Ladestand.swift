// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

/// Wie weit eine Datei der KI ist, oder mehrere, die zusammengehören.
enum Ladestand: Equatable, Sendable {
  case fehlt
  case laedt
  case pausiert
  case prueft
  case importiert
  case bereit

  /// Ein Stand für alles zusammen. Solange noch etwas läuft, gilt das Laufende. Ist nur ein Teil
  /// da und nichts läuft, geht es mit "Weiter" weiter.
  static func gesamt(_ teile: [Ladestand]) -> Ladestand {
    if teile.allSatisfy({ $0 == .bereit }) { return .bereit }
    for stand in [Ladestand.laedt, .importiert, .prueft] where teile.contains(stand) { return stand }
    return teile.allSatisfy({ $0 == .fehlt }) ? .fehlt : .pausiert
  }
}
