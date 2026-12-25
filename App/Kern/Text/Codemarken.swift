// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

/// Liest, was highlight.js liefert: Text mit `<span class="hljs-…">` und den fünf Ersatzzeichen
/// von HTML. Mehr kommt darin nicht vor.
enum Codemarken {
  struct Stueck: Equatable {
    var text: String
    /// Zum Beispiel "keyword". `nil` für normalen Code.
    let art: String?
  }

  static func lesen(_ html: String) -> [Stueck] {
    var ergebnis: [Stueck] = []
    var arten: [String?] = []
    var rest = html[...]
    func dazu(_ text: String) {
      guard !text.isEmpty else { return }
      let art = arten.last { $0 != nil } ?? nil
      if ergebnis.last?.art == art, !ergebnis.isEmpty {
        ergebnis[ergebnis.count - 1].text += text
      } else {
        ergebnis.append(Stueck(text: text, art: art))
      }
    }
    while let stelle = rest.firstIndex(where: { $0 == "<" || $0 == "&" }) {
      dazu(String(rest[..<stelle]))
      rest = rest[stelle...]
      if rest.hasPrefix("</span>") {
        _ = arten.popLast()
        rest = rest.dropFirst(7)
      } else if rest.hasPrefix("<span class=\""), let ende = rest.firstIndex(of: ">") {
        let klasse = rest[rest.index(rest.startIndex, offsetBy: 13)..<ende].dropLast()
        // Manche Blöcke tragen nur "language-css", die haben keine eigene Farbe.
        arten.append(klasse.hasPrefix("hljs-") ? klasse.dropFirst(5).filter { $0 != "_" } : nil)
        rest = rest[rest.index(after: ende)...]
      } else if let (zeichen, laenge) = ersatz(rest) {
        dazu(zeichen)
        rest = rest.dropFirst(laenge)
      } else {
        dazu(String(rest.removeFirst()))
      }
    }
    dazu(String(rest))
    return ergebnis
  }

  private static func ersatz(_ text: Substring) -> (String, Int)? {
    for (name, zeichen) in [("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&"), ("&quot;", "\""), ("&#x27;", "'")]
    where text.hasPrefix(name) {
      return (zeichen, name.count)
    }
    return nil
  }
}
