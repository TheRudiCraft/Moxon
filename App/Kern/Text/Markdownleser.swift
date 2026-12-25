// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import cmark_gfm
import cmark_gfm_extensions

/// Lässt `cmark-gfm` lesen und übersetzt dessen Baum in Bausteine für die Ansicht.
struct Markdownleser {
  private typealias Knoten = UnsafeMutablePointer<cmark_node>
  private typealias Block = Textaufbau.Block
  private typealias Lauf = Textaufbau.Lauf

  let merker: Vorbereitung.Merker
  /// Genau nach Spezifikation, ohne Nachhilfe.
  let streng: Bool
  var erweiterungen = ["table", "strikethrough", "autolink", "tasklist"]

  private static let angemeldet: Void = cmark_gfm_core_extensions_ensure_registered()

  func lesen(_ text: String) -> [Textaufbau.Block] {
    _ = Self.angemeldet
    guard let leser = cmark_parser_new(CMARK_OPT_DEFAULT) else { return [.absatz([.init(text: text)])] }
    defer { cmark_parser_free(leser) }
    for name in erweiterungen {
      if let erweiterung = cmark_find_syntax_extension(name) { cmark_parser_attach_syntax_extension(leser, erweiterung) }
    }
    var text = text
    text.withUTF8 { puffer in
      puffer.withMemoryRebound(to: CChar.self) { cmark_parser_feed(leser, $0.baseAddress, $0.count) }
    }
    guard let baum = cmark_parser_finish(leser) else { return [] }
    defer { cmark_node_free(baum) }
    return kinder(baum).flatMap(block)
  }

  private func kinder(_ knoten: Knoten) -> [Knoten] {
    var liste: [Knoten] = []
    var naechster = cmark_node_first_child(knoten)
    while let kind = naechster {
      liste.append(kind)
      naechster = cmark_node_next(kind)
    }
    return liste
  }

  private func art(_ knoten: Knoten) -> String { String(cString: cmark_node_get_type_string(knoten)) }

  private func inhalt(_ knoten: Knoten) -> String { cmark_node_get_literal(knoten).map { String(cString: $0) } ?? "" }

  // MARK: Blöcke

  private func block(_ knoten: Knoten) -> [Block] {
    switch art(knoten) {
    case "paragraph": return absatz(laeufe(knoten))
    case "heading": return [.ueberschrift(stufe: Int(cmark_node_get_heading_level(knoten)), laeufe(knoten))]
    case "thematic_break": return [.linie]
    case "block_quote":
      let innen = kinder(knoten).flatMap(block)
      return innen.isEmpty && !streng ? [] : [.zitat(innen)]
    case "code_block":
      let sprache = cmark_node_get_fence_info(knoten).map { String(cString: $0) } ?? ""
      var text = merker.original(inhalt(knoten))
      if text.hasSuffix("\n") { text.removeLast() }
      return [.code(sprache: sprache.split(whereSeparator: \.isWhitespace).first.map(String.init) ?? "", text: text)]
    case "html_block":
      let text = merker.original(inhalt(knoten)).trimmingCharacters(in: .newlines)
      return absatz(html(text).filter { !$0.text.isEmpty })
    case "list": return [.liste(liste(knoten))]
    case "table": return [tabelle(knoten)]
    default: return kinder(knoten).flatMap(block)
    }
  }

  private func liste(_ knoten: Knoten) -> Textaufbau.Liste {
    let nummeriert = cmark_node_get_list_type(knoten) == CMARK_ORDERED_LIST
    return Textaufbau.Liste(
      ab: nummeriert ? Int(cmark_node_get_list_start(knoten)) : nil,
      locker: cmark_node_get_list_tight(knoten) == 0,
      punkte: kinder(knoten).map { punkt in
        .init(
          erledigt: art(punkt) == "tasklist" ? cmark_gfm_extensions_get_tasklist_item_checked(punkt) : nil,
          inhalt: kinder(punkt).flatMap(block))
      })
  }

  private func tabelle(_ knoten: Knoten) -> Block {
    let spalten = Int(cmark_gfm_extensions_get_table_columns(knoten))
    let ausrichtung = cmark_gfm_extensions_get_table_alignments(knoten)
    let reihen = kinder(knoten).map { reihe in
      var zellen = kinder(reihe).map(laeufe)
      while zellen.count < spalten { zellen.append([]) }
      return zellen
    }
    return .tabelle(
      .init(
        kopf: reihen.first ?? [],
        seiten: (0..<spalten).map { spalte in
          switch ausrichtung?[spalte] {
          case UInt8(ascii: "c"): .mitte
          case UInt8(ascii: "r"): .rechts
          default: .links
          }
        },
        zeilen: Array(reihen.dropFirst())))
  }

  /// Teilt einen Absatz an abgesetzten Formeln, die bekommen ihren eigenen Platz.
  private func absatz(_ laeufe: [Lauf]) -> [Block] {
    var bloecke: [Block] = []
    var gesammelt: [Lauf] = []
    func ablegen() {
      let kern = beschnitten(gesammelt)
      if !kern.isEmpty { bloecke.append(.absatz(kern)) }
      gesammelt = []
    }
    for (stelle, lauf) in laeufe.enumerated() {
      guard lauf.art == .formel, let formel = Self.abgesetzt(lauf) else {
        // Ein Punkt oder Komma direkt hinter der Formel bekommt keine eigene Zeile.
        if case .formel(let formel)? = bloecke.last, gesammelt.isEmpty, stelle == laeufe.count - 1,
          [".", ",", ";"].contains(lauf.text.trimmingCharacters(in: .whitespacesAndNewlines))
        {
          bloecke[bloecke.count - 1] = .formel(formel + lauf.text.trimmingCharacters(in: .whitespacesAndNewlines))
          continue
        }
        gesammelt.append(lauf)
        continue
      }
      ablegen()
      bloecke.append(.formel(formel))
    }
    ablegen()
    return bloecke
  }

  private static let marke = "\u{2}"
  private static func abgesetzt(_ lauf: Lauf) -> String? {
    lauf.text.hasPrefix(marke) ? String(lauf.text.dropFirst()) : nil
  }

  private func beschnitten(_ laeufe: [Lauf]) -> [Lauf] {
    var laeufe = laeufe
    while let erster = laeufe.first, erster.art == .text {
      laeufe[0].text = String(erster.text.drop(while: \.isWhitespace))
      guard laeufe[0].text.isEmpty else { break }
      laeufe.removeFirst()
    }
    while let letzter = laeufe.last, letzter.art == .text {
      let kern = letzter.text.reversed().drop(while: \.isWhitespace).reversed()
      laeufe[laeufe.count - 1].text = String(kern)
      guard kern.isEmpty else { break }
      laeufe.removeLast()
    }
    return laeufe
  }

  // MARK: Text

  private func laeufe(_ knoten: Knoten) -> [Lauf] {
    var stil = Lauf(text: "")
    var ergebnis: [Lauf] = []
    sammeln(kinder(knoten), &stil, &ergebnis)
    if !streng { ergebnis = nachgeholfen(verbunden(ergebnis)) }
    ergebnis = verbunden(ergebnis)
    // In Tabellen und Überschriften gibt es keine eigene Zeile für Formeln.
    if art(knoten) != "paragraph" {
      for stelle in ergebnis.indices where ergebnis[stelle].art == .formel {
        if let formel = Self.abgesetzt(ergebnis[stelle]) { ergebnis[stelle].text = formel }
      }
    }
    return ergebnis
  }

  private func sammeln(_ knoten: [Knoten], _ stil: inout Lauf, _ ergebnis: inout [Lauf]) {
    func anfuegen(_ text: String, _ art: Lauf.Art = .text) {
      var lauf = stil
      lauf.text = text
      lauf.art = art
      ergebnis.append(lauf)
    }
    for kind in knoten {
      switch art(kind) {
      case "text":
        var text = ""
        for zeichen in inhalt(kind).unicodeScalars {
          guard let (ersatz, _) = merker[zeichen] else {
            text.unicodeScalars.append(zeichen)
            continue
          }
          if !text.isEmpty { anfuegen(text) }
          text = ""
          switch ersatz {
          case .formel(let formel, let abgesetzt): anfuegen(abgesetzt ? Self.marke + formel : formel, .formel)
          case .code(let code): anfuegen(code, .code)
          // Als eigene Art, damit die Nachhilfe ein gewolltes Sternchen nicht wegnimmt.
          case .zeichen(let zeichen): anfuegen(Self.fest(zeichen))
          }
        }
        if !text.isEmpty { anfuegen(text) }
      case "softbreak", "linebreak": anfuegen("\n")
      case "code": anfuegen(merker.original(inhalt(kind)), .code)
      case "html_inline":
        let marke = merker.original(inhalt(kind))
        if !streng, Self.anwenden(marke, &stil) { continue }
        for lauf in html(marke) where !lauf.text.isEmpty { anfuegen(lauf.text) }
      case "emph":
        let vorher = stil.kursiv
        stil.kursiv = true
        sammeln(kinder(kind), &stil, &ergebnis)
        stil.kursiv = vorher
      case "strong":
        let vorher = stil.fett
        stil.fett = true
        sammeln(kinder(kind), &stil, &ergebnis)
        stil.fett = vorher
      case "strikethrough":
        let vorher = stil.durchgestrichen
        stil.durchgestrichen = true
        sammeln(kinder(kind), &stil, &ergebnis)
        stil.durchgestrichen = vorher
      case "link", "image":
        // Bilder aus dem Netz lädt die App nicht nach, sie werden ein Link.
        let vorher = stil.link
        let vorherStil = stil
        let ziel = cmark_node_get_url(kind).map { merker.original(String(cString: $0)) } ?? ""
        stil.link = streng ? Self.adresse(ziel) ?? URL(string: "leer:") : Self.erlaubt(ziel)
        let anfang = ergebnis.count
        sammeln(kinder(kind), &stil, &ergebnis)
        if art(kind) == "image" {
          // Die Beschreibung eines Bildes ist einfacher Text.
          for stelle in anfang..<ergebnis.count {
            (ergebnis[stelle].fett, ergebnis[stelle].kursiv) = (vorherStil.fett, vorherStil.kursiv)
          }
        }
        if ergebnis.count == anfang, !streng, let link = stil.link { anfuegen(link.host() ?? ziel) }
        stil.link = vorher
      default: sammeln(kinder(kind), &stil, &ergebnis)
      }
    }
  }

  private static func adresse(_ ziel: String) -> URL? {
    URL(string: ziel) ?? ziel.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed).flatMap(URL.init(string:))
  }

  private static func erlaubt(_ ziel: String) -> URL? {
    guard let adresse = adresse(ziel), ["http", "https", "mailto"].contains(adresse.scheme?.lowercased() ?? "")
    else { return nil }
    return adresse
  }

  /// Nachbarn mit demselben Aussehen zusammenfassen.
  private func verbunden(_ laeufe: [Lauf]) -> [Lauf] {
    laeufe.reduce(into: []) { ergebnis, lauf in
      guard !lauf.text.isEmpty else { return }
      if let letzter = ergebnis.last, letzter.art == .text, lauf.art == .text {
        var gleich = letzter
        gleich.text = lauf.text
        if gleich == lauf {
          ergebnis[ergebnis.count - 1].text += lauf.text
          return
        }
      }
      ergebnis.append(lauf)
    }
  }

  // MARK: Nachhilfe

  /// Zeichen, die wirklich zu sehen sein sollen, tragen bis zum Schluss eine unsichtbare Marke.
  private static func fest(_ zeichen: String) -> String {
    String(zeichen.map { $0 == "*" ? "\u{1}" : $0 })
  }

  /// `**Preis:**30 €` ist nach den Regeln von Markdown nicht fett, gemeint ist es aber so. Und ein
  /// einzelnes, vergessenes `**` soll niemand sehen.
  private func nachgeholfen(_ laeufe: [Lauf]) -> [Lauf] {
    var ergebnis: [Lauf] = []
    var fett = false
    for lauf in laeufe {
      var lauf = lauf
      guard lauf.art == .text else {
        lauf.fett = lauf.fett || fett
        ergebnis.append(lauf)
        continue
      }
      let teile = lauf.text.components(separatedBy: "**")
      for (nummer, teil) in teile.enumerated() {
        if nummer > 0 { fett.toggle() }
        var stueck = lauf
        stueck.text = teil.replacingOccurrences(of: "\u{1}", with: "*")
        stueck.fett = lauf.fett || fett
        ergebnis.append(stueck)
      }
    }
    guard fett else { return ergebnis }
    // Ungerade Anzahl: Das letzte Zeichen war eins zu viel und wird nicht fett bis zum Ende.
    guard let letzte = laeufe.lastIndex(where: { $0.art == .text && $0.text.contains("**") }) else { return ergebnis }
    var ohne = laeufe
    let stelle = ohne[letzte].text.range(of: "**", options: .backwards)!
    ohne[letzte].text.removeSubrange(stelle)
    return nachgeholfen(ohne)
  }

  // MARK: HTML

  /// Ein paar Marken aus HTML benutzen Modelle auch mitten im Markdown. `true`, wenn erledigt.
  private static func anwenden(_ marke: String, _ stil: inout Lauf) -> Bool {
    let zu = marke.hasPrefix("</")
    let name = marke.drop { $0 == "<" || $0 == "/" }.prefix { $0.isLetter || $0.isNumber }.lowercased()
    switch name {
    case "b", "strong": stil.fett = !zu
    case "i", "em", "cite", "var": stil.kursiv = !zu
    case "u", "ins": stil.unterstrichen = !zu
    case "s", "del", "strike": stil.durchgestrichen = !zu
    case "sup": stil.hoch = !zu
    case "sub": stil.tief = !zu
    default: return false
    }
    return true
  }

  /// Marken, die nur etwas anordnen, verschwinden. Alles andere, etwa `<div>` in einer Erklärung,
  /// bleibt als Text stehen.
  private static let still: Set<String> = [
    "p", "span", "center", "font", "small", "big", "mark", "kbd", "samp", "code", "abbr", "details", "summary",
    "b", "strong", "i", "em", "cite", "var", "u", "ins", "s", "del", "strike", "sup", "sub", "br", "hr",
  ]

  /// Diese Marken zeigt GitHub laut Spezifikation immer als Text.
  private static let gefiltert: Set<String> = [
    "title", "textarea", "style", "xmp", "iframe", "noembed", "noframes", "script", "plaintext",
  ]

  private func html(_ text: String) -> [Lauf] {
    var stil = Lauf(text: "")
    var ergebnis: [Lauf] = []
    var rest = text[...]
    func anfuegen(_ text: String) {
      var lauf = stil
      lauf.text = text
      ergebnis.append(lauf)
    }
    while let auf = rest.firstIndex(of: "<") {
      anfuegen(Self.sonderzeichen(String(rest[..<auf])))
      if rest[auf...].hasPrefix("<!--") {
        rest = rest[auf...].range(of: "-->").map { rest[$0.upperBound...] } ?? ""
        continue
      }
      guard let zu = rest[auf...].firstIndex(of: ">") else {
        anfuegen(String(rest[auf...]))
        rest = ""
        break
      }
      let marke = String(rest[auf...zu])
      let name = marke.drop { $0 == "<" || $0 == "/" }.prefix { $0.isLetter || $0.isNumber }.lowercased()
      if name == "br" {
        anfuegen("\n")
      } else if streng {
        if erweiterungen.contains("tagfilter"), Self.gefiltert.contains(name) { anfuegen(marke) }
      } else if !Self.anwenden(marke, &stil), !Self.still.contains(name) {
        anfuegen(marke)
      }
      rest = rest[rest.index(after: zu)...]
    }
    anfuegen(Self.sonderzeichen(String(rest)))
    return ergebnis
  }

  private static func sonderzeichen(_ text: String) -> String {
    guard text.contains("&") else { return text }
    return [("&nbsp;", "\u{A0}"), ("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&#39;", "'"), ("&amp;", "&")]
      .reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
  }
}
