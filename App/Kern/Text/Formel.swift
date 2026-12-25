// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import SwaTex

/// Alles rund um Formeln, das nicht Zeichnen ist. Gezeichnet wird mit SwaTex.
enum Formel {
  /// Die Formel so, dass SwaTex sie zeichnen kann. `nil`, wenn das nicht geht, dann steht
  /// `lesbar` da.
  static func zeichenbar(_ latex: String) -> String? {
    if let bekannt = speicher.lesen(latex) { return bekannt.isEmpty ? nil : bekannt }
    // Unsinnig tief verschachteltes würde beim Lesen den Speicher für Aufrufe sprengen.
    let ergebnis = istZuTief(latex) ? nil : versuche(latex).first { (try? parseLaTeX($0)) != nil }
    speicher.merken(latex, ergebnis ?? "")
    return ergebnis
  }

  /// Lesbarer Text wie "x² + y₁ = √(a + b)", zum Kopieren und als Ersatz.
  static func lesbar(_ latex: String) -> String { schreiben(latex, gesprochen: false) }

  /// Zum Vorlesen, etwa "x hoch 2 plus y 1 gleich Wurzel aus a plus b".
  static func gesprochen(_ latex: String) -> String { schreiben(latex, gesprochen: true) }

  private static func schreiben(_ latex: String, gesprochen: Bool) -> String {
    guard let fertig = zeichenbar(latex), let baum = try? parseLaTeX(fertig) else { return roh(latex) }
    return Formelschreiber(gesprochen: gesprochen).schreiben(baum)
  }

  private static func istZuTief(_ latex: String) -> Bool {
    guard latex.utf8.count < 20_000 else { return true }
    var tiefe = 0
    var tiefste = 0
    for zeichen in latex.utf8 {
      if zeichen == UInt8(ascii: "{") { tiefe += 1 }
      if zeichen == UInt8(ascii: "}") { tiefe -= 1 }
      tiefste = max(tiefste, tiefe)
    }
    let klammern = latex.components(separatedBy: "\\left").count + latex.components(separatedBy: "\\begin").count
    return tiefste + klammern > 60
  }

  // MARK: Vorbereiten

  private static let speicher = Speicher()

  private final class Speicher: @unchecked Sendable {
    private let schloss = NSLock()
    private var inhalt: [String: String] = [:]

    func lesen(_ latex: String) -> String? { schloss.withLock { inhalt[latex] } }
    func merken(_ latex: String, _ ergebnis: String) {
      schloss.withLock {
        if inhalt.count > 500 { inhalt.removeAll() }
        inhalt[latex] = ergebnis
      }
    }
  }

  private static func versuche(_ latex: String) -> [String] {
    let gerichtet = richten(latex)
    var liste = [gerichtet]
    // Rechenwege mit `&=` und `\\`, bei denen die Umgebung fehlt.
    if gerichtet.contains("&") || gerichtet.contains("\\\\") {
      liste.append("\\begin{aligned}\(gerichtet)\\end{aligned}")
    }
    // Hört die Antwort mitten in der Formel auf, fehlen oft nur Klammern am Ende.
    let offen = gerichtet.reduce(0) { $0 + ($1 == "{" ? 1 : $1 == "}" ? -1 : 0) }
    if offen > 0 { liste.append(gerichtet + String(repeating: "}", count: min(offen, 20))) }
    return liste
  }

  /// Befehle, die Sprachmodelle gern benutzen, die es aber auch in KaTeX nicht gibt.
  private static let zusatz: [(befehl: String, gemeint: String)] = [
    ("SI", #"\def\SI#1#2{#1\,\mathrm{#2}}"#), ("qty", #"\def\qty#1#2{#1\,\mathrm{#2}}"#),
    ("si", #"\def\si#1{\mathrm{#1}}"#), ("unit", #"\def\unit#1{\mathrm{#1}}"#), ("num", #"\def\num#1{#1}"#),
    ("euro", #"\def\euro{\text{€}}"#), ("EUR", #"\def\EUR#1{#1\,\text{€}}"#), ("permil", #"\def\permil{\text{‰}}"#),
    ("celsius", #"\def\celsius{{}^\circ\mathrm{C}}"#), ("mbox", #"\def\mbox#1{\text{#1}}"#),
    ("nicefrac", #"\def\nicefrac#1#2{{}^{#1}\!/_{#2}}"#), ("sfrac", #"\def\sfrac#1#2{{}^{#1}\!/_{#2}}"#),
    ("mapsfrom", #"\def\mapsfrom{\mathrel{\text{↤}}}"#), ("textsubscript", #"\def\textsubscript#1{_{\text{#1}}}"#),
    ("textsuperscript", #"\def\textsuperscript#1{^{\text{#1}}}"#),
    ("reflectbox", #"\def\reflectbox#1{\text{#1}}"#), ("mathreflectbox", #"\def\mathreflectbox#1{#1}"#),
    ("kilo", #"\def\kilo{k}"#), ("centi", #"\def\centi{c}"#), ("milli", #"\def\milli{m}"#),
    ("meter", #"\def\meter{m}"#), ("metre", #"\def\metre{m}"#), ("gram", #"\def\gram{g}"#),
    ("second", #"\def\second{s}"#), ("hour", #"\def\hour{h}"#), ("newton", #"\def\newton{N}"#),
    ("joule", #"\def\joule{J}"#), ("watt", #"\def\watt{W}"#), ("volt", #"\def\volt{V}"#), ("ampere", #"\def\ampere{A}"#),
    ("ohm", #"\def\ohm{Ω}"#), ("liter", #"\def\liter{l}"#), ("litre", #"\def\litre{l}"#), ("mole", #"\def\mole{mol}"#),
    ("per", #"\def\per{/}"#), ("squared", #"\def\squared{^2}"#), ("cubed", #"\def\cubed{^3}"#),
  ]

  private static func richten(_ latex: String) -> String {
    var text = latex.trimmingCharacters(in: .whitespacesAndNewlines)
    // `20%` meint Prozent. In LaTeX wäre der Rest der Zeile ein Kommentar und einfach weg.
    text = ersetzt(text, #"(?<!\\)%"#, #"\\%"#)
    // Nummern an Gleichungen hat niemand verlangt.
    for name in ["align", "equation", "gather", "alignat"] {
      text = text.replacingOccurrences(of: "\\begin{\(name)}", with: "\\begin{\(name)*}")
        .replacingOccurrences(of: "\\end{\(name)}", with: "\\end{\(name)*}")
    }
    for name in ["eqnarray*", "eqnarray"] {
      text = text.replacingOccurrences(of: "\\begin{\(name)}", with: "\\begin{array}{rcl}")
        .replacingOccurrences(of: "\\end{\(name)}", with: "\\end{array}")
    }
    for name in ["multline*", "multline"] {
      text = text.replacingOccurrences(of: "\\begin{\(name)}", with: "\\begin{gather*}")
        .replacingOccurrences(of: "\\end{\(name)}", with: "\\end{gather*}")
    }
    text = ersetzt(text, #"\\(label|require)\s*\{[^{}]*\}"#, "")
    // SwaTex setzt `\tag` ohne Abstand und `\operatorname*` schräg.
    text = ersetzt(text, #"\\tag\*\s*\{([^{}]*)\}"#, #"\\qquad\\text{$1}"#)
    text = ersetzt(text, #"\\tag\s*\{([^{}]*)\}"#, #"\\qquad\\text{($1)}"#)
    text = ersetzt(text, #"\\operatorname\*\s*\{([A-Za-z ]+)\}"#, #"\\operatorname*{\\mathrm{$1}}"#)
    text = ersetzt(text, #"\\operatornamewithlimits\s*\{([A-Za-z ]+)\}"#, #"\\operatornamewithlimits{\\mathrm{$1}}"#)

    guard text.contains("\\") else { return text }
    var befehle = Set<Substring>()
    var rest = text[...]
    while let strich = rest.firstIndex(of: "\\") {
      rest = rest[rest.index(after: strich)...]
      let name = rest.prefix { $0.isASCII && $0.isLetter }
      befehle.insert(name)
      rest = name.isEmpty ? rest.dropFirst() : rest[name.endIndex...]
    }
    return zusatz.filter { befehle.contains($0.befehl[...]) }.map(\.gemeint).joined() + text
  }

  private static func ersetzt(_ text: String, _ muster: String, _ durch: String) -> String {
    text.replacingOccurrences(of: muster, with: durch, options: .regularExpression)
  }

  /// Letzter Ausweg für kaputtes LaTeX: Befehle durch ihr Zeichen ersetzen, Klammern weg.
  private static func roh(_ latex: String) -> String {
    var ergebnis = ""
    var rest = latex[...]
    while let zeichen = rest.first {
      rest = rest.dropFirst()
      switch zeichen {
      case "\\":
        let name = rest.prefix { $0.isASCII && $0.isLetter }
        rest = name.isEmpty ? rest.dropFirst() : rest[name.endIndex...]
        guard !name.isEmpty else {
          ergebnis += " "
          continue
        }
        if ["begin", "end"].contains(name), rest.first == "{", let zu = rest.firstIndex(of: "}") {
          rest = rest[rest.index(after: zu)...]
        } else if ["frac", "dfrac", "tfrac"].contains(name) {
          ergebnis += " Bruch "
        } else if let symbol = Formelschreiber.symbol("\\\(name)", .math) {
          ergebnis += symbol + " "
        } else if !["left", "right", "text", "mathrm", "mathbf", "displaystyle", "quad"].contains(name) {
          ergebnis += name + " "
        }
      case "{", "}", "&", "$": ergebnis += " "
      default: ergebnis.append(zeichen)
      }
    }
    return ergebnis.split(whereSeparator: \.isWhitespace).joined(separator: " ")
  }
}

/// Geht den Baum einer Formel durch und schreibt ihn als Text.
struct Formelschreiber {
  let gesprochen: Bool

  func schreiben(_ baum: [ParseNode]) -> String {
    var text = zeile(baum)
    if gesprochen { text = text.replacingOccurrences(of: "−", with: " minus ") }
    return text.split(separator: "\n").map { $0.split(whereSeparator: \.isWhitespace).joined(separator: " ") }
      .filter { !$0.isEmpty }.joined(separator: "\n")
      .replacingOccurrences(of: " ,", with: ",").replacingOccurrences(of: "( ", with: "(")
      .replacingOccurrences(of: " )", with: ")")
  }

  // MARK: Zeichen

  private static let sonder: [String: String] = [
    "\\cdot": "·", "\\ast": "*", "\\colon": ":", "\\ldots": "…", "\\cdots": "…", "\\dots": "…", "\\vert": "|",
    "\\lvert": "|", "\\rvert": "|", "\\Vert": "‖", "\\lVert": "‖", "\\rVert": "‖", "\\mid": "|", "\\backslash": "\\",
    "\\circ": "∘", "\\bullet": "•", "\\{": "{", "\\}": "}", "\\lbrace": "{", "\\rbrace": "}", "\\lbrack": "[",
    "\\rbrack": "]", "\\lparen": "(", "\\rparen": ")", "\\langle": "⟨", "\\rangle": "⟩", "\\%": "%", "\\$": "$",
    "\\#": "#", "\\&": "&", "\\_": "_", "\\prime": "′", "\\int": "∫", "\\sum": "∑", "\\prod": "∏", "\\not": "", ".": ".",
    "\\ ": " ", "\\space": " ", "\\nobreakspace": " ", "-": "-", "\\textdegree": "°", "\\degree": "°", "\\i": "ı", "\\j": "ȷ",
  ]

  static func symbol(_ name: String, _ modus: Mode) -> String? {
    if let bekannt = sonder[name] { return bekannt }
    guard name.hasPrefix("\\") else { return name }
    let gefunden = SymbolInfo(name: name, mode: modus)?.codepoint ?? SymbolInfo(name: name, mode: .text)?.codepoint
    return gefunden.map { String($0) }
  }

  private func zeichen(_ name: String, _ modus: Mode) -> String {
    let symbol = Self.symbol(name, modus) ?? String(name.drop { $0 == "\\" })
    guard gesprochen, modus == .math else { return symbol }
    return Self.woerter[symbol].map { " \($0) " } ?? (symbol.count == 1 && symbol.first!.isLetter ? " \(symbol) " : symbol)
  }

  private static let woerter: [String: String] = [
    "+": "plus", "-": "minus", "−": "minus", "=": "gleich", "·": "mal", "⋅": "mal", "×": "mal", "*": "mal", "∗": "mal",
    "÷": "geteilt durch", ":": "geteilt durch", "/": "durch", "<": "kleiner als", ">": "größer als",
    "≤": "kleiner gleich", "⩽": "kleiner gleich", "≥": "größer gleich", "⩾": "größer gleich", "≠": "ungleich",
    "≈": "ungefähr gleich", "≡": "identisch mit", "∼": "proportional zu", "∝": "proportional zu", "±": "plus minus",
    "∓": "minus plus", "∞": "unendlich", "→": "Pfeil nach", "⟶": "reagiert zu", "⇌": "im Gleichgewicht mit",
    "⇒": "daraus folgt", "⟹": "daraus folgt", "⇔": "genau dann, wenn", "⟺": "genau dann, wenn", "↦": "wird abgebildet auf",
    "∈": "Element von", "∉": "nicht Element von", "⊂": "Teilmenge von", "⊆": "Teilmenge von", "∪": "vereinigt mit",
    "∩": "geschnitten mit", "∅": "leere Menge", "∀": "für alle", "∃": "es gibt ein", "¬": "nicht", "∧": "und",
    "∨": "oder", "∂": "d", "∇": "Nabla", "°": "Grad", "∘": "Kreis", "%": "Prozent", "€": "Euro", "$": "Dollar",
    "!": "Fakultät", "′": "Strich", "…": "und so weiter", "∥": "parallel zu", "⊥": "senkrecht zu", "|": "mit",
    "(": "Klammer auf", ")": "Klammer zu", "[": "Klammer auf", "]": "Klammer zu", "{": "Klammer auf", "}": "Klammer zu",
    "∠": "Winkel", "△": "Dreieck", "∴": "also", "∵": "weil", "∑": "Summe", "∏": "Produkt", "∫": "Integral",
    "∬": "Doppelintegral", "∮": "Ringintegral", "α": "alpha", "β": "beta", "γ": "gamma", "δ": "delta", "ϵ": "epsilon",
    "ε": "epsilon", "ζ": "zeta", "η": "eta", "θ": "theta", "ϑ": "theta", "ι": "iota", "κ": "kappa", "λ": "lambda",
    "μ": "mü", "ν": "nü", "ξ": "xi", "π": "pi", "ρ": "rho", "σ": "sigma", "τ": "tau", "υ": "ypsilon", "ϕ": "phi",
    "φ": "phi", "χ": "chi", "ψ": "psi", "ω": "omega", "Γ": "Gamma", "Δ": "Delta", "Θ": "Theta", "Λ": "Lambda",
    "Ξ": "Xi", "Π": "Pi", "Σ": "Sigma", "Φ": "Phi", "Ψ": "Psi", "Ω": "Omega",
  ]

  private static let namen: [String: String] = [
    "sin": "Sinus", "cos": "Cosinus", "tan": "Tangens", "cot": "Cotangens", "arcsin": "Arcussinus",
    "arccos": "Arcuscosinus", "arctan": "Arcustangens", "ln": "Logarithmus", "log": "Logarithmus",
    "lg": "Logarithmus", "exp": "Exponentialfunktion von", "lim": "Limes", "max": "Maximum", "min": "Minimum",
    "det": "Determinante von", "ggT": "größter gemeinsamer Teiler von", "kgV": "kleinstes gemeinsames Vielfaches von",
  ]

  private static let doppelt: [Character: Character] = [
    "N": "ℕ", "Z": "ℤ", "Q": "ℚ", "R": "ℝ", "C": "ℂ", "P": "ℙ", "H": "ℍ",
  ]
  private static let hoch: [Character: Character] = [
    "0": "⁰", "1": "¹", "2": "²", "3": "³", "4": "⁴", "5": "⁵", "6": "⁶", "7": "⁷", "8": "⁸", "9": "⁹", "+": "⁺",
    "-": "⁻", "=": "⁼", "(": "⁽", ")": "⁾", "n": "ⁿ", "i": "ⁱ", "x": "ˣ", "′": "′", " ": " ", "∘": "°", "T": "ᵀ",
  ]
  private static let tief: [Character: Character] = [
    "0": "₀", "1": "₁", "2": "₂", "3": "₃", "4": "₄", "5": "₅", "6": "₆", "7": "₇", "8": "₈", "9": "₉", "+": "₊",
    "-": "₋", "=": "₌", "(": "₍", ")": "₎", "a": "ₐ", "e": "ₑ", "i": "ᵢ", "j": "ⱼ", "k": "ₖ", "m": "ₘ", "n": "ₙ",
    "x": "ₓ", " ": " ",
  ]
  private static let akzente: [String: String] = [
    "\\'": "\u{301}", "\\`": "\u{300}", "\\^": "\u{302}", "\\~": "\u{303}", "\\=": "\u{304}", "\\.": "\u{307}",
    "\\\"": "\u{308}", "\\r": "\u{30A}", "\\H": "\u{30B}", "\\v": "\u{30C}", "\\u": "\u{306}", "\\c": "\u{327}",
    "\\vec": "\u{20D7}", "\\overrightarrow": "\u{20D7}", "\\hat": "\u{302}", "\\widehat": "\u{302}", "\\bar": "\u{304}",
    "\\tilde": "\u{303}", "\\widetilde": "\u{303}", "\\dot": "\u{307}", "\\ddot": "\u{308}", "\\check": "\u{30C}",
    "\\acute": "\u{301}", "\\grave": "\u{300}", "\\breve": "\u{306}", "\\mathring": "\u{30A}",
  ]

  // MARK: Baum

  private func zeile(_ baum: [ParseNode]) -> String {
    var ergebnis = ""
    var vorherOffen = true
    for knoten in baum {
      let text = knotentext(knoten)
      switch knoten.kind {
      case .atom(let familie, let name) where !gesprochen && (familie == .bin || familie == .rel):
        // Ein Minus als Vorzeichen klebt an der Zahl.
        ergebnis += familie == .bin && vorherOffen && (name == "-" || name == "+") ? text : " \(text) "
        vorherOffen = true
      case .atom(let familie, _):
        ergebnis += familie == .punct && !gesprochen ? text + " " : text
        vorherOffen = familie == .open || familie == .punct
      case .ordGroup(let innen, _) where innen.count == 1 && knotentext(innen[0]) == ",":
        ergebnis += ","  // `3{,}5`
      case .spacing, .kern: ergebnis += text
      default:
        ergebnis += text
        vorherOffen = false
      }
    }
    return ergebnis
  }

  private func kern(_ knoten: ParseNode?) -> String {
    knoten.map { knotentext($0).split(whereSeparator: \.isWhitespace).joined(separator: " ") } ?? ""
  }

  private func geklammert(_ text: String) -> String {
    text.contains { " +-·/=".contains($0) } && !(text.hasPrefix("(") && text.hasSuffix(")")) ? "(\(text))" : text
  }

  private func istEinfach(_ text: String) -> Bool { text.split(separator: " ").count <= 2 }

  private func stelle(_ text: String, _ tabelle: [Character: Character], _ zeichen: String) -> String {
    guard !text.isEmpty else { return "" }
    let kurz = text.replacingOccurrences(of: " ", with: "")
    let umgesetzt = kurz.compactMap { tabelle[$0] }
    return umgesetzt.count == kurz.count ? String(umgesetzt) : zeichen + geklammert(text)
  }

  private func knotentext(_ knoten: ParseNode) -> String {
    switch knoten.kind {
    case .atom(_, let text), .mathOrd(let text), .textOrd(let text), .opToken(let text), .accentToken(let text):
      return zeichen(text, knoten.mode)
    case .spacing: return " "
    case .kern(let mass): return mass.number > 0.25 || mass.unit == "mu" && mass.number > 4 ? " " : ""
    case .ordGroup(let innen, _), .styling(_, let innen), .sizing(_, let innen), .color(_, let innen),
      .hbox(let innen), .pmb(_, let innen), .html(_, let innen), .href(_, let innen):
      return zeile(innen)
    case .mclass(let art, let innen, _):
      return !gesprochen && ["mrel", "mbin"].contains(art) ? " \(zeile(innen).trimmingCharacters(in: .whitespaces)) " : zeile(innen)
    case .text(let innen, _): return zeile(innen)
    case .font(let art, let innen):
      let text = knotentext(innen)
      return art == "mathbb" && !gesprochen ? String(text.map { Self.doppelt[$0] ?? $0 }) : text
    case .operatorName(let innen, _, _, _): return name(zeile(innen).filter { !$0.isWhitespace })
    case .op(_, _, _, _, let symbol, let bezeichnung, let innen):
      if let innen { return zeile(innen) }
      guard let bezeichnung else { return "" }
      return symbol ? zeichen(bezeichnung, .math) + " " : name(String(bezeichnung.drop { $0 == "\\" }))
    case .supSub(let basis, let oben, let unten): return hochTief(basis, oben, unten)
    case .genfrac(_, let oben, let unten, let strich, _, _, _):
      let (o, u) = (kern(oben), kern(unten))
      if !gesprochen { return strich ? "\(geklammert(o))/\(geklammert(u))" : "(\(o) über \(u))" }
      if !strich { return " \(o) über \(u) " }
      return istEinfach(o) && istEinfach(u) ? " \(o) durch \(u) " : " Bruch mit Zähler \(o) und Nenner \(u), Ende Bruch, "
    case .sqrt(let innen, let index):
      let text = kern(innen)
      if gesprochen {
        let art = index.map { "\(kern($0)). Wurzel" } ?? "Wurzel"
        return " \(art) aus \(text)\(istEinfach(text) ? "" : ", Ende Wurzel,") "
      }
      return (index.map { stelle(kern($0), Self.hoch, "") } ?? "") + "√" + geklammert(text)
    case .accent(let art, _, _, let basis), .accentUnder(let art, _, _, let basis):
      return akzent(art, basis)
    case .overline(let innen): return gesprochen ? " \(kern(innen)) quer " : ueberstrichen(kern(innen))
    case .underline(let innen), .vcenter(let innen), .raiseBox(_, let innen), .smash(let innen, _, _), .lap(_, let innen),
      .enclose(_, _, _, let innen), .horizBrace(_, _, let innen), .cdLabelParent(let innen), .cdLabel(_, let innen):
      return knotentext(innen)
    case .leftRight(let innen, let links, let rechts, _):
      return klammern(links, zeile(innen), rechts, innen)
    case .delimSizing(_, _, let text), .middle(let text), .leftRightRight(let text, _):
      return text == "." ? "" : zeichen(text, .math)
    case .array(let feld): return feldtext(feld)
    case .mathChoice(_, let text, _, _): return zeile(text)
    case .htmlMathML(_, let text): return zeile(text)
    case .xArrow(let art, let oben, let unten): return pfeil(art, kern(oben), kern(unten))
    case .cdArrow(let richtung, let oben, let unten):
      let zeichen = ["\\\\cdrightarrow": "→", "\\\\cdleftarrow": "←", "\\uparrow": "↑", "\\downarrow": "↓"][richtung] ?? "→"
      return " \(kern(oben)) \(zeichen) \(kern(unten)) "
    case .verb(let text, _), .url(let text), .raw(let text): return text
    case .includeGraphics(let text, _, _, _, _): return text
    case .tag(let innen, let marke): return zeile(innen) + "  (\(zeile(marke)))"
    case .proofTree(let baum): return beweis(baum)
    case .cr: return "\n"
    case .phantom, .vphantom, .rule, .noNumber, .internalNode, .infix, .environment, .size, .colorToken: return ""
    }
  }

  private func name(_ text: String) -> String { gesprochen ? " \(Self.namen[text] ?? text) " : text + " " }

  private func ueberstrichen(_ text: String) -> String {
    text.contains(" ") ? "\(text)" : String(text.flatMap { [$0, "\u{305}"] as [Character] })
  }

  private func akzent(_ art: String, _ basis: ParseNode) -> String {
    let innen = knotentext(basis).trimmingCharacters(in: .whitespaces)
    if gesprochen, basis.mode == .math {
      switch art {
      case "\\vec", "\\overrightarrow": return " Vektor \(innen) "
      case "\\hat", "\\widehat": return " \(innen) Dach "
      case "\\bar": return " \(innen) quer "
      case "\\dot": return " \(innen) Punkt "
      case "\\tilde", "\\widetilde": return " \(innen) Schlange "
      default: return " \(innen) "
      }
    }
    guard let zeichen = Self.akzente[art], !innen.isEmpty else { return innen }
    if innen.count > 1 { return innen + (zeichen == "\u{20D7}" ? "\u{20D7}" : "") }
    return (innen + zeichen).precomposedStringWithCanonicalMapping
  }

  private func hochTief(_ basis: ParseNode?, _ oben: ParseNode?, _ unten: ParseNode?) -> String {
    let (o, u) = (kern(oben), kern(unten))
    if case .horizBrace? = basis?.kind {
      let marke = [o, u].filter { !$0.isEmpty }.joined(separator: ", ")
      return knotentext(basis!) + (marke.isEmpty ? "" : " (\(marke))")
    }
    let anfang = basis.map(knotentext) ?? ""
    guard gesprochen else {
      return anfang.trimmingCharacters(in: .whitespaces) + stelle(u, Self.tief, "_") + stelle(o, Self.hoch, "^")
        + (anfang.hasSuffix(" ") ? " " : "")
    }
    let grund = anfang.trimmingCharacters(in: .whitespaces)
    switch grund {
    case "Summe", "Produkt", "Integral", "Doppelintegral", "Ringintegral":
      return " \(grund)" + (u.isEmpty ? "" : " von \(u)") + (o.isEmpty ? "" : " bis \(o)") + " über "
    case "Limes":
      return " Limes" + (u.isEmpty ? "" : " für \(u.replacingOccurrences(of: "Pfeil nach", with: "gegen"))") + " von "
    case "Logarithmus" where !u.isEmpty: return " Logarithmus zur Basis \(u) von "
    default: break
    }
    // Bei `90^\circ` ist die Basis nur die 0, vor Ziffern kommt deshalb kein Abstand.
    var text = (grund.first?.isNumber == true ? "" : " ") + grund + (u.isEmpty ? "" : " \(u)")
    if o == "Kreis" {
      text += " Grad"
    } else if !o.isEmpty {
      let striche = o.split(separator: " ")
      text += striche.allSatisfy { $0 == "Strich" } ? " \(o)" : " hoch \(o)"
    }
    return text + " "
  }

  private func klammern(_ links: String, _ innen: String, _ rechts: String, _ knoten: [ParseNode]) -> String {
    let (l, r) = (links == "." ? "" : Self.symbol(links, .math) ?? "", rechts == "." ? "" : Self.symbol(rechts, .math) ?? "")
    guard gesprochen else { return "\(l)\(innen.trimmingCharacters(in: .whitespaces))\(r)" }
    if knoten.count == 1, case .array = knoten[0].kind {
      return l == "{" && r.isEmpty ? " eine der Möglichkeiten: \(innen)" : " Matrix: \(innen)"
    }
    if l == "|", r == "|" { return " Betrag von \(innen), " }
    return " \(Self.woerter[l] ?? "") \(innen) \(Self.woerter[r] ?? "") "
  }

  private func feldtext(_ feld: ParseNode.ArrayInfo) -> String {
    // Rechenwege und Fallunterscheidungen bekommen Zeilen, Matrizen bleiben in einer.
    let rechenweg = feld.colSeparationType != nil || feld.addJot == true || feld.arraystretch > 1.1
    let zeilen = feld.body.map { reihe in
      reihe.map { kern($0) }.filter { !$0.isEmpty || !rechenweg }.joined(separator: rechenweg ? " " : ", ")
    }.filter { !$0.allSatisfy { ", ".contains($0) } }
    if gesprochen {
      return rechenweg ? zeilen.joined(separator: ".\n")
        : zeilen.enumerated().map { "Zeile \($0 + 1): \($1)" }.joined(separator: ". ") + ". "
    }
    return rechenweg ? zeilen.joined(separator: "\n") : zeilen.joined(separator: "; ")
  }

  private func pfeil(_ art: String, _ oben: String, _ unten: String) -> String {
    let nachLinks = art.contains("left") && !art.contains("right")
    let beide = art.contains("leftright") || art.contains("eftharpoons") || art.contains("equilibrium")
    let marke = [oben, unten].filter { !$0.isEmpty }.joined(separator: ", ")
    if gesprochen {
      let wort = beide ? "im Gleichgewicht mit" : nachLinks ? "Pfeil von" : "Pfeil nach"
      return marke.isEmpty ? " \(wort) " : " \(wort), \(marke), "
    }
    let zeichen = beide ? "⇌" : nachLinks ? "←" : "→"
    return marke.isEmpty ? " \(zeichen) " : " \(zeichen)(\(marke)) "
  }

  private func beweis(_ baum: ProofBranch) -> String {
    let voraus = baum.premises.map(beweis).joined(separator: ", ")
    return (voraus.isEmpty ? "" : "\(voraus) ⊢ ") + zeile(baum.conclusion)
  }
}
