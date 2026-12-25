// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import UIKit

/// Fehlerprotokoll in einer Datei. Steht auf der Testseite und lässt sich dort kopieren.
/// Chat-Inhalte kommen hier nicht hinein.
final class Protokoll: @unchecked Sendable {
  static let gemeinsam = Protokoll()

  private let schlange = DispatchQueue(label: "Protokoll")
  private let datei = Ordner.protokoll.appendingPathComponent("app.txt")
  private let laufzeitDatei = Ordner.protokoll.appendingPathComponent("laufzeit.txt")
  private let merker = Ordner.protokoll.appendingPathComponent("gerade.txt")
  private let zeit: DateFormatter = {
    let format = DateFormatter()
    format.locale = Locale(identifier: "de_DE")
    format.dateFormat = "dd.MM. HH:mm:ss"
    return format
  }()

  /// Womit die App beschäftigt war, als sie beim letzten Mal beendet wurde.
  /// `nil`, wenn sie dabei nichts zu tun hatte.
  let letzterAbbruch: String?

  private init() {
    letzterAbbruch = try? String(contentsOf: merker, encoding: .utf8)
    try? FileManager.default.removeItem(at: merker)
    kuerzen(datei, auf: 60_000)
    kuerzen(laufzeitDatei, auf: 20_000)
  }

  func schreiben(_ text: String) {
    let zeile = "\(zeit.string(from: Date()))  \(text)\n"
    schlange.async { [datei] in Self.anhaengen(zeile, an: datei) }
  }

  /// Lenkt die Ausgaben der KI-Laufzeit in eine Datei um, damit ihre Fehlermeldungen lesbar sind.
  func laufzeitMitschreiben() {
    freopen(laufzeitDatei.path, "a", stderr)
    setvbuf(stderr, nil, _IONBF, 0)
  }

  /// Vor allem, was abstürzen kann. Bleibt der Merker liegen, wurde die App mittendrin beendet.
  func beginnt(_ was: String) {
    try? was.write(to: merker, atomically: true, encoding: .utf8)
  }

  func beendet() {
    try? FileManager.default.removeItem(at: merker)
  }

  var text: String { schlange.sync { Self.ende(datei, 30_000) } }
  var laufzeitText: String { Self.ende(laufzeitDatei, 12_000) }

  func leeren() {
    schlange.sync {
      try? FileManager.default.removeItem(at: datei)
      // Nicht löschen, stderr schreibt noch hinein.
      truncate(laufzeitDatei.path, 0)
    }
  }

  private static func anhaengen(_ zeile: String, an datei: URL) {
    if let griff = try? FileHandle(forWritingTo: datei) {
      defer { try? griff.close() }
      _ = try? griff.seekToEnd()
      try? griff.write(contentsOf: Data(zeile.utf8))
    } else {
      try? Data(zeile.utf8).write(to: datei)
    }
  }

  private static func ende(_ datei: URL, _ bytes: Int) -> String {
    guard let griff = try? FileHandle(forReadingFrom: datei) else { return "" }
    defer { try? griff.close() }
    let laenge = (try? griff.seekToEnd()) ?? 0
    try? griff.seek(toOffset: laenge > UInt64(bytes) ? laenge - UInt64(bytes) : 0)
    return String(decoding: (try? griff.readToEnd()) ?? Data(), as: UTF8.self)
  }

  private func kuerzen(_ datei: URL, auf bytes: Int) {
    guard (Teilordner.groesse(datei) ?? 0) > bytes else { return }
    try? Data(Self.ende(datei, bytes).utf8).write(to: datei)
  }
}
