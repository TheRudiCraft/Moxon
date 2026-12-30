// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Die Zug-Aufgabe und der mittlere Wert, für den Gesamttest und den Kerne-Test.
enum Tempotest {
  static let zugfrage =
    "Zwei Städte liegen 420 km auseinander. Um 8:00 Uhr fährt in A ein Zug los, mit 90 km/h Richtung B. Um 8:30 Uhr fährt in B ein Zug los, mit 120 km/h Richtung A. Um wie viel Uhr treffen sie sich und wie weit von A entfernt? Erklär den Rechenweg."

  /// Nur für die mitgelieferte Frage: gegen 10:17 Uhr, rund 206 km von A.
  static func zugRichtig(_ antwort: String) -> Bool {
    // In Formeln steht das Komma oft als {,}.
    let antwort = antwort.replacingOccurrences(of: "{,}", with: ",")
    return antwort.contains("10:17") && ["205,7", "205.7", "206", "205,71"].contains { antwort.contains($0) }
  }

  /// Der mittlere Wert, bei zwei Werten die Mitte dazwischen.
  static func mitte(_ werte: [Double]) -> Double? {
    let sortiert = werte.sorted()
    guard !sortiert.isEmpty else { return nil }
    let stelle = sortiert.count / 2
    return sortiert.count % 2 == 1 ? sortiert[stelle] : (sortiert[stelle - 1] + sortiert[stelle]) / 2
  }
}
