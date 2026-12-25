// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Der Ordner mit den halbfertigen Dateien und dem Merkzettel, welche Stücke schon drin sind.
struct Teilordner: Sendable {
  let ordner: URL
  let dateien: [Modell.Datei]
  var stueckgroesse = Stueckplan.stueckgroesse

  private var merkzettel: URL { ordner.appendingPathComponent("stand") }

  func pfad(_ datei: Int) -> URL { ordner.appendingPathComponent(dateien[datei].name) }

  func plan() -> Stueckplan {
    var plan = Stueckplan(
      dateien: dateien.map(\.bytes), groesse: stueckgroesse, gespeichert: try? Data(contentsOf: merkzettel))
    for nummer in dateien.indices where Self.groesse(pfad(nummer)) != dateien[nummer].bytes {
      plan.setzen(datei: nummer, erledigt: false)
    }
    return plan
  }

  /// Legt die Dateien in voller Länge an. Der Platz wird erst belegt, wenn Stücke dazukommen.
  func anlegen() throws {
    try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
    for nummer in dateien.indices where Self.groesse(pfad(nummer)) != dateien[nummer].bytes {
      try Data().write(to: pfad(nummer))
      let griff = try FileHandle(forWritingTo: pfad(nummer))
      defer { try? griff.close() }
      try griff.truncate(atOffset: UInt64(dateien[nummer].bytes))
    }
  }

  func einsetzen(_ quelle: URL, als stueck: Stueckplan.Stueck) throws {
    let lesen = try FileHandle(forReadingFrom: quelle)
    defer { try? lesen.close() }
    let schreiben = try FileHandle(forWritingTo: pfad(stueck.datei))
    defer { try? schreiben.close() }
    try schreiben.seek(toOffset: UInt64(stueck.anfang))
    while let block = try lesen.read(upToCount: 1 << 20), !block.isEmpty {
      try schreiben.write(contentsOf: block)
    }
  }

  func merken(_ plan: Stueckplan) throws {
    try plan.daten.write(to: merkzettel, options: .atomic)
  }

  /// Alles da und geprüft: Der Ordner bekommt seinen endgültigen Namen.
  func abschliessen(als ziel: URL) throws {
    try? FileManager.default.removeItem(at: ziel)
    try FileManager.default.moveItem(at: ordner, to: ziel)
    try? FileManager.default.removeItem(at: ziel.appendingPathComponent(merkzettel.lastPathComponent))
  }

  func loeschen() {
    try? FileManager.default.removeItem(at: ordner)
  }

  static func groesse(_ url: URL) -> Int64? {
    let werte = try? FileManager.default.attributesOfItem(atPath: url.path)
    return (werte?[.size] as? NSNumber)?.int64Value
  }
}
