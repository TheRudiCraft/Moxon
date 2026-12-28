// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

#if canImport(CDory) && !targetEnvironment(simulator)
  import CDory
  import Foundation

  /// Versuch auf der Testseite: Nemotron Dory 2.0 mit einem eigenen llama.cpp (MIT), gebaut aus dem
  /// noch offenen Pull Request 32766, siehe Pakete/dory. Das llama.cpp der anderen Modelle bleibt,
  /// wie es ist. Ohne Werkzeuge und Bilder.
  ///
  /// Dory hat einen Speicher, der sich nicht zurückspulen lässt, deshalb liest der Antrieb vor jeder
  /// Antwort das ganze Gespräch neu.
  final class DoryAntrieb: Antrieb, @unchecked Sendable {
    let rechnet = DispatchGroup()
    /// Die Engine darf nur von einem Faden aus benutzt werden.
    private let schlange = DispatchQueue(label: "dory", qos: .userInitiated)
    private let wunsch = Wunsch()

    // Nur auf `schlange`.
    private var zeiger: OpaquePointer?
    private var modell: Modell?
    private var beschreibung = ""

    struct Fehler: LocalizedError {
      let text: String
      var errorDescription: String? { text }
    }

    // MARK: Laden

    func laden(_ modell: Modell, ordner: URL) async throws {
      try await aufSchlange { [self] in
        schliessen()
        let datei = ordner.appendingPathComponent(modell.dateien[0].name).path
        let durchlaeufe = modell.durchlaeufe ?? 2
        let kerne = modell.rechnetMitKernen(von: ProcessInfo.processInfo.processorCount) ?? 4
        let grafik = modell.rechnetAuf != .cpu
        var grund = [CChar](repeating: 0, count: 400)
        let beginn = ContinuousClock.now
        guard
          let neu = dory_oeffnen(
            datei, Int32(modell.kontext), Int32(durchlaeufe), Int32(kerne), grafik, &grund, Int32(grund.count))
        else {
          let text = String(decoding: grund.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
          throw Fehler(text: "Dory lädt nicht. \(text)")
        }
        (zeiger, self.modell) = (neu, modell)
        beschreibung = "Dory, \(durchlaeufe) Durchläufe, \(grafik ? "Grafikeinheit" : "Prozessor")"
        let dauer = Int(beginn.duration(to: .now) / .seconds(1))
        Protokoll.gemeinsam.schreiben("\(beschreibung), geladen in \(dauer) s")
      }
    }

    func entladen() async {
      try? await aufSchlange { [self] in schliessen() }
    }

    private func schliessen() {
      if let zeiger { dory_schliessen(zeiger) }
      zeiger = nil
      modell = nil
    }

    // MARK: Antworten

    func antworten(
      _ auftrag: Auftrag,
      ausfuehren: @escaping @Sendable (Werkzeugaufruf) async -> String,
      ereignis: @escaping @Sendable (Ereignis) -> Void
    ) async throws -> Antwortergebnis {
      wunsch.beginnen()
      return try await withTaskCancellationHandler {
        try await aufSchlange { [self] in try runde(auftrag, ereignis) }
      } onCancel: {
        wunsch.abbrechen()
      }
    }

    private func runde(_ auftrag: Auftrag, _ ereignis: @Sendable (Ereignis) -> Void) throws -> Antwortergebnis {
      if wunsch.halt { return Antwortergebnis(ende: .gestoppt, messung: nil) }
      guard let zeiger, let modell, let art = modell.chatml else { throw Antriebsfehler.nichtGeladen }

      func zerlegen(_ text: String, spezial: Bool) -> [Int32] {
        let laenge = Int32(text.utf8.count)
        var token = [Int32](repeating: 0, count: text.utf8.count + 8)
        let anzahl = dory_zerlegen(zeiger, text, laenge, spezial, &token, Int32(token.count))
        return anzahl > 0 ? Array(token.prefix(Int(anzahl))) : []
      }
      let anfang = dory_anfang(zeiger)
      var gelesen: [Int32] = anfang >= 0 ? [anfang] : []
      for teil in Chatml.gespraech(auftrag, verlauf: auftrag.verlauf, art: art, anfang: "").teile {
        switch teil {
        case .steuer(let text): gelesen += zerlegen(text, spezial: true)
        case .text(let text): gelesen += zerlegen(text, spezial: false)
        case .bild: break
        }
      }
      guard gelesen.count < modell.kontext - 256 else { throw Fehler(text: "Der Chat ist zu lang, fang einen neuen an.") }
      let endeZeichen = zerlegen(art.zu.trimmingCharacters(in: .whitespacesAndNewlines), spezial: true)

      dory_leeren(zeiger)
      dory_auswahl(zeiger, modell.temperatur, modell.topP, Int32(modell.topK), UInt32.random(in: 0...UInt32.max))
      let beginn = ContinuousClock.now
      var ramSpitze: Int64 = 0
      func lesen(_ token: [Int32]) throws {
        let status = token.withUnsafeBufferPointer { dory_lesen(zeiger, $0.baseAddress, Int32($0.count)) }
        guard status == 0 else { throw Fehler(text: "Dory kann nicht rechnen (\(status)).") }
      }
      try lesen(gelesen)

      var filter = Gedankenfilter()
      var denkt = auftrag.denken
      var erstesWort: ContinuousClock.Instant?
      var schreibbeginn: ContinuousClock.Instant?
      func melden(_ text: String) {
        for stueck in filter.dazu(text) {
          if case .text = stueck {
            if erstesWort == nil { erstesWort = .now }
            wunsch.textDa()
          }
          ereignis(stueck)
        }
      }
      // Die Frage endet schon mit <think>, der Filter soll das wissen.
      if denkt { melden("<think>") }
      var bytes: [UInt8] = []
      var stueck = [CChar](repeating: 0, count: 256)
      var geschrieben = 0
      var speicher = gelesen.count
      var ende = Antwortende.fertig
      while true {
        if wunsch.halt {
          ende = .gestoppt
          break
        }
        if geschrieben >= auftrag.hoechstens || speicher >= modell.kontext - 8 {
          ende = .abgeschnitten
          break
        }
        if denkt, wunsch.sofortNehmen() {
          let schluss = zerlegen("\n</think>\n\n", spezial: true)
          try lesen(schluss)
          speicher += schluss.count
          melden("</think>")
          denkt = false
        }
        let token = dory_ziehen(zeiger)
        if dory_ist_ende(zeiger, token) || endeZeichen == [token] { break }
        geschrieben += 1
        if schreibbeginn == nil { schreibbeginn = .now }
        let laenge = dory_stueck(zeiger, token, &stueck, Int32(stueck.count))
        bytes += stueck.prefix(Int(laenge)).map { UInt8(bitPattern: $0) }
        // Ein Zeichen wie ü kann über zwei Token verteilt sein.
        if let text = String(bytes: bytes, encoding: .utf8) ?? (bytes.count > 8 ? String(decoding: bytes, as: UTF8.self) : nil) {
          if denkt, text.contains("</think>") { denkt = false }
          melden(text)
          bytes = []
        }
        ramSpitze = max(ramSpitze, Geraet.ram().jetzt)
        try lesen([token])
        speicher += 1
      }
      for letztes in filter.schluss() { ereignis(letztes) }
      guard geschrieben > 0 else { return Antwortergebnis(ende: ende, messung: nil) }
      let jetzt = ContinuousClock.now
      var messung = Antwortmessung(
        bisErstesWort: beginn.duration(to: erstesWort ?? jetzt) / .seconds(1),
        schreibdauer: (schreibbeginn ?? jetzt).duration(to: jetzt) / .seconds(1), token: geschrieben,
        gelesen: gelesen.count, wiederverwendet: 0, ramSpitze: ramSpitze)
      messung.geraet = beschreibung
      return Antwortergebnis(ende: ende, messung: messung)
    }

    /// Den Titel braucht nur der normale Chat, dort gibt es diesen Antrieb nicht.
    func nebenbei(_ frage: String, hoechstens token: Int) async throws -> String { "" }

    func stoppen() async -> Bool { wunsch.anhalten() }

    func jetztAntworten() { wunsch.sofortAntworten() }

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
  }

  /// Anhalten, Abbrechen und "Jetzt antworten", von außen gesetzt, während die Engine rechnet.
  private final class Wunsch: @unchecked Sendable {
    private let sperre = NSLock()
    private var angehalten = false
    private var abgebrochen = false
    private var sofort = false
    private var text = false

    func beginnen() { sperre.withLock { (angehalten, abgebrochen, sofort, text) = (false, false, false, false) } }
    func textDa() { sperre.withLock { text = true } }
    /// `false`, wenn noch kein Text da ist.
    func anhalten() -> Bool {
      sperre.withLock {
        angehalten = true
        return text
      }
    }
    func abbrechen() { sperre.withLock { abgebrochen = true } }
    func sofortAntworten() { sperre.withLock { sofort = true } }
    func sofortNehmen() -> Bool {
      sperre.withLock {
        defer { sofort = false }
        return sofort
      }
    }
    var halt: Bool { sperre.withLock { angehalten || abgebrochen } }
  }
#endif
