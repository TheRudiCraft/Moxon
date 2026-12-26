// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Macht den Text der KI fertig für `cmark-gfm`:
/// - Formeln und Code kommen heraus und werden durch ein unsichtbares Ersatzzeichen vertreten. So
///   macht Markdown aus `a_1 * b_1` keine Schrägschrift.
/// - Kleine Fehler, die Sprachmodelle machen, werden ausgebügelt (`##Titel`, `2*3*4`, `Schüler*innen`).
/// - Solange die KI schreibt, wird Angefangenes unsichtbar geschlossen oder zurückgehalten.
enum Vorbereitung {
  enum Ersatz: Equatable, Sendable {
    case formel(String, abgesetzt: Bool)
    case code(String)
    case zeichen(String)
  }

  /// Merkt sich, was hinter den Ersatzzeichen steckt.
  struct Merker: Sendable {
    fileprivate static let erstes: UInt32 = 0x10F000
    fileprivate static let platz = 4000
    private(set) var liste: [(ersatz: Ersatz, original: String)] = []

    fileprivate mutating func merken(_ ersatz: Ersatz, _ original: some Sequence<Unicode.Scalar>) -> Unicode.Scalar? {
      guard liste.count < Self.platz else { return nil }
      var text = String.UnicodeScalarView()
      text.append(contentsOf: original)
      liste.append((ersatz, String(text)))
      return Unicode.Scalar(Self.erstes + UInt32(liste.count - 1))
    }

    subscript(_ zeichen: Unicode.Scalar) -> (ersatz: Ersatz, original: String)? {
      guard zeichen.value >= Self.erstes, zeichen.value < Self.erstes + UInt32(liste.count) else { return nil }
      return liste[Int(zeichen.value - Self.erstes)]
    }

    /// Setzt überall wieder ein, was ursprünglich dastand.
    func original(_ text: String) -> String {
      guard text.unicodeScalars.contains(where: { $0.value >= Self.erstes }) else { return text }
      return text.unicodeScalars.reduce(into: "") { ergebnis, zeichen in
        if let eintrag = self[zeichen] { ergebnis += eintrag.original } else { ergebnis.unicodeScalars.append(zeichen) }
      }
    }
  }

  static func machen(_ text: String, offen: Bool) -> (String, Merker) {
    var arbeit = Arbeit(text, offen: offen)
    arbeit.zeilenweise()
    if offen { arbeit.endeVersorgen() }
    var ergebnis = String.UnicodeScalarView()
    ergebnis.append(contentsOf: arbeit.aus)
    return (String(ergebnis), arbeit.merker)
  }

  /// Umgebungen, die manche Modelle ohne Dollarzeichen hinschreiben.
  static let umgebungen: Set<String> = [
    "align", "align*", "aligned", "equation", "equation*", "gather", "gather*", "gathered", "alignat", "alignat*",
    "split", "cases", "matrix", "pmatrix", "bmatrix", "vmatrix", "Vmatrix", "Bmatrix", "array", "eqnarray",
    "eqnarray*", "multline", "multline*", "CD",
  ]

  /// Ist das eine Formel oder nur Text zwischen zwei Preisen wie "20 $-Schein und ein 50 $"?
  static func istFormel(_ inhalt: some Collection<Unicode.Scalar>) -> Bool {
    let text = String(String.UnicodeScalarView(inhalt))
    if text.contains(where: { "\\^_=<>+{}".contains($0) }) { return true }
    if text.contains(" | ") { return false }
    let woerter = text.split { !$0.isLetter }.filter { $0.count > 2 }
    return woerter.count < 2
  }
}

private typealias Z = Unicode.Scalar

extension Unicode.Scalar {
  fileprivate var istLeer: Bool { properties.isWhitespace }
  fileprivate var istBuchstabe: Bool { properties.isAlphabetic }
  fileprivate var istZiffer: Bool { value >= 48 && value <= 57 }
  fileprivate var istWort: Bool { istBuchstabe || istZiffer }
  fileprivate var istSatzzeichen: Bool { !istWort && !istLeer && value < Vorbereitung.Merker.erstes }
}

private struct Arbeit {
  let ein: [Z]
  let offen: Bool
  var aus: [Z] = []
  var merker = Vorbereitung.Merker()
  private var i = 0
  /// Ab hier läuft im Ergebnis der letzte zusammenhängende Absatz. `nil` mitten in einem Codeblock.
  private var absatzAb: Int? = 0
  /// Die KI hat mitten in einer Formel aufgehört, dahinter kommt nichts mehr.
  private var abgebrochen = false

  init(_ text: String, offen: Bool) {
    ein = text.replacingOccurrences(of: "\r\n", with: "\n").unicodeScalars.filter {
      $0.value < Vorbereitung.Merker.erstes && $0.value != 0
    }
    self.offen = offen
    aus.reserveCapacity(ein.count + 16)
  }

  private func zeilenende(ab stelle: Int) -> Int { ein[stelle...].firstIndex(of: "\n") ?? ein.count }

  private func istLeer(_ bereich: Range<Int>) -> Bool { ein[bereich].allSatisfy(\.istLeer) }

  private func steht(_ was: StaticString, bei stelle: Int, bis ende: Int? = nil) -> Bool {
    let laenge = was.utf8CodeUnitCount
    guard stelle >= 0, stelle + laenge <= ende ?? ein.count else { return false }
    return was.withUTF8Buffer { puffer in (0..<laenge).allSatisfy { ein[stelle + $0].value == UInt32(puffer[$0]) } }
  }

  /// Anfang des eigentlichen Inhalts hinter Einrückung, `>` und Listenzeichen.
  private func inhaltsbeginn(_ zeile: [Z], ab: Int = 0) -> Int {
    var j = ab
    while j < zeile.count {
      if zeile[j].istLeer || zeile[j] == ">" {
        j += 1
      } else if "-*+".unicodeScalars.contains(zeile[j]), j + 1 < zeile.count, zeile[j + 1].istLeer {
        j += 2
      } else if zeile[j].istZiffer {
        var k = j
        while k < zeile.count, k - j < 9, zeile[k].istZiffer { k += 1 }
        guard k + 1 < zeile.count, ".)".unicodeScalars.contains(zeile[k]), zeile[k + 1].istLeer else { return j }
        j = k + 2
      } else {
        return j
      }
    }
    return j
  }

  /// Öffnender Codezaun: Zeichen und Länge.
  private func zaun(_ zeile: [Z]) -> (Z, Int)? {
    let j = inhaltsbeginn(zeile)
    guard j < zeile.count, zeile[j] == "`" || zeile[j] == "~" else { return nil }
    let laenge = zeile[j...].prefix { $0 == zeile[j] }.count
    guard laenge >= 3 else { return nil }
    if zeile[j] == "`", zeile[(j + laenge)...].contains("`") { return nil }
    return (zeile[j], laenge)
  }

  // MARK: Zeilen

  mutating func zeilenweise() {
    while i < ein.count, !abgebrochen {
      let ende = zeilenende(ab: i)
      let zeile = Array(ein[i..<ende])
      if let (zeichen, laenge) = zaun(zeile) {
        codeblock(zeichen, laenge)
        continue
      }
      if zeile.allSatisfy(\.istLeer) {
        aus.append(contentsOf: zeile)
        if ende < ein.count { aus.append("\n") }
        absatzAb = aus.count
        i = ende + 1
        continue
      }
      if htmlOhneZaun(zeile) { continue }
      titelRichten(zeile)
      if trennzeileRichten(zeile, ende) { continue }
      absatzzeile(bis: ende)
    }
  }

  private mutating func codeblock(_ zeichen: Z, _ laenge: Int) {
    let anfang = zeilenende(ab: i)
    // Solange die Sprache noch geschrieben wird, kommt der Block noch nicht.
    if offen, anfang == ein.count {
      i = ein.count
      absatzAb = nil
      return
    }
    aus.append(contentsOf: ein[i..<min(anfang + 1, ein.count)])
    i = min(anfang + 1, ein.count)
    absatzAb = nil
    while i < ein.count {
      let ende = zeilenende(ab: i)
      let kern = ein[i..<ende].drop { $0.istLeer || $0 == ">" }
      let striche = kern.prefix { $0 == zeichen }.count
      let nurStriche = striche > 0 && kern.dropFirst(striche).allSatisfy(\.istLeer)
      if nurStriche, striche >= laenge {
        aus.append(contentsOf: ein[i..<min(ende + 1, ein.count)])
        i = ende + 1
        absatzAb = aus.count
        return
      }
      if offen, ende == ein.count, nurStriche {
        i = ein.count
        return
      }
      aus.append(contentsOf: ein[i..<min(ende + 1, ein.count)])
      i = ende + 1
    }
  }

  // MARK: HTML ohne Zaun

  private static let seitenanfaenge = ["<!doctype html", "<html"]
  private static let bausteinanfaenge = [
    "<head", "<body", "<div", "<section", "<header", "<main", "<nav", "<footer", "<form", "<table", "<ul", "<ol",
    "<style", "<script",
  ]

  /// Manche Modelle schreiben eine Webseite ohne ``` hin. Dann stünde sie zerstückelt als Text da.
  /// Sie kommt deshalb selbst in einen Codeblock: eine ganze Seite bis `</html>`, ein Stück davon bis
  /// zur ersten Leerzeile, hinter der wieder gewöhnlicher Text steht.
  private mutating func htmlOhneZaun(_ erste: [Z]) -> Bool {
    func klein(_ bereich: Range<Int>) -> String {
      var text = String.UnicodeScalarView()
      text.append(contentsOf: ein[bereich].drop(while: \.istLeer))
      return String(text).lowercased()
    }
    let beginn = klein(i..<zeilenende(ab: i))
    let seite = Self.seitenanfaenge.contains(where: beginn.hasPrefix)
    if !seite {
      guard Self.bausteinanfaenge.contains(where: beginn.hasPrefix) else { return false }
      // Eine einzelne Marke mitten in einer Erklärung bleibt Text: es müssen drei Zeilen Code sein.
      var (stelle, zeilen) = (i, 0)
      while stelle < ein.count, zeilen < 3 {
        let ende = zeilenende(ab: stelle)
        let zeile = klein(stelle..<ende)
        if !zeile.isEmpty {
          guard zeile.hasPrefix("<") || ein[stelle].istLeer else { return false }
          zeilen += 1
        }
        stelle = ende + 1
      }
      if zeilen < 3 { return false }
    }

    absatzAb = nil
    aus.append(contentsOf: "```html\n".unicodeScalars)
    var (inStil, leerDavor) = (false, false)
    while i < ein.count {
      let ende = zeilenende(ab: i)
      let zeile = klein(i..<ende)
      if zaun(Array(ein[i..<ende])) != nil { break }
      if !seite, !inStil, leerDavor, !zeile.isEmpty, !zeile.hasPrefix("<"), !ein[i].istLeer { break }
      aus.append(contentsOf: ein[i..<ende])
      aus.append("\n")
      i = ende + 1
      if zeile.contains("<style") || zeile.contains("<script") { inStil = true }
      if zeile.contains("</style>") || zeile.contains("</script>") { inStil = false }
      leerDavor = zeile.isEmpty
      if seite, zeile.contains("</html>") { break }
    }
    // Beim Schreiben bleibt der Block offen, bis er zu Ende ist.
    if !offen || i < ein.count { aus.append(contentsOf: "```\n".unicodeScalars) }
    absatzAb = aus.count
    return true
  }

  /// `##Titel` ohne Leerzeichen ist fast immer als Überschrift gemeint. Ein einzelnes `#` bleibt,
  /// das kann ein Hashtag sein.
  private mutating func titelRichten(_ zeile: [Z]) {
    let j = inhaltsbeginn(zeile)
    let rauten = zeile[j...].prefix { $0 == "#" }.count
    guard (2...6).contains(rauten), j + rauten < zeile.count, !zeile[j + rauten].istLeer else { return }
    aus.append(contentsOf: zeile[..<(j + rauten)])
    aus.append(" ")
    i += j + rauten
  }

  /// Passt die Trennzeile einer Tabelle nicht zur Zahl der Spalten, wäre es für Markdown keine
  /// Tabelle mehr. Dann bekommt sie die richtige Länge.
  private mutating func trennzeileRichten(_ zeile: [Z], _ ende: Int) -> Bool {
    guard zeile.contains("|"), zeile.contains("-"), zeile.allSatisfy({ "|-: \t".unicodeScalars.contains($0) }),
      aus.last == "\n"
    else { return false }
    let kopf = aus.dropLast().reversed().prefix { $0 != "\n" }.reversed()
    guard kopf.contains("|") else { return false }
    let spalten = spaltenzahl(Array(kopf))
    let teile = String(String.UnicodeScalarView(zeile)).split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
      .filter { !$0.isEmpty }
    guard spalten > 0, spalten != teile.count, ende < ein.count || !offen else { return false }
    let neu = (0..<spalten).map { $0 < teile.count ? teile[$0] : "---" }.joined(separator: "|")
    aus.append(contentsOf: "|\(neu)|".unicodeScalars)
    if ende < ein.count { aus.append("\n") }
    i = ende + 1
    return true
  }

  private func spaltenzahl(_ zeile: [Z]) -> Int {
    let text = String(String.UnicodeScalarView(zeile)).trimmingCharacters(in: .whitespaces)
    var striche = 0
    var zuvor: Character = " "
    for zeichen in text {
      if zeichen == "|", zuvor != "\\" { striche += 1 }
      zuvor = zeichen
    }
    return striche + 1 - (text.hasPrefix("|") ? 1 : 0) - (text.hasSuffix("|") && text.count > 1 ? 1 : 0)
  }

  // MARK: Innerhalb eines Absatzes

  /// Ende des Absatzes ab hier: Leerzeile, Codezaun oder Schluss.
  private func absatzende(ab stelle: Int) -> Int {
    var j = zeilenende(ab: stelle)
    while j < ein.count {
      let ende = zeilenende(ab: j + 1)
      let zeile = Array(ein[(j + 1)..<ende])
      if zeile.allSatisfy(\.istLeer) || zaun(zeile) != nil { return j }
      j = ende
    }
    return j
  }

  private func suche(_ was: StaticString, ab stelle: Int, bis ende: Int) -> Int? {
    var j = stelle
    while j < ende {
      if steht(was, bei: j, bis: ende) { return j }
      // `\$` innerhalb einer Formel ist ein Dollarzeichen.
      j += ein[j] == "\\" && was.utf8Start.pointee != UInt8(ascii: "\\") ? 2 : 1
    }
    return nil
  }

  private mutating func ersetzen(_ ersatz: Vorbereitung.Ersatz, bis ende: Int) {
    if let zeichen = merker.merken(ersatz, ein[i..<ende]) {
      aus.append(zeichen)
    } else {
      aus.append(contentsOf: ein[i..<ende])
    }
    i = ende
  }

  /// Formel über mehrere Zeilen: `>` und Einrückung aus Zitaten und Listen gehören nicht dazu.
  private func formeltext(_ bereich: Range<Int>) -> String {
    let text = String(String.UnicodeScalarView(ein[bereich]))
    guard text.contains("\n") else { return text.trimmingCharacters(in: .whitespaces) }
    let anfang = ein[..<bereich.lowerBound].lastIndex(of: "\n").map { $0 + 1 } ?? 0
    let imZitat = ein[anfang...].first { !$0.istLeer } == ">"
    return text.split(separator: "\n", omittingEmptySubsequences: false).enumerated().map { nummer, zeile in
      let kern = zeile.trimmingCharacters(in: .whitespaces)
      guard imZitat, nummer > 0 else { return kern }
      return kern.drop { $0 == ">" }.trimmingCharacters(in: .whitespaces)
    }.filter { !$0.isEmpty }.joined(separator: "\n")
  }

  /// Abgesetzte Formel. `false`, wenn hier doch keine steht.
  private mutating func abgesetzt(_ auf: StaticString, _ zu: StaticString) -> Bool {
    let anfang = i + auf.utf8CodeUnitCount
    // Steht der Anfang allein in der Zeile, darf die Formel Leerzeilen enthalten.
    let allein = istLeer(anfang..<max(anfang, zeilenende(ab: min(anfang, ein.count))))
    let grenze = allein ? ein.count : absatzende(ab: i)
    if let schluss = suche(zu, ab: anfang, bis: grenze) {
      let inhalt = formeltext(anfang..<schluss)
      guard !inhalt.isEmpty else {
        i = schluss + zu.utf8CodeUnitCount
        return true
      }
      ersetzen(.formel(inhalt, abgesetzt: true), bis: schluss + zu.utf8CodeUnitCount)
      return true
    }
    guard grenze == ein.count || absatzende(ab: i) == ein.count else { return false }
    // Hier hört der Text mitten in der Formel auf.
    let inhalt = formeltext(anfang..<ein.count)
    if !offen, !inhalt.isEmpty { ersetzen(.formel(inhalt, abgesetzt: true), bis: ein.count) }
    i = ein.count
    abgebrochen = true
    return true
  }

  private mutating func absatzzeile(bis ende: Int) {
    while i < ende, !abgebrochen {
      switch ein[i] {
      case "\\": schraegstrich()
      case "`": codestueck()
      case "$": dollar()
      case "*": stern()
      default:
        aus.append(ein[i])
        i += 1
      }
    }
    // Eine Formel oder ein Codestück kann über das Zeilenende hinausgegangen sein.
    if i < ein.count, ein[i] == "\n", !abgebrochen {
      aus.append("\n")
      i += 1
    }
  }

  private mutating func schraegstrich() {
    if steht("\\[", bei: i), abgesetzt("\\[", "\\]") { return }
    if steht("\\(", bei: i) {
      let grenze = absatzende(ab: i)
      if let schluss = suche("\\)", ab: i + 2, bis: grenze) {
        ersetzen(.formel(formeltext((i + 2)..<schluss), abgesetzt: false), bis: schluss + 2)
        return
      }
      if grenze == ein.count {
        let inhalt = formeltext((i + 2)..<ein.count)
        if !offen, !inhalt.isEmpty { ersetzen(.formel(inhalt, abgesetzt: false), bis: ein.count) }
        i = ein.count
        abgebrochen = true
        return
      }
    }
    if steht("\\begin{", bei: i), let zu = ein[i...].prefix(24).firstIndex(of: "}") {
      let name = String(String.UnicodeScalarView(ein[(i + 7)..<zu]))
      if Vorbereitung.umgebungen.contains(name) {
        let schlusszeichen = "\\end{\(name)}".unicodeScalars
        var j = zu
        while j < ein.count, !ein[j...].starts(with: schlusszeichen) { j += 1 }
        if j < ein.count || absatzende(ab: i) == ein.count {
          let ende = min(j + schlusszeichen.count, ein.count)
          if j < ein.count || !offen {
            ersetzen(.formel(formeltext(i..<ende), abgesetzt: true), bis: ende)
          } else {
            i = ein.count
            abgebrochen = true
          }
          return
        }
      }
    }
    // `\*` soll als Stern zu sehen sein, auch nach der Nachhilfe für vergessene Sternchen.
    if i + 1 < ein.count, "*_~`$".unicodeScalars.contains(ein[i + 1]) {
      ersetzen(.zeichen(String(ein[i + 1])), bis: i + 2)
      return
    }
    // Nackte LaTeX-Befehle ohne Dollarzeichen, etwa `\rightarrow`, stehen bleiben lassen.
    aus.append("\\")
    i += 1
    if i < ein.count, ein[i] == "\\" {
      aus.append("\\")
      i += 1
    }
  }

  private mutating func codestueck() {
    let laenge = ein[i...].prefix { $0 == "`" }.count
    let grenze = absatzende(ab: i)
    var j = i + laenge
    while j < grenze {
      let striche = ein[j..<grenze].prefix { $0 == "`" }.count
      if striche == laenge {
        ersetzen(.code(codetext((i + laenge)..<j)), bis: j + laenge)
        return
      }
      j += max(1, striche)
    }
    if offen, grenze == ein.count {
      let inhalt = ein[(i + laenge)..<grenze].reversed().drop { $0 == "`" }.count
      if inhalt > 0 {
        ersetzen(.code(codetext((i + laenge)..<(i + laenge + inhalt))), bis: ein.count)
      }
      i = ein.count
      return
    }
    // Ein einzelnes ` ohne Gegenstück. Mitten im Wort ist es ein Apostroph.
    let mitten = i > 0 && ein[i - 1].istWort
    if laenge > 1 || mitten || i + laenge >= ein.count || ein[i + laenge].istLeer {
      ersetzen(.zeichen(String(repeating: "`", count: laenge)), bis: i + laenge)
    } else {
      i += laenge
    }
  }

  private func codetext(_ bereich: Range<Int>) -> String {
    let text = String(String.UnicodeScalarView(ein[bereich])).replacingOccurrences(of: "\n", with: " ")
    let kern = text.hasPrefix(" ") && text.hasSuffix(" ") && !text.allSatisfy { $0 == " " }
    return kern ? String(text.dropFirst().dropLast()) : text
  }

  private mutating func dollar() {
    if steht("$$", bei: i) {
      if abgesetzt("$$", "$$") { return }
      ersetzen(.zeichen("$$"), bis: i + 2)
      return
    }
    let grenze = absatzende(ab: i)
    let anfang = i + 1
    func literal() -> Void { ersetzen(.zeichen("$"), bis: anfang) }
    guard anfang < grenze else {
      // Kommt danach noch etwas? Dann erst entscheiden.
      if offen, anfang == ein.count, !(i > 0 && (ein[i - 1].istZiffer || ein[i - 1].istLeer && i > 1 && ein[i - 2].istZiffer)) {
        i = ein.count
      } else {
        literal()
      }
      return
    }
    guard !ein[anfang].istLeer else { return literal() }
    let nachWort = i > 0 && ein[i - 1].istWort
    var j = anfang
    while j < grenze {
      if ein[j] == "\\" {
        j += 2
        continue
      }
      if ein[j] == "$" {
        let gueltig = j > anfang && !ein[j - 1].istLeer && !(j + 1 < ein.count && ein[j + 1].istZiffer)
        let inhalt = ein[anfang..<j]
        guard gueltig, Vorbereitung.istFormel(inhalt), !nachWort || inhalt.contains(where: { "\\^_=".unicodeScalars.contains($0) })
        else { return literal() }
        ersetzen(.formel(formeltext(anfang..<j), abgesetzt: false), bis: j + 1)
        return
      }
      j += 1
    }
    // Kein Ende in Sicht. Beim Schreiben warten, solange es noch nach Formel aussieht.
    if offen, grenze == ein.count, !nachWort, !istPreis(anfang..<grenze) {
      i = ein.count
      abgebrochen = true
    } else {
      literal()
    }
  }

  /// "$30 im Monat" oder "$5, ": nach der Zahl geht es mit normalem Text weiter.
  private func istPreis(_ bereich: Range<Int>) -> Bool {
    let zahl = ein[bereich].prefix { $0.istZiffer || $0 == "." || $0 == "," }
    guard !zahl.isEmpty else {
      return bereich.count > 300 || !Vorbereitung.istFormel(ein[bereich])
    }
    let danach = ein[(bereich.lowerBound + zahl.count)..<bereich.upperBound]
    guard let erstes = danach.first else { return false }
    if zahl.last == "." || zahl.last == "," { return true }
    if !erstes.istLeer { return "!?;:)".unicodeScalars.contains(erstes) }
    return danach.dropFirst().prefix(2).filter(\.istBuchstabe).count == 2
  }

  /// Sterne, die Malzeichen oder Gendersterne sind und keine Auszeichnung.
  private mutating func stern() {
    let laenge = ein[i...].prefix { $0 == "*" }.count
    let danach = i + laenge
    func wort(vor stelle: Int) -> Int { ein[..<stelle].reversed().prefix(4).prefix { $0.istWort }.count }
    func wort(ab stelle: Int) -> ArraySlice<Z> { ein[min(stelle, ein.count)...].prefix(6).prefix { $0.istWort } }
    let links = wort(vor: i)
    let rechts = wort(ab: danach)
    if links > 0, !rechts.isEmpty, laenge <= 2 {
      let kurzLinks = links <= 2 || ein[(i - links)..<i].allSatisfy(\.istZiffer)
      let kurzRechts = rechts.count <= 2 || rechts.allSatisfy(\.istZiffer)
      let endung = String(String.UnicodeScalarView(rechts)).lowercased()
      let schreibtNoch = offen && danach + rechts.count == ein.count && "innen".hasPrefix(endung)
      let gender = laenge == 1 && links > 1 && (schreibtNoch || endung.hasPrefix("in") || ["r", "n", "e", "s"].contains(endung))
      if gender || kurzLinks && kurzRechts {
        ersetzen(.zeichen(String(repeating: "*", count: laenge)), bis: danach)
        return
      }
    }
    aus.append(contentsOf: ein[i..<danach])
    i = danach
  }

  // MARK: Das Ende, während die KI schreibt

  mutating func endeVersorgen() {
    guard let absatzAb else { return }
    let zeileFertig = aus.last == "\n"
    var ende = Array(aus[absatzAb...])
    while ende.last?.istLeer == true { ende.removeLast() }
    var zeilen = ende.split(separator: "\n", omittingEmptySubsequences: false).map(Array.init)
    guard var letzte = zeilen.popLast(), !letzte.isEmpty else { return }

    if !zeileFertig {
      letzte = zurueckhalten(letzte)
      if inhaltsbeginn(letzte) >= letzte.count { letzte = [] }
    }
    zeilen.append(letzte)

    // Eine Tabelle erst zeigen, wenn die Trennzeile unter dem Kopf fertig ist.
    var kopf = zeilen.count - 1
    while kopf > 0, zeilen[kopf - 1].contains("|") { kopf -= 1 }
    if zeilen[kopf].contains("|") {
      let trenner = kopf + 1 < zeilen.count ? zeilen[kopf + 1] : []
      let istTrenner = trenner.allSatisfy { "|-: ".unicodeScalars.contains($0) }
      let fertig = kopf + 2 < zeilen.count || (kopf + 1 < zeilen.count && zeileFertig)
      if istTrenner, !fertig { zeilen.removeSubrange(kopf...) }
    }

    // Offene Auszeichnungen schließen. Der Absatz kann mehrere Zeilen haben, jede Zeile mit
    // Listenzeichen, Raute oder Tabellenstrich beginnt aber neu.
    while zeilen.last?.allSatisfy(\.istLeer) == true { zeilen.removeLast() }
    if var schluss = zeilen.popLast() {
      while schluss.last?.istLeer == true { schluss.removeLast() }
      schluss = linkVersorgen(schluss)
      zeilen.append(geschlossen(schluss))
    }
    aus.replaceSubrange(absatzAb..., with: Array(zeilen.joined(separator: ["\n" as Z])))
    if zeileFertig { aus.append("\n") }
  }

  /// Zeilen, die bisher nur aus Zeichen wie `-`, `##` oder `1.` bestehen, werden noch etwas anderes.
  private func zurueckhalten(_ zeile: [Z]) -> [Z] {
    let kern = zeile[inhaltsbeginn(zeile)...]
    if kern.allSatisfy({ "-*+_=#~`|:>.<$![]xX ".unicodeScalars.contains($0) }) { return [] }
    let ohnePunkt = kern.last == "." || kern.last == ")" ? kern.dropLast() : kern
    if ohnePunkt.count <= 3, ohnePunkt.allSatisfy(\.istZiffer) { return [] }
    var zeile = zeile
    if zeile.last == "\\" { zeile.removeLast() }
    // Angefangene HTML-Marke oder Sonderzeichen wie `&nbsp;`.
    if let auf = zeile.lastIndex(of: "<"), !zeile[auf...].contains(">"), zeile.count - auf < 60,
      auf + 1 == zeile.count || zeile[auf + 1].istBuchstabe || "/!".unicodeScalars.contains(zeile[auf + 1])
    {
      zeile.removeSubrange(auf...)
    } else if let und = zeile.lastIndex(of: "&"), zeile.count - und < 12, !zeile[und...].contains(where: { $0 == ";" || $0.istLeer }) {
      zeile.removeSubrange(und...)
    }
    return zeile
  }

  private func linkVersorgen(_ zeile: [Z]) -> [Z] {
    var auf: Int?
    var tiefe = 0
    var zu: Int?
    for (stelle, zeichen) in zeile.enumerated() {
      if zeichen == "[" {
        if tiefe == 0 {
          auf = stelle
          zu = nil
        }
        tiefe += 1
      } else if zeichen == "]", tiefe > 0 {
        tiefe -= 1
        if tiefe == 0 { zu = stelle }
      }
    }
    guard let auf else { return zeile }
    let anfang = auf > 0 && zeile[auf - 1] == "!" ? auf - 1 : auf
    guard tiefe == 0, let zu else {
      return zeile.count - auf < 300 ? Array(zeile[..<anfang]) : zeile
    }
    if zu + 1 == zeile.count { return Array(zeile[..<anfang]) }
    guard zeile[zu + 1] == "(" else { return zeile }
    var klammern = 0
    for zeichen in zeile[(zu + 1)...] {
      if zeichen == "(" { klammern += 1 }
      if zeichen == ")" { klammern -= 1 }
      if klammern == 0 { return zeile }
    }
    return Array(zeile[..<anfang] + zeile[(auf + 1)..<zu])
  }

  private func geschlossen(_ zeile: [Z]) -> [Z] {
    var stapel: [(zeichen: Z, anzahl: Int, ab: Int)] = []
    var j = inhaltsbeginn(zeile)
    // Nur die letzte Zelle einer Tabelle ist noch offen.
    if zeile.contains("|"), let strich = zeile.lastIndex(of: "|") { j = max(j, strich + 1) }
    var ergebnis = zeile
    while j < zeile.count {
      let z = zeile[j]
      guard z == "*" || z == "_" || z == "~" else {
        j += 1
        continue
      }
      let laenge = zeile[j...].prefix { $0 == z }.count
      let davor = j > 0 ? zeile[j - 1] : " "
      guard j + laenge < zeile.count else {
        // Ganz am Ende: Anfang oder halbes Ende, beides bleibt weg.
        ergebnis.removeLast(laenge)
        break
      }
      let danach = zeile[j + laenge]
      let linksbuendig = !danach.istLeer && (!danach.istSatzzeichen || davor.istLeer || davor.istSatzzeichen)
      let rechtsbuendig = !davor.istLeer && (!davor.istSatzzeichen || danach.istLeer || danach.istSatzzeichen)
      let oeffnet = linksbuendig && (z != "_" || !rechtsbuendig || davor.istSatzzeichen)
      let schliesst = rechtsbuendig && (z != "_" || !linksbuendig || danach.istSatzzeichen)
      var rest = laenge
      if z == "~" {
        if schliesst, let stelle = stapel.lastIndex(where: { $0.zeichen == z && $0.anzahl == laenge }) {
          stapel.removeSubrange(stelle...)
        } else if oeffnet, laenge <= 2 {
          stapel.append((z, laenge, j))
        }
      } else {
        while schliesst, rest > 0, let stelle = stapel.lastIndex(where: { $0.zeichen == z }) {
          let weg = min(rest >= 2 && stapel[stelle].anzahl >= 2 ? 2 : 1, rest)
          stapel.removeSubrange((stelle + 1)...)
          stapel[stelle].anzahl -= weg
          rest -= weg
          if stapel[stelle].anzahl == 0 { stapel.removeLast() }
        }
        if oeffnet, rest > 0 { stapel.append((z, rest, j)) }
      }
      j += laenge
    }
    while ergebnis.last?.istLeer == true { ergebnis.removeLast() }
    for offen in stapel.reversed() where offen.ab < ergebnis.count {
      ergebnis.append(contentsOf: Array(repeating: offen.zeichen, count: offen.anzahl))
    }
    return ergebnis
  }
}
