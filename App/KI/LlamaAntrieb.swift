#if canImport(llama)
  import Dispatch
  import Foundation
  import llama

  /// Rechnet mit llama.cpp auf der Grafikeinheit, zum Vergleich mit MLX.
  ///
  /// Kann nur Text und Nachdenken. Bilder und Werkzeuge fehlen noch. Der Aufbau des Gesprächs
  /// entspricht dem, was die Vorlage von Gemma 4 ergibt.
  actor LlamaAntrieb: Antrieb {
    nonisolated let rechnet = DispatchGroup()
    private nonisolated let halt = Haltesignal()

    private var daten: OpaquePointer?
    private var lauf: OpaquePointer?
    private var woerter: OpaquePointer?
    private var modell: Modell?
    /// Was gerade im Gesprächsspeicher steht, Token für Token.
    private var imSpeicher: [llama_token] = []

    private static let einmal: Void = {
      llama_log_set(
        { stufe, text, _ in
          guard stufe == GGML_LOG_LEVEL_ERROR, let text else { return }
          Protokoll.gemeinsam.schreiben("llama: \(String(cString: text))")
        }, nil)
      llama_backend_init()
    }()

    // MARK: Laden

    func laden(_ modell: Modell, ordner: URL) async throws {
      rechnet.enter()
      defer { rechnet.leave() }
      try Task.checkCancellation()
      await entladen()
      _ = Self.einmal

      var angaben = llama_model_default_params()
      angaben.n_gpu_layers = -1
      angaben.progress_callback = { _, _ in !Task.isCancelled }
      let pfad = ordner.appending(path: modell.dateien[0].name).path
      guard let daten = llama_model_load_from_file(pfad, angaben) else {
        try Task.checkCancellation()
        throw Llamafehler.laden
      }
      var rahmen = llama_context_default_params()
      rahmen.n_ctx = UInt32(modell.kontext)
      rahmen.n_batch = 512
      rahmen.n_ubatch = 512
      guard let lauf = llama_init_from_model(daten, rahmen) else {
        llama_model_free(daten)
        throw Llamafehler.laden
      }
      self.daten = daten
      self.lauf = lauf
      woerter = llama_model_get_vocab(daten)
      self.modell = modell
    }

    func entladen() async {
      if let lauf { llama_free(lauf) }
      if let daten { llama_model_free(daten) }
      lauf = nil
      daten = nil
      woerter = nil
      imSpeicher = []
    }

    // MARK: Antworten

    func antworten(
      _ auftrag: Auftrag,
      ausfuehren: @escaping @Sendable (Werkzeugaufruf) async -> String,
      ereignis: @escaping @Sendable (Ereignis) -> Void
    ) async throws -> Antwortergebnis {
      rechnet.enter()
      defer {
        halt.fertig()
        rechnet.leave()
      }
      halt.beginnen()
      if Task.isCancelled { return Antwortergebnis(ende: .gestoppt, messung: nil) }
      guard let modell, lauf != nil else { throw Antriebsfehler.nichtGeladen }

      let beginn = ContinuousClock.now
      var frage = gespraech(auftrag, verlauf: Gedaechtnis.behalten(auftrag, kontext: modell.kontext))
      if frage.count > modell.kontext - 512 { frage = gespraech(auftrag, verlauf: []) }
      guard frage.count <= modell.kontext - 64 else { throw Llamafehler.zuLang }

      let wiederverwendet = try einlesen(frage)
      if Task.isCancelled { return Antwortergebnis(ende: .gestoppt, messung: nil) }

      let ergebnis = try schreiben(
        hoechstens: min(Gedaechtnis.laengsteAntwort, modell.kontext - frage.count - 8),
        temperatur: modell.temperatur, ereignis: ereignis)
      llama_synchronize(lauf)
      if Task.isCancelled { return Antwortergebnis(ende: .gestoppt, messung: nil) }

      var messung: Antwortmessung?
      if ergebnis.token > 0 {
        let erstesWort = beginn.duration(to: ergebnis.erstesWortUm ?? .now) / .seconds(1)
        messung = Antwortmessung(
          bisErstesWort: erstesWort, schreibdauer: ergebnis.dauer, token: ergebnis.token,
          gelesen: frage.count - wiederverwendet, wiederverwendet: wiederverwendet, ramSpitze: ergebnis.ramSpitze)
      }
      return Antwortergebnis(ende: ergebnis.ende, messung: messung)
    }

    func nebenbei(_ frage: String, hoechstens token: Int) async throws -> String {
      rechnet.enter()
      defer {
        halt.fertig()
        rechnet.leave()
      }
      halt.beginnen()
      guard lauf != nil else { throw Antriebsfehler.nichtGeladen }
      var auftrag = Auftrag(chat: UUID(), frage: Nachricht(rolle: .ich, text: frage), anweisung: "")
      auftrag.denken = false
      _ = try einlesen(gespraech(auftrag, verlauf: []))
      let antwort = Sammler()
      _ = try schreiben(hoechstens: token, temperatur: 0) {
        if case .text(let text) = $0 { antwort.text += text }
      }
      llama_synchronize(lauf)
      // Danach liest die KI den Chat neu, sonst bliebe die Zwischenfrage darin stehen.
      vergessen()
      try Task.checkCancellation()
      return antwort.text
    }

    nonisolated func stoppen() async -> Bool { halt.anhalten() }

    // MARK: Gespräch

    private func gespraech(_ auftrag: Auftrag, verlauf: [Nachricht]) -> [llama_token] {
      var ergebnis = zerlegen("<bos>", besonders: true)
      func runde(_ wer: String, _ text: String, denken: Bool = false) {
        ergebnis += zerlegen("<|turn>\(wer)\n" + (denken ? "<|think|>\n" : ""), besonders: true)
        // Text von Menschen und KI wird nie als Steuerzeichen gelesen.
        ergebnis += zerlegen(text.trimmingCharacters(in: .whitespacesAndNewlines), besonders: false)
        ergebnis += zerlegen("<turn|>\n", besonders: true)
      }
      if !auftrag.anweisung.isEmpty || auftrag.denken {
        runde("system", auftrag.anweisung, denken: auftrag.denken)
      }
      for nachricht in verlauf + [auftrag.frage] {
        runde(nachricht.rolle == .ich ? "user" : "model", nachricht.fuerKI)
      }
      ergebnis += zerlegen("<|turn>model\n", besonders: true)
      return ergebnis
    }

    private func zerlegen(_ text: String, besonders: Bool) -> [llama_token] {
      let laenge = Int32(text.utf8.count)
      var token = [llama_token](repeating: 0, count: Int(laenge) + 16)
      let anzahl = llama_tokenize(woerter, text, laenge, &token, Int32(token.count), false, besonders)
      return anzahl > 0 ? Array(token.prefix(Int(anzahl))) : []
    }

    /// Das eine Token für ein Steuerzeichen.
    private func zeichen(_ text: String) -> llama_token? {
      let token = zerlegen(text, besonders: true)
      return token.count == 1 ? token[0] : nil
    }

    private func vergessen() {
      llama_memory_clear(llama_get_memory(lauf), true)
      imSpeicher = []
    }

    /// Liest, was noch nicht im Speicher steht. Gibt zurück, wie viele Token schon da waren.
    private func einlesen(_ frage: [llama_token]) throws -> Int {
      var gleich = 0
      // Mindestens ein Token muss neu gelesen werden, sonst gibt es nichts zum Weiterschreiben.
      while gleich < min(imSpeicher.count, frage.count - 1), imSpeicher[gleich] == frage[gleich] { gleich += 1 }
      if gleich == 0 || !llama_memory_seq_rm(llama_get_memory(lauf), 0, llama_pos(gleich), -1) {
        vergessen()
        gleich = 0
      } else {
        imSpeicher = Array(imSpeicher.prefix(gleich))
      }
      var stelle = gleich
      while stelle < frage.count {
        if Task.isCancelled { break }
        let ende = min(stelle + 512, frage.count)
        try rechnen(Array(frage[stelle..<ende]))
        stelle = ende
      }
      return gleich
    }

    private func rechnen(_ token: [llama_token]) throws {
      var token = token
      let status = token.withUnsafeMutableBufferPointer {
        llama_decode(lauf, llama_batch_get_one($0.baseAddress, Int32($0.count)))
      }
      guard status == 0 else {
        vergessen()
        Protokoll.gemeinsam.schreiben("llama: Rechnen fehlgeschlagen, Status \(status)")
        throw Llamafehler.rechnen
      }
      imSpeicher += token
    }

    private struct Ausbeute {
      var ende = Antwortende.fertig
      var token = 0
      var dauer = 0.0
      var erstesWortUm: ContinuousClock.Instant?
      var ramSpitze: Int64 = 0
    }

    private func schreiben(
      hoechstens: Int, temperatur: Float, ereignis: (Ereignis) -> Void
    ) throws -> Ausbeute {
      guard let modell, let wahl = llama_sampler_chain_init(llama_sampler_chain_default_params()) else {
        throw Antriebsfehler.nichtGeladen
      }
      defer { llama_sampler_free(wahl) }
      if temperatur > 0 {
        llama_sampler_chain_add(wahl, llama_sampler_init_top_k(Int32(modell.topK)))
        llama_sampler_chain_add(wahl, llama_sampler_init_top_p(modell.topP, 1))
        llama_sampler_chain_add(wahl, llama_sampler_init_temp(temperatur))
        llama_sampler_chain_add(wahl, llama_sampler_init_dist(UInt32.random(in: 0..<UInt32.max)))
      } else {
        llama_sampler_chain_add(wahl, llama_sampler_init_greedy())
      }

      let (kanalAuf, kanalZu, rundeZu) = (zeichen("<|channel>"), zeichen("<channel|>"), zeichen("<turn|>"))
      let beginn = ContinuousClock.now
      var ausbeute = Ausbeute()
      var bytes: [UInt8] = []
      var denkt = false
      /// Vor den Gedanken steht noch eine Zeile mit dem Namen des Kanals.
      var kanalname = false
      var gedacht = 0

      while true {
        if Task.isCancelled || halt.angehalten {
          ausbeute.ende = .gestoppt
          break
        }
        if ausbeute.token >= hoechstens {
          ausbeute.ende = .abgeschnitten
          break
        }
        var naechstes = llama_sampler_sample(wahl, lauf, -1)
        if llama_vocab_is_eog(woerter, naechstes) || naechstes == rundeZu { break }
        ausbeute.token += 1
        if denkt {
          gedacht += 1
          // Findet die KI beim Nachdenken kein Ende, muss sie irgendwann antworten.
          if gedacht > Gedaechtnis.laengsteGedanken, let kanalZu { naechstes = kanalZu }
        }

        if naechstes == kanalAuf {
          (denkt, kanalname, bytes) = (true, true, [])
        } else if naechstes == kanalZu {
          (denkt, kanalname, bytes) = (false, false, [])
        } else {
          bytes += stueck(naechstes)
          if kanalname, let umbruch = bytes.firstIndex(of: 10) {
            bytes.removeSubrange(...umbruch)
            kanalname = false
          }
          if !kanalname {
            let text = Self.ganzeZeichen(&bytes)
            if !text.isEmpty {
              halt.textDa()
              if denkt {
                ereignis(.gedanke(text))
              } else {
                if ausbeute.erstesWortUm == nil { ausbeute.erstesWortUm = .now }
                ereignis(.text(text))
              }
            }
          }
        }
        if ausbeute.token % 16 == 1 { ausbeute.ramSpitze = max(ausbeute.ramSpitze, Geraet.ram().jetzt) }
        try rechnen([naechstes])
      }
      ausbeute.dauer = beginn.duration(to: .now) / .seconds(1)
      ausbeute.ramSpitze = max(ausbeute.ramSpitze, Geraet.ram().jetzt)
      return ausbeute
    }

    private func stueck(_ token: llama_token) -> [UInt8] {
      var puffer = [CChar](repeating: 0, count: 256)
      let laenge = llama_token_to_piece(woerter, token, &puffer, Int32(puffer.count), 0, false)
      return laenge > 0 ? puffer.prefix(Int(laenge)).map { UInt8(bitPattern: $0) } : []
    }

    /// Gibt nur vollständige Zeichen heraus. Ein halbes Emoji wartet auf den Rest.
    private static func ganzeZeichen(_ bytes: inout [UInt8]) -> String {
      var schnitt = bytes.count
      for zurueck in stride(from: 1, through: min(3, bytes.count), by: 1) {
        let byte = bytes[bytes.count - zurueck]
        if byte & 0xC0 == 0x80 { continue }
        let laenge = byte >= 0xF0 ? 4 : byte >= 0xE0 ? 3 : byte >= 0xC0 ? 2 : 1
        if laenge > zurueck { schnitt = bytes.count - zurueck }
        break
      }
      let text = String(decoding: bytes.prefix(schnitt), as: UTF8.self)
      bytes.removeFirst(schnitt)
      return text
    }
  }

  private enum Llamafehler: LocalizedError {
    case laden, rechnen, zuLang

    var errorDescription: String? {
      switch self {
      case .laden: "Die KI konnte nicht starten."
      case .rechnen: "Da ist beim Rechnen etwas schiefgegangen."
      case .zuLang: "Das ist zu lang für einmal."
      }
    }
  }

  private final class Sammler {
    var text = ""
  }

  /// Der Stopp-Knopf muss durchkommen, während gerechnet wird.
  private final class Haltesignal: @unchecked Sendable {
    private let sperre = NSLock()
    private var schreibt = false
    private var halt = false

    var angehalten: Bool { sperre.withLock { halt } }
    func beginnen() { sperre.withLock { (schreibt, halt) = (false, false) } }
    func textDa() { sperre.withLock { schreibt = true } }
    func fertig() { sperre.withLock { schreibt = false } }
    func anhalten() -> Bool {
      sperre.withLock {
        if schreibt { halt = true }
        return schreibt
      }
    }
  }
#endif
