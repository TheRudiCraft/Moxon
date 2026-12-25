// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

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
    private nonisolated let sofort = Schalter()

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
      guard let lauf = Self.rahmen(daten, groesse: modell.kontext) else {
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

    private static func rahmen(_ daten: OpaquePointer, groesse: Int) -> OpaquePointer? {
      var rahmen = llama_context_default_params()
      rahmen.n_ctx = UInt32(groesse)
      rahmen.n_batch = 512
      rahmen.n_ubatch = 512
      return llama_init_from_model(daten, rahmen)
    }

    private var platz: Int { lauf.map { Int(llama_n_ctx($0)) } ?? 0 }

    /// Verdoppelt den Gesprächsspeicher, solange genug RAM frei ist, und liest alles neu hinein.
    private func vergroessern() throws -> Bool {
      let frei = Geraet.ramFrei
      let neu = min(platz * 2, Denkwaechter.modellgrenze)
      guard let daten, neu > platz, frei == 0 || frei > 2 * Denkwaechter.ramReserve else { return false }
      let bisher = imSpeicher
      let alt = platz
      llama_free(lauf)
      lauf = Self.rahmen(daten, groesse: neu) ?? Self.rahmen(daten, groesse: alt)
      imSpeicher = []
      guard lauf != nil else { throw Llamafehler.rechnen }
      _ = try einlesen(bisher + [0], nur: bisher.count)
      Protokoll.gemeinsam.schreiben("llama: Gesprächsspeicher jetzt \(platz) Token")
      return platz > alt
    }

    nonisolated func jetztAntworten() { sofort.setzen(true) }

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
      sofort.setzen(false)
      if Task.isCancelled { return Antwortergebnis(ende: .gestoppt, messung: nil) }
      guard let modell, lauf != nil else { throw Antriebsfehler.nichtGeladen }

      let beginn = ContinuousClock.now
      var verlauf = Gedaechtnis.behalten(auftrag, kontext: modell.kontext)
      var frage = gespraech(auftrag, verlauf: verlauf)
      if frage.count > platz - 512, !verlauf.isEmpty {
        verlauf = []
        frage = gespraech(auftrag, verlauf: verlauf)
      }
      while frage.count > platz - 512, try vergroessern() {}
      guard frage.count <= platz - 64 else { throw Llamafehler.zuLang }

      var waechter = Denkwaechter()
      var gesamt = Ausbeute()
      var wiederverwendet = 0
      var gelesen = 0
      var gedanken = ""
      var denkt = false
      var vorsatz: [llama_token] = []
      var denkende: Denkende?
      var zusammengefasst = false
      var erste = true

      while true {
        let schon = try einlesen(frage + vorsatz)
        if erste { (wiederverwendet, gelesen, erste) = (schon, frage.count - schon, false) }
        if Task.isCancelled { return Antwortergebnis(ende: .gestoppt, messung: nil) }

        let runde = try schreiben(
          hoechstens: Gedaechtnis.laengsteAntwort, temperatur: modell.temperatur,
          gedanken: gedanken, denkt: denkt, waechter: &waechter, ereignis: ereignis)
        gesamt.dazu(runde)
        if !runde.gedanken.isEmpty { denkende = denkende ?? (runde.fertigGedacht ? .fertig : nil) }
        guard var eingriff = runde.eingriff else { break }

        // Ist es nur eng, hilft es vielleicht, den alten Chat zusammenzufassen.
        if case .antworten(let stand, .kontextVoll) = eingriff, !zusammengefasst, !verlauf.isEmpty {
          zusammengefasst = true
          verlauf = try zusammenfassen(verlauf)
          frage = gespraech(auftrag, verlauf: verlauf)
          eingriff = .zurueck(String(stand.dropLast(Denkwaechter.schlussVoll.count)))
        }
        switch eingriff {
        case .zurueck(let stand):
          (gedanken, denkt) = (stand, true)
          ereignis(.gedankenNeu(stand))
        case .antworten(let stand, let grund):
          (gedanken, denkt, denkende) = (stand, false, grund)
          if grund != .vonDir { ereignis(.gedankenNeu(stand)) }
        }
        sofort.setzen(false)
        vorsatz =
          zerlegen("<|channel>thought\n", besonders: true) + zerlegen(gedanken, besonders: false)
          + (denkt ? [] : zerlegen("\n<channel|>", besonders: true))
      }
      llama_synchronize(lauf)
      if Task.isCancelled { return Antwortergebnis(ende: .gestoppt, messung: nil) }

      var messung: Antwortmessung?
      if gesamt.token > 0 {
        messung = Antwortmessung(
          bisErstesWort: beginn.duration(to: gesamt.erstesWortUm ?? .now) / .seconds(1), schreibdauer: gesamt.dauer,
          token: gesamt.token, gelesen: gelesen, wiederverwendet: wiederverwendet, gedacht: gesamt.gedacht,
          denkende: denkende, ramSpitze: gesamt.ramSpitze)
      }
      return Antwortergebnis(ende: gesamt.ende, messung: messung, denkende: denkende)
    }

    private func zusammenfassen(_ verlauf: [Nachricht]) throws -> [Nachricht] {
      let chat = verlauf.map { ($0.rolle == .ich ? "Frage: " : "Antwort: ") + $0.fuerKI }.joined(separator: "\n")
      let kurz = try kurzfragen(
        "Fasse diesen Chat knapp zusammen. Behalte alle Fakten, Zahlen und Namen:\n\n\(chat)", hoechstens: 400)
      return [Nachricht(rolle: .ich, text: "Worum ging es bisher?"), Nachricht(rolle: .ki, text: kurz)]
    }

    /// Eine kleine Frage neben dem Gespräch. Danach muss der Speicher neu gefüllt werden.
    private func kurzfragen(_ frage: String, hoechstens token: Int) throws -> String {
      let auftrag = Auftrag(chat: UUID(), frage: Nachricht(rolle: .ich, text: frage), anweisung: "")
      let gelesen = gespraech(auftrag, verlauf: [])
      guard gelesen.count < platz - token else { return "" }
      _ = try einlesen(gelesen)
      let antwort = Sammler()
      var waechter = Denkwaechter()
      _ = try schreiben(
        hoechstens: token, temperatur: 0, gedanken: "", denkt: false, waechter: &waechter
      ) {
        if case .text(let text) = $0 { antwort.text += text }
      }
      llama_synchronize(lauf)
      vergessen()
      return antwort.text
    }

    func nebenbei(_ frage: String, hoechstens token: Int) async throws -> String {
      rechnet.enter()
      defer {
        halt.fertig()
        rechnet.leave()
      }
      halt.beginnen()
      sofort.setzen(false)
      guard lauf != nil else { throw Antriebsfehler.nichtGeladen }
      let antwort = try kurzfragen(frage, hoechstens: token)
      try Task.checkCancellation()
      return antwort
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
    private func einlesen(_ frage: [llama_token], nur: Int? = nil) throws -> Int {
      let bis = nur ?? frage.count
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
      while stelle < bis {
        if Task.isCancelled { break }
        let ende = min(stelle + 512, bis)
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
      var gedanken = ""
      var gedacht = 0
      var fertigGedacht = false
      var eingriff: Denkwaechter.Eingriff?

      mutating func dazu(_ runde: Ausbeute) {
        ende = runde.ende
        token += runde.token
        gedacht += runde.gedacht
        dauer += runde.dauer
        erstesWortUm = erstesWortUm ?? runde.erstesWortUm
        ramSpitze = max(ramSpitze, runde.ramSpitze)
      }
    }

    private func schreiben(
      hoechstens: Int, temperatur: Float, gedanken: String, denkt: Bool, waechter: inout Denkwaechter,
      ereignis: (Ereignis) -> Void
    ) throws -> Ausbeute {
      guard let modell, let wahl = llama_sampler_chain_init(llama_sampler_chain_default_params()) else {
        throw Antriebsfehler.nichtGeladen
      }
      defer { llama_sampler_free(wahl) }
      if temperatur > 0 {
        // Nach einer Schleife mit etwas anderen Einstellungen.
        if waechter.anders { llama_sampler_chain_add(wahl, llama_sampler_init_penalties(llama_vocab_n_tokens(woerter), 256, 1.1, 0, 0)) }
        llama_sampler_chain_add(wahl, llama_sampler_init_top_k(Int32(modell.topK)))
        llama_sampler_chain_add(wahl, llama_sampler_init_top_p(modell.topP, 1))
        llama_sampler_chain_add(wahl, llama_sampler_init_temp(waechter.anders ? temperatur * 1.2 : temperatur))
        llama_sampler_chain_add(wahl, llama_sampler_init_dist(UInt32.random(in: 0..<UInt32.max)))
      } else {
        llama_sampler_chain_add(wahl, llama_sampler_init_greedy())
      }

      let (kanalAuf, kanalZu, rundeZu) = (zeichen("<|channel>"), zeichen("<channel|>"), zeichen("<turn|>"))
      let beginn = ContinuousClock.now
      var ausbeute = Ausbeute()
      ausbeute.gedanken = gedanken
      var bytes: [UInt8] = []
      var denkt = denkt
      /// Vor den Gedanken steht noch eine Zeile mit dem Namen des Kanals.
      var kanalname = false
      var geprueft = gedanken.utf8.count

      while true {
        if Task.isCancelled || halt.angehalten {
          ausbeute.ende = .gestoppt
          break
        }
        // Die Grenze gilt nur für die Antwort, nie für das Nachdenken.
        if !denkt, ausbeute.token - ausbeute.gedacht >= hoechstens {
          ausbeute.ende = .abgeschnitten
          break
        }
        var knapp = false
        if imSpeicher.count > platz - 768 {
          let ging = try vergroessern()
          knapp = !ging
          if imSpeicher.count >= platz - 8 {
            ausbeute.ende = .abgeschnitten
            break
          }
        }
        if denkt {
          let jetzt = sofort.an
          if jetzt || knapp || ausbeute.gedanken.utf8.count - geprueft >= 160 {
            geprueft = ausbeute.gedanken.utf8.count
            if let eingriff = waechter.pruefen(ausbeute.gedanken, jetzt: jetzt, knapp: knapp) {
              ausbeute.eingriff = eingriff
              break
            }
          }
        }
        let naechstes = llama_sampler_sample(wahl, lauf, -1)
        if llama_vocab_is_eog(woerter, naechstes) || naechstes == rundeZu { break }
        ausbeute.token += 1
        if denkt { ausbeute.gedacht += 1 }

        if naechstes == kanalAuf {
          (denkt, kanalname, bytes) = (true, true, [])
        } else if naechstes == kanalZu {
          if denkt { ausbeute.fertigGedacht = true }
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
                ausbeute.gedanken += text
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

  private final class Schalter: @unchecked Sendable {
    private let sperre = NSLock()
    private var wert = false
    var an: Bool { sperre.withLock { wert } }
    func setzen(_ neu: Bool) { sperre.withLock { wert = neu } }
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
