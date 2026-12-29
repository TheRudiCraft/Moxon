// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

#if canImport(llama)
  import Foundation
  import llama

  /// MTP, im Testchat für ganze Antworten, in den normalen Chats beim Denken: Googles kleines Hilfsmodell zu Gemma 4 rät die nächsten Wörter,
  /// Gemma prüft sie alle in einem einzigen Rechengang und behält, was passt.
  ///
  /// Geraten und geprüft wird so (Leviathan u. a., spekulatives Ziehen), dass am Ende jedes Wort
  /// genauso wahrscheinlich ist wie ohne Hilfsmodell. Nur das Tempo ändert sich.
  ///
  /// Das Hilfsmodell liest den Gesprächsspeicher von Gemma mit und hat keinen eigenen.
  final class Entwurf {
    /// So viele Wörter höchstens auf einmal. Für die Prüfung auf Linux änderbar.
    nonisolated(unsafe) static var hoechstens = 6
    /// Ist sich das Hilfsmodell beim wahrscheinlichsten Wort weniger sicher, rät es nicht.
    nonisolated(unsafe) static var grenze: Float = 0.3

    private let daten: OpaquePointer
    private let breite: Int
    private let woerter: Int
    private var lauf: OpaquePointer?
    private var ziel: OpaquePointer?
    private var hilfsBatch: OpaquePointer?
    private var zielBatch: OpaquePointer?
    /// Die Auswahlschritte der Stufe ohne den Zufall. Damit sehen beide Seiten dieselbe Verteilung.
    private var kette: UnsafeMutablePointer<llama_sampler>?
    private var gierig = false
    /// Gemmas Zwischenergebnis an der Stelle, aus der das zuletzt gewählte Wort kam.
    private var spur: [Float] = []
    /// Wie viele Wörter gerade auf einmal geraten werden. Passt sich an.
    private var weite = 2
    private var puffer: [llama_token_data] = []

    private(set) var geraten = 0
    private(set) var getroffen = 0
    /// Für die Prüfung: in wie vielen Runden geraten wurde und wie oft schon das erste Wort galt.
    nonisolated(unsafe) static var runden = 0
    nonisolated(unsafe) static var ersteRichtig = 0

    private struct Anteil {
      let wort: llama_token
      var p: Float
    }

    init?(pfad: String, angaben: llama_model_params) {
      guard let daten = llama_model_load_from_file(pfad, angaben) else { return nil }
      self.daten = daten
      breite = Int(llama_model_n_embd_nextn(daten))
      woerter = Int(llama_vocab_n_tokens(llama_model_get_vocab(daten)))
    }

    deinit {
      abhaengen()
      llama_model_free(daten)
    }

    /// Legt den Rechenkontext des Hilfsmodells zu Gemmas Kontext `ziel` an.
    func anbinden(_ ziel: OpaquePointer, rahmen: llama_context_params) -> Bool {
      abhaengen()
      guard breite > 0, breite == Int(llama_model_n_embd_nextn(llama_get_model(ziel))) else { return false }
      var rahmen = rahmen
      rahmen.ctx_type = LLAMA_CONTEXT_TYPE_MTP
      rahmen.ctx_other = ziel
      rahmen.n_ctx = llama_n_ctx(ziel)
      guard let lauf = llama_init_from_model(daten, rahmen) else { return false }
      llama_set_embeddings_nextn(ziel, true, true)
      llama_set_embeddings_nextn(lauf, true, true)
      self.lauf = lauf
      self.ziel = ziel
      hilfsBatch = llama_batch_ext_init(lauf)
      zielBatch = llama_batch_ext_init(ziel)
      return true
    }

    /// Vor jedem Abbauen von Gemmas Kontext nötig.
    func abhaengen() {
      if let hilfsBatch { llama_batch_ext_free(hilfsBatch) }
      if let zielBatch { llama_batch_ext_free(zielBatch) }
      if let lauf { llama_free(lauf) }
      (hilfsBatch, zielBatch, lauf, ziel) = (nil, nil, nil, nil)
      if let kette { llama_sampler_free(kette) }
      kette = nil
    }

    /// Am Anfang einer Antwort, direkt nach Gemmas letztem Rechengang.
    func beginnen(topK: Int, topP: Float, temperatur: Float) -> Bool {
      guard let ziel else { return false }
      if let kette { llama_sampler_free(kette) }
      kette = nil
      gierig = temperatur <= 0
      if !gierig, let neu = llama_sampler_chain_init(llama_sampler_chain_default_params()) {
        llama_sampler_chain_add(neu, llama_sampler_init_top_k(Int32(topK)))
        llama_sampler_chain_add(neu, llama_sampler_init_top_p(topP, 1))
        llama_sampler_chain_add(neu, llama_sampler_init_temp(temperatur))
        kette = neu
      }
      weite = 2
      return (gierig || kette != nil) && spurMerken(ziel, -1)
    }

    /// `erstes` ist schon gewählt, aber noch nicht gerechnet, und kommt an die Stelle `stelle`.
    /// Gibt die nächsten Wörter zurück: erst die richtig geratenen, die schon gerechnet sind, und
    /// als letztes eines, das noch gerechnet werden muss. `erstes` steht danach im Speicher.
    /// `nil`: Es ging nicht, dann steht der Speicher wie vorher.
    func runde(erstes: llama_token, stelle: Int) -> [llama_token]? {
      guard let ziel, let zielBatch, spur.count == breite else { return nil }
      let platz = Int(llama_n_ctx(ziel)) - stelle - 4
      guard platz > 0 else { return nil }

      // Raten.
      let anzahl = min(weite, Self.hoechstens, platz)
      var entwurf: [llama_token] = []
      var vermutet: [[Anteil]] = []
      var eingabe = erstes
      var h = spur
      while entwurf.count < anzahl {
        guard let q = raten(eingabe, stelle: stelle, h: &h), let beste = q.map(\.p).max(), beste >= Self.grenze
        else { break }
        eingabe = ziehen(q)
        entwurf.append(eingabe)
        vermutet.append(q)
      }

      // Alle auf einmal von Gemma prüfen lassen.
      llama_batch_ext_clear(zielBatch)
      for (nummer, wort) in ([erstes] + entwurf).enumerated() {
        let i = llama_batch_ext_add_token(zielBatch, 0, wort)
        var pos = llama_pos(stelle + nummer)
        guard i >= 0, llama_batch_ext_set_pos(zielBatch, i, &pos),
          llama_batch_ext_set_output_logits(zielBatch, i, true)
        else { return nil }
      }
      guard llama_process(ziel, LLAMA_PROCESS_TYPE_DECODE, zielBatch) == 0 else {
        _ = llama_memory_seq_rm(llama_get_memory(ziel), 0, llama_pos(stelle), -1)
        return nil
      }

      var ergebnis: [llama_token] = []
      var daneben = false
      for (nummer, wort) in entwurf.enumerated() {
        let p = verteilung(llama_get_logits_ith(ziel, Int32(nummer)))
        let echt = p.first { $0.wort == wort }?.p ?? 0
        let q = vermutet[nummer].first { $0.wort == wort }?.p ?? 1
        if Float.random(in: 0..<1) * q < echt {
          ergebnis.append(wort)
          continue
        }
        // Daneben: aus dem ziehen, was Gemma wahrscheinlicher fand als das Hilfsmodell.
        let rest = p.map { anteil in
          Anteil(wort: anteil.wort, p: max(0, anteil.p - (vermutet[nummer].first { $0.wort == anteil.wort }?.p ?? 0)))
        }
        ergebnis.append(ziehen(rest.contains { $0.p > 0 } ? rest : p))
        daneben = true
        break
      }
      if !daneben { ergebnis.append(ziehen(verteilung(llama_get_logits_ith(ziel, Int32(entwurf.count))))) }

      let richtig = ergebnis.count - 1
      geraten += entwurf.count
      getroffen += richtig
      if !entwurf.isEmpty {
        Self.runden += 1
        if richtig > 0 { Self.ersteRichtig += 1 }
      }
      if richtig == entwurf.count, entwurf.count == anzahl {
        weite = min(weite + 1, Self.hoechstens)
      } else if richtig < entwurf.count {
        weite = max(1, weite - 1)
      }
      let gut = spurMerken(ziel, Int32(richtig))
      // Was danebenlag, wieder aus dem Speicher.
      if richtig < entwurf.count,
        !llama_memory_seq_rm(llama_get_memory(ziel), 0, llama_pos(stelle + 1 + richtig), -1)
      {
        _ = llama_memory_seq_rm(llama_get_memory(ziel), 0, llama_pos(stelle), -1)
        return nil
      }
      if !gut { spur = [] }
      return ergebnis
    }

    /// Ein geratenes Wort: die Verteilung dafür, und in `h` steht danach die Spur fürs nächste.
    private func raten(_ wort: llama_token, stelle: Int, h: inout [Float]) -> [Anteil]? {
      guard let lauf, let hilfsBatch else { return nil }
      llama_batch_ext_clear(hilfsBatch)
      let i = llama_batch_ext_add_token(hilfsBatch, 0, wort)
      // Alle geratenen Wörter bekommen dieselbe Stelle, so will es Gemmas Hilfsmodell.
      var pos = llama_pos(stelle)
      guard i >= 0, llama_batch_ext_set_pos(hilfsBatch, i, &pos),
        llama_batch_ext_set_output_logits(hilfsBatch, i, true)
      else { return nil }
      let status = h.withUnsafeBufferPointer { zeiger -> Int32 in
        let zeile = llama_embd(data: zeiger.baseAddress, n_rows: 1, n_embd: zeiger.count)
        guard llama_batch_ext_set_embd_state(hilfsBatch, i, zeile) else { return -1 }
        return llama_process(lauf, LLAMA_PROCESS_TYPE_DECODE, hilfsBatch)
      }
      guard status == 0, let logits = llama_get_logits_ith(lauf, i),
        let neu = llama_get_embeddings_nextn_ith(lauf, i)
      else { return nil }
      h = Array(UnsafeBufferPointer(start: neu, count: breite))
      return verteilung(logits)
    }

    private func spurMerken(_ ziel: OpaquePointer, _ stelle: Int32) -> Bool {
      guard let zeile = llama_get_embeddings_nextn_ith(ziel, stelle) else { return false }
      spur = Array(UnsafeBufferPointer(start: zeile, count: breite))
      return true
    }

    /// Die Wahrscheinlichkeiten so, wie die Auswahl der Stufe sie sieht.
    private func verteilung(_ logits: UnsafeMutablePointer<Float>?) -> [Anteil] {
      guard let logits else { return [] }
      guard !gierig, let kette else {
        var beste = 0
        for i in 1..<woerter where logits[i] > logits[beste] { beste = i }
        return [Anteil(wort: llama_token(beste), p: 1)]
      }
      if puffer.count != woerter { puffer = Array(repeating: llama_token_data(id: 0, logit: 0, p: 0), count: woerter) }
      let uebrig = puffer.withUnsafeMutableBufferPointer { feld -> [(llama_token, Float)] in
        for i in 0..<woerter { feld[i] = llama_token_data(id: llama_token(i), logit: logits[i], p: 0) }
        var liste = llama_token_data_array(data: feld.baseAddress, size: woerter, selected: -1, sorted: false)
        llama_sampler_apply(kette, &liste)
        return (0..<liste.size).map { (liste.data[$0].id, liste.data[$0].logit) }
      }
      let hoechste = uebrig.map(\.1).max() ?? 0
      let gewichte = uebrig.map { exp($0.1 - hoechste) }
      let summe = gewichte.reduce(0, +)
      return zip(uebrig, gewichte).map { Anteil(wort: $0.0, p: $1 / summe) }
    }

    private func ziehen(_ anteile: [Anteil]) -> llama_token {
      var rest = Float.random(in: 0..<1) * anteile.reduce(0) { $0 + $1.p }
      for anteil in anteile {
        rest -= anteil.p
        if rest < 0 { return anteil.wort }
      }
      return anteile.max { $0.p < $1.p }?.wort ?? 0
    }
  }
#endif
