// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Antworten als Text ohne Auszeichnung, zum Kopieren und zum Vorlesen.
enum Reintext {
  // MARK: Kopieren

  static func kopieren(_ text: String) -> String {
    bloecke(Textaufbau.bloecke(text)).trimmingCharacters(in: .whitespacesAndNewlines)
  }

  private static func bloecke(_ liste: [Textaufbau.Block]) -> String {
    liste.map(block).filter { !$0.isEmpty }.joined(separator: "\n\n")
  }

  static func zeile(_ laeufe: [Textaufbau.Lauf]) -> String {
    var ergebnis = ""
    for (stelle, lauf) in laeufe.enumerated() {
      ergebnis += lauf.art == .formel ? Formel.lesbar(lauf.text).replacingOccurrences(of: "\n", with: "; ") : lauf.text
      // Die Adresse nur einmal hinter dem ganzen Link, und nicht, wenn sie schon dasteht.
      guard let link = lauf.link, stelle + 1 == laeufe.count || laeufe[stelle + 1].link != link else { continue }
      let adresse = link.absoluteString
      if !ergebnis.hasSuffix(adresse), !adresse.hasPrefix("mailto:"), !adresse.hasSuffix(lauf.text) { ergebnis += " (\(adresse))" }
    }
    return ergebnis
  }

  private static func block(_ block: Textaufbau.Block) -> String {
    switch block {
    case .absatz(let laeufe), .ueberschrift(_, let laeufe): zeile(laeufe)
    case .code(_, let text): text
    case .formel(let formel): Formel.lesbar(formel)
    case .zitat(let innen): bloecke(innen)
    case .linie: ""
    case .tabelle(let tabelle):
      ([tabelle.kopf] + tabelle.zeilen).map { $0.map(zeile).joined(separator: "\t") }.joined(separator: "\n")
    case .liste(let liste):
      liste.punkte.enumerated().map { nummer, punkt in
        let zeichen = punkt.erledigt.map { $0 ? "☑" : "☐" } ?? liste.ab.map { "\($0 + nummer)." } ?? "•"
        let innen = punkt.inhalt.map(Self.block).filter { !$0.isEmpty }.joined(separator: "\n")
        return zeichen + " " + innen.replacingOccurrences(of: "\n", with: "\n  ")
      }.joined(separator: "\n")
    }
  }

  // MARK: Vorlesen

  /// Absatz für Absatz, damit die Stimme zwischendurch absetzt.
  static func vorlesen(_ text: String) -> [String] {
    Textaufbau.bloecke(text).map(gesprochen).map(ohneEmojis).filter { $0.contains { $0.isLetter || $0.isNumber } }
  }

  private static func gesprochen(_ laeufe: [Textaufbau.Lauf]) -> String {
    laeufe.map { lauf in
      if lauf.art == .formel { return " \(Formel.gesprochen(lauf.text)) " }
      // Eine Internetadresse liest niemand gern vor.
      if let link = lauf.link, link.absoluteString.hasSuffix(lauf.text) { return " \(link.host() ?? lauf.text) " }
      return lauf.text
    }.joined().split(separator: " ", omittingEmptySubsequences: true).joined(separator: " ")
  }

  private static func gesprochen(_ block: Textaufbau.Block) -> String {
    switch block {
    case .absatz(let laeufe): gesprochen(laeufe)
    case .ueberschrift(_, let laeufe): gesprochen(laeufe) + "."
    case .code: "Hier steht ein Stück Code."
    case .formel(let formel): Formel.gesprochen(formel)
    case .zitat(let innen): innen.map(gesprochen).joined(separator: "\n")
    case .linie: ""
    case .tabelle(let tabelle):
      tabelle.zeilen.map { zeile in
        zip(tabelle.kopf, zeile).map { kopf, zelle in
          let (k, z) = (gesprochen(kopf), gesprochen(zelle))
          return k.isEmpty ? z : "\(k): \(z)"
        }.joined(separator: ", ")
      }.joined(separator: ".\n")
    case .liste(let liste):
      liste.punkte.enumerated().map { nummer, punkt in
        let innen = punkt.inhalt.map(gesprochen).joined(separator: "\n")
        return (liste.ab.map { "\($0 + nummer). " } ?? "") + innen
      }.joined(separator: ".\n")
    }
  }

  private static func ohneEmojis(_ text: String) -> String {
    String(text.filter { !istEmoji($0) }).replacingOccurrences(of: "  ", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
  }

  static func istEmoji(_ zeichen: Character) -> Bool {
    guard let erstes = zeichen.unicodeScalars.first else { return false }
    if erstes.properties.isEmojiPresentation { return true }
    return erstes.properties.isEmoji && !erstes.isASCII
      && zeichen.unicodeScalars.dropFirst().contains { $0.value == 0xFE0F || $0.properties.isEmojiModifier }
      || erstes.isASCII && zeichen.unicodeScalars.contains { $0.value == 0x20E3 }
  }
}
