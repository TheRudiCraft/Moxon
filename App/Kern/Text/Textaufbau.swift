// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Der Text einer Antwort, zerlegt in das, was auf dem Bildschirm steht.
///
/// Der Weg: `Vorbereitung` legt Formeln und Code beiseite, `cmark-gfm` (die Referenz von GitHub)
/// liest das Markdown, `Markdownleser` macht daraus diese Bausteine. SwaTex zeichnet die Formeln.
enum Textaufbau {
  indirect enum Block: Equatable, Sendable {
    case absatz([Lauf])
    case ueberschrift(stufe: Int, [Lauf])
    case liste(Liste)
    case tabelle(Tabelle)
    case code(sprache: String, text: String)
    case formel(String)
    case zitat([Block])
    case linie
  }

  struct Liste: Equatable, Sendable {
    struct Punkt: Equatable, Sendable {
      /// Nur bei Aufgabenlisten.
      var erledigt: Bool?
      var inhalt: [Block]
    }
    /// Erste Nummer, `nil` bei Punkten statt Zahlen.
    var ab: Int?
    /// Mit Abstand zwischen den Punkten.
    var locker = false
    var punkte: [Punkt]
  }

  struct Tabelle: Equatable, Sendable {
    enum Seite: Equatable, Sendable { case links, mitte, rechts }
    var kopf: [[Lauf]]
    var seiten: [Seite]
    var zeilen: [[[Lauf]]]
  }

  /// Ein Stück Text mit einheitlichem Aussehen.
  struct Lauf: Equatable, Sendable {
    enum Art: Equatable, Sendable { case text, code, formel }
    var text: String
    var art = Art.text
    var fett = false
    var kursiv = false
    var durchgestrichen = false
    var unterstrichen = false
    var hoch = false
    var tief = false
    var link: URL?
  }

  /// `offen`: Die KI schreibt noch, am Ende fehlt vielleicht etwas. Solche Reste bleiben
  /// unsichtbar, bis klar ist, was daraus wird.
  static func bloecke(_ text: String, offen: Bool = false) -> [Block] {
    let sauber = Steuerzeichen.entfernt(text, offen: offen)
    let (vorbereitet, merker) = Vorbereitung.machen(sauber, offen: offen)
    return Markdownleser(merker: merker, streng: false).lesen(vorbereitet)
  }

  /// Genau nach der GFM-Spezifikation, ohne Formeln und ohne Nachhilfe. Für den Test gegen spec.txt.
  static func streng(_ text: String, erweiterungen: [String]) -> [Block] {
    Markdownleser(merker: .init(), streng: true, erweiterungen: erweiterungen).lesen(text)
  }
}

/// Steuerzeichen des Modells wie `<|channel>` oder `<turn|>` gehören nie auf den Bildschirm.
enum Steuerzeichen {
  private static let namen: Set<String> = [
    "eos", "bos", "pad", "unk", "mask", "start_of_turn", "end_of_turn", "start_of_image", "end_of_image",
    "image_soft_token", "/s",
  ]
  private static let laengstes = 40

  static func entfernt(_ text: String, offen: Bool = false) -> String {
    guard text.utf8.contains(UInt8(ascii: "<")) else { return offen ? ohneHalbesZeichen(text) : text }
    var ergebnis = ""
    var rest = text[...]
    while let auf = rest.firstIndex(of: "<") {
      ergebnis += rest[..<auf]
      let danach = rest.index(after: auf)
      let fenster = rest[danach...].prefix(laengstes)
      if let zu = fenster.firstIndex(of: ">") {
        let inhalt = fenster[..<zu]
        if istSteuerzeichen(inhalt) {
          rest = rest[rest.index(after: zu)...]
        } else {
          ergebnis.append("<")
          rest = rest[danach...]
        }
      } else if offen, fenster.endIndex == rest.endIndex, koennteWerden(fenster) {
        return ergebnis
      } else {
        ergebnis.append("<")
        rest = rest[danach...]
      }
    }
    ergebnis += rest
    return offen ? ohneHalbesZeichen(ergebnis) : ergebnis
  }

  private static func istSteuerzeichen(_ inhalt: Substring) -> Bool {
    if namen.contains(String(inhalt)) || inhalt.hasPrefix("unused") { return true }
    guard inhalt.hasPrefix("|") || inhalt.hasSuffix("|") else { return false }
    let kern = inhalt.drop { $0 == "|" }.prefix { $0 != "|" }
    return kern == "\"" || kern.isEmpty || kern.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_") }
  }

  /// Kann aus `<|chan` noch ein Steuerzeichen werden?
  private static func koennteWerden(_ anfang: Substring) -> Bool {
    if anfang.isEmpty || namen.contains(where: { $0.hasPrefix(anfang) }) { return true }
    return anfang.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "_|\"".contains($0)) }
  }

  /// Hält das letzte Zeichen zurück, solange es noch wachsen kann: Emojis aus mehreren Teilen,
  /// Hautfarben, Flaggen, Akzente. Einfache Buchstaben bleiben stehen.
  private static func ohneHalbesZeichen(_ text: String) -> String {
    guard let letztes = text.last else { return text }
    if letztes.isASCII { return text }
    if letztes == "\u{FFFD}" { return ohneHalbesZeichen(String(text.dropLast())) }
    let schlicht = letztes.unicodeScalars.count == 1 && letztes.isLetter && letztes.unicodeScalars.first!.value < 0x250
    return schlicht ? text : String(text.dropLast())
  }
}
