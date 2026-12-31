// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

#if canImport(llama)
  import Dispatch
  import Foundation
  import llama

  /// Rechnet mit llama.cpp auf der Grafikeinheit.
  ///
  /// Gemma 4 schaut meist nur auf die letzten paar hundert Token (Sliding Window). llama.cpp hält
  /// dafür nur einen kleinen Ring (`swa_full = false`), das spart viel RAM. Zurückspulen geht dann
  /// nur ein kurzes Stück. Damit bei der nächsten Frage trotzdem nicht der ganze Chat neu gelesen
  /// werden muss, merkt sich der Antrieb den Ring an der Stelle, bis zu der alles gleich bleibt.
  actor LlamaAntrieb: Antrieb {
    nonisolated let rechnet = DispatchGroup()
    private nonisolated let halt = Haltesignal()
    private nonisolated let sofort = Schalter()

    private var daten: OpaquePointer?
    private var lauf: OpaquePointer?
    private var woerter: OpaquePointer?
    private var modell: Modell?
    /// Was gerade im Gesprächsspeicher steht, Token für Token. Bilder stehen mit ihrer eigenen
    /// negativen Nummer darin, so oft wie sie Platz brauchen.
    private var imSpeicher: [llama_token] = []
    /// Der Ring an der letzten Stelle, bis zu der bei der nächsten Frage alles gleich bleibt.
    private var zwischenstand: Zwischenstand?
    /// Der berechnete Start jedes Gesprächs, auch als Datei. Er wird genommen, wenn im Speicher
    /// sonst weniger übrig bliebe: nach dem Öffnen und in einem neuen Chat.
    private var start: Startstand?
    private var startOrdner = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
      .appending(path: "Start")
    private var chatOrdner = Chatstand.ablage
    /// Der ganze Gesprächsspeicher, solange das Modell nicht im RAM ist.
    private var gemerkt: Gemerkt?
    /// Ob der berechnete Stand der letzten Antwort als Datei liegt.
    private var gesichert = false
    /// Der Bildteil, nur während eine Antwort mit Bildern entsteht.
    private var sehen: OpaquePointer?
    /// MTP: das Hilfsmodell, das mitrechnet.
    private var entwurf: Entwurf?

    private struct Zwischenstand {
      let ids: [llama_token]
      let daten: [UInt8]
    }

    private struct Gemerkt {
      let kennung: String
      let genauigkeit: Modell.Genauigkeit
      let ids: [llama_token]
      let daten: [UInt8]
    }

    /// Ein Stück der Eingabe.
    private enum Eingabe {
      case token([llama_token])
      case bild(OpaquePointer, nummer: llama_token, anzahl: Int)

      var ids: [llama_token] {
        switch self {
        case .token(let token): token
        case .bild(_, let nummer, let anzahl): Array(repeating: nummer, count: anzahl)
        }
      }
    }

    private static let einmal: Void = {
      llama_log_set(
        { stufe, text, _ in
          guard let text else { return }
          let zeile = String(cString: text)
          Speicherbericht.gemeinsam.lesen(zeile)
          if stufe == GGML_LOG_LEVEL_ERROR { Protokoll.gemeinsam.schreiben("llama: \(zeile)") }
        }, nil)
      mtmd_helper_log_set(
        { stufe, text, _ in
          guard stufe == GGML_LOG_LEVEL_ERROR, let text else { return }
          Protokoll.gemeinsam.schreiben("llama Bildteil: \(String(cString: text))")
        }, nil)
      llama_backend_init()
    }()

    // MARK: Laden

    /// Die Liste für llama.cpp: Alles mit Experten im Namen bleibt beim Prozessor. Sie wird nie
    /// freigegeben, weil llama.cpp den Zeiger behalten darf.
    private nonisolated(unsafe) static let expertenAufProzessor = {
      let liste = UnsafeMutablePointer<llama_model_tensor_buft_override>.allocate(capacity: 2)
      liste[0] = llama_model_tensor_buft_override(
        pattern: UnsafePointer(strdup("_exps\\.weight")), buft: ggml_backend_cpu_buffer_type())
      liste[1] = llama_model_tensor_buft_override(pattern: nil, buft: nil)
      return liste
    }()

    func laden(_ modell: Modell, ordner: URL) async throws {
      rechnet.enter()
      defer { rechnet.leave() }
      try Task.checkCancellation()
      await entladen()
      _ = Self.einmal
      Speicherbericht.gemeinsam.grafikLeeren()

      var angaben = llama_model_default_params()
      angaben.n_gpu_layers = modell.rechnetAuf == .cpu ? 0 : -1
      angaben.progress_callback = { _, _ in !Task.isCancelled }
      if modell.expertenAufSpeicher {
        // Eingeblendet und nicht umgepackt, sonst läge am Ende doch alles im RAM.
        angaben.load_mode = LLAMA_LOAD_MODE_MMAP
        angaben.use_extra_bufts = false
        if modell.rechnetAuf != .gpu { angaben.tensor_buft_overrides = UnsafePointer(Self.expertenAufProzessor) }
      }
      let pfad = ordner.appending(path: modell.dateien[0].name).path
      guard let daten = llama_model_load_from_file(pfad, angaben) else {
        try Task.checkCancellation()
        throw Llamafehler.laden
      }
      // Reicht es nicht für die volle Größe, dann eben kleiner.
      var groesse = modell.kontext
      var lauf = Self.rahmen(daten, groesse: groesse, modell: modell)
      while lauf == nil, groesse > 4096 {
        groesse /= 2
        Protokoll.gemeinsam.schreiben("llama: versuche es mit \(groesse) Token")
        lauf = Self.rahmen(daten, groesse: groesse, modell: modell)
      }
      guard let lauf else {
        llama_model_free(daten)
        throw Llamafehler.laden
      }
      self.daten = daten
      self.lauf = lauf
      woerter = llama_model_get_vocab(daten)
      self.modell = modell
      start = nil
      Protokoll.gemeinsam.schreiben(
        "llama: \(platz) Token, Gesprächsspeicher \(modell.genauigkeit.name), "
          + "\(Speicherbericht.gemeinsam.bytes / 1_000_000) MB, Fenster \(llama_model_n_swa(daten))")
      if let datei = modell.hilfsdatei {
        var hilfe = llama_model_default_params()
        hilfe.n_gpu_layers = angaben.n_gpu_layers
        entwurf = Entwurf(pfad: datei.path, angaben: hilfe)
        if entwurf == nil { Protokoll.gemeinsam.schreiben("llama: MTP-Hilfsmodell ließ sich nicht laden") }
        entwurfAnbinden()
      }

      if let gemerkt, gemerkt.kennung == modell.kennung, gemerkt.genauigkeit == modell.genauigkeit,
        gemerkt.ids.count < platz, zustandSetzen(gemerkt.daten, flags: 0)
      {
        imSpeicher = gemerkt.ids
      } else {
        zwischenstand = nil
      }
      gemerkt = nil
    }

    /// Nach jedem neuen Kontext: das Hilfsmodell wieder dazuhängen.
    private func entwurfAnbinden() {
      guard let entwurf, let lauf, let modell else { return }
      if entwurf.anbinden(lauf, rahmen: Self.angaben(platz, modell)) {
        Protokoll.gemeinsam.schreiben("llama: MTP an")
      } else {
        Protokoll.gemeinsam.schreiben("llama: MTP geht nicht, rechnet ohne")
        self.entwurf = nil
      }
    }

    func entladen() async {
      // Zuerst, sein Kontext hängt an unserem.
      entwurf = nil
      if let lauf, let modell, imSpeicher.count >= 1000, let daten = zustand(flags: 0, hoechstens: 700_000_000) {
        gemerkt = Gemerkt(kennung: modell.kennung, genauigkeit: modell.genauigkeit, ids: imSpeicher, daten: daten)
        llama_free(lauf)
      } else if let lauf {
        llama_free(lauf)
      }
      if let daten { llama_model_free(daten) }
      bildteilFreigeben()
      lauf = nil
      daten = nil
      woerter = nil
      imSpeicher = []
    }

    /// Ein privater Chat hat keine Datei, sein Stand bleibt deshalb wie beim Entladen im RAM.
    func sparen() async {
      await entladen()
      if gesichert { gemerkt = nil }
    }

    func verwerfen() async {
      gemerkt = nil
      zwischenstand = nil
      if lauf != nil { vergessen() }
    }

    private static func rahmen(
      _ daten: OpaquePointer, groesse: Int, modell: Modell
    ) -> OpaquePointer? {
      let rahmen = angaben(groesse, modell)
      Speicherbericht.gemeinsam.leeren()
      return llama_init_from_model(daten, rahmen)
    }

    private static func angaben(_ groesse: Int, _ modell: Modell) -> llama_context_params {
      var rahmen = llama_context_default_params()
      rahmen.n_ctx = UInt32(groesse)
      rahmen.n_batch = 512
      rahmen.n_ubatch = 512
      rahmen.swa_full = false
      // Sonst kopiert llama.cpp die Experten zum Rechnen doch auf die Grafikeinheit.
      if modell.expertenAufSpeicher, modell.rechnetAuf != .gpu { rahmen.op_offload = false }
      if modell.rechnetAuf == .cpu { (rahmen.op_offload, rahmen.offload_kqv) = (false, false) }
      // Ohne Vorgabe nimmt llama.cpp vier.
      if let kerne = modell.rechnetMitKernen(von: ProcessInfo.processInfo.processorCount) { (rahmen.n_threads, rahmen.n_threads_batch) = (Int32(kerne), Int32(kerne)) }
      switch modell.genauigkeit {
      case .voll: break
      case .acht: (rahmen.type_k, rahmen.type_v) = (GGML_TYPE_Q8_0, GGML_TYPE_Q8_0)
      case .fuenf: (rahmen.type_k, rahmen.type_v) = (GGML_TYPE_Q5_0, GGML_TYPE_Q5_0)
      case .vier: (rahmen.type_k, rahmen.type_v) = (GGML_TYPE_Q4_0, GGML_TYPE_Q4_0)
      }
      return rahmen
    }

    private var platz: Int { lauf.map { Int(llama_n_ctx($0)) } ?? 0 }

    /// Vergrößert den Gesprächsspeicher in Schritten, solange genug RAM frei ist: um einen, oder
    /// gleich um so viele, dass `bedarf` Token hineinpassen. Der berechnete Inhalt zieht mit um,
    /// nur wenn das nicht klappt, wird `bisher` neu gelesen.
    private func vergroessern(
      bisher: [Eingabe], bedarf: Int = 0, bis grenze: Int = Denkwaechter.modellgrenze
    ) throws -> Bool {
      let schritt = Denkwaechter.wachsschritt
      let schritte = max(1, (bedarf - platz + schritt - 1) / schritt)
      let neu = min(platz + schritte * schritt, grenze)
      guard let daten, let modell, modell.waechst, neu > platz else { return false }
      let groesse = lauf.map { Int(llama_state_seq_get_size_ext($0, 0, 0)) } ?? 0
      let frei = Geraet.ramFrei
      guard frei == 0 || frei > 2 * Denkwaechter.ramReserve + Int64(groesse) else { return false }
      let ids = imSpeicher
      let inhalt = ids.isEmpty ? nil : zustand(flags: 0, hoechstens: .max)
      let alt = platz
      entwurf?.abhaengen()
      llama_free(lauf)
      lauf =
        Self.rahmen(daten, groesse: neu, modell: modell) ?? Self.rahmen(daten, groesse: alt, modell: modell)
      imSpeicher = []
      guard lauf != nil else { throw Llamafehler.rechnen }
      entwurfAnbinden()
      if let inhalt, zustandSetzen(inhalt, flags: 0) {
        imSpeicher = ids
      } else if !ids.isEmpty {
        zwischenstand = nil
        _ = try einlesen(bisher, marke: 0)
      }
      Protokoll.gemeinsam.schreiben("llama: Gesprächsspeicher jetzt \(platz) Token")
      return platz > alt
    }

    /// Zurück auf den Standard, wenn eine frühere Antwort mehr gebraucht hat und jetzt wieder alles
    /// hineinpasst. Der berechnete Inhalt geht dabei verloren und wird neu gelesen.
    private func verkleinern(auf groesse: Int) throws {
      guard let daten, let modell, modell.waechst, platz > groesse else { return }
      let alt = platz
      entwurf?.abhaengen()
      llama_free(lauf)
      lauf =
        Self.rahmen(daten, groesse: groesse, modell: modell) ?? Self.rahmen(daten, groesse: alt, modell: modell)
      imSpeicher = []
      zwischenstand = nil
      guard lauf != nil else { throw Llamafehler.rechnen }
      entwurfAnbinden()
      Protokoll.gemeinsam.schreiben("llama: Gesprächsspeicher wieder \(platz) Token")
    }

    private func zustand(flags: llama_state_seq_flags, hoechstens: Int) -> [UInt8]? {
      guard let lauf else { return nil }
      let groesse = llama_state_seq_get_size_ext(lauf, 0, flags)
      guard groesse > 0, groesse <= hoechstens else { return nil }
      var puffer = [UInt8](repeating: 0, count: groesse)
      let geschrieben = llama_state_seq_get_data_ext(lauf, &puffer, groesse, 0, flags)
      return geschrieben == groesse ? puffer : nil
    }

    private func zustandSetzen(_ daten: [UInt8], flags: llama_state_seq_flags) -> Bool {
      guard let lauf else { return false }
      return llama_state_seq_set_data_ext(lauf, daten, daten.count, 0, flags) == daten.count
    }

    private func zustandSetzen(_ daten: Data, flags: llama_state_seq_flags) -> Bool {
      guard let lauf else { return false }
      return daten.withUnsafeBytes { puffer in
        guard let anfang = puffer.bindMemory(to: UInt8.self).baseAddress else { return false }
        return llama_state_seq_set_data_ext(lauf, anfang, puffer.count, 0, flags) == puffer.count
      }
    }

    nonisolated func jetztAntworten() { sofort.setzen(true) }

    /// Nur für Messläufe, gilt für die laufende Antwort.
    private var messen = false
    private var wahlAufGrafik = false
    /// Nur für die Prüfung auf Linux: alles, was die KI roh geschrieben hat, samt Steuerzeichen.
    /// So lässt sich nachweisen, dass auf dem Weg in die Antwort nichts verloren geht.
    private(set) var mitschnitt: [UInt8]?
    func mitschneiden() { mitschnitt = [] }
    /// Auch nur für die Prüfung: Der Speicher wird nicht schon vor der Antwort größer, damit das
    /// sicher mitten darin passiert.
    private var ohneVorsorge = false
    func ohneVorsorgeAntworten() { ohneVorsorge = true }

    /// Auch nur für die Prüfung: rechnet die letzten `anzahl` Token im Speicher noch einmal einzeln.
    /// Je Token: wie weit es unter dem besten lag (0 heißt, es war das beste) und wie wahrscheinlich
    /// es war (als Logarithmus). Danach ist der Gesprächsspeicher wie vorher.
    func nachrechnen(letzte anzahl: Int) throws -> [(abstand: Float, ln: Float)] {
      let ids = imSpeicher
      let anfang = ids.count - anzahl
      guard anfang > 0, !ids.contains(where: { $0 < 0 }) else { return [] }
      vergessen()
      try rechnen(Array(ids[..<anfang]))
      let woerterzahl = Int(llama_vocab_n_tokens(woerter))
      return try ids[anfang...].map { wort in
        guard let logits = llama_get_logits_ith(lauf, -1) else { throw Llamafehler.rechnen }
        var beste = logits[0]
        for i in 1..<woerterzahl where logits[i] > beste { beste = logits[i] }
        var summe: Float = 0
        for i in 0..<woerterzahl { summe += exp(logits[i] - beste) }
        let ergebnis = (abstand: beste - logits[Int(wort)], ln: logits[Int(wort)] - beste - log(summe))
        try rechnen([wort])
        return ergebnis
      }
    }

    // MARK: Vorauslesen

    func vorauslesen(_ auftrag: Auftrag) async {
      rechnet.enter()
      var chunks: [OpaquePointer] = []
      defer {
        for stueck in chunks { mtmd_input_chunks_free(stueck) }
        rechnet.leave()
      }
      guard lauf != nil, !Task.isCancelled else { return }
      // In kleinen Stücken, damit die App beim Verlassen schnell anhalten kann.
      let (ids, frisch) = startBereitlegen(auftrag, &chunks, stueck: 128)
      // War er schon gespeichert, kommt er so aus der Datei in den Gesprächsspeicher.
      if frisch == 0, !ids.isEmpty, !Task.isCancelled {
        _ = try? einlesen([.token(ids)], marke: ids.count, stueck: 128)
        llama_synchronize(lauf)
      }
    }

    // MARK: Gespeicherter Start

    /// Wohin Start und Chats gespeichert werden. Nur die Prüfung auf Linux ändert das.
    func startSpeichern(in ordner: URL) {
      (startOrdner, chatOrdner, start) = (ordner, ordner.appending(path: "chats"), nil)
    }

    /// Nur zum Prüfen: Wie weit liegen die Rechenwerte nach dem Zurückladen eines Stands von den
    /// frisch gerechneten weg? Zum Vergleich dasselbe in kleineren Stücken gerechnet, das ist reine
    /// Rundung. Gibt je den größten Abstand über alle Wörter, dasselbe für die Wahrscheinlichkeiten
    /// (Anteil, der anders verteilt ist, 0 bis 1) und ob dasselbe Wort vorne liegt.
    func standProbe(_ text: String) throws -> (
      rundung: Float, geladen: Float, rundungAnteil: Float, geladenAnteil: Float, gleichesWort: Bool, token: Int
    ) {
      let ids = zerlegen(text, besonders: true)
      let teil = ids.count - 20
      guard teil > 600, let woerter else { throw Llamafehler.rechnen }
      func werte() throws -> [Float] {
        guard let logits = llama_get_logits_ith(lauf, -1) else { throw Llamafehler.rechnen }
        return Array(UnsafeBufferPointer(start: logits, count: Int(llama_vocab_n_tokens(woerter))))
      }
      func abstand(_ a: [Float], _ b: [Float]) -> Float { zip(a, b).map { abs($0 - $1) }.max() ?? .infinity }
      func vorne(_ a: [Float]) -> Int? { a.indices.max { a[$0] < a[$1] } }
      func verteilung(_ a: [Float]) -> [Float] {
        let hoechster = a.max() ?? 0
        let roh = a.map { exp($0 - hoechster) }
        let summe = roh.reduce(0, +)
        return roh.map { $0 / summe }
      }
      func anteil(_ a: [Float], _ b: [Float]) -> Float {
        zip(verteilung(a), verteilung(b)).reduce(0) { $0 + abs($1.0 - $1.1) } / 2
      }
      defer { (zwischenstand, start) = (nil, nil) }

      vergessen()
      try rechnen(Array(ids[..<teil]))
      guard let daten = zustand(flags: 0, hoechstens: 400_000_000) else { throw Llamafehler.rechnen }
      try rechnen(Array(ids[teil...]))
      let frisch = try werte()

      vergessen()
      for anfang in stride(from: 0, to: teil, by: 128) {
        try rechnen(Array(ids[anfang..<min(anfang + 128, teil)]))
      }
      try rechnen(Array(ids[teil...]))
      let gestueckelt = try werte()

      vergessen()
      guard zustandSetzen(daten, flags: 0) else { throw Llamafehler.rechnen }
      imSpeicher = Array(ids[..<teil])
      try rechnen(Array(ids[teil...]))
      let ausStand = try werte()
      vergessen()
      return (
        abstand(frisch, gestueckelt), abstand(frisch, ausStand), anteil(frisch, gestueckelt), anteil(frisch, ausStand),
        vorne(frisch) == vorne(ausStand), ids.count)
    }

    /// Wozu eine Datei gehört. Mit der App-Version, weil sich mit ihr llama.cpp ändern kann.
    private var standKennung: String {
      let version = ["CFBundleShortVersionString", "CFBundleVersion"]
        .map { Bundle.main.object(forInfoDictionaryKey: $0) as? String ?? "" }
      return "\(modell?.kennung ?? "")-\(modell.map { "\($0.genauigkeit)" } ?? "")-\(version.joined(separator: "-"))"
    }

    /// Legt den Start bereit: aus dem RAM, aus der Datei oder frisch gerechnet. Frisch gerechnet
    /// wird nur, wenn er ohnehin gelesen werden müsste. Zurück kommen seine Token und wie viele
    /// davon gerade neu gelesen wurden.
    private func startBereitlegen(
      _ auftrag: Auftrag, _ chunks: inout [OpaquePointer], stueck: Int = 512
    ) -> (ids: [llama_token], frisch: Int) {
      // Zwei verschiedene Fragen: Was bei beiden gleich beginnt, steht schon vor dem Senden fest.
      var proben: [[llama_token]] = []
      for frage in ["A", "B"] {
        var probe = auftrag
        probe.frage = Nachricht(rolle: .ich, text: frage)
        let gespraech = aufbauen(probe, verlauf: [], mitBildern: false)
        guard let eingaben = try? umsetzen(gespraech, &chunks).0 else { return ([], 0) }
        proben.append(eingaben.flatMap(\.ids))
      }
      let ids = zip(proben[0], proben[1]).prefix { $0 == $1 }.map(\.0)
      guard ids.count > 1, ids.count < platz - 512 else { return ([], 0) }
      if start?.ids == ids { return (ids, 0) }
      let kennung = standKennung
      let datei = startOrdner.appending(path: Startstand.name(kennung: kennung, ids: ids))
      if let stand = Startstand.lesen(datei, kennung: kennung, ids: ids) {
        start = stand
        Protokoll.gemeinsam.schreiben("llama: gespeicherter Start gefunden, \(ids.count) Token")
        return (ids, 0)
      }
      // Steht er schon vorne im Speicher, läuft gerade ein Chat: den nicht anfassen.
      guard !imSpeicher.starts(with: ids) else { return ([], 0) }
      let beginn = ContinuousClock.now
      guard let schon = try? einlesen([.token(ids)], marke: ids.count, stueck: stueck) else { return ([], 0) }
      llama_synchronize(lauf)
      guard !Task.isCancelled, imSpeicher == ids else { return (ids, ids.count - schon) }
      let dauer = beginn.duration(to: .now) / .seconds(1)
      Protokoll.gemeinsam.schreiben(
        "llama: \(ids.count - schon) Token vorausgelesen in "
          + "\(dauer.formatted(.number.precision(.fractionLength(1)))) s")
      if let daten = zustand(flags: 0, hoechstens: 300_000_000) {
        let stand = Startstand(ids: ids, daten: daten)
        stand.schreiben(datei, kennung: kennung)
        start = stand
      }
      return (ids, ids.count - schon)
    }

    // MARK: Gespeicherte Chats

    /// Holt den gespeicherten Stand des Chats, wenn davon mehr zur Eingabe passt als von dem, was
    /// gerade im Speicher steht.
    private func chatHolen(_ chat: UUID, ziel: [llama_token]) {
      let kennung = standKennung
      let datei = Chatstand.datei(chat: chat, modell: modell?.kennung ?? "", in: chatOrdner)
      guard let stand = Chatstand.lesen(datei, kennung: kennung), stand.ids.count < platz else { return }
      func gemeinsam(_ ids: [llama_token]) -> Int { zip(ids, ziel).prefix { $0 == $1 }.count }
      guard gemeinsam(stand.ids) > gemeinsam(imSpeicher) else { return }
      vergessen()
      zwischenstand = nil
      guard zustandSetzen(stand.daten, flags: 0) else { return vergessen() }
      imSpeicher = stand.ids
      if let stelle = stand.ringStelle, !stand.ring.isEmpty {
        zwischenstand = Zwischenstand(ids: Array(stand.ids.prefix(stelle)), daten: [UInt8](stand.ring))
      }
      Protokoll.gemeinsam.schreiben("llama: gespeicherter Chat geladen, \(imSpeicher.count) Token")
    }

    private func chatSichern(_ chat: UUID) -> Bool {
      guard !imSpeicher.isEmpty, let daten = zustand(flags: 0, hoechstens: 400_000_000) else { return false }
      // Der Ring gilt nur, wenn er zum Anfang dessen gehört, was jetzt im Speicher steht.
      let ring = zwischenstand.flatMap { imSpeicher.starts(with: $0.ids) ? $0 : nil }
      Chatstand.schreiben(
        Chatstand.datei(chat: chat, modell: modell?.kennung ?? "", in: chatOrdner), kennung: standKennung,
        ids: imSpeicher, daten: daten, ringStelle: ring?.ids.count, ring: ring?.daten ?? [])
      return true
    }

    // MARK: Antworten

    func zaehlen(_ auftrag: Auftrag) async -> Int? {
      guard woerter != nil else { return nil }
      var chunks: [OpaquePointer] = []
      defer { for stueck in chunks { mtmd_input_chunks_free(stueck) } }
      let gespraech = aufbauen(auftrag, verlauf: auftrag.verlauf, mitBildern: false)
      return (try? umsetzen(gespraech, &chunks)).map { laenge($0.0) }
    }

    func antworten(
      _ auftrag: Auftrag,
      ausfuehren: @escaping @Sendable (Werkzeugaufruf) async -> String,
      ereignis: @escaping @Sendable (Ereignis) -> Void
    ) async throws -> Antwortergebnis {
      rechnet.enter()
      var drin = true
      var chunks: [OpaquePointer] = []
      (messen, wahlAufGrafik) = (auftrag.messen, auftrag.wahlAufGrafik)
      defer {
        (messen, wahlAufGrafik) = (false, false)
        halt.fertig()
        for stueck in chunks { mtmd_input_chunks_free(stueck) }
        bildteilFreigeben()
        // Nach jeder Antwort, damit die Datei zum Chat passt. Nicht, wenn er gerade gelöscht wird.
        gesichert = auftrag.standMerken && !auftrag.messen && !Task.isCancelled && chatSichern(auftrag.chat)
        if drin { rechnet.leave() }
      }
      halt.beginnen()
      sofort.setzen(false)
      if Task.isCancelled { return Antwortergebnis(ende: .gestoppt, messung: nil) }
      guard let modell, lauf != nil else { throw Antriebsfehler.nichtGeladen }

      let beginn = ContinuousClock.now
      let waermeVorher = Geraet.waerme
      bildteilLaden(auftrag)

      // Erst wachsen, dann vergessen: Der Verlauf bleibt, bis es wirklich eng wird.
      let alles = auftrag.verlauf.reduce(Gedaechtnis.schaetzung(vorspann: auftrag)) { $0 + zaehlen($1) }
      let bedarf = alles + zaehlen(auftrag.frage) + Gedaechtnis.reserve
      if bedarf <= modell.kontext { try verkleinern(auf: modell.kontext) }
      // Was danach darüber liegt, ist für diese Antwort dazugekommen.
      let standard = max(platz, modell.kontext)
      while !ohneVorsorge, bedarf > platz,
        try vergroessern(bisher: imSpeicherAlsEingabe, bedarf: bedarf, bis: modell.kontextBeiBedarf)
      {}
      var verlauf = Gedaechtnis.behalten(auftrag, kontext: platz) { zaehlen($0) }
      var (frage, marke) = try umsetzen(aufbauen(auftrag, verlauf: verlauf), &chunks)
      while laenge(frage) > platz - 512,
        try vergroessern(bisher: imSpeicherAlsEingabe, bedarf: laenge(frage) + 512)
      {}
      if laenge(frage) > platz - 512, !verlauf.isEmpty {
        verlauf = []
        (frage, marke) = try umsetzen(aufbauen(auftrag, verlauf: []), &chunks)
      }
      guard laenge(frage) <= platz - 64 else { throw Llamafehler.zuLang }

      var waechter = Denkwaechter()
      var gesamt = Ausbeute()
      var wiederverwendet = 0
      var gelesen = 0
      var gedanken = ""
      // Manche Vorlagen schreiben beim Denken den Anfang der Gedanken schon selbst hin.
      var denkt = auftrag.denken && modell.chatml.map { $0.kannDenken && $0.denkenVorgeschrieben } == true
      var vorsatz: [llama_token] = []
      var denkende: Denkende?
      var zusammengefasst = false
      var erste = true
      // Nach dem Öffnen oder in einem neuen Chat den gespeicherten Start nehmen. Beim Messen
      // nicht, sonst hinge die Zeit davon ab, was auf dem Gerät schon liegt.
      if auftrag.standMerken, !auftrag.messen {
        chatHolen(auftrag.chat, ziel: frage.flatMap(\.ids))
      }
      let frisch = auftrag.messen ? 0 : startBereitlegen(auftrag, &chunks).frisch
      var aufrufe = 0
      var nachgehakt = false
      var ergebnisse: [String] = []
      var versuche = 0

      while true {
        var bisher = frage + [.token(vorsatz)]
        let schon: Int
        do {
          schon = try einlesen(bisher, marke: marke)
        } catch Llamafehler.rechnen where versuche < 2 && !Task.isCancelled {
          versuche += 1
          try neuAufbauen()
          continue
        }
        if erste { (wiederverwendet, gelesen, erste) = (max(0, schon - frisch), laenge(frage) - max(0, schon - frisch), false) }
        if Task.isCancelled { return Antwortergebnis(ende: .gestoppt, messung: nil) }

        // Eine Antwort kann aus mehreren Runden bestehen, nach jedem Werkzeug geht es weiter.
        var runde: Ausbeute
        /// Der Anfang eines Aufrufs, den die App vorgeschrieben hat.
        var vorgabe: String?
        while true {
          runde = try schreiben(
            werkzeuge: auftrag.werkzeuge.map(\.name), temperatur: modell.temperatur, gedanken: gedanken,
            denkt: denkt, waechter: &waechter, bisher: &bisher, versuche: &versuche, hoechstens: auftrag.hoechstens,
            vorgabe: vorgabe,
            ereignis: ereignis)
          vorgabe = nil
          gesamt.dazu(runde)
          (gedanken, denkt) = (runde.gedanken, runde.denkt)
          if !runde.gedanken.isEmpty { denkende = denkende ?? (runde.fertigGedacht ? .fertig : nil) }
          guard let roh = runde.aufruf else { break }

          aufrufe += 1
          let aufruf =
            roh == Self.nurName
            ? Werkzeugaufruf("websuche", ["suche": auftrag.frage.text]) : Gemmaformat.aufruf(roh)
          if aufruf == nil { Protokoll.gemeinsam.schreiben("llama: unbrauchbarer Werkzeugaufruf") }
          // Die ersten vier Aufrufe gehen immer, weitere nur, solange im Gespräch Platz ist.
          var eng = false
          if aufrufe > Schritte.aufrufeImmer {
            while imSpeicher.count + Schritte.platzJeSchritt > platz - 512,
              try vergroessern(bisher: bisher, bedarf: imSpeicher.count + Schritte.platzJeSchritt + 512)
            {}
            eng = imSpeicher.count + Schritte.platzJeSchritt > platz - 512
          }
          // Solange die Werkzeuge arbeiten, ist die Grafikeinheit frei.
          llama_synchronize(lauf)
          rechnet.leave()
          drin = false
          let antwort =
            if eng {
              Schritte.zuEng
            } else if let aufruf, aufrufe <= auftrag.aufrufe {
              await ausfuehren(aufruf)
            } else if aufruf == nil {
              "Der Aufruf war nicht zu verstehen. Antworte ohne Werkzeug."
            } else {
              "Mehr Aufrufe gehen nicht. Antworte jetzt mit dem, was du schon weißt."
            }
          rechnet.enter()
          drin = true
          if Task.isCancelled { return Antwortergebnis(ende: .gestoppt, messung: nil) }
          ergebnisse.append(antwort)
          if aufrufe > auftrag.aufrufe + 2 { break }
          var passend = antwort
          var zusatz = try umsetzen((Gemmaformat.ergebnis(aufruf?.werkzeug ?? "unbekannt", passend), 0), &chunks).0
          while imSpeicher.count + laenge(zusatz) > platz - 512,
            try vergroessern(bisher: bisher, bedarf: imSpeicher.count + laenge(zusatz) + 512)
          {}
          // Passt es auch dann nicht, lieber ein gekürztes Ergebnis als gar keine Antwort.
          while imSpeicher.count + laenge(zusatz) > platz - 768, passend.count > 1500 {
            passend = Webtext.abschneiden(passend, passend.count * 2 / 3)
            zusatz = try umsetzen((Gemmaformat.ergebnis(aufruf?.werkzeug ?? "unbekannt", passend), 0), &chunks).0
          }
          guard imSpeicher.count + laenge(zusatz) < platz - 8 else {
            runde.ende = .abgeschnitten
            gesamt.ende = .abgeschnitten
            break
          }
          try anhaengen(zusatz, &bisher, &versuche)
          let gesagt = (auftrag.verlauf.filter { $0.rolle == .ich } + [auftrag.frage]).map(\.text)
          if let aufruf, Schritte.neueNamen(nach: antwort, aufruf: aufruf, gesagt: gesagt.joined(separator: "\n")) {
            let anfang = "call:\(Werkzeugliste.pruefen.name){liste:"
            let teile: [Gemmaformat.Teil] = [.steuer("<|tool_call>"), .text(anfang), .steuer("<|\"|>")]
            try anhaengen(try umsetzen((teile, 0), &chunks).0, &bisher, &versuche)
            vorgabe = anfang + "<|\"|>"
          }
        }

        // Kleine Modelle hören nach einem Werkzeug manchmal auf, ohne etwas zu schreiben.
        if runde.eingriff == nil, aufrufe > 0, !gesamt.schrieb, runde.ende == .fertig, !nachgehakt {
          nachgehakt = true
          Protokoll.gemeinsam.schreiben("llama: keine Antwort nach dem Werkzeug, hakt nach")
          var mit = auftrag
          mit.werkzeuge = []
          mit.frage.text += "\n\n[Ergebnisse der Plugins]\n" + ergebnisse.joined(separator: "\n\n")
          (frage, marke) = try umsetzen(aufbauen(mit, verlauf: verlauf), &chunks)
          (gedanken, denkt, vorsatz) = ("", false, [])
          continue
        }
        guard var eingriff = runde.eingriff else { break }

        // Beim Weiterdenken beginnt die Antwort neu, die Ergebnisse der Plugins stehen dann in der Frage.
        var mit = auftrag
        if !ergebnisse.isEmpty {
          mit.frage.text += "\n\n[Ergebnisse der Plugins]\n" + ergebnisse.joined(separator: "\n\n")
          mit.werkzeuge = []
        }
        // Ist es nur eng, hilft es vielleicht, den alten Chat zusammenzufassen.
        if case .antworten(let stand, .kontextVoll) = eingriff, !zusammengefasst, !verlauf.isEmpty {
          zusammengefasst = true
          verlauf = try zusammenfassen(verlauf)
          eingriff = .zurueck(String(stand.dropLast(Denkwaechter.schlussVoll.count)))
        }
        (frage, marke) = try umsetzen(aufbauen(mit, verlauf: verlauf), &chunks)
        switch eingriff {
        case .zurueck(let stand):
          (gedanken, denkt) = (stand, true)
          ereignis(.gedankenNeu(stand))
        case .antworten(let stand, let grund):
          (gedanken, denkt, denkende) = (stand, false, grund)
          if grund != .vonDir { ereignis(.gedankenNeu(stand)) }
        }
        sofort.setzen(false)
        let (auf, zu) =
          switch modell.chatml {
          case nil: ("<|channel>thought\n", "\n<channel|>")
          case let art?: (art.denkenVorgeschrieben ? "" : "<think>\n", "\n</think>\n\n")
          }
        vorsatz =
          zerlegen(auf, besonders: true) + zerlegen(gedanken, besonders: false)
          + (denkt ? [] : zerlegen(zu, besonders: true))
      }
      llama_synchronize(lauf)
      if Task.isCancelled { return Antwortergebnis(ende: .gestoppt, messung: nil) }

      var messung: Antwortmessung?
      if gesamt.token > 0 {
        var werte = Antwortmessung(
          bisErstesWort: beginn.duration(to: gesamt.erstesWortUm ?? .now) / .seconds(1), schreibdauer: gesamt.dauer,
          token: gesamt.token, gelesen: gelesen, wiederverwendet: wiederverwendet, gedacht: gesamt.gedacht,
          denkende: denkende, ramSpitze: gesamt.ramSpitze)
        werte.nachgeladen = gesamt.nachgeladen
        let waermeJetzt = Geraet.waerme
        werte.waerme = waermeVorher == waermeJetzt ? waermeJetzt : "\(waermeVorher), danach \(waermeJetzt)"
        werte.kv = Speicherbericht.gemeinsam.bytes
        werte.zeiten = auftrag.messen ? gesamt.zeiten : nil
        (werte.mtpGeraten, werte.mtpGetroffen) = (gesamt.geraten, gesamt.getroffen)
        werte.geraet = Speicherbericht.gemeinsam.grafikbericht
        messung = werte
      }
      return Antwortergebnis(
        ende: gesamt.ende, messung: messung, denkende: denkende, gewachsen: platz > standard)
    }

    private func zusammenfassen(_ verlauf: [Nachricht]) throws -> [Nachricht] {
      let chat = verlauf.map { ($0.rolle == .ich ? "Frage: " : "Antwort: ") + $0.fuerKI }.joined(separator: "\n")
      let kurz = try kurzfragen(
        "Fasse diesen Chat knapp zusammen. Behalte alle Fakten, Zahlen und Namen:\n\n\(chat)", hoechstens: 400)
      return [Nachricht(rolle: .ich, text: "Worum ging es bisher?"), Nachricht(rolle: .ki, text: kurz)]
    }

    /// Eine kleine Frage neben dem Gespräch. Der berechnete Chat liegt so lange beiseite.
    private func kurzfragen(_ frage: String, anweisung: String = "", hoechstens token: Int) throws -> String {
      let auftrag = Auftrag(chat: UUID(), frage: Nachricht(rolle: .ich, text: frage), anweisung: anweisung)
      var chunks: [OpaquePointer] = []
      let (gelesen, _) = try umsetzen(aufbauen(auftrag, verlauf: [], mitBildern: false), &chunks)
      guard laenge(gelesen) < platz - token else { return "" }
      let ids = imSpeicher
      let stand = zwischenstand
      let beiseite = ids.isEmpty ? nil : zustand(flags: 0, hoechstens: 300_000_000)
      _ = try einlesen(gelesen, marke: 0)
      let antwort = Sammler()
      var waechter = Denkwaechter()
      var (bisher, versuche) = (gelesen, 2)
      _ = try schreiben(
        werkzeuge: [], temperatur: 0, gedanken: "", denkt: false, waechter: &waechter, bisher: &bisher,
        versuche: &versuche, hoechstens: token
      ) {
        if case .text(let text) = $0 { antwort.text += text }
      }
      llama_synchronize(lauf)
      vergessen()
      if let beiseite, zustandSetzen(beiseite, flags: 0) {
        imSpeicher = ids
        zwischenstand = stand
      }
      return antwort.text
    }

    func nebenbei(_ frage: String, anweisung: String, hoechstens token: Int) async throws -> String {
      rechnet.enter()
      defer {
        halt.fertig()
        rechnet.leave()
      }
      halt.beginnen()
      sofort.setzen(false)
      guard lauf != nil else { throw Antriebsfehler.nichtGeladen }
      let antwort = try kurzfragen(frage, anweisung: anweisung, hoechstens: token)
      try Task.checkCancellation()
      return antwort
    }

    nonisolated func stoppen() async -> Bool { halt.anhalten() }

    // MARK: Bilder

    private func bildteilLaden(_ auftrag: Auftrag) {
      bildtoken = auftrag.bildtoken ?? modell?.bildtoken
      let bilder = (auftrag.verlauf + [auftrag.frage]).flatMap(\.bilder).filter { $0.auszug == nil }
      guard !bilder.isEmpty, modell?.chatml == nil, let daten, let pfad = auftrag.bildteil?.path else { return }
      var angaben = mtmd_context_params_default()
      angaben.use_gpu = true
      angaben.print_timings = false
      if let bildtoken { angaben.image_max_tokens = Int32(bildtoken) }
      if !mitAudio, Bildteildatei.ohneAudio(pfad) {
        Protokoll.gemeinsam.schreiben("llama: Audioteil im Bildteil abgeschaltet")
      }
      let vorher = Self.freierRam
      sehen = mtmd_init_from_file(pfad, daten, angaben)
      if sehen == nil { Protokoll.gemeinsam.schreiben("llama: Bildteil ließ sich nicht laden") }
      Protokoll.gemeinsam.schreiben("llama: \(bilder.count) Bild(er), Bildteil geladen, frei \(vorher) → \(Self.freierRam)")
      (bildNummer, bilderGesamt) = (0, bilder.count)
      ordnerDerBilder = auftrag.anhaenge
    }

    /// So viele Token je Bild höchstens, `nil`: wie in der Datei vorgegeben.
    private var bildtoken: Int?
    private var bildNummer = 0
    private var bilderGesamt = 0
    /// Nur für die Prüfung auf Linux: der Vergleich mit dem unveränderten Bildteil.
    private var mitAudio = false
    func audioBehalten() { mitAudio = true }
    private static var freierRam: String { "\(Geraet.ramFrei / 1_048_576) MB" }

    private var ordnerDerBilder = URL(fileURLWithPath: "/")

    private func bildteilFreigeben() {
      if let sehen { mtmd_free(sehen) }
      sehen = nil
    }

    /// Ein Bild als Stücke der Eingabe. Die Stücke leben, bis die Antwort fertig ist.
    private func bild(_ name: String, _ chunks: inout [OpaquePointer]) -> [Eingabe] {
      guard let sehen else { return [] }
      let pfad = ordnerDerBilder.appending(path: name).path
      let huelle = mtmd_helper_bitmap_init_from_file(sehen, pfad, false, mtmd_helper_init_opt_default())
      guard let karte = huelle.bitmap, let stuecke = mtmd_input_chunks_init() else {
        Protokoll.gemeinsam.schreiben("llama: Bild nicht lesbar")
        return []
      }
      chunks.append(stuecke)
      defer { mtmd_bitmap_free(karte) }
      let ergebnis = String(cString: mtmd_default_marker()).withCString { marke -> Int32 in
        var text = mtmd_input_text()
        text.text = marke
        text.text_len = strlen(marke)
        text.add_special = false
        text.parse_special = true
        var bilder: [OpaquePointer?] = [karte]
        return mtmd_tokenize(sehen, stuecke, &text, &bilder, 1)
      }
      guard ergebnis == 0 else {
        Protokoll.gemeinsam.schreiben("llama: Bild nicht zerlegt, Status \(ergebnis)")
        return []
      }
      // Jedes Bild bekommt eine feste Nummer, damit dasselbe Bild beim nächsten Mal erkannt wird. Die
      // Feinheit zählt mit: Anders fein gelesen, darf vom alten Stand nichts wiederverwendet werden.
      let start = 5381 + (bildtoken ?? 0)
      let nummer = -llama_token(truncatingIfNeeded: name.utf8.reduce(start) { ($0 &* 33 &+ Int($1)) % 1_000_000_007 }) - 1
      return (0..<mtmd_input_chunks_size(stuecke)).compactMap { stelle in
        guard let stueck = mtmd_input_chunks_get(stuecke, stelle) else { return nil }
        if mtmd_input_chunk_get_type(stueck) == MTMD_INPUT_CHUNK_TYPE_TEXT {
          var anzahl = 0
          guard let zeiger = mtmd_input_chunk_get_tokens_text(stueck, &anzahl) else { return nil }
          return .token(Array(UnsafeBufferPointer(start: zeiger, count: anzahl)))
        }
        return .bild(stueck, nummer: nummer, anzahl: Int(mtmd_input_chunk_get_n_pos(stueck)))
      }
    }

    // MARK: Gespräch

    /// Das Gespräch so, wie das geladene Modell es erwartet.
    private func aufbauen(
      _ auftrag: Auftrag, verlauf: [Nachricht], mitBildern: Bool? = nil
    ) -> (teile: [Gemmaformat.Teil], marke: Int) {
      if let art = modell?.chatml, let woerter {
        let anfang = llama_vocab_get_text(woerter, llama_vocab_bos(woerter)).map { String(cString: $0) } ?? ""
        return Chatml.gespraech(auftrag, verlauf: verlauf, art: art, anfang: anfang)
      }
      return Gemmaformat.gespraech(auftrag, verlauf: verlauf, mitBildern: mitBildern ?? (sehen != nil))
    }

    private func umsetzen(
      _ gespraech: (teile: [Gemmaformat.Teil], marke: Int), _ chunks: inout [OpaquePointer]
    ) throws -> ([Eingabe], Int) {
      var eingaben: [Eingabe] = []
      var marke = 0
      var offen: [llama_token] = []
      func abschliessen() {
        if !offen.isEmpty { eingaben.append(.token(offen)) }
        offen = []
      }
      for (nummer, teil) in gespraech.teile.enumerated() {
        switch teil {
        case .steuer(let text): offen += zerlegen(text, besonders: true)
        case .text(let text): offen += zerlegen(text, besonders: false)
        case .bild(let name):
          abschliessen()
          eingaben += bild(name, &chunks)
        }
        if nummer + 1 == gespraech.marke { marke = laenge(eingaben) + offen.count }
      }
      abschliessen()
      return (eingaben, marke)
    }

    private func laenge(_ eingaben: [Eingabe]) -> Int {
      eingaben.reduce(0) { summe, eingabe in
        switch eingabe {
        case .token(let token): summe + token.count
        case .bild(_, _, let anzahl): summe + anzahl
        }
      }
    }

    private func zaehlen(_ nachricht: Nachricht) -> Int {
      zerlegen(nachricht.fuerKI, besonders: false).count + 8
        + nachricht.bilder.filter { $0.auszug == nil }.count * (bildtoken.map { $0 + 20 } ?? Gedaechtnis.jeBild)
    }

    /// Nur zum Weiterlesen nach dem Vergrößern, Bilder gehen dabei nicht.
    private var imSpeicherAlsEingabe: [Eingabe] { imSpeicher.contains { $0 < 0 } ? [] : [.token(imSpeicher)] }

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

    // MARK: Lesen

    private func vergessen() {
      llama_memory_clear(llama_get_memory(lauf), true)
      imSpeicher = []
    }

    /// Lässt sich der Gesprächsspeicher noch bis hierher zurückspulen? Beim Sliding Window nur,
    /// wenn die Token davor noch im Ring liegen.
    private func zurueckspulbar(_ stelle: Int) -> Bool {
      guard let daten else { return false }
      let fenster = Int(llama_model_n_swa(daten))
      if fenster == 0 { return true }
      let aeltestes = Int(llama_memory_seq_pos_min(llama_get_memory(lauf), 0))
      return aeltestes <= max(0, stelle - fenster + 1)
    }

    /// Kürzt den Gesprächsspeicher auf den Teil, der zu `ziel` passt. Gibt dessen Länge zurück.
    private func zurueckspulen(auf ziel: [llama_token]) -> Int {
      var gleich = 0
      // Mindestens ein Token muss neu gelesen werden, sonst gibt es nichts zum Weiterschreiben.
      while gleich < min(imSpeicher.count, ziel.count - 1), imSpeicher[gleich] == ziel[gleich] { gleich += 1 }
      // Ein Bild nie in der Mitte teilen.
      while gleich > 0, ziel[gleich] < 0, ziel[gleich - 1] == ziel[gleich] { gleich -= 1 }
      // Liegt der Start bereit und reicht weiter als das, was im Speicher steht, zählt er.
      let bereit = start.flatMap { ziel.starts(with: $0.ids) ? $0 : nil }
      if let bereit, gleich < bereit.ids.count - 1 { gleich = 0 }

      if gleich < imSpeicher.count, gleich > 0, !zurueckspulbar(gleich) {
        if let stand = zwischenstand, stand.ids.count <= gleich, ziel.starts(with: stand.ids),
          llama_memory_seq_rm(llama_get_memory(lauf), 0, llama_pos(stand.ids.count), -1),
          zustandSetzen(stand.daten, flags: llama_state_seq_flags(LLAMA_STATE_SEQ_FLAGS_PARTIAL_ONLY))
        {
          imSpeicher = stand.ids
          return stand.ids.count
        }
        gleich = 0
      }
      if gleich == 0 || !llama_memory_seq_rm(llama_get_memory(lauf), 0, llama_pos(gleich), -1) {
        vergessen()
        if let bereit {
          if zustandSetzen(bereit.daten, flags: 0) {
            imSpeicher = bereit.ids
            return bereit.ids.count
          }
          // Passt nicht mehr, dann wird er neu gerechnet.
          vergessen()
          start = nil
        }
        return 0
      }
      imSpeicher = Array(imSpeicher.prefix(gleich))
      return gleich
    }

    /// Liest, was noch nicht im Speicher steht. An der Stelle `marke` entsteht ein neuer
    /// Zwischenstand. Gibt zurück, wie viele Token schon da waren.
    private func einlesen(_ eingaben: [Eingabe], marke: Int, stueck hoechstens: Int = 512) throws -> Int {
      let ziel = eingaben.flatMap(\.ids)
      let gleich = zurueckspulen(auf: ziel)
      var anfang = 0
      for eingabe in eingaben {
        if Task.isCancelled { break }
        switch eingabe {
        case .token(let token):
          var stelle = max(anfang, gleich)
          let ende = anfang + token.count
          while stelle < ende {
            Pause.gemeinsam.abwarten { Task.isCancelled }
            if Task.isCancelled { break }
            var bis = min(stelle + hoechstens, ende)
            if stelle < marke, marke < bis { bis = marke }
            try rechnen(Array(token[(stelle - anfang)..<(bis - anfang)]))
            stelle = bis
            if stelle == marke { merken() }
          }
          anfang = ende
        case .bild(let stueck, let nummer, let anzahl):
          if anfang >= gleich {
            var neu = llama_pos(0)
            let status = mtmd_helper_eval_chunk_single(sehen, lauf, stueck, llama_pos(anfang), 0, 512, false, &neu)
            guard status == 0 else {
              vergessen()
              Protokoll.gemeinsam.schreiben("llama: Bild nicht gelesen, Status \(status)")
              throw Llamafehler.rechnen
            }
            imSpeicher += Array(repeating: nummer, count: anzahl)
            bildNummer += 1
            Protokoll.gemeinsam.schreiben("llama: Bild \(bildNummer) von \(bilderGesamt) gelesen, frei \(Self.freierRam)")
          }
          anfang += anzahl
        }
      }
      return gleich
    }

    private func merken() {
      guard let daten, llama_model_n_swa(daten) > 0 else { return }
      let flags = llama_state_seq_flags(LLAMA_STATE_SEQ_FLAGS_PARTIAL_ONLY)
      if let ring = zustand(flags: flags, hoechstens: 500_000_000) {
        zwischenstand = Zwischenstand(ids: imSpeicher, daten: ring)
      }
    }

    private func rechnen(_ token: [llama_token]) throws {
      var token = token
      // llama.cpp nimmt höchstens 512 auf einmal. Ein Suchergebnis ist schnell länger.
      for anfang in stride(from: 0, to: token.count, by: 512) {
        let anzahl = min(512, token.count - anfang)
        let status = token.withUnsafeMutableBufferPointer {
          llama_decode(lauf, llama_batch_get_one($0.baseAddress! + anfang, Int32(anzahl)))
        }
        guard status == 0 else {
          vergessen()
          Protokoll.gemeinsam.schreiben("llama: Rechnen fehlgeschlagen, Status \(status), Gerät \(Geraet.waerme)")
          throw Llamafehler.rechnen
        }
        imSpeicher += token[anfang..<(anfang + anzahl)]
      }
    }

    /// Nach einem Rechenfehler, etwa wenn die Grafikeinheit bei Hitze aussetzt: kurz warten und
    /// den Gesprächsspeicher neu anlegen.
    private func neuAufbauen() throws {
      guard let daten, let modell else { throw Llamafehler.rechnen }
      let groesse = max(platz, 4096)
      entwurf?.abhaengen()
      llama_free(lauf)
      lauf = nil
      imSpeicher = []
      zwischenstand = nil
      Thread.sleep(forTimeInterval: 3)
      lauf = Self.rahmen(daten, groesse: groesse, modell: modell)
      guard lauf != nil else { throw Llamafehler.rechnen }
      entwurfAnbinden()
      Protokoll.gemeinsam.schreiben("llama: nach dem Fehler neu aufgebaut, Gerät \(Geraet.waerme)")
    }

    /// Hängt an die laufende Antwort an. Klappt das Rechnen nicht, wird alles neu gelesen.
    private func anhaengen(_ neu: [Eingabe], _ bisher: inout [Eingabe], _ versuche: inout Int) throws {
      bisher += neu
      do {
        for eingabe in neu { if case .token(let token) = eingabe { try rechnen(token) } }
      } catch Llamafehler.rechnen where versuche < 2 {
        versuche += 1
        try neuAufbauen()
        _ = try einlesen(bisher, marke: 0)
      }
    }

    // MARK: Schreiben

    private struct Ausbeute {
      var ende = Antwortende.fertig
      var token = 0
      var dauer = 0.0
      var erstesWortUm: ContinuousClock.Instant?
      var ramSpitze: Int64 = 0
      var nachgeladen: Int64 = 0
      var gedanken = ""
      var gedacht = 0
      var denkt = false
      var fertigGedacht = false
      var eingriff: Denkwaechter.Eingriff?
      /// Was zwischen den Zeichen für einen Werkzeugaufruf stand.
      var aufruf: String?
      var schrieb = false
      var zeiten = Antwortmessung.Tokenzeiten()
      /// MTP: so viele Wörter geraten, so viele davon richtig.
      var geraten = 0
      var getroffen = 0

      mutating func dazu(_ runde: Ausbeute) {
        ende = runde.ende
        token += runde.token
        gedacht += runde.gedacht
        dauer += runde.dauer
        erstesWortUm = erstesWortUm ?? runde.erstesWortUm
        ramSpitze = max(ramSpitze, runde.ramSpitze)
        nachgeladen += runde.nachgeladen
        schrieb = schrieb || runde.schrieb
        zeiten.dazu(runde.zeiten)
        geraten += runde.geraten
        getroffen += runde.getroffen
      }
    }

    /// Steht für einen Aufruf, von dem nur der Name kam.
    private static let nurName = "websuche"

    private func schreiben(
      werkzeuge: [String], temperatur: Float, gedanken: String, denkt: Bool, waechter: inout Denkwaechter,
      bisher: inout [Eingabe], versuche: inout Int, hoechstens: Int = .max, vorgabe: String? = nil,
      ereignis: (Ereignis) -> Void
    ) throws -> Ausbeute {
      guard let modell else { throw Antriebsfehler.nichtGeladen }
      /// Eine Auswahlkette mit den Einstellungen der Stufe.
      func kette() throws -> UnsafeMutablePointer<llama_sampler> {
        guard let wahl = llama_sampler_chain_init(llama_sampler_chain_default_params()) else {
          throw Antriebsfehler.nichtGeladen
        }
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
        return wahl
      }
      let wahl = try kette()
      defer { llama_sampler_free(wahl) }
      // Versuch: dieselben Einstellungen, aber ausgewählt wird gleich im Rechengang. Das braucht
      // eine zweite Kette: Sobald eine am Rechengang hängt, lässt llama.cpp auf dem Prozessor die
      // dort erledigten Schritte aus, und das erste Wort käme ohne Auswahl (Absturz).
      // Nach dem Vergrößern des Gesprächsspeichers wählt wieder der Prozessor.
      var rechengang = wahlAufGrafik && temperatur > 0 && !waechter.anders && entwurf == nil ? try kette() : nil
      var angehaengt: OpaquePointer?
      var rechengangVorbei = false
      /// Der Speicher ist fast voll und ließ sich nicht vergrößern.
      var knapp = false
      defer {
        // Erst abhängen, dann freigeben.
        if let angehaengt, angehaengt == lauf { _ = llama_set_sampler(lauf, 0, nil) }
        if let rechengang { llama_sampler_free(rechengang) }
      }
      // Das Lesen der Frage darf nicht beim ersten Token mitzählen.
      if messen { llama_synchronize(lauf) }

      let chatml = modell.chatml != nil
      let kanalAuf = zeichen(chatml ? "<think>" : "<|channel>")
      let kanalZu = zeichen(chatml ? "</think>" : "<channel|>")
      let rundeZu = zeichen("<turn|>")
      // Manche Versuchsmodelle beenden die Antwort mit einem Zeichen, das die Datei nicht als Ende führt.
      let eigenesEnde = modell.chatml.flatMap { zeichen($0.zu.trimmingCharacters(in: .whitespacesAndNewlines)) }
      let (aufrufAuf, aufrufZu, antwortAuf) = (zeichen("<|tool_call>"), zeichen("<tool_call|>"), zeichen("<|tool_response>"))
      var pausiert = 0.0
      let beginn = ContinuousClock.now
      let nachgeladenVorher = Geraet.nachgeladen
      var ausbeute = Ausbeute()
      ausbeute.gedanken = gedanken
      var bytes: [UInt8] = []
      var roh: [UInt8]? = vorgabe.map { Array($0.utf8) }
      var denkt = denkt
      /// Vor den Gedanken steht noch eine Zeile mit dem Namen des Kanals.
      var kanalname = false
      var geprueft = gedanken.utf8.count
      var antwort = ""
      var schleifeGeprueft = 0
      /// Hält den Anfang der Antwort, solange er noch ein Werkzeugaufruf sein könnte.
      var sieb = Aufrufsieb(werkzeuge: werkzeuge)
      var anfang = ""
      // MTP rät mehrere Wörter auf einmal. Nicht mit den Strafen nach einer Schleife, die hängen
      // an jedem einzelnen Wort.
      var mtp = !waechter.anders && entwurf != nil
      var mtpBegonnen = false
      /// Von MTP schon gewählt. Alle bis auf das letzte sind auch schon gerechnet.
      var vorrat: [llama_token] = []
      let (geratenVorher, getroffenVorher) = (entwurf?.geraten ?? 0, entwurf?.getroffen ?? 0)

      while true {
        // Die Wartezeit zählt nicht zum Tempo.
        pausiert += Pause.gemeinsam.abwarten { Task.isCancelled || halt.angehalten }
        if Task.isCancelled || halt.angehalten {
          ausbeute.ende = .gestoppt
          break
        }
        if ausbeute.token >= hoechstens {
          ausbeute.ende = .abgeschnitten
          break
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
        let vorWahl = ContinuousClock.now
        let vorab = angehaengt != nil && llama_get_sampled_token_ith(lauf, -1) >= 0
        let ausVorrat = !vorrat.isEmpty
        let naechstes = ausVorrat ? vorrat.removeFirst() : llama_sampler_sample(vorab ? rechengang : wahl, lauf, -1)
        let gerechnet = ausVorrat && !vorrat.isEmpty
        // Nach dem ersten Wort: ab dem nächsten Rechengang wird dort gewählt.
        if angehaengt == nil, !rechengangVorbei, let kette = rechengang {
          if llama_set_sampler(lauf, 0, kette) {
            angehaengt = lauf
          } else {
            llama_sampler_free(kette)
            rechengang = nil
          }
        }
        let nachWahl = ContinuousClock.now
        mitschnitt?.append(contentsOf: stueck(naechstes, besonders: true))
        if messen {
          ausbeute.zeiten.wahl += vorWahl.duration(to: nachWahl) / .seconds(1)
          if vorab { ausbeute.zeiten.grafikwahl += 1 }
        }
        if naechstes == rundeZu || naechstes == eigenesEnde || (naechstes != aufrufZu && naechstes == antwortAuf)
          || llama_vocab_is_eog(woerter, naechstes) && naechstes != aufrufZu
        {
          break
        }
        ausbeute.token += 1
        if denkt { ausbeute.gedacht += 1 }

        var fertig = false
        if ausbeute.token <= 6 { anfang += String(decoding: stueck(naechstes, besonders: true), as: UTF8.self) }
        if !werkzeuge.isEmpty, naechstes == aufrufAuf {
          roh = []
        } else if roh != nil {
          if naechstes == aufrufZu {
            ausbeute.aufruf = String(decoding: roh ?? [], as: UTF8.self)
            fertig = true
          } else {
            roh?.append(contentsOf: stueck(naechstes, besonders: true))
          }
        } else if naechstes == kanalAuf {
          (denkt, kanalname, bytes) = (true, !chatml, [])
        } else if naechstes == kanalZu {
          if denkt { ausbeute.fertigGedacht = true }
          (denkt, kanalname, bytes) = (false, false, [])
        } else {
          bytes += stueck(naechstes, besonders: false)
          if kanalname, let umbruch = bytes.firstIndex(of: 10) {
            bytes.removeSubrange(...umbruch)
            kanalname = false
          }
          if !kanalname {
            var text = Self.ganzeZeichen(&bytes)
            // Manchmal fehlt das Anfangszeichen, dann stünde der Aufruf als Text in der Antwort.
            if !denkt, !ausbeute.schrieb {
              let (frei, aufruf) = sieb.nimm(text)
              if let aufruf {
                Protokoll.gemeinsam.schreiben("llama: Aufruf ohne Anfangszeichen, begann mit \(anfang.debugDescription)")
                roh = Array(aufruf.utf8)
              }
              text = frei
            }
            if !text.isEmpty {
              halt.textDa()
              if denkt {
                ausbeute.gedanken += text
                ereignis(.gedanke(text))
              } else {
                if ausbeute.erstesWortUm == nil { ausbeute.erstesWortUm = .now }
                ausbeute.schrieb = ausbeute.schrieb || text.contains { !$0.isWhitespace }
                antwort += text
                ereignis(.text(text))
              }
            }
          }
        }
        if ausbeute.token % 16 == 1 { ausbeute.ramSpitze = max(ausbeute.ramSpitze, Geraet.ram().jetzt) }
        // Keine feste Grenze für die Länge. Schluss ist erst, wenn der Platz wirklich aus ist.
        // Vergrößert wird erst hier, nach der Wortauswahl: Ein neuer Speicher hat noch nichts
        // gerechnet, aus ihm ließe sich kein Wort wählen (Absturz). Das Rechnen gleich darunter füllt ihn.
        if imSpeicher.count > platz - 768, !knapp, !gerechnet {
          // Vor dem Abbauen des alten Speichers abhängen.
          if angehaengt != nil { _ = llama_set_sampler(lauf, 0, nil) }
          (angehaengt, rechengangVorbei) = (nil, true)
          knapp = try !vergroessern(bisher: bisher)
        }
        if imSpeicher.count >= platz - 8 {
          ausbeute.ende = .abgeschnitten
          break
        }
        let vorRechnen = ContinuousClock.now
        if messen { ausbeute.zeiten.uebergabe += nachWahl.duration(to: vorRechnen) / .seconds(1) }
        do {
          // Im normalen Chat rät das Hilfsmodell nur beim Denken mit, beim Antworten pausiert es.
          let raetMit = mtp && !fertig && !gerechnet && (denkt || !modell.hilfeNurBeimDenken)
          if raetMit, !mtpBegonnen {
            mtp = entwurf?.beginnen(topK: modell.topK, topP: modell.topP, temperatur: temperatur) == true
            mtpBegonnen = true
          }
          if gerechnet {
            imSpeicher.append(naechstes)
          } else if raetMit, mtp, let neu = entwurf?.runde(erstes: naechstes, stelle: imSpeicher.count) {
            imSpeicher.append(naechstes)
            vorrat = neu
          } else {
            // Ging das Raten schief, bleibt es für diese Antwort aus. Nach einer Pause beginnt es neu.
            if raetMit { mtp = false } else { mtpBegonnen = false }
            try rechnen([naechstes])
          }
          bisher.append(.token([naechstes]))
        } catch Llamafehler.rechnen where versuche < 2 {
          versuche += 1
          (angehaengt, rechengangVorbei) = (nil, true)
          try neuAufbauen()
          bisher.append(.token([naechstes]))
          _ = try einlesen(bisher, marke: 0)
        }
        if messen {
          // Warten, bis die Grafikeinheit fertig ist, sonst landet die Zeit bei der Wortauswahl.
          llama_synchronize(lauf)
          ausbeute.zeiten.rechnen += vorRechnen.duration(to: .now) / .seconds(1)
          ausbeute.zeiten.token += 1
        }
        if fertig { break }
        // Nur bei sehr langen Antworten: dreht sich die KI im Kreis, ist Schluss.
        if !denkt, antwort.utf8.count > 8000, antwort.utf8.count - schleifeGeprueft >= 400 {
          schleifeGeprueft = antwort.utf8.count
          if Schleife.davor(antwort) != nil {
            ausbeute.ende = .abgeschnitten
            break
          }
        }
      }
      // Geraten, aber nicht mehr gebraucht: wieder aus dem Speicher.
      if entwurf != nil, Int(llama_memory_seq_pos_max(llama_get_memory(lauf), 0)) >= imSpeicher.count {
        _ = llama_memory_seq_rm(llama_get_memory(lauf), 0, llama_pos(imSpeicher.count), -1)
      }
      ausbeute.geraten = (entwurf?.geraten ?? 0) - geratenVorher
      ausbeute.getroffen = (entwurf?.getroffen ?? 0) - getroffenVorher
      // Ohne Schlusszeichen: trotzdem als Aufruf nehmen. Sonst war es doch nur Text.
      if ausbeute.aufruf == nil, ausbeute.ende == .fertig, ausbeute.eingriff == nil, let roh {
        ausbeute.aufruf = String(decoding: roh, as: UTF8.self)
      }
      // Manchmal kommt nur das Wort "websuche" und sonst nichts. Gemeint ist eine Suche zur Frage.
      if ausbeute.aufruf == nil, ausbeute.ende == .fertig, ausbeute.eingriff == nil, werkzeuge.contains("websuche"),
        sieb.zurueck.trimmingCharacters(in: .whitespacesAndNewlines) == "websuche"
      {
        Protokoll.gemeinsam.schreiben("llama: nur der Werkzeugname, suche nach der Frage")
        ausbeute.aufruf = Self.nurName
        sieb.verwerfen()
      }
      if !sieb.zurueck.isEmpty {
        ausbeute.schrieb = true
        ereignis(.text(sieb.zurueck))
      }
      ausbeute.denkt = denkt
      ausbeute.dauer = beginn.duration(to: .now) / .seconds(1) - pausiert
      ausbeute.nachgeladen = Geraet.nachgeladen - nachgeladenVorher
      ausbeute.ramSpitze = max(ausbeute.ramSpitze, Geraet.ram().jetzt)
      return ausbeute
    }

    private func stueck(_ token: llama_token, besonders: Bool) -> [UInt8] {
      var puffer = [CChar](repeating: 0, count: 256)
      let laenge = llama_token_to_piece(woerter, token, &puffer, Int32(puffer.count), 0, besonders)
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
      case .rechnen: "Beim Rechnen ist etwas schiefgegangen, vielleicht war das Gerät zu heiß."
      case .zuLang: "Das ist zu lang für einmal."
      }
    }
  }

  /// Liest aus den Meldungen von llama.cpp, wie groß der Gesprächsspeicher ist.
  private final class Speicherbericht: @unchecked Sendable {
    static let gemeinsam = Speicherbericht()
    private let sperre = NSLock()
    private var mib = 0.0

    private var grafik: [String] = []

    var bytes: Int64 { sperre.withLock { Int64(mib * 1_048_576) } }
    var grafikbericht: String { sperre.withLock { grafik.joined(separator: "\n") } }
    func leeren() { sperre.withLock { mib = 0 } }
    // Den Namen meldet Metal nur einmal beim Start, der bleibt.
    func grafikLeeren() { sperre.withLock { grafik.removeAll { !$0.contains("GPU name") } } }
    func lesen(_ zeile: String) {
      // Womit wirklich gerechnet wird: Gerät, Schichten auf der Grafikeinheit und wo die Gewichte liegen.
      if zeile.contains("GPU name") || zeile.contains("offloaded") && zeile.contains("layers")
        || zeile.contains("model buffer size")
      {
        let text = zeile.trimmingCharacters(in: .whitespacesAndNewlines)
        sperre.withLock { if grafik.count < 12, !grafik.contains(text) { grafik.append(text) } }
      }
      guard zeile.contains("KV buffer size"), let gleich = zeile.lastIndex(of: "=") else { return }
      let zahl = zeile[zeile.index(after: gleich)...].split(separator: " ").first
      if let wert = zahl.flatMap({ Double($0) }) { sperre.withLock { mib += wert } }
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
