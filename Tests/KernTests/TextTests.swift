// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import XCTest

@testable import Kern

private let wurzel = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
  .deletingLastPathComponent()

private func datei(_ pfad: String) throws -> String {
  try String(contentsOf: wurzel.appending(path: pfad), encoding: .utf8)
}

/// Lässt alle Beispiele der offiziellen GFM-Spezifikation durch die Kette laufen und vergleicht jedes
/// Zeichen samt Aussehen mit dem HTML, das die Spezifikation verlangt.
final class GFMTests: XCTestCase {
  struct Beispiel {
    let nummer: Int
    let erweiterungen: [String]
    let markdown: String
    let html: String
  }

  static func beispiele() throws -> [Beispiel] {
    let zaun = String(repeating: "`", count: 32)
    var liste: [Beispiel] = []
    var teile: [[String]]?
    var erweiterungen: [String] = []
    for zeile in try datei("Tests/KernTests/Listen/gfm-spec.txt").components(separatedBy: "\n") {
      if teile == nil, zeile.hasPrefix(zaun + " example") {
        // Manche Beispiele brauchen eine Erweiterung, "disabled" sind dort nur die Aufgabenlisten.
        erweiterungen = zeile.dropFirst(zaun.count).split(separator: " ").dropFirst()
          .map { $0 == "disabled" ? "tasklist" : String($0) }
        teile = [[]]
      } else if let fertig = teile, zeile == zaun {
        let texte = fertig.map { ($0 + [""]).joined(separator: "\n").replacingOccurrences(of: "→", with: "\t") }
        liste.append(.init(nummer: liste.count + 1, erweiterungen: erweiterungen, markdown: texte[0], html: texte.count > 1 ? texte[1] : ""))
        teile = nil
      } else if teile != nil, zeile == ".", teile!.count == 1 {
        teile!.append([])
      } else if let letzter = teile?.indices.last {
        teile?[letzter].append(zeile)
      }
    }
    return liste
  }

  func testAlleBeispieleDerSpezifikation() throws {
    let beispiele = try Self.beispiele()
    XCTAssertGreaterThanOrEqual(beispiele.count, 672)
    var falsch: [String] = []
    var nurText = 0
    for beispiel in beispiele {
      let bloecke = Textaufbau.streng(beispiel.markdown, erweiterungen: beispiel.erweiterungen)
      // Rohes HTML zeigt die App nur als Text, der Aufbau lässt sich dort nicht vergleichen.
      let fremd = Abdruck.hatRohesHTML(beispiel)
      let ist = Abdruck.von(bloecke), soll = Abdruck.von(html: beispiel.html)
      let gleich = fremd ? Abdruck.nurZeichen(ist) == Abdruck.nurZeichen(soll) : ist == soll
      if fremd { nurText += 1 }
      if !gleich {
        falsch.append("Beispiel \(beispiel.nummer)\n\(beispiel.markdown)--- soll\n\(soll)\n--- ist\n\(ist)\n--- html\n\(beispiel.html)")
      }
    }
    print("GFM: \(beispiele.count - falsch.count) von \(beispiele.count) richtig, davon \(nurText) mit rohem HTML nur als Text verglichen")
    XCTAssertTrue(falsch.isEmpty, "\(falsch.count) falsch:\n" + falsch.prefix(6).joined(separator: "\n\n"))
  }

  /// Mit der Nachhilfe und halb geschrieben darf nichts abstürzen, egal wie seltsam der Text ist.
  func testAlleBeispieleHalbGeschrieben() throws {
    for beispiel in try Self.beispiele() {
      for ende in beispiel.markdown.indices { _ = Textaufbau.bloecke(String(beispiel.markdown[..<ende]), offen: true) }
      _ = Reintext.kopieren(beispiel.markdown)
      _ = Reintext.vorlesen(beispiel.markdown)
    }
  }
}

/// Bringt Bausteine und HTML in dieselbe Form, damit man sie vergleichen kann.
enum Abdruck {
  private static let bloecke: Set<String> = [
    "h1", "h2", "h3", "h4", "h5", "h6", "blockquote", "ul", "ol", "li", "pre", "table", "th", "td",
  ]
  private static let stile = ["strong": "f", "em": "k", "del": "d", "code": "c", "a": "l"]
  private static let bekannt = bloecke.union(stile.keys).union(["p", "br", "hr", "img", "thead", "tbody", "tr", "input"])

  static func hatRohesHTML(_ beispiel: GFMTests.Beispiel) -> Bool {
    marken(beispiel.html).contains { !bekannt.contains($0) } || marken(beispiel.markdown).contains(where: bekannt.contains)
  }

  private static func marken(_ html: String) -> [String] {
    var liste: [String] = []
    var rest = html[...]
    while let auf = rest.firstIndex(of: "<") {
      rest = rest[rest.index(after: auf)...]
      liste.append(rest.drop { $0 == "/" }.prefix { $0 != ">" && !$0.isWhitespace && $0 != "/" }.lowercased())
      rest = rest.firstIndex(of: ">").map { rest[rest.index(after: $0)...] } ?? ""
    }
    return liste
  }

  static func nurZeichen(_ zeilen: [String]) -> String {
    zeilen.map { $0.split(separator: "\u{3}", maxSplits: 1, omittingEmptySubsequences: false).last.map(String.init) ?? "" }.joined().filter { !$0.isWhitespace }
  }

  // MARK: Aus Bausteinen

  static func von(_ liste: [Textaufbau.Block]) -> [String] {
    var ergebnis: [String] = []
    func zeile(_ pfad: String, _ laeufe: [Textaufbau.Lauf]) {
      for lauf in laeufe {
        var stil = ""
        if lauf.fett { stil += "f" }
        if lauf.kursiv { stil += "k" }
        if lauf.durchgestrichen { stil += "d" }
        if lauf.art == .code { stil += "c" }
        if lauf.link != nil { stil += "l" }
        ergebnis.append("\(pfad)|\(stil)\u{3}\(lauf.text)")
      }
    }
    func gehen(_ pfad: String, _ bloecke: [Textaufbau.Block]) {
      for block in bloecke {
        switch block {
        case .absatz(let laeufe): zeile(pfad, laeufe)
        case .ueberschrift(let stufe, let laeufe): zeile("\(pfad)/h\(stufe)", laeufe)
        case .linie: ergebnis.append("\(pfad)/hr|\u{3}-")
        case .code(let sprache, let text): ergebnis.append("\(pfad)/pre \(sprache)|\u{3}\(text)")
        case .formel(let text): ergebnis.append("formel \(text)")
        case .zitat(let innen):
          ergebnis.append("\(pfad)/blockquote|\u{3}")
          gehen(pfad + "/blockquote", innen)
        case .tabelle(let tabelle):
          for zelle in tabelle.kopf { zeile("\(pfad)/table/th", zelle) }
          for reihe in tabelle.zeilen { for zelle in reihe { zeile("\(pfad)/table/td", zelle) } }
        case .liste(let liste):
          let art = liste.ab.map { "ol\($0)" } ?? "ul"
          for punkt in liste.punkte {
            let haken = punkt.erledigt.map { $0 ? " x" : " o" } ?? ""
            ergebnis.append("\(pfad)/\(art)/li\(haken)|\u{3}")
            gehen("\(pfad)/\(art)/li", punkt.inhalt)
          }
        }
      }
    }
    gehen("", liste)
    return zusammen(ergebnis)
  }

  // MARK: Aus HTML

  static func von(html: String) -> [String] {
    var ergebnis: [String] = []
    var pfad: [String] = []
    var stil: [String] = []
    var rest = html[...]
    func text(_ roh: Substring) {
      guard !roh.isEmpty else { return }
      let inPre = pfad.last?.hasPrefix("pre") == true
      let stile = inPre ? "" : ["f", "k", "d", "c", "l"].filter(stil.contains).joined()
      ergebnis.append((pfad.isEmpty ? "" : "/" + pfad.joined(separator: "/")) + "|\(stile)\u{3}\(entziffert(String(roh)))")
    }
    while let auf = rest.firstIndex(of: "<") {
      text(rest[..<auf])
      guard let zu = rest[auf...].firstIndex(of: ">") else { break }
      let marke = rest[rest.index(after: auf)..<zu]
      rest = rest[rest.index(after: zu)...]
      let schliesst = marke.hasPrefix("/")
      let name = marke.drop { $0 == "/" }.prefix { !$0.isWhitespace && $0 != "/" }.lowercased()
      func angabe(_ was: String) -> String? {
        marke.range(of: "\(was)=\"").map { entziffert(String(marke[$0.upperBound...].prefix { $0 != "\"" })) }
      }
      switch name {
      case "hr": ergebnis.append((pfad.isEmpty ? "" : "/" + pfad.joined(separator: "/")) + "/hr|\u{3}-")
      case "br": text("\n")
      case "img":
        stil.append("l")
        text((angabe("alt") ?? "")[...])
        stil.removeLast()
      case "input": ergebnis[ergebnis.count - 1] = ergebnis.last!.replacingOccurrences(of: "li|", with: marke.contains("checked") ? "li x|" : "li o|")
      case "code" where !schliesst && pfad.last?.hasPrefix("pre") == true:
        if let sprache = angabe("class") { pfad[pfad.count - 1] = "pre " + sprache.dropFirst("language-".count) }
      case _ where bloecke.contains(name):
        if schliesst {
          pfad.removeLast()
        } else {
          pfad.append(name == "ol" ? "ol\(angabe("start") ?? "1")" : name == "pre" ? "pre " : name)
          if name == "li" || name == "blockquote" { ergebnis.append("/" + pfad.joined(separator: "/") + "|\u{3}") }
          if name == "pre", rest.hasPrefix("<code></code>") || rest.hasPrefix("<code class=\"language-;\"></code>") {
            // Leerer Codeblock
            ergebnis.append("/" + pfad.joined(separator: "/") + (rest.hasPrefix("<code>") ? "" : ";") + "|\u{3}")
          }
        }
      case _ where stile[name] != nil:
        if schliesst { if let stelle = stil.lastIndex(of: stile[name]!) { stil.remove(at: stelle) } } else { stil.append(stile[name]!) }
      default: break
      }
    }
    text(rest)
    return zusammen(ergebnis)
  }

  private static func entziffert(_ text: String) -> String {
    [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&amp;", "&")].reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
  }

  /// Leerraum zählt nur im Code, gleiche Nachbarn werden eins.
  private static func zusammen(_ zeilen: [String]) -> [String] {
    var ergebnis: [(String, String)] = []
    for zeile in zeilen {
      let teile = zeile.split(separator: "\u{3}", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
      let code = teile[0].contains("pre ")
      let text = code ? teile[1].trimmingCharacters(in: .newlines) : teile[1].filter { !$0.isWhitespace }
      let marke = teile[0].hasSuffix("li|") || teile[0].hasSuffix("li x|") || teile[0].hasSuffix("li o|") || teile[0].hasSuffix("blockquote|")
      if text.isEmpty, !(marke && teile[1].isEmpty), !code { continue }
      if let letzter = ergebnis.last, letzter.0 == teile[0], !letzter.1.isEmpty, !text.isEmpty, !code, text != "-" {
        ergebnis[ergebnis.count - 1].1 += text
      } else {
        ergebnis.append((teile[0], text))
      }
    }
    return ergebnis.map { "\($0.0)\u{3}\($0.1)" }
  }
}

final class FormelTests: XCTestCase {
  struct Eintrag: Decodable {
    let name: String
    let formel: String
    let gross: Bool
  }

  func testGanzeKaTeXListe() throws {
    let liste = try JSONDecoder().decode([Eintrag].self, from: Data(datei("App/Texte/KaTeX-Liste.json").utf8))
    XCTAssertGreaterThan(liste.count, 1000)
    let ohne = liste.filter { Formel.zeichenbar($0.formel) == nil }
    print("KaTeX-Liste: \(liste.count - ohne.count) von \(liste.count) zeichenbar, nicht: \(ohne.map(\.name))")
    XCTAssertEqual(Set(ohne.map(\.name)), ["\\begingroup", "\\endgroup", "\\includegraphics"])
    var roh: [String] = []
    var leer: [String] = []
    for eintrag in liste {
      let text = Formel.lesbar(eintrag.formel)
      if text.contains("\\"), !eintrag.name.contains("backslash"), !eintrag.name.contains("setminus"), eintrag.name != "\\verb" { roh.append("\(eintrag.name): \(text)") }
      if text.isEmpty { leer.append(eintrag.name) }
      _ = Formel.gesprochen(eintrag.formel)
    }
    print("ohne Text:", leer)
    XCTAssertTrue(roh.isEmpty, roh.joined(separator: "\n"))
  }

  func testLesbar() {
    let paare = [
      ("x^2 + y_1 = \\sqrt{a+b}", "x² + y₁ = √(a + b)"),
      ("\\frac{-b \\pm \\sqrt{b^2-4ac}}{2a}", "(-b ± √(b² - 4ac))/2a"),
      ("90^\\circ, \\text{Zeit } t \\to \\infty", "90°, Zeit t → ∞"),
      ("3{,}5 \\cdot 2 = 7", "3,5 · 2 = 7"),
      ("\\ce{2H2 + O2 -> 2H2O}", "2 H₂ + O₂ → 2 H₂O"),
      ("\\ce{SO4^2-}", "SO₄²⁻"),
      ("\\mathbb{N} \\subset \\mathbb{R}", "ℕ ⊂ ℝ"),
      ("\\sum_{k=1}^{n} k", "∑ₖ₌₁ⁿ k"),
      ("20% \\cdot 50", "20% · 50"),
      ("\\begin{aligned} x + 1 &= 3 \\\\ x &= 2 \\end{aligned}", "x + 1 = 3\nx = 2"),
      ("\\begin{pmatrix} 1 & 2 \\\\ 3 & 4 \\end{pmatrix}", "(1, 2; 3, 4)"),
      ("a \\neq b", "a ≠ b"), ("\\text{Größe}", "Größe"), ("e^{i\\pi}", "e^iπ"), ("\\sin^2 x", "sin² x"),
      ("\\vec{v}", "v⃗"), ("\\SI{5}{km}", "5 km"), ("\\euro", "€"),
      ("\\gibtesnicht{x} + \\frac{1}{2}", "gibtesnicht x + Bruch 1 2"),
    ]
    for (formel, soll) in paare { XCTAssertEqual(Formel.lesbar(formel), soll, formel) }
  }

  func testGesprochen() {
    let paare = [
      ("x^2 + 1 = 5", "x hoch 2 plus 1 gleich 5"),
      ("\\frac{1}{2}", "1 durch 2"),
      ("\\sqrt{x}", "Wurzel aus x"),
      ("\\int_0^1 x\\,dx", "Integral von 0 bis 1 über x d x"),
      ("\\lim_{x \\to 0} f(x)", "Limes für x gegen 0 von f Klammer auf x Klammer zu"),
      ("\\log_2 8", "Logarithmus zur Basis 2 von 8"),
      ("\\alpha = 90^\\circ", "alpha gleich 90 Grad"),
      ("3 \\cdot 4", "3 mal 4"),
      ("\\left| x \\right|", "Betrag von x,"),
      ("\\binom{6}{2}", "6 über 2"),
    ]
    for (formel, soll) in paare { XCTAssertEqual(Formel.gesprochen(formel), soll, formel) }
  }

  func testKaputtesStuerztNichtAb() {
    for kaputt in ["\\", "{", "}", "^", "_{", "\\frac{", "\\sqrt[", "\\frac", "x^\\", "\\left(", "\\begin{pmatrix} 1", "\\\\", "&"] {
      _ = Formel.zeichenbar(kaputt)
      _ = Formel.lesbar(kaputt)
      _ = Formel.gesprochen(kaputt)
    }
    XCTAssertEqual(Formel.lesbar("\\frac{1}{2"), "1/2")
    XCTAssertNotNil(Formel.zeichenbar("a &= b \\\\ &= c"))
    _ = Formel.lesbar(String(repeating: "{", count: 20000))
    _ = Formel.lesbar(String(repeating: "\\sqrt{", count: 5000))
  }
}

final class DarstellungTests: XCTestCase {
  private typealias L = Textaufbau.Lauf
  private func absatz(_ text: String, offen: Bool = false) -> [Textaufbau.Lauf] {
    guard case .absatz(let laeufe)? = Textaufbau.bloecke(text, offen: offen).first else { return [] }
    return laeufe
  }

  /// Alles, was zu sehen ist, ohne Leerraum. Formeln und Code zählen als ihr Text.
  private func sichtbar(_ bloecke: [Textaufbau.Block]) -> String {
    func t(_ laeufe: [Textaufbau.Lauf]) -> String { laeufe.map { $0.art == .formel ? "⟦\($0.text)⟧" : $0.text }.joined() }
    func b(_ block: Textaufbau.Block) -> String {
      switch block {
      case .absatz(let laeufe), .ueberschrift(_, let laeufe): t(laeufe)
      case .liste(let liste): liste.punkte.map { $0.inhalt.map(b).joined() }.joined()
      case .tabelle(let tabelle): (tabelle.kopf + tabelle.zeilen.flatMap { $0 }).map(t).joined()
      case .code(_, let text): text
      case .formel(let text): "⟦\(text)⟧"
      case .zitat(let innen): innen.map(b).joined()
      case .linie: ""
      }
    }
    return bloecke.map(b).joined().filter { !$0.isWhitespace }
  }

  /// Schreibt den Text Zeichen für Zeichen, wie die KI. Was einmal zu sehen ist, muss auch am Ende
  /// genau dort stehen. So blitzt kein `**` und kein `$` auf, und nichts springt.
  private func pruefeSchreiben(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
    let ende = sichtbar(Textaufbau.bloecke(text))
    var fehler: [String] = []
    var stand = String.UnicodeScalarView()
    for zeichen in text.unicodeScalars {
      stand.append(zeichen)
      let jetzt = sichtbar(Textaufbau.bloecke(String(stand), offen: true))
      if !ende.unicodeScalars.starts(with: jetzt.unicodeScalars) {
        let gemeinsam = zip(ende, jetzt).prefix { $0 == $1 }.count
        fehler.append("nach …\(String(stand).suffix(30).debugDescription): …\(jetzt.dropFirst(max(0, gemeinsam - 10)).prefix(40))… statt …\(ende.dropFirst(max(0, gemeinsam - 10)).prefix(40))…")
      }
    }
    XCTAssertTrue(fehler.isEmpty, "\(fehler.count) mal falsch:\n" + fehler.prefix(8).joined(separator: "\n"), file: file, line: line)
  }

  func testTestseiteBeimSchreiben() throws { pruefeSchreiben(try datei("App/Texte/Darstellung.md")) }

  func testTestseiteOhneRoheZeichen() throws {
    let text = sichtbar(Textaufbau.bloecke(try datei("App/Texte/Darstellung.md")))
    let ohneFormeln = text.replacingOccurrences(of: "⟦[^⟧]*⟧", with: "", options: .regularExpression)
      .replacingOccurrences(of: "n**0.5", with: "")  // steht so im Python-Beispiel
    for roh in ["**", "~~", "##", "$$", "\\(", "\\[", "](", "|", "[x]", "```"] { XCTAssertFalse(ohneFormeln.contains(roh), roh) }
    let kopie = Reintext.kopieren(try datei("App/Texte/Darstellung.md")).replacingOccurrences(of: "n**0.5", with: "")
    for roh in ["**", "~~", "##", "$$", "\\", "](", "[x]", "```", "\u{1}", "\u{2}"] { XCTAssertFalse(kopie.contains(roh), roh) }
  }

  func testAndereTexteBeimSchreiben() {
    for text in [
      "Klar! Hier sind **drei Ideen**:\n\n1. **Kino:** Der *neue* Film\n2. **Essen:**Pizza\n\nWas meinst du?",
      "Das kostet 30 $ oder 40 $ im Monat, also $360 im Jahr. Und 5$ extra.",
      "* eins\n* **zwei**\n  * _drei_\n\nText mit `a*b` und ``c`d``.",
      "Siehe [hier](https://a.de/x_(y)) und [1] und [ ] leer.\n\nEnde",
      "| A | B |\n|---|---|\n| **1** | $x$ |\n| 2 | [L](https://b.de) |\n\nDanach.",
      "Vorher\n```html\n<b>**nicht fett**</b> $kein$\n```\nNachher **fett**",
      "Es gilt \\(a_1 * b_1 = c\\) und\n\\[ x = \\frac{1}{2} \\]\nfertig.",
      "Kleiner: a < b und c > d & e. HTML: <b>fett</b><br>neu",
      "Titel\n\n---\n\nText\n\n***\n\nEnde -- mit Strich - und mehr",
      "2 * 3 * 4 = 24, 2*3 = 6, Schüler*innen und Lehrer*innen, 2**3 = 8",
      "Emoji 👨‍👩‍👧 und 👍🏽 und 🇩🇪🇫🇷 und é und é.",
      "> **Zitat**\n> weiter\n\n- [ ] offen\n- [x] fertig",
      "Zahl am Anfang:\n100 Euro\n1999. Das war gut.",
    ] { pruefeSchreiben(text) }
  }

  /// So schrieb Bienenelfe am 26.12.2026 eine Webseite hin, ganz ohne ```.
  func testHTMLOhneZaun() {
    func codes(_ text: String) -> [String] {
      Textaufbau.bloecke(text).compactMap { if case .code(_, let inhalt) = $0 { inhalt } else { nil } }
    }
    let seite = "<!DOCTYPE html>\n<html lang=\"de\">\n<head>\n<style>\n\nbody { margin: 0 }\n</style>\n</head>\n"
      + "<body>\n\n    <h2>Speisekarte</h2> 5 $ und 6 $\n</body>\n</html>"
    XCTAssertEqual(codes("Hier ist die Seite:\n\n" + seite + "\n\nViel Erfolg!"), [seite])
    XCTAssertEqual(codes(seite), [seite])
    // Noch beim Schreiben ist es schon ein Codeblock.
    XCTAssertEqual(Textaufbau.bloecke("<!DOCTYPE html>\n<html>\n<bo", offen: true).count, 1)
    let stueck = "<div class=\"filter\">\n  <button>Essen</button>\n</div>"
    XCTAssertEqual(codes(stueck + "\n\nDas ist der Filter."), [stueck + "\n"])
    // Eine Marke in einer Erklärung bleibt Text, und ein echter Zaun bleibt, wie er ist.
    XCTAssertEqual(codes("<div> ist ein Behälter.\nMehr nicht."), [])
    XCTAssertEqual(codes("```html\n<html>\n</html>\n```"), ["<html>\n</html>"])
    pruefeSchreiben("Los:\n\n" + seite + "\n\nFertig.")
  }

  func testNachhilfe() {
    XCTAssertEqual(absatz("**Preis:**30 €"), [L(text: "Preis:", fett: true), L(text: "30 €")])
    XCTAssertEqual(absatz("Ein **vergessenes Ende"), [L(text: "Ein vergessenes Ende")])
    XCTAssertEqual(absatz("Schüler*innen und Lehrer*innen"), [L(text: "Schüler*innen und Lehrer*innen")])
    XCTAssertEqual(absatz("2*3*4 und a*b*c und 2**3**4"), [L(text: "2*3*4 und a*b*c und 2**3**4")])
    XCTAssertEqual(absatz("Datei a\\_b \\*x\\* \\*\\*y\\*\\*"), [L(text: "Datei a_b *x* **y**")])
    XCTAssertEqual(absatz("Wie geht`s"), [L(text: "Wie geht`s")])
    XCTAssertEqual(Textaufbau.bloecke("##Titel"), [.ueberschrift(stufe: 2, [L(text: "Titel")])])
    XCTAssertEqual(absatz("#hashtag"), [L(text: "#hashtag")])
    guard case .tabelle(let t)? = Textaufbau.bloecke("| A | B | C |\n|---|---|\n| 1 | 2 | 3 |").first else { return XCTFail() }
    XCTAssertEqual(t.kopf.count, 3)
    XCTAssertEqual(absatz("Ein <div> und H<sub>2</sub>O"), [L(text: "Ein <div> und H"), L(text: "2", tief: true), L(text: "O")])
  }

  func testFormelnErkennen() {
    XCTAssertEqual(absatz("Es gilt $E = mc^2$ hier."), [L(text: "Es gilt "), L(text: "E = mc^2", art: .formel), L(text: " hier.")])
    XCTAssertEqual(absatz("**Es gilt $x$**"), [L(text: "Es gilt ", fett: true), L(text: "x", art: .formel, fett: true)])
    for preis in [
      "Das kostet 30 $ oder 40 $.", "Zwischen $5 und $10", "Von $5-$10", "Ein 20 $-Schein und ein 50 $-Schein",
      "US$ 30 bis US$ 50", "10$/Monat oder 100$/Jahr", "ein 20$-Schein und ein 50$-Schein", "$30", "30 $", "$20 pro Kopf, macht 80$",
    ] { XCTAssertEqual(absatz(preis), [L(text: preis)]) }
    XCTAssertEqual(
      Textaufbau.bloecke("Also:\n$$\n\\frac{a}{b}\n$$\nEnde"),
      [.absatz([L(text: "Also:")]), .formel("\\frac{a}{b}"), .absatz([L(text: "Ende")])])
    XCTAssertEqual(Textaufbau.bloecke("> $$\n> a\n> = b\n> $$"), [.zitat([.formel("a\n= b")])])
    XCTAssertEqual(Textaufbau.bloecke("\\[ x^2 \\]."), [.formel("x^2.")])
    XCTAssertEqual(Textaufbau.bloecke("\\begin{align}\na &= b\n\\end{align}"), [.formel("\\begin{align}\na &= b\n\\end{align}")])
    XCTAssertEqual(Textaufbau.bloecke("Rest: $$x = \\frac{1}{2"), [.absatz([L(text: "Rest:")]), .formel("x = \\frac{1}{2")])
    XCTAssertEqual(Textaufbau.bloecke("```\n$a$ **b**\n```"), [.code(sprache: "", text: "$a$ **b**")])
    XCTAssertEqual(Textaufbau.bloecke("Text\n\n    $a$ `b` \\* c"), [.absatz([L(text: "Text")]), .code(sprache: "", text: "$a$ `b` \\* c")])
  }

  func testSteuerzeichen() {
    XCTAssertEqual(Steuerzeichen.entfernt("<|channel>thought\nHm<channel|>Hallo<turn|><eos>"), "thought\nHmHallo")
    XCTAssertEqual(Steuerzeichen.entfernt("a<|tool_call>x<tool_call|>b<|\"|>c<unused12>"), "axbc")
    XCTAssertEqual(Steuerzeichen.entfernt("a < b, <div> und <a href=\"x\">"), "a < b, <div> und <a href=\"x\">")
    for halb in ["Hallo<", "Hallo<|", "Hallo<|chan", "Hallo<turn|", "Hallo<channel"] {
      XCTAssertEqual(Steuerzeichen.entfernt(halb, offen: true), "Hallo", halb)
    }
    XCTAssertEqual(Steuerzeichen.entfernt("Hallo\u{FFFD}", offen: true), "Hallo")
    XCTAssertEqual(Steuerzeichen.entfernt("Größe ä", offen: true), "Größe ä")
    XCTAssertEqual(Steuerzeichen.entfernt("Hey 👨\u{200D}", offen: true), "Hey ")
  }

  func testKopierenUndVorlesen() {
    let text = """
      ## Hey 👋
      **Das** ist $x^2$, siehe [hier](https://a.de).

      - a
        - b
      - [x] c

      | N | W |
      |---|---|
      | 1 | *2* |

      ```
      code
      ```
      """
    XCTAssertEqual(
      Reintext.kopieren(text),
      "Hey 👋\n\nDas ist x², siehe hier (https://a.de).\n\n• a\n  • b\n☑ c\n\nN\tW\n1\t2\n\ncode")
    XCTAssertEqual(
      Reintext.vorlesen(text),
      ["Hey .", "Das ist x hoch 2 , siehe hier.", "a\nb.\nc", "N: 1, W: 2", "Hier steht ein Stück Code."])
    XCTAssertEqual(Reintext.vorlesen("Super 😀 gemacht 👍🏽! 1️⃣ 100 %"), ["Super gemacht ! 100 %"])
  }

  func testSchnellGenug() throws {
    let text = String(repeating: try datei("App/Texte/Darstellung.md") + "\n\n", count: 4)
    let beginn = Date()
    for _ in 0..<10 { _ = Textaufbau.bloecke(text, offen: true) }
    print("Zerlegen von \(text.count) Zeichen: \(Int(Date().timeIntervalSince(beginn) * 100)) ms ohne Optimierung")
  }
}

final class CodeTests: XCTestCase {
  /// Ausgaben von highlight.js 11.12, wie sie in der App ankommen.
  func testMarken() {
    let html =
      "<span class=\"hljs-keyword\">def</span> <span class=\"hljs-title function_\">f</span>(<span class=\"hljs-params\">x</span>):\n    <span class=\"hljs-keyword\">return</span> <span class=\"hljs-string\">f&quot;a<span class=\"hljs-subst\">{x}</span>&quot;</span> &lt; <span class=\"language-css\">&#x27;b&#x27;</span> &amp;&amp; c"
    let stuecke = Codemarken.lesen(html)
    XCTAssertEqual(stuecke.map(\.text).joined(), "def f(x):\n    return f\"a{x}\" < 'b' && c")
    XCTAssertEqual(stuecke.first, .init(text: "def", art: "keyword"))
    XCTAssertEqual(stuecke.first { $0.text == "f" }?.art, "title function")
    XCTAssertEqual(stuecke.first { $0.text == "{x}" }?.art, "subst")
  }

  func testRichtung() {
    XCTAssertTrue(Textrichtung.istRechtsNachLinks("1. مرحبا بالعالم"))
    XCTAssertTrue(Textrichtung.istRechtsNachLinks("„שלום“ heißt hallo"))
    XCTAssertFalse(Textrichtung.istRechtsNachLinks("Hallo heißt שלום"))
    XCTAssertFalse(Textrichtung.istRechtsNachLinks("30 € 😀"))
  }
}
