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
          case .reasoning(let text):
            schreibt = true
            zaehler.ramMerken()
            ereignis(.gedanke(text))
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
          gestoppt ? .gestoppt : info?.stopReason == .length ? .abgeschnitten : .fertig
        return Antwortergebnis(ende: ende, messung: zaehler.messung)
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
      }
      rechnet.enter()
      if Task.isCancelled {
        veraltet = true
        return Antwortergebnis(ende: .gestoppt, messung: nil)
      }
    }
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

  func stoppen() async -> Bool {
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
      maxTokens: Gedaechtnis.laengsteAntwort, temperature: modell.temperatur, topP: modell.topP,
      topK: modell.topK)
    ergebnis.components = auftrag.denken ? await denkgrenze(behaelter) : GenerationComponents()
    // Passt der Speicher nicht, liest die Sitzung den Verlauf einfach neu.
    if sitzung == nil, let gemerkt { try? await ergebnis.attachCache(gemerkt) }
    gemerkt = nil
    sitzung = ergebnis
    chat = auftrag.chat
    bekannt = fragen
    veraltet = false
    return ergebnis
  }

  /// Findet die KI beim Nachdenken kein Ende, muss sie irgendwann antworten.
  private func denkgrenze(_ behaelter: ModelContainer) async -> GenerationComponents {
    guard let art = await behaelter.configuration.reasoningConfig else { return GenerationComponents() }
    do {
      return try GenerationComponents().applyingThinkingBudget(
        ThinkingBudgetConfiguration(
          maximumTokenCount: Gedaechtnis.laengsteGedanken, minimumAnswerTokenCount: 512,
          transitionOverride: .immediate),
        reasoning: art, tokenizer: await behaelter.tokenizer)
    } catch {
      Protokoll.gemeinsam.schreiben("Keine Grenze fürs Nachdenken möglich: \(error)")
      return GenerationComponents()
    }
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
