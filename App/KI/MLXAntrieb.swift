import Dispatch
import Foundation
import MLX
import MLXLMCommon
import MLXVLM

/// Rechnet mit MLX auf der Grafikeinheit.
///
/// Geladen wird die Fassung des Modells, die auch Bilder kann. Der Teil für Bilder kommt erst in
/// den RAM, wenn wirklich ein Bild dabei ist.
actor MLXAntrieb: Antrieb {
  nonisolated let rechnet = DispatchGroup()

  private var behaelter: ModelContainer?
  private var modell: Modell?
  private var sitzung: ChatSession?
  /// Zu welchem Chat die Sitzung gehört.
  private var chat: UUID?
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

  func laden(_ modell: Modell, ordner: URL) async throws {
    rechnet.enter()
    defer { rechnet.leave() }
    try Task.checkCancellation()
    await entladen()
    if modell != self.modell { gemerkt = nil }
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

  func antworten(
    auf frage: String, chat: UUID, verlauf: [Nachricht], anweisung: String,
    stueck: @escaping @Sendable (String) -> Void
  ) async throws -> Antwortergebnis {
    rechnet.enter()
    defer { rechnet.leave() }
    if Task.isCancelled { return Antwortergebnis(ende: .gestoppt, messung: nil) }
    let beginn = ContinuousClock.now
    let sitzung = try await passendeSitzung(
      frage: frage, chat: chat, verlauf: verlauf, anweisung: anweisung)

    var bisErstesWort: Double?
    var werte: GenerateCompletionInfo?
    var ramSpitze: Int64 = 0
    defer { schreibt = false }
    do {
      for try await teil in sitzung.streamDetails(to: frage) {
        switch teil {
        case .chunk(let text):
          if bisErstesWort == nil { bisErstesWort = beginn.duration(to: .now) / .seconds(1) }
          schreibt = true
          ramSpitze = max(ramSpitze, Geraet.ram().jetzt)
          stueck(text)
        case .info(let info):
          werte = info
        default:
          break
        }
      }
    } catch {
      veraltet = true
      guard Task.isCancelled else { throw error }
    }

    if Task.isCancelled {
      // Erst zurückkehren, wenn die Grafikeinheit wirklich nichts mehr zu tun hat.
      await sitzung.synchronize()
      veraltet = true
      return Antwortergebnis(ende: .gestoppt, messung: nil)
    }
    guard let werte else { return Antwortergebnis(ende: .fertig, messung: nil) }
    belegt = werte.totalPromptTokenCount + werte.generationTokenCount
    let ende: Antwortende =
      switch werte.stopReason {
      case .length: .abgeschnitten
      case .interrupted, .cancelled: .gestoppt
      case .stop, .steered: .fertig
      }
    return Antwortergebnis(
      ende: ende,
      messung: Antwortmessung(
        bisErstesWort: bisErstesWort ?? 0, schreibdauer: werte.generateTime,
        token: werte.generationTokenCount, gelesen: werte.promptTokenCount,
        wiederverwendet: werte.cachedPromptTokenCount, gedacht: werte.reasoningTokenCount ?? 0,
        ramSpitze: ramSpitze))
  }

  func stoppen() async -> Bool {
    guard schreibt, let sitzung else { return false }
    return (try? sitzung.interrupt()) != nil
  }

  /// Im selben Chat geht es mit der Sitzung weiter, dann muss nur die neue Frage gelesen werden.
  /// Sonst entsteht eine neue, die vom alten Speicher behält, was am Anfang gleich ist.
  private func passendeSitzung(
    frage: String, chat: UUID, verlauf: [Nachricht], anweisung: String
  ) async throws -> ChatSession {
    guard let behaelter, let modell else { throw Antriebsfehler.nichtGeladen }
    if let sitzung, self.chat == chat, !veraltet,
      !Gedaechtnis.istVoll(belegt: belegt, frage: frage, kontext: modell.kontext)
    {
      return sitzung
    }

    let bisher = Gedaechtnis.behalten(
      verlauf, frage: frage, anweisung: anweisung, kontext: modell.kontext
    ).map { $0.rolle == .ich ? MLXLMCommon.Chat.Message.user($0.text) : .assistant($0.text) }
    let neue: ChatSession
    if let sitzung {
      neue = await sitzung.fork(history: bisher)
      neue.instructions = anweisung
    } else {
      neue = ChatSession(
        behaelter, instructions: anweisung, history: bisher,
        generateParameters: GenerateParameters(
          maxTokens: Gedaechtnis.laengsteAntwort, temperature: modell.temperatur,
          topP: modell.topP, topK: modell.topK),
        additionalContext: ["enable_thinking": false])
      // Passt der Speicher nicht, liest die Sitzung den Verlauf einfach neu.
      if let gemerkt { try? await neue.attachCache(gemerkt) }
    }
    gemerkt = nil
    sitzung = neue
    self.chat = chat
    belegt = 0
    veraltet = false
    return neue
  }
}
