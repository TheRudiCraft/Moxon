// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Was die KI sich über die Person gemerkt hat. Bleibt als kleine Datei auf dem Gerät. Die Einträge
/// stehen am Ende der Anweisung, deshalb gibt es eine feste Obergrenze.
struct Notizliste: Codable, Equatable, Sendable {
  struct Eintrag: Codable, Equatable, Sendable, Identifiable {
    /// Bleibt für immer dieselbe, so nennt die KI den Eintrag beim Vergessen.
    let id: Int
    var text: String
    var datum: Date
  }

  private(set) var eintraege: [Eintrag] = []
  private var naechste = 1

  /// Zusammen höchstens so viele Zeichen, rund 800 Token.
  static let hoechstensZeichen = 2400
  /// Ein Eintrag ist ein Satz, kein Aufsatz.
  static let jeEintrag = 200

  enum Ergebnis: Equatable {
    case gemerkt(Eintrag)
    case schonBekannt(Eintrag)
    case voll
    case leer
  }

  mutating func merken(_ roh: String, am datum: Date = Date()) -> Ergebnis {
    let text = Notizliste.gesaeubert(roh)
    guard !text.isEmpty else { return .leer }
    if let da = eintraege.first(where: { Notizliste.vergleichsform($0.text) == Notizliste.vergleichsform(text) }) {
      return .schonBekannt(da)
    }
    guard eintraege.reduce(0, { $0 + $1.text.count }) + text.count <= Notizliste.hoechstensZeichen else { return .voll }
    let neu = Eintrag(id: naechste, text: text, datum: datum)
    naechste += 1
    eintraege.append(neu)
    return .gemerkt(neu)
  }

  /// Gibt den gelöschten Eintrag zurück, oder `nil`, wenn es die Nummer nicht gibt.
  @discardableResult
  mutating func vergessen(_ id: Int) -> Eintrag? {
    guard let stelle = eintraege.firstIndex(where: { $0.id == id }) else { return nil }
    return eintraege.remove(at: stelle)
  }

  mutating func alleVergessen() { eintraege = [] }

  /// Der Absatz für die Anweisung. `nummern` sind die Einträge, die es beim Beginn des Chats gab,
  /// Gelöschtes fällt sofort weg. `nil`, wenn nichts übrig ist.
  func absatz(_ nummern: [Int]) -> String? {
    let gewaehlt = Set(nummern)
    let zeilen = eintraege.filter { gewaehlt.contains($0.id) }.map { "\($0.id). \($0.text)" }
    guard !zeilen.isEmpty else { return nil }
    return
      "Das weißt du aus früheren Chats über die Person. Nutze es nur, wenn es zur Frage passt, und zähl es nicht von selbst auf:\n"
      + zeilen.joined(separator: "\n")
  }

  /// Eine Zeile ohne Steuerzeichen, gekürzt.
  static func gesaeubert(_ roh: String) -> String {
    let zeile = String(
      roh.unicodeScalars.map { $0.properties.generalCategory == .control ? " " : Character($0) })
    let einfach = zeile.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    return String(einfach.prefix(jeEintrag)).trimmingCharacters(in: .whitespaces)
  }

  private static func vergleichsform(_ text: String) -> String {
    text.lowercased().filter { $0.isLetter || $0.isNumber }
  }

  // MARK: Datei

  static func laden(_ datei: URL) -> Notizliste {
    guard let inhalt = try? Data(contentsOf: datei) else { return Notizliste() }
    return (try? JSONDecoder().decode(Notizliste.self, from: inhalt)) ?? Notizliste()
  }

  func sichern(_ datei: URL) throws {
    try JSONEncoder().encode(self).write(to: datei, options: .atomic)
  }
}
