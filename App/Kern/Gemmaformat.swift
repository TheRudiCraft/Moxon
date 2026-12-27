// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// So sieht ein Gespräch für Gemma 4 aus, wenn man es ohne die Vorlage des Modells aufbaut.
/// llama.cpp kann die Vorlage nicht lesen, deshalb steht sie hier nachgebaut. `KI prüfen` mit
/// llama.cpp vergleicht das Ergebnis mit der echten Vorlage aus der Datei des Modells.
enum Gemmaformat {
  enum Teil: Equatable, Sendable {
    /// Steuerzeichen wie `<turn|>`.
    case steuer(String)
    /// Text von Menschen, KI und Plugins. Wird nie als Steuerzeichen gelesen.
    case text(String)
    /// Ein Bild, mit dem Dateinamen im Ordner für Anhänge.
    case bild(String)
  }

  /// Das Gespräch bis zum Anfang der neuen Antwort. `marke` zeigt auf die Stelle, bis zu der
  /// bei der nächsten Frage alles gleich bleibt: nach dem Beginn der Antwort, vor allem, was
  /// später nicht in den Verlauf kommt.
  static func gespraech(
    _ auftrag: Auftrag, verlauf: [Nachricht], mitBildern: Bool
  ) -> (teile: [Teil], marke: Int) {
    var teile: [Teil] = [.steuer("<bos>")]
    if !auftrag.anweisung.isEmpty || auftrag.denken || !auftrag.werkzeuge.isEmpty {
      teile.append(.steuer("<|turn>system\n" + (auftrag.denken ? "<|think|>\n" : "")))
      teile.append(.text(auftrag.anweisung.trimmingCharacters(in: .whitespacesAndNewlines)))
      for werkzeug in auftrag.werkzeuge { teile += beschreibung(werkzeug) }
      teile.append(.steuer("<turn|>\n"))
    }
    for nachricht in verlauf + [auftrag.frage] {
      let ich = nachricht.rolle == .ich
      teile.append(.steuer("<|turn>\(ich ? "user" : "model")\n"))
      if ich, mitBildern {
        for bild in nachricht.bilder where bild.auszug == nil { teile.append(.bild(bild.ablage)) }
      }
      teile.append(.text(nachricht.fuerKI.trimmingCharacters(in: .whitespacesAndNewlines)))
      teile.append(.steuer("<turn|>\n"))
    }
    teile.append(.steuer("<|turn>model\n"))
    let marke = teile.count
    // Auch ohne Nachdenken kommt nichts weiter davor: E2B und E4B haben keinen leeren Gedankengang in
    // ihrer Vorlage. Setzt man ihn trotzdem, schreiben sie ihre Überlegungen in die Antwort.
    return (teile, marke)
  }

  /// Text in den Anführungszeichen von Gemma 4.
  private static func zitat(_ text: String) -> [Teil] {
    [.steuer("<|\"|>"), .text(text), .steuer("<|\"|>")]
  }

  private static func beschreibung(_ werkzeug: Werkzeug) -> [Teil] {
    var teile: [Teil] = [.steuer("<|tool>"), .text("declaration:\(werkzeug.name){description:")]
    teile += zitat(werkzeug.erklaerung)
    teile.append(.text(",parameters:{"))
    if !werkzeug.angaben.isEmpty {
      teile.append(.text("properties:{"))
      let sortiert = werkzeug.angaben.sorted { $0.name.lowercased() < $1.name.lowercased() }
      for (nummer, angabe) in sortiert.enumerated() {
        teile.append(.text((nummer > 0 ? "," : "") + "\(angabe.name):{"))
        if !angabe.erklaerung.isEmpty {
          teile.append(.text("description:"))
          teile += zitat(angabe.erklaerung)
          teile.append(.text(","))
        }
        teile.append(.text("type:"))
        teile += zitat(angabe.art.rawValue.uppercased())
        teile.append(.text("}"))
      }
      teile.append(.text("},"))
    }
    let pflicht = werkzeug.angaben.filter(\.pflicht)
    if !pflicht.isEmpty {
      teile.append(.text("required:["))
      for (nummer, angabe) in pflicht.enumerated() {
        if nummer > 0 { teile.append(.text(",")) }
        teile += zitat(angabe.name)
      }
      teile.append(.text("],"))
    }
    teile.append(.text("type:"))
    teile += zitat("OBJECT")
    teile += [.text("}}"), .steuer("<tool|>")]
    return teile
  }

  /// Was die KI nach einem Werkzeug zu lesen bekommt.
  static func ergebnis(_ werkzeug: String, _ text: String) -> [Teil] {
    [.steuer("<|tool_response>"), .text("response:\(werkzeug){value:")] + zitat(text)
      + [.text("}"), .steuer("<tool_response|>")]
  }

  /// Liest, was zwischen `<|tool_call>` und `<tool_call|>` steht:
  /// `call:name{ort:<|"|>Köln<|"|>,tage:3}`. `nil`, wenn es nicht zu verstehen ist.
  static func aufruf(_ roh: String) -> Werkzeugaufruf? {
    let zeichen = Array(roh.trimmingCharacters(in: .whitespacesAndNewlines))
    let anfuehrung = Array("<|\"|>")
    if let rund = zeichen.firstIndex(of: "("), rund < zeichen.firstIndex(of: "{") ?? zeichen.endIndex {
      return rundgeklammert(zeichen, klammer: rund)
    }
    guard roh.contains("call:"), let klammer = zeichen.firstIndex(of: "{"), zeichen.last == "}" else { return nil }
    let kopf = String(zeichen[..<klammer])
    guard let start = kopf.range(of: "call:") else { return nil }
    let name = werkzeugname(kopf[start.upperBound...])
    guard !name.isEmpty else { return nil }

    var stelle = klammer + 1
    let ende = zeichen.count - 1
    func istAnfuehrung(_ i: Int) -> Bool {
      i + anfuehrung.count <= ende && Array(zeichen[i..<i + anfuehrung.count]) == anfuehrung
    }
    var angaben: [String: String] = [:]
    while stelle < ende {
      guard let punkt = zeichen[stelle..<ende].firstIndex(of: ":") else { return nil }
      let schluessel = String(zeichen[stelle..<punkt]).trimmingCharacters(in: CharacterSet(charactersIn: " ,\n\"'"))
      stelle = punkt + 1
      var wert = ""
      var tiefe = 0
      var imText = false
      while stelle < ende {
        if istAnfuehrung(stelle) {
          imText.toggle()
          stelle += anfuehrung.count
          continue
        }
        let c = zeichen[stelle]
        if !imText {
          if c == "{" || c == "[" { tiefe += 1 }
          if c == "}" || c == "]" { tiefe -= 1 }
          if c == ",", tiefe == 0 { break }
        }
        wert.append(c)
        stelle += 1
      }
      stelle += 1
      if !schluessel.isEmpty { angaben[schluessel] = wert.trimmingCharacters(in: .whitespacesAndNewlines) }
    }
    return Werkzeugaufruf(name, angaben)
  }

  private static func werkzeugname(_ text: some StringProtocol) -> String {
    let name = text.trimmingCharacters(in: .whitespaces)
    return name == "prüfen" ? "pruefen" : name
  }

  /// Ein Aufruf wie in Programmcode: `call:pruefen(liste: "A,B", wozu: "App")`, auch ohne
  /// Anführungszeichen. Was hinter der letzten Klammer steht, zählt nicht.
  private static func rundgeklammert(_ zeichen: [Character], klammer: Int) -> Werkzeugaufruf? {
    let kopf = String(zeichen[..<klammer])
    guard let start = kopf.range(of: "call:"), let ende = zeichen.lastIndex(of: ")"), ende > klammer else {
      return nil
    }
    let name = werkzeugname(kopf[start.upperBound...])
    guard !name.isEmpty else { return nil }

    var stuecke = [""]
    var imText = false
    let inhalt = String(zeichen[(klammer + 1)..<ende]).replacingOccurrences(of: "<|\"|>", with: "\"")
    for c in inhalt {
      if c == "\"" { imText.toggle() }
      if c == ",", !imText { stuecke.append("") } else { stuecke[stuecke.count - 1].append(c) }
    }

    var angaben: [String: String] = [:]
    var zuletzt: String?
    for stueck in stuecke {
      if let trenner = stueck.firstIndex(where: { $0 == ":" || $0 == "=" }) {
        let schluessel = stueck[..<trenner].trimmingCharacters(in: .whitespacesAndNewlines)
        if !schluessel.isEmpty, schluessel.allSatisfy({ $0.isLetter || $0 == "_" }) {
          angaben[schluessel] = String(stueck[stueck.index(after: trenner)...])
          zuletzt = schluessel
          continue
        }
      }
      // Ohne Anführungszeichen gehören die Kommas zum Wert davor.
      if let zuletzt { angaben[zuletzt, default: ""] += "," + stueck }
    }
    let rand = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'"))
    return Werkzeugaufruf(name, angaben.mapValues { $0.trimmingCharacters(in: rand) })
  }
}

/// Für die Versuchsmodelle auf der Testseite: das verbreitete Format ChatML und was ihm gleicht,
/// ohne Werkzeuge und Bilder.
enum Chatml {
  struct Art: Equatable, Sendable {
    /// Beginnt das Gespräch mit dem Anfangszeichen des Modells?
    var anfangszeichen = false
    /// Denkt das Modell zwischen `<think>` und `</think>`? Ohne Denken wird ihm dann ein leerer
    /// Gedankengang vorgeschrieben.
    var kannDenken = false
    /// Schreibt die Vorlage beim Denken schon das öffnende `<think>` hin?
    var denkenVorgeschrieben = false
    /// Denkt das Modell immer, lässt sich das also nicht abschalten?
    var denktImmer = false
    /// Genau so schreibt die Vorlage den Anfang der Gedanken und den leeren Gedankengang.
    var denkAnfang = "<think>\n"
    var leererGedanke = "<think>\n\n</think>\n\n"
    /// Manche Vorlagen setzen das vor jede frühere Antwort.
    var vorFrueherer = ""
    /// Das Format von gpt-oss mit seinen Kanälen. Dann gelten `auf`, `rolleZu` und `zu` nicht.
    var harmonie = false
    /// Gibt es im Chat einen Schalter fürs Denken?
    var schaltbar: Bool { kannDenken && !denktImmer }
    /// Sätze, die die Vorlage selbst an die Anweisung hängt, ohne und mit Denken.
    var zusatzOhne: String? = nil
    var zusatzMit: String? = nil
    /// Ein eigener Satz je Denkstufe statt `zusatzMit`. Leer heißt: das Modell kennt nur an und aus.
    var stufen: [Denkstufe: String] = [:]
    /// Mit dieser Stufe beginnt ein neuer Chat, dann ist das Denken an. `nil`: Denken ist erst aus.
    var startStufe: Denkstufe? = nil
    /// Welcher Satz gilt, wenn nichts anderes gewählt ist.
    func stufe(gewaehlt: Denkstufe?) -> Denkstufe { gewaehlt ?? startStufe ?? .hoch }
    /// Womit eine Nachricht beginnt, was nach der Rolle kommt und womit sie endet.
    var auf = "<|im_start|>"
    var rolleZu = "\n"
    var zu = "<|im_end|>\n"
  }

  /// `anfang` ist das Anfangszeichen aus der Datei des Modells. `marke` wie bei Gemma 4: bis
  /// dorthin bleibt bei der nächsten Frage alles gleich.
  static func gespraech(
    _ auftrag: Auftrag, verlauf: [Nachricht], art: Art, anfang: String, heute: Date = Date()
  ) -> (teile: [Gemmaformat.Teil], marke: Int) {
    if art.harmonie { return Harmonie.gespraech(auftrag, verlauf: verlauf, art: art, heute: heute) }
    var teile: [Gemmaformat.Teil] = art.anfangszeichen ? [.steuer(anfang)] : []
    func runde(_ rolle: String, _ text: String) {
      teile.append(.steuer(art.auf + rolle + art.rolleZu))
      if rolle == "assistant", !art.vorFrueherer.isEmpty { teile.append(.steuer(art.vorFrueherer)) }
      teile.append(.text(text.trimmingCharacters(in: .whitespacesAndNewlines)))
      teile.append(.steuer(art.zu))
    }
    let stufe = art.stufe(gewaehlt: auftrag.denkstufe)
    let zusatz = auftrag.denken ? art.stufen[stufe] ?? art.zusatzMit : art.zusatzOhne
    let system = [auftrag.anweisung.trimmingCharacters(in: .whitespacesAndNewlines), zusatz ?? ""]
      .filter { !$0.isEmpty }.joined(separator: "\n\n")
    if !system.isEmpty { runde("system", system) }
    for nachricht in verlauf + [auftrag.frage] {
      runde(nachricht.rolle == .ich ? "user" : "assistant", nachricht.fuerKI)
    }
    teile.append(.steuer(art.auf + "assistant" + art.rolleZu))
    let marke = teile.count
    if art.kannDenken {
      if !auftrag.denken {
        teile.append(.steuer(art.leererGedanke))
      } else if art.denkenVorgeschrieben {
        teile.append(.steuer(art.denkAnfang))
      }
    }
    return (teile, marke)
  }
}

/// Für gpt-oss von OpenAI ("Harmony"): Jede Nachricht hat eine Rolle, jede Antwort der KI dazu
/// einen Kanal. In `analysis` denkt sie, in `final` steht die Antwort:
/// `<|channel|>analysis<|message|>…<|end|><|start|>assistant<|channel|>final<|message|>…<|return|>`
struct Harmonie {
  /// Nachgebaut nach der Vorlage, die llama.cpp für gpt-oss mitbringt, ohne Werkzeuge.
  static func gespraech(
    _ auftrag: Auftrag, verlauf: [Nachricht], art: Chatml.Art, heute: Date
  ) -> (teile: [Gemmaformat.Teil], marke: Int) {
    var teile: [Gemmaformat.Teil] = []
    func nachricht(_ kopf: String, _ text: String) {
      teile += [.steuer("<|start|>\(kopf)<|message|>"), .text(text), .steuer("<|end|>")]
    }
    // Ganz abschalten lässt sich das Denken nicht.
    let stufe = auftrag.denken ? art.stufe(gewaehlt: auftrag.denkstufe) : .niedrig
    let aufwand = switch stufe { case .niedrig: "low"; case .mittel: "medium"; case .hoch: "high" }
    let tag = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: heute)
    nachricht(
      "system",
      "You are a helpful assistant.\nKnowledge cutoff: 2024-06\n"
        + String(format: "Current date: %04d-%02d-%02d", tag.year ?? 0, tag.month ?? 0, tag.day ?? 0)
        + "\n\nReasoning: \(aufwand)\n\n"
        + "# Valid channels: analysis, commentary, final. Channel must be included for every message.")
    let anweisung = auftrag.anweisung.trimmingCharacters(in: .whitespacesAndNewlines)
    if !anweisung.isEmpty { nachricht("developer", "# Instructions\n\n\(anweisung)\n\n") }
    for eintrag in verlauf + [auftrag.frage] {
      // Frühere Gedanken gehen nie zurück, nur die Antwort.
      nachricht(
        eintrag.rolle == .ich ? "user" : "assistant<|channel|>final",
        eintrag.fuerKI.trimmingCharacters(in: .whitespacesAndNewlines))
    }
    teile.append(.steuer("<|start|>assistant"))
    return (teile, teile.count)
  }

  // MARK: Beim Schreiben

  enum Zeichen: String, CaseIterable {
    case kanal = "<|channel|>"
    case nachricht = "<|message|>"
    case start = "<|start|>"
    case ende = "<|end|>"
  }

  enum Folge: Equatable {
    case weiter
    /// Ab jetzt kommt Inhalt: Gedanken oder die Antwort.
    case inhalt(gedanken: Bool)
    case schluss
  }

  private enum Stelle: Equatable { case dazwischen, kopf, gedanken, antwort }
  private var stelle: Stelle
  private var kopf: [UInt8] = []

  /// `mittendrin`: Die App hat den Anfang der Nachricht schon selbst hingeschrieben.
  init(mittendrin: Bool, denkt: Bool) {
    stelle = mittendrin ? (denkt ? .gedanken : .antwort) : .dazwischen
  }

  mutating func steuer(_ zeichen: Zeichen) -> Folge {
    switch zeichen {
    case .kanal:
      (stelle, kopf) = (.kopf, [])
    case .nachricht:
      let gedanken = kopf.starts(with: "analysis".utf8)
      stelle = gedanken ? .gedanken : .antwort
      return .inhalt(gedanken: gedanken)
    case .start:
      stelle = .dazwischen
    case .ende:
      // Endet die Antwort so statt mit dem Schlusszeichen, ist trotzdem Schluss.
      if stelle == .antwort { return .schluss }
      stelle = .dazwischen
    }
    return .weiter
  }

  /// Gehört dieses Stück zum Inhalt? Der Name des Kanals und die Rolle gehören nicht dazu.
  mutating func inhalt(_ stueck: [UInt8]) -> Bool {
    if stelle == .kopf { kopf += stueck }
    return stelle == .gedanken || stelle == .antwort
  }
}
