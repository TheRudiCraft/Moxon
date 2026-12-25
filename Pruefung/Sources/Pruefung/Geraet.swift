// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

// Ersatz für App/Diagnose, das nur auf dem iPhone läuft.

enum Geraet {
  /// Unbekannt, dann gilt der Speicher nie als knapp.
  static var ramFrei: Int64 { 0 }

  static func ram() -> (jetzt: Int64, spitze: Int64) {
    let status = (try? String(contentsOfFile: "/proc/self/status", encoding: .utf8)) ?? ""
    func wert(_ name: String) -> Int64 {
      let zeile = status.split(separator: "\n").first { $0.hasPrefix(name) }
      return (zeile?.split(whereSeparator: \.isWhitespace).dropFirst().first).flatMap { Int64($0) }.map { $0 * 1024 } ?? 0
    }
    return (wert("VmRSS"), wert("VmHWM"))
  }
}

struct Protokoll {
  static let gemeinsam = Protokoll()
  func schreiben(_ text: String) { print("  [Protokoll] \(text)") }
}
