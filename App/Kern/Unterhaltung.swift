// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Ein Chat mit allem, was dazugehört.
struct Unterhaltung: Identifiable, Equatable, Sendable, Codable {
  var id = UUID()
  /// Leer, bis der Chat einen Namen hat.
  var titel = ""
  /// Von Hand vergebene Namen ändert die App nicht mehr.
  var titelVonHand = false
  var erstellt = Date()
  var geaendert = Date()
  var angeheftet = false
  /// Kennung des Ordners, in dem der Chat liegt.
  var ordner: UUID?
  var stufe = Modell.Stufe.klein
  var denken = false
  var nachrichten: [Nachricht] = []
  /// Zusammenfassung der älteren Nachrichten, bis einschließlich `zusammenfassungBis`. Fehlt sie,
  /// steht im Verlauf alles.
  var zusammenfassung: String?
  var zusammenfassungBis: UUID?

  /// Nummern der Einträge aus der Merkliste, die es beim Beginn des Chats gab. Neue kommen erst in
  /// neuen Chats dazu, so ändert sich der Anfang eines Chats nicht mitten drin.
  var gemerkt: [Int]?

  /// Privater Chat. Wird nie gespeichert, deshalb steht das auch nicht in der Datei.
  var privat = false

  enum CodingKeys: String, CodingKey {
    case id, titel, titelVonHand, erstellt, geaendert, angeheftet, ordner, stufe, denken, nachrichten
    case zusammenfassung, zusammenfassungBis, gemerkt
  }

  init(stufe: Modell.Stufe = .klein, denken: Bool = false, privat: Bool = false) {
    self.stufe = stufe
    self.denken = denken
    self.privat = privat
  }

  init(from decoder: Decoder) throws {
    let werte = try decoder.container(keyedBy: CodingKeys.self)
    id = try werte.decode(UUID.self, forKey: .id)
    titel = (try? werte.decode(String.self, forKey: .titel)) ?? ""
    titelVonHand = (try? werte.decode(Bool.self, forKey: .titelVonHand)) ?? false
    erstellt = (try? werte.decode(Date.self, forKey: .erstellt)) ?? .distantPast
    geaendert = (try? werte.decode(Date.self, forKey: .geaendert)) ?? erstellt
    angeheftet = (try? werte.decode(Bool.self, forKey: .angeheftet)) ?? false
    ordner = try? werte.decode(UUID.self, forKey: .ordner)
    stufe = (try? werte.decode(Modell.Stufe.self, forKey: .stufe)) ?? .klein
    denken = (try? werte.decode(Bool.self, forKey: .denken)) ?? false
    nachrichten = try werte.decode([Nachricht].self, forKey: .nachrichten)
    zusammenfassung = try? werte.decode(String.self, forKey: .zusammenfassung)
    zusammenfassungBis = try? werte.decode(UUID.self, forKey: .zusammenfassungBis)
    gemerkt = try? werte.decode([Int].self, forKey: .gemerkt)
    // Beendet iOS die App mitten in einer Antwort, bleibt sie sonst für immer auf "läuft".
    for stelle in nachrichten.indices where nachrichten[stelle].stand == .laeuft {
      nachrichten[stelle].stand =
        nachrichten[stelle].text.isEmpty ? .gestoppt : .fehler("Die App wurde mittendrin beendet.")
    }
  }

  var anzeigetitel: String { titel.isEmpty ? (privat ? "Privater Chat" : "Neuer Chat") : titel }

  /// Alles ab dieser Nachricht fällt weg, zum Bearbeiten und neu Antworten.
  mutating func kuerzen(ab id: UUID) {
    guard let stelle = nachrichten.firstIndex(where: { $0.id == id }) else { return }
    // Liegt die Zusammenfassung auf dem, was jetzt wegfällt, stimmt sie nicht mehr.
    if let bis = zusammenfassungBis, let bisStelle = nachrichten.firstIndex(where: { $0.id == bis }),
      stelle <= bisStelle
    {
      zusammenfassung = nil
      zusammenfassungBis = nil
    }
    nachrichten.removeSubrange(stelle...)
  }
}

struct Chatordner: Identifiable, Equatable, Sendable, Codable {
  var id = UUID()
  var name: String
}

enum Titel {
  /// Vorläufiger Name aus der ersten Frage, bis die KI einen besseren gefunden hat.
  static func vorlaeufig(_ frage: String) -> String {
    let zeile =
      frage.split(whereSeparator: \.isNewline).first.map(String.init)?
      .trimmingCharacters(in: .whitespaces) ?? ""
    guard zeile.count > 40 else { return zeile }
    let kurz = zeile.prefix(40)
    // Nicht mitten im Wort abschneiden.
    let ende = kurz.lastIndex(of: " ") ?? kurz.endIndex
    return kurz[..<ende].trimmingCharacters(in: CharacterSet(charactersIn: " ,;:.-")) + "…"
  }

  static func auftrag(frage: String, antwort: String) -> String {
    """
    Gib diesem Gespräch eine Überschrift aus zwei bis fünf Wörtern, in der Sprache der Frage. \
    Schreib nur die Überschrift, ohne Anführungszeichen und ohne Punkt.

    Frage: \(frage.prefix(400))
    Antwort: \(antwort.prefix(400))
    """
  }

  /// Räumt auf, was die KI als Überschrift liefert. `nil`, wenn es keine ist.
  static func saeubern(_ roh: String) -> String? {
    guard var titel = roh.split(whereSeparator: \.isNewline).map(String.init)
      .first(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty })
    else { return nil }
    for vorsatz in ["Überschrift:", "Titel:", "Title:"] where titel.hasPrefix(vorsatz) {
      titel = String(titel.dropFirst(vorsatz.count))
    }
    titel = titel.unicodeScalars.filter { !$0.properties.isEmojiPresentation }
      .reduce(into: "") { $0.unicodeScalars.append($1) }
    titel = titel.trimmingCharacters(in: CharacterSet(charactersIn: " \t*#_`\"'„“”«».:!-"))
    guard (2...60).contains(titel.count) else { return nil }
    return titel
  }
}

/// Teilt den Verlauf nach Datum auf, wie es in der Seitenleiste steht.
enum Verlauf {
  struct Gruppe: Identifiable, Equatable {
    let titel: String
    let chats: [Unterhaltung]
    var id: String { titel }
  }

  static func gruppen(_ chats: [Unterhaltung], heute: Date, kalender: Calendar = .current) -> [Gruppe] {
    let tagesanfang = kalender.startOfDay(for: heute)
    let monat = DateFormatter()
    monat.locale = Locale(identifier: "de_DE")
    monat.timeZone = kalender.timeZone
    monat.dateFormat = "LLLL yyyy"

    func titel(_ zeit: Date) -> String {
      let tage = kalender.dateComponents([.day], from: kalender.startOfDay(for: zeit), to: tagesanfang).day ?? 0
      switch tage {
      case ...0: return "Heute"
      case 1: return "Gestern"
      case 2...7: return "Letzte 7 Tage"
      case 8...30: return "Letzte 30 Tage"
      default: return monat.string(from: zeit)
      }
    }

    var gruppen: [Gruppe] = []
    for chat in chats.sorted(by: { $0.geaendert > $1.geaendert }) {
      let name = titel(chat.geaendert)
      if gruppen.last?.titel == name {
        gruppen[gruppen.count - 1] = Gruppe(titel: name, chats: gruppen[gruppen.count - 1].chats + [chat])
      } else {
        gruppen.append(Gruppe(titel: name, chats: [chat]))
      }
    }
    return gruppen
  }
}

/// Sucht in Titeln und Nachrichten.
enum Chatsuche {
  struct Fund: Identifiable, Equatable {
    let chat: Unterhaltung
    /// Die Stelle im Chat. Fehlt, wenn nur der Titel passt.
    let ausschnitt: String?
    let nachricht: UUID?
    var id: UUID { chat.id }
  }

  static func suchen(_ eingabe: String, in chats: [Unterhaltung]) -> [Fund] {
    let woerter = eingabe.split(separator: " ").map(String.init)
    guard !woerter.isEmpty else { return [] }
    func enthaelt(_ text: String, _ wort: String) -> Bool {
      text.range(of: wort, options: [.caseInsensitive, .diacriticInsensitive]) != nil
    }
    return chats.sorted { $0.geaendert > $1.geaendert }.compactMap { chat in
      // Jedes Wort muss irgendwo im Chat vorkommen.
      guard
        woerter.allSatisfy({ wort in
          enthaelt(chat.titel, wort) || chat.nachrichten.contains { enthaelt($0.text, wort) }
        })
      else { return nil }
      let stelle = chat.nachrichten.first { nachricht in woerter.allSatisfy { enthaelt(nachricht.text, $0) } }
        ?? chat.nachrichten.first { nachricht in woerter.contains { enthaelt(nachricht.text, $0) } }
      return Fund(
        chat: chat, ausschnitt: stelle.map { ausschnitt($0.text, um: woerter) }, nachricht: stelle?.id)
    }
  }

  static func ausschnitt(_ text: String, um woerter: [String]) -> String {
    let flach = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    guard
      let treffer = woerter.lazy.compactMap({
        flach.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive])
      }).first
    else { return String(flach.prefix(90)) }
    let anfang = flach.index(treffer.lowerBound, offsetBy: -30, limitedBy: flach.startIndex) ?? flach.startIndex
    let ende = flach.index(treffer.upperBound, offsetBy: 60, limitedBy: flach.endIndex) ?? flach.endIndex
    return (anfang > flach.startIndex ? "…" : "") + flach[anfang..<ende] + (ende < flach.endIndex ? "…" : "")
  }
}

enum Chatexport {
  static func markdown(_ chat: Unterhaltung, appName: String, zeitzone: TimeZone = .current) -> String {
    let zeit = DateFormatter()
    zeit.locale = Locale(identifier: "de_DE")
    zeit.timeZone = zeitzone
    zeit.dateFormat = "d. MMMM yyyy, HH:mm"
    var teile = ["# \(chat.anzeigetitel)", "Chat mit \(appName), \(zeit.string(from: chat.erstellt)) Uhr"]
    for nachricht in chat.nachrichten {
      teile.append("## \(nachricht.rolle == .ich ? "Ich" : appName)")
      for anhang in nachricht.anhaenge {
        teile.append(anhang.art == .bild ? "(Bild)" : "(Datei: \(anhang.name))")
      }
      if !nachricht.text.isEmpty { teile.append(nachricht.text) }
      if !nachricht.quellen.isEmpty {
        teile.append(
          "Quellen:\n"
            + nachricht.quellen.map { "- [\($0.titel)](\($0.adresse.absoluteString))" }
            .joined(separator: "\n"))
      }
    }
    return teile.joined(separator: "\n\n") + "\n"
  }

  /// Dateiname ohne Zeichen, die in Dateien stören.
  static func dateiname(_ chat: Unterhaltung) -> String {
    let erlaubt = chat.anzeigetitel.map { "/\\:?*\"<>|\n".contains($0) ? "-" : $0 }
    return String(String(erlaubt).prefix(60)).trimmingCharacters(in: .whitespaces) + ".md"
  }
}
