// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Dispatch
import Foundation
import MLX
import MLXLMCommon
import MLXVLM

/// Rechnet mit MLX auf der Grafikeinheit.
///
/// Geladen wird die Fassung des Modells, die auch Bilder kann. Ihr Bildteil liegt nur im RAM,
/// solange ein Bild angesehen wird, siehe Bildteil.swift.
actor MLXAntrieb: Antrieb {
  nonisolated let rechnet = DispatchGroup()

  private var behaelter: ModelContainer?
  private var modell: Modell?
  private var ordner: URL?
  private var sitzung: ChatSession?
  /// Welcher Chat in der Sitzung steckt und welche Fragen daraus sie schon kennt.
  private var chat: UUID?
  private var bekannt: [UUID] = []
  /// Länge des Gesprächs in Token.
  private var belegt = 0
  /// Die Sitzung kennt die letzte Antwort nicht oder nur halb, etwa nach einem Abbruch.
  private var veraltet = false
  /// Der berechnete Verlauf, solange das Modell nicht im RAM ist.
  private var gemerkt: PromptCacheSnapshot?
  private var schreibt = false
  private nonisolated let sofort = Schalter()

  /// So viel freigegebenen Speicher darf MLX zum Wiederverwenden behalten. Ohne Grenze wächst
  /// der RAM-Verbrauch auf dem iPhone unnötig.
  private static let vorrat = 64 * 1024 * 1024

  // MARK: Laden

  func laden(_ modell: Modell, ordner: URL) async throws {
    rechnet.enter()
    defer { rechnet.leave() }
    try Task.checkCancellation()
    await entladen()
    if modell.kennung != self.modell?.kennung { gemerkt = nil }
    Memory.cacheLimit = Self.vorrat
    // Gemma 4 hat riesige Worttabellen. `backed` lässt sie in der Datei auf dem iPhone, das spart
    // beim E2B 1,3 GB RAM.
    let einstellungen = ModelConfiguration(directory: ordner, embeddingStorage: .backed)
    let kontext = try await VLMModelFactory.shared._load(
      configuration: einstellungen.resolved(modelDirectory: ordner, tokenizerDirectory: ordner),
      tokenizerLoader: Tokenlader())
    try Task.checkCancellation()
    behaelter = ModelContainer(context: kontext)
    self.modell = modell
    self.ordner = ordner
    await bildteilAuslagern()
  }

  func entladen() async {
    if let sitzung {
      await sitzung.synchronize()
      gemerkt = await sitzung.detachCache()
    }
    sitzung = nil
    behaelter = nil
    Memory.clearCache()
  }

  private func bildteilAuslagern() async {
    guard let behaelter, let ordner else { return }
    await behaelter.perform { kontext in Bildteil.auslagern(aus: kontext.model, ordner: ordner) }
  }

  // MARK: Antworten

  func zaehlen(_ auftrag: Auftrag) async -> Int? {
    guard let behaelter else { return nil }
    let text = ([auftrag.anweisung] + (auftrag.verlauf + [auftrag.frage]).map(\.fuerKI)).joined(separator: "\n")
    // Dazu ein paar Zeichen der Vorlage je Nachricht.
    let rahmen = 8 * (auftrag.verlauf.count + 2)
    return await behaelter.perform { $0.tokenizer.encode(text: text, addSpecialTokens: false).count } + rahmen
  }

  func antworten(
    _ auftrag: Auftrag,
    ausfuehren: @escaping @Sendable (Werkzeugaufruf) async -> String,
    ereignis: @escaping @Sendable (Ereignis) -> Void
  ) async throws -> Antwortergebnis {
    rechnet.enter()
    defer {
      rechnet.leave()
      schreibt = false
    }
    sofort.setzen(false)
    if Task.isCancelled { return Antwortergebnis(ende: .gestoppt, messung: nil) }
    let mitBildern = !(auftrag.verlauf + [auftrag.frage]).allSatisfy(\.bilder.isEmpty)
    let ergebnis = try await schreiben(auftrag, ausfuehren: ausfuehren, ereignis: ereignis)
    if mitBildern { await bildteilAuslagern() }
    return ergebnis
  }

  private func schreiben(
    _ auftrag: Auftrag,
    ausfuehren: @escaping @Sendable (Werkzeugaufruf) async -> String,
    ereignis: @escaping @Sendable (Ereignis) -> Void
  ) async throws -> Antwortergebnis {
    let sitzung = try await passendeSitzung(auftrag)
    let mitglieder = auftrag.verlauf.filter { $0.rolle == .ich }.map(\.id) + [auftrag.frage.id]
    var zaehler = Zaehler()
    var schrieb = false
    var offen = [Self.nachricht(auftrag.frage, anhaenge: auftrag.anhaenge)]
    var aufrufe = 0
    var nachgehakt = false
    var waechter = Denkwaechter()
    var gedanken = ""
    var geprueft = 0
    var antwortStuecke = 0
    var zuLang = false
    var eingriff: Denkwaechter.Eingriff?
    var ergebnisse: [String] = []
    let vorher = Gedaechtnis.schaetzung(vorspann: auftrag)
      + (auftrag.verlauf + [auftrag.frage]).reduce(0) { $0 + Gedaechtnis.schaetzung($1) }

    while true {
      var gewuenscht: [ToolCall] = []
      var verunglueckt = false
      var info: GenerateCompletionInfo?
      do {
        for try await teil in sitzung.streamDetails(to: offen) {
          switch teil {
          case .chunk(let text):
            zaehler.ersterText()
            schreibt = true
            schrieb = schrieb || text.contains { !$0.isWhitespace }
            ereignis(.text(text))
            // Ohne Nachdenken begrenzt das schon maxTokens.
            antwortStuecke += 1
            if auftrag.denken, antwortStuecke == Gedaechtnis.laengsteAntwort {
              zuLang = true
              try? sitzung.interrupt()
            }
          case .reasoning(let text):
            schreibt = true
            zaehler.ramMerken()
            ereignis(.gedanke(text))
            gedanken += text
            // Nach dem ersten Wort der Antwort ist das Nachdenken vorbei.
            if eingriff == nil, !schrieb {
              let jetzt = sofort.an
              if jetzt || gedanken.utf8.count - geprueft >= 160 {
                geprueft = gedanken.utf8.count
                eingriff = waechter.pruefen(gedanken, jetzt: jetzt, knapp: knapp(vorher + gedanken.utf8.count / 3))
                if eingriff != nil { try? sitzung.interrupt() }
              }
            }
          case .toolCall(let aufruf): gewuenscht.append(aufruf)
          case .rejectedToolCall(let grund):
            verunglueckt = true
            Protokoll.gemeinsam.schreiben("Unbrauchbarer Werkzeugaufruf: \(grund.reason.rawValue)")
          case .info(let werte): info = werte
          case .steering: break
          }
        }
      } catch {
        veraltet = true
        guard Task.isCancelled else { throw error }
      }

      // Erst weitermachen, wenn die Grafikeinheit wirklich nichts mehr zu tun hat.
      await sitzung.synchronize()
      schreibt = false
      if Task.isCancelled {
        veraltet = true
        return Antwortergebnis(ende: .gestoppt, messung: nil)
      }
      if let info {
        zaehler.dazu(info)
        belegt = info.totalPromptTokenCount + info.generationTokenCount
      }
      let gestoppt = [.interrupted, .cancelled].contains(info?.stopReason)

      if let eingriff, !schrieb {
        // Die Sitzung kann mitten in den Gedanken nicht weitermachen, das geht Token für Token.
        self.sitzung = nil
        gemerkt = nil
        Memory.clearCache()
        veraltet = true
        var mit = auftrag
        if !ergebnisse.isEmpty {
          mit.frage.text += "\n\n[Ergebnisse der Plugins]\n" + ergebnisse.joined(separator: "\n\n")
        }
        return try await fortsetzen(mit, eingriff, waechter, &zaehler, ereignis: ereignis)
      }

      if gewuenscht.isEmpty, verunglueckt, !schrieb, !gestoppt, !auftrag.werkzeuge.isEmpty {
        // Die KI hat sich beim Aufruf verhaspelt. Dann eben noch einmal ohne Werkzeuge.
        veraltet = true
        var ohne = auftrag
        ohne.werkzeuge = []
        ereignis(.vonVorn)
        return try await schreiben(ohne, ausfuehren: ausfuehren, ereignis: ereignis)
      }

      if gewuenscht.isEmpty, aufrufe > 0, !schrieb, !gestoppt, !nachgehakt {
        // Kleine Modelle hören nach einem Werkzeug manchmal auf, ohne etwas zu schreiben.
        nachgehakt = true
        Protokoll.gemeinsam.schreiben("Keine Antwort nach dem Werkzeug, hakt nach")
        offen = [.user("Und was heißt das jetzt für meine Frage?")]
        continue
      }

      if gewuenscht.isEmpty || gestoppt || aufrufe >= auftrag.aufrufe + 2 {
        // Ohne Text gibt es keine Antwort, an die es im Chat weitergehen könnte.
        veraltet = !gewuenscht.isEmpty || !schrieb
        bekannt = mitglieder
        let ende: Antwortende =
          zuLang || info?.stopReason == .length ? .abgeschnitten : gestoppt ? .gestoppt : .fertig
        var messung = zaehler.messung
        let denkende: Denkende? = gedanken.isEmpty ? nil : .fertig
        messung?.denkende = denkende
        return Antwortergebnis(ende: ende, messung: messung, denkende: denkende)
      }

      // Solange die Werkzeuge arbeiten, ist die Grafikeinheit frei. Verlässt man jetzt die App,
      // muss niemand warten.
      offen = []
      rechnet.leave()
      for aufruf in gewuenscht {
        aufrufe += 1
        let antwort =
          aufrufe > auftrag.aufrufe
          ? "Mehr Aufrufe gehen nicht. Antworte jetzt mit dem, was du schon weißt."
          : await ausfuehren(
            Werkzeugaufruf(aufruf.function.name, aufruf.function.arguments.mapValues(\.alsText)))
        offen.append(.tool(antwort, id: aufruf.id, name: aufruf.function.name))
        ergebnisse.append(antwort)
      }
      rechnet.enter()
      if Task.isCancelled {
        veraltet = true
        return Antwortergebnis(ende: .gestoppt, messung: nil)
      }
    }
  }

  nonisolated func jetztAntworten() { sofort.setzen(true) }

  /// Wird es eng? Das Gespräch wächst, solange genug RAM frei ist.
  private nonisolated func knapp(_ token: Int) -> Bool {
    let frei = Geraet.ramFrei
    return token > Denkwaechter.modellgrenze - 1024 || (frei > 0 && frei < Denkwaechter.ramReserve)
  }

  // MARK: Weiterdenken nach einem Eingriff

  private struct Stueck: Sendable {
    var eingriff: Denkwaechter.Eingriff?
    var waechter: Denkwaechter
    var gedanken: String
    var antwort = false
    var token = 0
    var gedacht = 0
    var dauer = 0.0
    var ende = Antwortende.fertig
    var fertigGedacht: Bool
  }

  private func fortsetzen(
    _ auftrag: Auftrag, _ erster: Denkwaechter.Eingriff, _ waechter: Denkwaechter, _ zaehler: inout Zaehler,
    ereignis: @escaping @Sendable (Ereignis) -> Void
  ) async throws -> Antwortergebnis {
    guard let behaelter, let modell else { throw Antriebsfehler.nichtGeladen }
    halt.setzen(false)
    rohLaeuft = true
    defer { rohLaeuft = false }
    var auftrag = auftrag
    var (eingriff, waechter) = (erster, waechter)
    var verlauf = Gedaechtnis.behalten(auftrag, kontext: modell.kontext)
    var zusammengefasst = false
    var denkende = Denkende.fertig
    var gedacht = 0

    while true {
      var (gedanken, offen) = ("", true)
      switch eingriff {
      case .zurueck(let stand):
        gedanken = stand
        ereignis(.gedankenNeu(stand))
      case .antworten(let stand, let grund):
        // Ist es nur eng, hilft es vielleicht, den alten Chat zusammenzufassen.
        if grund == .kontextVoll, !zusammengefasst, !verlauf.isEmpty {
          zusammengefasst = true
          verlauf = try await zusammenfassen(verlauf)
          gedanken = String(stand.dropLast(Denkwaechter.schlussVoll.count))
        } else {
          (gedanken, offen, denkende) = (stand, false, grund)
          if grund != .vonDir { ereignis(.gedankenNeu(stand)) }
        }
      }
      sofort.setzen(false)
      auftrag.verlauf = verlauf

      let (eingabe, stand, darfEingreifen, halt, sofort) = (auftrag, gedanken, offen, self.halt, self.sofort)
      let waechterJetzt = waechter
      let stueck: Stueck = try await behaelter.perform { kontext in
        try await Self.erzeugen(
          eingabe, gedanken: stand, denkt: darfEingreifen, waechter: waechterJetzt, modell: modell,
          kontext: kontext, sofort: sofort, halt: halt, ereignis: ereignis)
      }
      zaehler.dazu(token: stueck.token, dauer: stueck.dauer)
      gedacht += stueck.gedacht
      if let neu = stueck.eingriff {
        (eingriff, waechter) = (neu, stueck.waechter)
        continue
      }
      if stueck.fertigGedacht, offen { denkende = .fertig }
      var messung = zaehler.messung
      messung?.gedacht += gedacht
      messung?.denkende = denkende
      return Antwortergebnis(ende: stueck.ende, messung: messung, denkende: denkende)
    }
  }

  private func zusammenfassen(_ verlauf: [Nachricht]) async throws -> [Nachricht] {
    let chat = verlauf.map { ($0.rolle == .ich ? "Frage: " : "Antwort: ") + $0.fuerKI }.joined(separator: "\n")
    let kurz = try await nebenbei(
      "Fasse diesen Chat knapp zusammen. Behalte alle Fakten, Zahlen und Namen:\n\n\(chat)", hoechstens: 400)
    return [
      Nachricht(rolle: .ich, text: "Worum ging es bisher?"), Nachricht(rolle: .ki, text: kurz),
    ]
  }

  /// Schreibt ab einem festen Stand der Gedanken weiter. Endet `denkt`, ist auch das
  /// Nachdenken schon abgeschlossen und nur noch die Antwort kommt.
  private static func erzeugen(
    _ auftrag: Auftrag, gedanken: String, denkt: Bool, waechter: Denkwaechter, modell: Modell,
    kontext: ModelContext, sofort: Schalter, halt: Schalter, ereignis: @Sendable (Ereignis) -> Void
  ) async throws -> Stueck {
    let nachrichten =
      [MLXLMCommon.Chat.Message.system(auftrag.anweisung)]
      + (auftrag.verlauf + [auftrag.frage]).map { nachricht($0, anhaenge: auftrag.anhaenge) }
    var eingabe = try await kontext.processor.prepare(
      input: UserInput(chat: nachrichten, additionalContext: ["enable_thinking": true]))

    let tokenizer = kontext.tokenizer
    let vorsatz = "<|channel>thought\n" + gedanken + (denkt ? "" : "\n<channel|>")
    let zusatz = tokenizer.encode(text: vorsatz, addSpecialTokens: false).map(Int32.init)
    var neu = MLXArray(zusatz)
    if eingabe.text.tokens.ndim == 2 { neu = neu.reshaped([1, zusatz.count]) }
    let tokens = concatenated([eingabe.text.tokens, neu], axis: -1)
    let maske = eingabe.text.mask.map {
      concatenated([$0, MLXArray.ones(neu.shape, dtype: $0.dtype)], axis: -1)
    }
    eingabe = LMInput(
      text: .init(tokens: tokens, mask: maske), image: eingabe.image, video: eingabe.video,
      audio: eingabe.audio)

    // Nach einer Schleife mit etwas anderen Einstellungen.
    let anders = waechter.anders
    let angaben = GenerateParameters(
      temperature: anders ? modell.temperatur * 1.2 : modell.temperatur, topP: modell.topP, topK: modell.topK,
      repetitionPenalty: anders ? 1.1 : nil, repetitionContextSize: 256)
    var folge = try TokenIterator(input: eingabe, model: kontext.model, parameters: angaben)
    var entziffern = NaiveStreamingDetokenizer(tokenizer: tokenizer)

    let (kanalAuf, kanalZu) = (tokenizer.convertTokenToId("<|channel>"), tokenizer.convertTokenToId("<channel|>"))
    var schluss = kontext.configuration.eosTokenIds
    for wert in [tokenizer.eosTokenId, tokenizer.convertTokenToId("<turn|>")] {
      if let wert { schluss.insert(wert) }
    }

    var stueck = Stueck(waechter: waechter, gedanken: gedanken, fertigGedacht: !denkt)
    var nachdenken = denkt
    var geprueft = gedanken.utf8.count
    var gelesen = tokens.size
    let beginn = ContinuousClock.now
    while let token = folge.next() {
      if Task.isCancelled || halt.an {
        stueck.ende = .gestoppt
        break
      }
      if schluss.contains(token) { break }
      stueck.token += 1
      gelesen += 1
      if nachdenken { stueck.gedacht += 1 }
      if token == kanalZu {
        (nachdenken, stueck.fertigGedacht) = (false, true)
        entziffern = NaiveStreamingDetokenizer(tokenizer: tokenizer)
        continue
      }
      if token == kanalAuf { continue }
      entziffern.append(token: token)
      if let text = entziffern.next() {
        if nachdenken {
          stueck.gedanken += text
          ereignis(.gedanke(text))
        } else {
          stueck.antwort = true
          ereignis(.text(text))
        }
      }
      if nachdenken {
        let jetzt = sofort.an
        if jetzt || stueck.gedanken.utf8.count - geprueft >= 160 {
          geprueft = stueck.gedanken.utf8.count
          let frei = Geraet.ramFrei
          let eng = gelesen > Denkwaechter.modellgrenze - 1024 || (frei > 0 && frei < Denkwaechter.ramReserve)
          if let eingriff = stueck.waechter.pruefen(stueck.gedanken, jetzt: jetzt, knapp: eng) {
            stueck.eingriff = eingriff
            break
          }
        }
      } else if gelesen >= Denkwaechter.modellgrenze
        || stueck.token - stueck.gedacht >= Gedaechtnis.laengsteAntwort
      {
        stueck.ende = .abgeschnitten
        break
      }
    }
    Stream().synchronize()
    stueck.dauer = beginn.duration(to: .now) / .seconds(1)
    return stueck
  }

  func nebenbei(_ frage: String, hoechstens token: Int) async throws -> String {
    rechnet.enter()
    defer { rechnet.leave() }
    guard let behaelter else { throw Antriebsfehler.nichtGeladen }
    let kleine = ChatSession(
      behaelter, generateParameters: GenerateParameters(maxTokens: token, temperature: 0),
      additionalContext: ["enable_thinking": false])
    var antwort = ""
    do {
      for try await teil in kleine.streamDetails(to: frage) {
        if case .chunk(let text) = teil { antwort += text }
      }
    } catch {
      await kleine.synchronize()
      throw error
    }
    await kleine.synchronize()
    try Task.checkCancellation()
    return antwort
  }

  private nonisolated let halt = Schalter()

  private var rohLaeuft = false

  func stoppen() async -> Bool {
    if rohLaeuft {
      halt.setzen(true)
      return true
    }
    guard schreibt, let sitzung else { return false }
    return (try? sitzung.interrupt()) != nil
  }

  // MARK: Sitzung

  /// Im selben Chat geht es mit der Sitzung weiter, dann muss nur die neue Frage gelesen werden.
  /// Sonst entsteht eine neue, die vom alten Speicher behält, was am Anfang gleich ist.
  private func passendeSitzung(_ auftrag: Auftrag) async throws -> ChatSession {
    guard let behaelter, let modell else { throw Antriebsfehler.nichtGeladen }
    let fragen = auftrag.verlauf.filter { $0.rolle == .ich }.map(\.id)
    let passt =
      chat == auftrag.chat && bekannt == fragen && !veraltet
      && !Gedaechtnis.istVoll(belegt: belegt, frage: auftrag.frage, kontext: modell.kontext)

    let ergebnis: ChatSession
    if let sitzung, passt {
      ergebnis = sitzung
    } else {
      let bisher = Gedaechtnis.behalten(auftrag, kontext: modell.kontext)
        .map { Self.nachricht($0, anhaenge: auftrag.anhaenge) }
      if let sitzung {
        ergebnis = await sitzung.fork(history: bisher)
      } else {
        ergebnis = ChatSession(behaelter, instructions: auftrag.anweisung, history: bisher)
      }
      belegt = 0
    }
    ergebnis.instructions = auftrag.anweisung
    ergebnis.tools = auftrag.werkzeuge.isEmpty ? nil : auftrag.werkzeuge.map(\.schema)
    ergebnis.additionalContext = ["enable_thinking": auftrag.denken]
    ergebnis.generateParameters = GenerateParameters(
      // Beim Nachdenken gibt es keine Grenze, darauf achtet der Denkwächter.
      maxTokens: auftrag.denken ? nil : Gedaechtnis.laengsteAntwort, temperature: modell.temperatur, topP: modell.topP,
      topK: modell.topK)
    // Passt der Speicher nicht, liest die Sitzung den Verlauf einfach neu.
    if sitzung == nil, let gemerkt { try? await ergebnis.attachCache(gemerkt) }
    gemerkt = nil
    sitzung = ergebnis
    chat = auftrag.chat
    bekannt = fragen
    veraltet = false
    return ergebnis
  }

  private static func nachricht(_ nachricht: Nachricht, anhaenge: URL) -> MLXLMCommon.Chat.Message {
    guard nachricht.rolle == .ich else { return .assistant(nachricht.fuerKI) }
    let bilder = nachricht.bilder.filter { $0.auszug == nil }
    return .user(
      nachricht.fuerKI,
      images: bilder.map { UserInput.Image(source: .url(anhaenge.appending(path: $0.ablage))) })
  }
}

/// Zählt über alle Runden einer Antwort zusammen. Jeder Werkzeugaufruf ist eine eigene Runde.
private struct Zaehler {
  private let beginn = ContinuousClock.now
  private var bisErstesWort: Double?
  private var schreibdauer = 0.0
  private var token = 0
  private var gelesen = 0
  private var wiederverwendet: Int?
  private var gedacht = 0
  private var ramSpitze: Int64 = 0

  mutating func ersterText() {
    if bisErstesWort == nil { bisErstesWort = beginn.duration(to: .now) / .seconds(1) }
    ramMerken()
  }

  mutating func ramMerken() { ramSpitze = max(ramSpitze, Geraet.ram().jetzt) }

  mutating func dazu(token anzahl: Int, dauer: Double) {
    token += anzahl
    schreibdauer += dauer
    ramMerken()
  }

  mutating func dazu(_ info: GenerateCompletionInfo) {
    schreibdauer += info.generateTime
    token += info.generationTokenCount
    gelesen += info.promptTokenCount
    if wiederverwendet == nil { wiederverwendet = info.cachedPromptTokenCount }
    gedacht += info.reasoningTokenCount ?? 0
  }

  var messung: Antwortmessung? {
    guard token > 0 else { return nil }
    return Antwortmessung(
      bisErstesWort: bisErstesWort ?? beginn.duration(to: .now) / .seconds(1),
      schreibdauer: schreibdauer, token: token, gelesen: gelesen,
      wiederverwendet: wiederverwendet ?? 0, gedacht: gedacht, ramSpitze: ramSpitze)
  }
}

/// Von außen umlegbar, während gerechnet wird.
private final class Schalter: @unchecked Sendable {
  private let sperre = NSLock()
  private var wert = false
  var an: Bool { sperre.withLock { wert } }
  func setzen(_ neu: Bool) { sperre.withLock { wert = neu } }
}

extension JSONValue {
  /// Alle Angaben eines Werkzeugaufrufs werden als Text weitergereicht.
  fileprivate var alsText: String {
    switch self {
    case .null: ""
    case .bool(let wert): wert ? "true" : "false"
    case .int(let wert): String(wert)
    case .double(let wert): String(wert)
    case .string(let wert): wert
    case .array(let werte): werte.map(\.alsText).joined(separator: ", ")
    case .object(let werte): werte.map { "\($0.key): \($0.value.alsText)" }.joined(separator: ", ")
    }
  }
}
