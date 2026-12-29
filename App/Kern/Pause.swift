// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Hält das Rechnen an, ohne etwas zu verlieren: Die KI wartet zwischen zwei Schritten und macht
/// danach an derselben Stelle weiter. Nur die Mac-App benutzt das, wenn man es einstellt.
final class Pause: @unchecked Sendable {
  static let gemeinsam = Pause()

  private let bedingung = NSCondition()
  private var wert = false

  var an: Bool { bedingung.withLock { wert } }

  func setzen(_ neu: Bool) {
    bedingung.withLock {
      wert = neu
      bedingung.broadcast()
    }
  }

  /// Wartet, solange die Pause an ist, und gibt die gewarteten Sekunden zurück. `abbruch` beendet
  /// das Warten trotzdem, etwa beim Stoppen.
  @discardableResult
  func abwarten(_ abbruch: () -> Bool) -> Double {
    bedingung.lock()
    defer { bedingung.unlock() }
    guard wert else { return 0 }
    let beginn = ContinuousClock.now
    while wert, !abbruch() {
      _ = bedingung.wait(until: Date(timeIntervalSinceNow: 0.1))
    }
    return beginn.duration(to: .now) / .seconds(1)
  }
}
