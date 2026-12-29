// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Der berechnete Start eines Gesprächs (Anweisung und Werkzeuge) als Datei, damit er nach dem
/// Öffnen geladen statt neu gerechnet wird. Chats stehen nie darin.
struct Startstand: Equatable, Sendable {
  /// Die Token, zu denen `daten` gehört. Nur wenn die Eingabe genau so beginnt, passt er.
  let ids: [Int32]
  let daten: [UInt8]

  /// So viele bleiben höchstens liegen: je Modell mit und ohne Denken, etwas Luft dazu.
  static let hoechstens = 6

  private struct Inhalt: Codable {
    let kennung: String
    let ids: [Int32]
    let daten: Data
  }

  /// Dateiname für diese Token. Anweisung mit Datum, Werkzeuge und Denken stecken in den Token,
  /// jede Abweichung gibt also eine andere Datei.
  static func name(kennung: String, ids: [Int32]) -> String {
    var pruefzahl: UInt64 = 0xcbf2_9ce4_8422_2325
    for byte in kennung.utf8 { pruefzahl = (pruefzahl ^ UInt64(byte)) &* 0x100_0000_01b3 }
    for id in ids { pruefzahl = (pruefzahl ^ UInt64(UInt32(bitPattern: id))) &* 0x100_0000_01b3 }
    return "start-\(String(pruefzahl, radix: 16)).bin"
  }

  /// `nil`, wenn es die Datei nicht gibt, sie kaputt ist oder zu etwas anderem gehört.
  static func lesen(_ datei: URL, kennung: String, ids: [Int32]) -> Startstand? {
    guard let roh = try? Data(contentsOf: datei),
      let inhalt = try? PropertyListDecoder().decode(Inhalt.self, from: roh),
      inhalt.kennung == kennung, inhalt.ids == ids, !inhalt.daten.isEmpty
    else { return nil }
    return Startstand(ids: inhalt.ids, daten: [UInt8](inhalt.daten))
  }

  /// Schreibt die Datei und räumt die ältesten weg. Geht das nicht, wird eben neu gerechnet.
  func schreiben(_ datei: URL, kennung: String) {
    let ordner = datei.deletingLastPathComponent()
    try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
    let packer = PropertyListEncoder()
    packer.outputFormat = .binary
    guard let roh = try? packer.encode(Inhalt(kennung: kennung, ids: ids, daten: Data(daten))),
      (try? roh.write(to: datei, options: .atomic)) != nil
    else { return }
    Self.aufraeumen(ordner)
  }

  static func aufraeumen(_ ordner: URL) {
    let alle = (try? FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil)) ?? []
    let mitZeit = alle.filter { $0.lastPathComponent.hasPrefix("start-") }.map { datei in
      let zeit = (try? FileManager.default.attributesOfItem(atPath: datei.path))?[.modificationDate] as? Date
      return (datei: datei, zeit: zeit ?? .distantPast)
    }
    for alt in mitZeit.sorted(by: { $0.zeit > $1.zeit }).dropFirst(hoechstens) {
      try? FileManager.default.removeItem(at: alt.datei)
    }
  }
}
