// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

#if canImport(CTensorFold) && !targetEnvironment(simulator)
  import CTensorFold
  import Foundation

  /// Versuch auf der Testseite: die Engine TensorFold (Apache License 2.0). Sie lässt bei großen
  /// MoE-Modellen die Experten in den Dateien und holt nur die gerade gebrauchten in den RAM.
  ///
  /// Die Engine führt das Gespräch selbst: Sie bekommt je Runde nur die neue Frage. Werkzeuge und
  /// Bilder sind nicht angeschlossen. Eingestellt wird sie über Umgebungsvariablen, die sie beim
  /// Öffnen liest.
  final class TensorFoldAntrieb: Antrieb, @unchecked Sendable {
    let rechnet = DispatchGroup()
    /// Die Sitzung der Engine darf nur von einem Faden aus benutzt werden.
    private let schlange = DispatchQueue(label: "tensorfold", qos: .userInitiated)
    private let halt = Haltewunsch()

    // Alles Folgende nur auf `schlange`.
    private var sitzung: OpaquePointer?
    private var modell: Modell?
    private var ordner = URL(fileURLWithPath: "/")
    private var beschreibung = ""
    /// Welches Gespräch die Engine gerade im Speicher hat, und wie viele Nachrichten.
    private var gespraech: UUID?
    private var nachrichten = 0
    /// Mit dieser Anweisung wurde die Engine geöffnet, sie liest sie nur dabei.
    private var anweisung = ""
    /// Länge des Gesprächs nach der letzten Runde, in Token.
    private var laenge = 0

    /// So viele Token fasst ein Gespräch, mehr hat das Projekt auf 8-GB-iPhones nicht geprüft.
    private static let platz = 4096

    struct Fehler: LocalizedError {
      let text: String
      var errorDescription: String? { text }
    }

    // MARK: Laden

    /// Geöffnet wird die Engine erst bei der ersten Frage: Vorher ist die Anweisung nicht bekannt.
    func laden(_ modell: Modell, ordner: URL) async throws {
      try await aufSchlange { [self] in
        schliessen()
        guard modell.tensorfold != nil,
          FileManager.default.fileExists(atPath: ordner.appendingPathComponent("config.json").path)
        else { throw Antriebsfehler.nichtGeladen }
        (self.modell, self.ordner) = (modell, ordner)
      }
    }

    private func oeffnen(_ modell: Modell, anweisung: String) throws -> OpaquePointer {
      zumachen()
      guard let familie = modell.tensorfold else { throw Antriebsfehler.nichtGeladen }
      let frei = Int(Geraet.ramFrei / 1_048_576)
      let zweiBit = einstellen(familie, modell: modell, ordner: ordner, frei: frei)
      setenv("TF_QWEN4_SYSTEM", anweisung, 1)
      var werte = TFQwen4Stats()
      let beginn = ContinuousClock.now
      let neu = ordner.path.withCString { tf_qwen4_open($0, Self.platz, &werte) }
      // Die 2-Bit-Datei schreibt die Engine bei jedem Öffnen mit diesem Schalter neu.
      unsetenv("TF_QWEN4_EXPERT_Q2_WRITE")
      guard let neu else { throw Fehler(text: "TensorFold lädt nicht: \(Self.grund(werte))") }
      (sitzung, self.anweisung) = (neu, anweisung)
      beschreibung += familie == .qwen ? (zweiBit ? ", Experten 2 Bit" : ", Experten 4 Bit") : ""
      let dauer = Int(beginn.duration(to: .now) / .seconds(1))
      Protokoll.gemeinsam.schreiben("\(beschreibung), geöffnet in \(dauer) s, \(frei) MB waren frei")
      return neu
    }

    /// Setzt die Schalter der Engine. Die Werte sind die, die das Projekt auf iPhones gemessen hat.
    /// Gibt zurück, ob die Experten in 2 Bit gerechnet werden.
    private func einstellen(_ familie: Modell.TensorFold, modell: Modell, ordner: URL, frei: Int) -> Bool {
      func setzen(_ name: String, _ wert: String?) {
        if let wert { setenv(name, wert, 1) } else { unsetenv(name) }
      }
      if familie == .minicpm {
        let cache = min(modell.expertenCacheMB, max(64, (frei - 2100) / 64 * 64))
        setzen("TF_MINICPM5_DENSE_Q8", "1")
        setzen("TF_MINICPM5_CACHE_MB", String(cache))
        beschreibung = "TensorFold, Experten-Cache \(cache) MB"
        return false
      }
      // Die 2-Bit-Datei (7,5 GB) schreibt die Engine beim ersten Laden selbst.
      let datei = ordner.appendingPathComponent("experts_q2").path
      let vorhanden = FileManager.default.fileExists(atPath: datei)
      let zweiBit = modell.experten2Bit && (vorhanden || Geraet.speicherFrei > 10_000_000_000)
      if modell.experten2Bit, !zweiBit {
        Protokoll.gemeinsam.schreiben("Zu wenig Speicher für die 2-Bit-Datei, es bleibt bei 4 Bit")
      }
      let bedarf = zweiBit ? 1800 : 2900
      let cache = min(zweiBit ? 2560 : 1536, max(256, (frei - bedarf) / 64 * 64))
      for (name, wert) in [
        ("TF_QWEN4_ROUTED", "1"), ("TF_QWEN4_RESIDENT_Q8", "1"), ("TF_QWEN4_RESIDENT_Q8_FILE", "1"),
        ("TF_QWEN4_GPU_WARM", "1"), ("TF_QWEN4_GPU_WARM_GAP_US", "1000"), ("TF_QWEN4_EXPERT_SPLIT", "1"),
        ("TF_QWEN4_TG32", "3"), ("TF_QWEN4_MOE_SERIAL", "3"), ("TF_QWEN4_MOE_SERIAL_T", "1"),
        ("TF_QWEN4_EXPERT_FORECAST", "2"), ("TF_QWEN4_EXPERT_CACHE_MB", String(cache)),
      ] {
        setzen(name, wert)
      }
      setzen("TF_QWEN4_EXPERT_FORECAST_SRC", zweiBit ? "0" : "1")
      setzen("TF_QWEN4_RESIDENT_Q4", zweiBit ? "1" : nil)
      setzen("TF_QWEN4_EXPERT_Q2", zweiBit ? "1" : nil)
      setzen("TF_QWEN4_EXPERT_Q2_FILE", zweiBit ? "experts_q2" : nil)
      setzen("TF_QWEN4_EXPERT_Q2_WRITE", zweiBit && !vorhanden ? "1" : nil)
      setzen("TF_QWEN4_GEMV4_LANES", zweiBit ? "1" : nil)
      setzen("TF_QWEN4_Q2_WIDE", zweiBit ? "3" : nil)
      for (name, schnell, genau) in [
        ("TF_WO_ANE_GEMM", "1", "0"), ("TF_WO_MPS_GEMM", "0", "0"), ("TF_QWEN4_QSA_FLASH16", "1", "0"),
        ("TF_WO_MLX8_SG", "1", "0"), ("TF_WO_MLX8_SG64", "1", "0"), ("TF_WO_BF16_SG", "1", "0"),
        ("TF_QWEN4_PREFILL_MOE_SG", "1", "0"), ("TF_QWEN4_PREFILL_P1_WIDE", "1", "0"),
        ("TF_QWEN4_ROUTER_SG", "1", "0"), ("TF_QWEN4_PREFILL_MACRO", "4096", "512"),
        ("TF_QWEN4_PREFILL_PREFETCH", "1", "0"),
      ] {
        setzen(name, zweiBit ? schnell : genau)
      }
      beschreibung = "TensorFold, Experten-Cache \(cache) MB"
      return zweiBit
    }

    func entladen() async {
      try? await aufSchlange { [self] in schliessen() }
    }

    func verwerfen() async {
      try? await aufSchlange { [self] in gespraech = nil }
    }

    private func schliessen() {
      zumachen()
      modell = nil
    }

    private func zumachen() {
      if let sitzung { tf_qwen4_close(sitzung) }
      sitzung = nil
      gespraech = nil
      laenge = 0
    }

    // MARK: Antworten

    func antworten(
      _ auftrag: Auftrag,
      ausfuehren: @escaping @Sendable (Werkzeugaufruf) async -> String,
      ereignis: @escaping @Sendable (Ereignis) -> Void
    ) async throws -> Antwortergebnis {
      halt.beginnen()
      let sammler = Textempfaenger(halt: halt, ereignis: ereignis, hoechstens: auftrag.hoechstens)
      return try await withTaskCancellationHandler {
        try await aufSchlange { [self] in try runde(auftrag, sammler) }
      } onCancel: {
        halt.abbrechen()
      }
    }

    private func runde(_ auftrag: Auftrag, _ sammler: Textempfaenger) throws -> Antwortergebnis {
      if halt.abgebrochen { return Antwortergebnis(ende: .gestoppt, messung: nil) }
      guard let modell else { throw Antriebsfehler.nichtGeladen }
      // Andere Anweisung, etwa ein neuer Tag: dann neu öffnen.
      let sitzung: OpaquePointer
      if let offen = self.sitzung, anweisung == auftrag.anweisung {
        sitzung = offen
      } else {
        sitzung = try oeffnen(modell, anweisung: auftrag.anweisung)
      }
      var frage = auftrag.frage.fuerKI
      let weiter = gespraech == auftrag.chat && nachrichten == auftrag.verlauf.count
      if !weiter {
        guard tf_qwen4_reset(sitzung) == 0 else { throw Fehler(text: "TensorFold kann den Chat nicht leeren.") }
        laenge = 0
        // Die Engine nimmt keinen fertigen Verlauf an, etwa nach "Neu erzeugen" oder wenn das
        // Modell neu geladen wurde. Dann liest sie ihn als Teil der Frage.
        if !auftrag.verlauf.isEmpty {
          let bisher = auftrag.verlauf.map { ($0.rolle == .ich ? "Ich: " : "Du: ") + $0.fuerKI }
          frage = "Unser Gespräch bisher:\n" + bisher.joined(separator: "\n") + "\n\nMeine nächste Nachricht:\n" + frage
        }
      }
      (gespraech, nachrichten) = (auftrag.chat, auftrag.verlauf.count + 2)

      var werte = TFQwen4Stats()
      // Frage und Antwort müssen zusammen in den Speicher passen, sonst lehnt die Engine vorher ab.
      func senden(_ hoechstens: Int) -> Int32 {
        var text = frage
        return text.withUTF8 { zeichen in
          zeichen.withMemoryRebound(to: CChar.self) { zeichen in
            tf_qwen4_chat(
              sitzung, zeichen.baseAddress, zeichen.count, hoechstens, modell.temperatur, Textempfaenger.stueck,
              Unmanaged.passUnretained(sammler).toOpaque(), &werte)
          }
        }
      }
      let beginn = ContinuousClock.now
      var fehler = withExtendedLifetime(sammler) { senden(max(512, min(2048, Self.platz - laenge - 1024))) }
      if fehler != 0, Self.grund(werte) == "ContextFull" {
        fehler = withExtendedLifetime(sammler) { senden(256) }
      }
      for letztes in sammler.filter.schluss() { sammler.ereignis(letztes) }
      guard fehler == 0 else {
        gespraech = nil
        let grund = Self.grund(werte)
        throw Fehler(
          text: grund == "ContextFull" ? "Der Chat ist zu lang, fang einen neuen an." : "TensorFold: \(grund)")
      }
      laenge = Int(werte.context_tokens)

      let ende: Antwortende = halt.gewollt ? .gestoppt : .fertig
      // Eine angehaltene Antwort steht in der Engine vielleicht anders als im Chat.
      if halt.gewollt { gespraech = nil }
      guard werte.generated > 0 else { return Antwortergebnis(ende: ende, messung: nil) }
      let (token, gelesen) = (Int(werte.generated), Int(werte.prompt_tokens))
      var messung = Antwortmessung(
        bisErstesWort: beginn.duration(to: sammler.erstesWortUm ?? .now) / .seconds(1),
        schreibdauer: werte.decode_seconds, token: token, gelesen: gelesen,
        wiederverwendet: max(0, laenge - gelesen - token), ramSpitze: sammler.ramSpitze)
      messung.geraet = beschreibung
      return Antwortergebnis(ende: ende, messung: messung)
    }

    /// Den Titel braucht nur der normale Chat, dort gibt es diesen Antrieb nicht.
    func nebenbei(_ frage: String, hoechstens token: Int) async throws -> String { "" }

    func stoppen() async -> Bool { halt.anhalten() }

    func jetztAntworten() {}

    // MARK: Helfer

    private func aufSchlange<Wert: Sendable>(_ arbeit: @escaping @Sendable () throws -> Wert) async throws -> Wert {
      rechnet.enter()
      return try await withCheckedThrowingContinuation { weiter in
        schlange.async { [rechnet] in
          let ergebnis = Result { try arbeit() }
          rechnet.leave()
          weiter.resume(with: ergebnis)
        }
      }
    }

    private static func grund(_ werte: TFQwen4Stats) -> String {
      withUnsafeBytes(of: werte.error_name) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) }
    }
  }

  /// Anhalten und Abbrechen, von außen gesetzt, während die Engine rechnet.
  private final class Haltewunsch: @unchecked Sendable {
    private let sperre = NSLock()
    private var anhaltenGewollt = false
    private var abbruch = false
    private var text = false

    func beginnen() { sperre.withLock { (anhaltenGewollt, abbruch, text) = (false, false, false) } }
    func textDa() { sperre.withLock { text = true } }
    /// `false`, wenn noch kein Text da ist.
    func anhalten() -> Bool {
      sperre.withLock {
        anhaltenGewollt = true
        return text
      }
    }
    func abbrechen() { sperre.withLock { abbruch = true } }
    var abgebrochen: Bool { sperre.withLock { abbruch } }
    var gewollt: Bool { sperre.withLock { anhaltenGewollt || abbruch } }
  }

  /// Nimmt die Textstücke der Engine an.
  private final class Textempfaenger: @unchecked Sendable {
    var filter = Gedankenfilter()
    var erstesWortUm: ContinuousClock.Instant?
    var ramSpitze: Int64 = 0
    let ereignis: @Sendable (Ereignis) -> Void
    private let halt: Haltewunsch
    private var frei: Int

    init(halt: Haltewunsch, ereignis: @escaping @Sendable (Ereignis) -> Void, hoechstens: Int) {
      (self.halt, self.ereignis, frei) = (halt, ereignis, hoechstens)
    }

    /// Die Engine ruft das für jedes Textstück, ein Wert ungleich 0 beendet die Antwort.
    static let stueck: @convention(c) (UnsafeMutableRawPointer?, UnsafePointer<CChar>?, Int) -> Int32 = {
      zeiger, zeichen, anzahl in
      guard let zeiger, let zeichen else { return 1 }
      let sammler = Unmanaged<Textempfaenger>.fromOpaque(zeiger).takeUnretainedValue()
      let text = zeichen.withMemoryRebound(to: UInt8.self, capacity: anzahl) {
        String(decoding: UnsafeBufferPointer(start: $0, count: anzahl), as: UTF8.self)
      }
      for ereignis in sammler.filter.dazu(text) {
        if case .text = ereignis {
          if sammler.erstesWortUm == nil { sammler.erstesWortUm = .now }
          sammler.halt.textDa()
        }
        sammler.ereignis(ereignis)
      }
      sammler.ramSpitze = max(sammler.ramSpitze, Geraet.ram().jetzt)
      sammler.frei -= 1
      return sammler.halt.gewollt || sammler.frei <= 0 ? 1 : 0
    }
  }
#endif
