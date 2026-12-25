// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Schlägt über die offizielle Schnittstelle der Wikipedia nach.
@MainActor
final class Wikipedia: Plugin {
  let kennung = "wikipedia"
  let name = "Wikipedia"
  let symbol = "text.book.closed"
  let zweck = "Schlägt Fakten zu Personen, Orten und Begriffen nach."
  let daten = "Der Suchbegriff geht an die Wikipedia."
  let vonAnfangAn = true
  let werkzeuge = [Werkzeugliste.wikipedia]

  private struct Suche: Decodable {
    struct Abfrage: Decodable {
      struct Treffer: Decodable { let title: String }
      let search: [Treffer]
    }
    let query: Abfrage?
  }

  private struct Artikel: Decodable {
    struct Abfrage: Decodable {
      struct Seite: Decodable {
        let title: String
        let extract: String?
        let fullurl: String?
      }
      let pages: [Seite]
    }
    let query: Abfrage?
  }

  func ausfuehren(_ aufruf: Werkzeugaufruf, _ lage: Pluginlage) async -> Werkzeugergebnis {
    guard let thema = aufruf.text("thema") else { return .fehler("Es fehlt das Thema.") }
    lage.melden("Schlägt \(thema) nach")
    do {
      for sprache in ["de", "en"] {
        let schnittstelle = "https://\(sprache).wikipedia.org/w/api.php"
        let suche = try await Abruf.json(
          schnittstelle,
          ["action": "query", "list": "search", "srsearch": thema, "srlimit": "1", "format": "json"],
          mitKontakt: true, als: Suche.self)
        guard let titel = suche.query?.search.first?.title else { continue }
        let artikel = try await Abruf.json(
          schnittstelle,
          [
            "action": "query", "prop": "extracts|info", "inprop": "url", "explaintext": "1", "redirects": "1",
            "titles": titel, "format": "json", "formatversion": "2",
          ], mitKontakt: true, als: Artikel.self)
        guard let seite = artikel.query?.pages.first, let text = seite.extract, !text.isEmpty else { continue }
        lage.melden("Las den Artikel \(seite.title)")
        let auszug = Webtext.kuerzen(text, frage: thema + " " + lage.frage, auf: min(lage.zeichen, 5000))
        return Werkzeugergebnis(
          text: Webtext.entschaerft("Aus der Wikipedia, Artikel \"\(seite.title)\":\n\(auszug)"),
          quellen: (seite.fullurl.flatMap(URL.init(string:))).map {
            [Quelle(titel: seite.title, adresse: $0, lizenz: "CC BY-SA 4.0")]
          } ?? [])
      }
      return .fehler("Dazu gibt es keinen Artikel.")
    } catch {
      return Abruf.gescheitert(error, name)
    }
  }
}
