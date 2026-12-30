// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import CryptoKit
import Foundation

/// Prüft und übernimmt die Dateien der KI. Läuft abseits der Oberfläche.
enum Dateipruefung {
  enum Fehler: LocalizedError, Equatable {
    case falscheDatei
    case beschaedigt
    case keinPlatz

    var errorDescription: String? {
      switch self {
      case .falscheDatei: "Da war keine passende KI-Datei dabei."
      case .beschaedigt: "Die Datei ist beschädigt. Bitte noch einmal laden."
      case .keinPlatz: "Auf dem \(Geraetename.name) ist zu wenig Speicher frei."
      }
    }
  }

  static func pruefsumme(_ datei: URL) throws -> String {
    let griff = try FileHandle(forReadingFrom: datei)
    defer { try? griff.close() }
    var summe = SHA256()
    while try autoreleasepool(invoking: {
      guard let block = try griff.read(upToCount: 4 << 20), !block.isEmpty else { return false }
      summe.update(data: block)
      return true
    }) {}
    return summe.finalize().map { String(format: "%02x", $0) }.joined()
  }

  /// Nummern der Dateien, deren Prüfsumme nicht stimmt.
  static func beschaedigte(in teilordner: Teilordner) throws -> [Int] {
    try teilordner.dateien.indices.filter {
      try pruefsumme(teilordner.pfad($0)) != teilordner.dateien[$0].sha256
    }
  }

  /// Wie groß die Dateien in einer Auswahl sind, bei einem Ordner die darin.
  static func groessen(_ quelle: URL) -> [Int64] {
    let zugriff = quelle.startAccessingSecurityScopedResource()
    defer { if zugriff { quelle.stopAccessingSecurityScopedResource() } }
    let inhalt = try? FileManager.default.contentsOfDirectory(at: quelle, includingPropertiesForKeys: nil)
    return (inhalt ?? [quelle]).compactMap { Teilordner.groesse($0) }
  }

  /// Aus der Dateien-App: ein Ordner oder einzelne Dateien. Erkannt wird am Inhalt, nicht am Namen,
  /// weil Safari Dateien beim Laden gern umbenennt. Gibt die Nummern der übernommenen Dateien zurück.
  static func importieren(_ auswahl: [URL], in teilordner: Teilordner) throws -> [Int] {
    try FileManager.default.createDirectory(at: teilordner.ordner, withIntermediateDirectories: true)
    var gefunden: [Int] = []
    var beschaedigt = false
    for quelle in auswahl {
      let zugriff = quelle.startAccessingSecurityScopedResource()
      defer { if zugriff { quelle.stopAccessingSecurityScopedResource() } }
      let inhalt = try? FileManager.default.contentsOfDirectory(at: quelle, includingPropertiesForKeys: nil)
      for datei in inhalt ?? [quelle] {
        let groesse = Teilordner.groesse(datei)
        for nummer in teilordner.dateien.indices
        where teilordner.dateien[nummer].bytes == groesse && !gefunden.contains(nummer) {
          if try uebernehmen(datei, als: nummer, in: teilordner) {
            gefunden.append(nummer)
            break
          }
          beschaedigt = true
        }
      }
    }
    if gefunden.isEmpty { throw beschaedigt ? Fehler.beschaedigt : Fehler.falscheDatei }
    return gefunden
  }

  /// `false`, wenn der Inhalt nicht stimmt.
  private static func uebernehmen(_ quelle: URL, als nummer: Int, in teilordner: Teilordner) throws -> Bool {
    let angaben = teilordner.dateien[nummer]
    guard Geraet.speicherFrei > angaben.bytes else { throw Fehler.keinPlatz }
    let kopie = teilordner.pfad(nummer).appendingPathExtension("import")
    defer { try? FileManager.default.removeItem(at: kopie) }

    var ergebnis: Result<Void, Error> = .failure(Fehler.falscheDatei)
    var koordination: NSError?
    // Liegt die Datei in iCloud, lädt das hier sie zuerst herunter.
    NSFileCoordinator().coordinate(readingItemAt: quelle, error: &koordination) { datei in
      ergebnis = Result {
        try? FileManager.default.removeItem(at: kopie)
        try FileManager.default.copyItem(at: datei, to: kopie)
      }
    }
    if let koordination { throw koordination }
    try ergebnis.get()

    guard try pruefsumme(kopie) == angaben.sha256 else { return false }
    try? FileManager.default.removeItem(at: teilordner.pfad(nummer))
    try FileManager.default.moveItem(at: kopie, to: teilordner.pfad(nummer))
    return true
  }
}
