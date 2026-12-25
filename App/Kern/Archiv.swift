// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Speichert Chats auf dem iPhone, je Chat eine Datei. So kann ein Fehler in einem Chat nie die
/// anderen mitreißen.
struct Archiv: Sendable {
  let ordner: URL
  /// Bilder und Dateien aus den Chats.
  let anhaenge: URL

  init(ordner: URL) {
    self.ordner = ordner
    anhaenge = ordner.appending(path: "Anhaenge")
    try? FileManager.default.createDirectory(at: anhaenge, withIntermediateDirectories: true)
  }

  private var ordnerliste: URL { ordner.appending(path: "ordner.json") }

  private func datei(_ id: UUID) -> URL { ordner.appending(path: "\(id.uuidString).chat.json") }

  func laden() -> [Unterhaltung] {
    let dateien =
      (try? FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil)) ?? []
    return dateien.filter { $0.lastPathComponent.hasSuffix(".chat.json") }.compactMap { datei in
      guard let inhalt = try? Data(contentsOf: datei) else { return nil }
      if let chat = try? JSONDecoder().decode(Unterhaltung.self, from: inhalt) { return chat }
      // Nicht löschen. Vielleicht lässt sich der Chat später noch retten.
      try? FileManager.default.moveItem(at: datei, to: datei.appendingPathExtension("kaputt"))
      return nil
    }
  }

  func sichern(_ chat: Unterhaltung) throws {
    guard !chat.privat else { return }
    try JSONEncoder().encode(chat).write(to: datei(chat.id), options: .atomic)
  }

  /// Löscht den Chat mitsamt seinen Bildern und Dateien.
  func loeschen(_ chat: Unterhaltung) {
    try? FileManager.default.removeItem(at: datei(chat.id))
    chat.nachrichten.flatMap(\.anhaenge).forEach(loeschen)
  }

  func ladeOrdner() -> [Chatordner] {
    guard let inhalt = try? Data(contentsOf: ordnerliste) else { return [] }
    return (try? JSONDecoder().decode([Chatordner].self, from: inhalt)) ?? []
  }

  func sichern(_ ordner: [Chatordner]) throws {
    try JSONEncoder().encode(ordner).write(to: ordnerliste, options: .atomic)
  }

  // MARK: Anhänge

  func adresse(_ anhang: Anhang) -> URL { anhaenge.appending(path: anhang.ablage) }

  func ablegen(_ inhalt: Data, art: Anhang.Art, name: String, endung: String) throws -> Anhang {
    let id = UUID()
    let ablage = endung.isEmpty ? id.uuidString : "\(id.uuidString).\(endung)"
    try inhalt.write(to: anhaenge.appending(path: ablage), options: .atomic)
    return Anhang(id: id, art: art, name: name, ablage: ablage)
  }

  func loeschen(_ anhang: Anhang) {
    try? FileManager.default.removeItem(at: adresse(anhang))
    try? FileManager.default.removeItem(at: volltext(anhang))
  }

  /// Bei Dateien liegt der ganze Text daneben, die KI liest ihn in Teilen.
  func volltext(_ anhang: Anhang) -> URL { anhaenge.appending(path: anhang.ablage + ".text") }

  /// Räumt Anhänge weg, zu denen es keinen Chat mehr gibt, etwa aus privaten Chats.
  func verwaisteAnhaengeLoeschen(_ chats: [Unterhaltung]) {
    // Ließ sich ein Chat nicht lesen, bleiben seine Bilder lieber liegen.
    let namen = (try? FileManager.default.contentsOfDirectory(atPath: ordner.path)) ?? []
    guard !namen.contains(where: { $0.hasSuffix(".kaputt") }),
      namen.count(where: { $0.hasSuffix(".chat.json") }) <= chats.count
    else { return }
    let bekannt = Set(chats.flatMap { $0.nachrichten.flatMap(\.anhaenge) }.map(\.id.uuidString))
    let dateien = (try? FileManager.default.contentsOfDirectory(atPath: anhaenge.path)) ?? []
    for name in dateien where !bekannt.contains(String(name.prefix(36))) {
      try? FileManager.default.removeItem(at: anhaenge.appending(path: name))
    }
  }
}
