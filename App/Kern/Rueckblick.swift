// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Sucht für die KI in früheren Chats und fasst die passenden Stellen kurz zusammen. Ein Aufruf soll
/// reichen: die besten Chats samt Ausschnitten, nicht mehr als in den Gesprächsspeicher passt.
enum Rueckblick {
  static let hoechstensChats = 3
  static let jeChat = 1400
  static let jeStelle = 450

  /// `chats` ohne den offenen. Private Chats werden nie gespeichert und kommen so nicht vor.
  static func antwort(_ begriff: String, in chats: [Unterhaltung], zeichen: Int, zeitzone: TimeZone = .current) -> String {
    let woerter = stichwoerter(begriff)
    let vorhanden = chats.filter { !$0.privat && !$0.nachrichten.isEmpty }
    guard !vorhanden.isEmpty else { return "Es gibt noch keine früheren Chats." }
    let datum = Anweisung.datumsform(zeitzone)
    func kopf(_ chat: Unterhaltung) -> String {
      "Chat vom \(datum.string(from: chat.geaendert)): \(chat.titel.isEmpty ? "ohne Titel" : chat.titel)"
    }
    var bewertet: [(chat: Unterhaltung, punkte: Int)] = []
    for chat in vorhanden {
      let punkte = woerter.filter { wort in
        enthaelt(chat.titel, wort) || chat.nachrichten.contains { enthaelt($0.text, wort) }
      }.count
      if punkte > 0 { bewertet.append((chat, punkte)) }
    }
    bewertet.sort { a, b in a.punkte == b.punkte ? a.chat.geaendert > b.chat.geaendert : a.punkte > b.punkte }
    guard !bewertet.isEmpty else {
      // Ohne Treffer helfen die Titel: Vielleicht meint die Person etwas davon.
      let neueste = vorhanden.sorted { $0.geaendert > $1.geaendert }.prefix(8).map(kopf)
      return "Nichts gefunden. Die letzten Chats:\n" + neueste.joined(separator: "\n")
    }
    var teile: [String] = []
    var frei = max(zeichen, 600)
    for (chat, _) in bewertet.prefix(hoechstensChats) {
      let block = String((kopf(chat) + "\n" + stellen(chat, woerter)).prefix(min(jeChat, frei)))
      teile.append(block)
      frei -= block.count
      if frei < 200 { break }
    }
    return teile.joined(separator: "\n\n")
  }

  /// Die Nachrichten mit den meisten Treffern, mit der Antwort dahinter, in der Reihenfolge des Chats.
  private static func stellen(_ chat: Unterhaltung, _ woerter: [String]) -> String {
    var gezaehlt: [(stelle: Int, punkte: Int)] = []
    for (stelle, nachricht) in chat.nachrichten.enumerated() {
      let punkte = woerter.filter { enthaelt(nachricht.text, $0) }.count
      if punkte > 0 { gezaehlt.append((stelle, punkte)) }
    }
    gezaehlt.sort { a, b in a.punkte == b.punkte ? a.stelle < b.stelle : a.punkte > b.punkte }
    let treffer = gezaehlt.prefix(2).map { $0.stelle }
    // Passt nur der Titel, der Anfang des Chats.
    var stellen = Set(treffer.isEmpty ? [0] : treffer)
    for stelle in stellen where chat.nachrichten[stelle].rolle == .ich && stelle + 1 < chat.nachrichten.count {
      stellen.insert(stelle + 1)
    }
    return stellen.sorted().map { stelle in
      let nachricht = chat.nachrichten[stelle]
      let wer = nachricht.rolle == .ich ? "Person" : "Du"
      return "\(wer): \(ausschnitt(nachricht.text, woerter))"
    }.joined(separator: "\n")
  }

  private static func ausschnitt(_ text: String, _ woerter: [String]) -> String {
    let flach = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    guard flach.count > jeStelle else { return flach }
    let treffer = woerter.lazy.compactMap {
      flach.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive])
    }.first
    let mitte = treffer?.lowerBound ?? flach.startIndex
    let anfang = flach.index(mitte, offsetBy: -jeStelle / 3, limitedBy: flach.startIndex) ?? flach.startIndex
    let ende = flach.index(anfang, offsetBy: jeStelle, limitedBy: flach.endIndex) ?? flach.endIndex
    return (anfang > flach.startIndex ? "…" : "") + flach[anfang..<ende] + (ende < flach.endIndex ? "…" : "")
  }

  private static let fuellwoerter: Set<String> = [
    "der", "die", "das", "den", "dem", "ein", "eine", "einen", "und", "oder", "mit", "von", "zu", "zum", "zur", "im",
    "in", "am", "an", "auf", "für", "was", "wie", "wir", "ich", "du", "mein", "meine", "unser", "unsere", "letzte",
    "letzten", "chat", "chats", "gespräch", "über", "bei", "nach", "es", "ist", "war", "hat", "haben", "hatten",
  ]

  static func stichwoerter(_ begriff: String) -> [String] {
    let alle = begriff.split { !$0.isLetter && !$0.isNumber }.map(String.init)
    let wichtig = alle.filter { $0.count > 1 && !fuellwoerter.contains($0.lowercased()) }
    return wichtig.isEmpty ? alle : wichtig
  }

  private static func enthaelt(_ text: String, _ wort: String) -> Bool {
    text.range(of: wort, options: [.caseInsensitive, .diacriticInsensitive]) != nil
  }
}
