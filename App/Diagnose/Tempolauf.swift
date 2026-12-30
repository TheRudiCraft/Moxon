// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import Metal
import UIKit

/// Führt den Vergleich zweier Genauigkeiten aus: beide Dateien einer Stufe, abwechselnd, jeder Lauf dreimal.
extension Pruefstand {
  func tempo(_ aufgabe: Tempotest.Aufgabe, _ einstellung: Tempotest.Einstellung = .init()) -> [Tempotest.Lauf] {
    tempolaeufe[einstellung.name(aufgabe)] ?? []
  }

  func tempoTesten(_ art: Tempotest.Aufgabe, _ einstellung: Tempotest.Einstellung = .init(), frage: String) {
    guard laeuft == nil else { return }
    laeuft = "Bereitet vor"
    let name = einstellung.name(art)
    let einstellung = einstellung.fuer(art)
    tempolaeufe[name] = []
    aufgabe = Task {
      UIApplication.shared.isIdleTimerDisabled = true
      await normal {
        // Beide Fassungen ohne MTP-Hilfsmodell, sonst trägt nur die jetzige dessen Speicher.
        betrieb.mtpVorgabe = false
        do {
          switch art {
          case .zug: try await zugLaeufe(name, einstellung, frage)
          case .kontext: try await kontextLaeufe(name, einstellung)
          case .fragen:
            try await fragenLaeufe(name, einstellung, Testfrage.alle, teil: "20 Fragen")
          case .deutsch:
            let aufgaben = Tempotest.deutschfragen.map { Testfrage(text: $0, brauchtSuche: false) }
            try await fragenLaeufe(name, einstellung, aufgaben, teil: "Deutsch")
          }
        } catch {
          Protokoll.gemeinsam.schreiben("Tempo-Vergleich abgebrochen: \(error)")
        }
        betrieb.vergleicht = false
        betrieb.mtpVorgabe = nil
        betrieb.messvorgabe = nil
        zeigt = nil
        await betrieb.entladen(alles: true)
      }
      UIApplication.shared.isIdleTimerDisabled = false
      laeuft = nil
      betrieb.vorladen()
    }
  }

  private func eintragen(_ lauf: Tempotest.Lauf, _ name: String) {
    tempolaeufe[name, default: []].append(lauf)
    sichern(tempolaeufe[name] ?? [], name)
    CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication)
  }

  /// Wartet, bis das iPhone wieder normal warm ist, sonst höchstens vier Minuten. Ob es geklappt hat,
  /// steht bei jedem Lauf dabei.
  func kaltWerden(hoechstens: Int = 240) async throws {
    await betrieb.entladen(alles: true)
    for sekunde in 0..<hoechstens {
      let kalt = ProcessInfo.processInfo.thermalState == .nominal
      if sekunde >= 10, kalt { break }
      laeuft = kalt ? "Pause, noch \(10 - sekunde) s" : "Wartet, bis \(Geraetename.der) abgekühlt ist"
      UIApplication.shared.isIdleTimerDisabled = true
      try await Task.sleep(for: .seconds(1))
    }
    try Task.checkCancellation()
  }

  /// Lädt die Fassung frisch und lässt sie kurz warm laufen, ungemessen. Beim ersten Mal baut die
  /// Grafikeinheit sonst noch ihre Programme.
  private func bereitmachen(_ variante: Tempotest.Variante, _ stufe: Modell.Stufe, _ was: String) async throws {
    betrieb.vergleicht = variante != .q4
    _ = try await betrieb.dran("Tempo, lädt", stufe) {
      laeuft = "\(was), läuft sich warm"
    } _: { ki in
      try await ki.nebenbei("Sag nur: Hallo", hoechstens: 8)
    }
  }

  private nonisolated static func grafikspeicher() -> Int64 {
    Int64(MTLCreateSystemDefaultDevice()?.currentAllocatedSize ?? 0)
  }

  private func zugLaeufe(_ name: String, _ einstellung: Tempotest.Einstellung, _ frage: String) async throws {
    // Beide Fassungen bekommen dieselben Treffer, auch wenn das Netz gerade anders antwortet.
    let vorrat = Suchvorrat()
    let werkzeuge = einstellung.werkzeuge ? plugins.werkzeuge(dateien: []) : []
    let stufe = einstellung.paar.stufe
    for (variante, nummer) in Tempotest.reihenfolge(einstellung.paar) {
      let was = "\(variante.name), Lauf \(nummer) von \(Tempotest.laeufe)"
      try await kaltWerden()
      try await bereitmachen(variante, stufe, was)
      let ladezeit = betrieb.ladezeit
      // Mit und ohne Anzeige abwechselnd zuerst.
      for anzeige in nummer % 2 == 1 ? [true, false] : [false, true] {
        var lauf = Tempotest.Lauf(variante: variante, teil: anzeige ? "Mit Anzeige" : "Ohne Anzeige", nummer: nummer)
        lauf[.laden] = ladezeit
        lauf.waermeStart = Geraet.waerme
        var auftrag = Auftrag(
          chat: UUID(), frage: Nachricht(rolle: .ich, text: frage),
          anweisung: Anweisungstext.fertig(werkzeuge, eigene: "", fuer: einstellung.paar.modell(variante)),
          werkzeuge: werkzeuge, aufrufe: Schritte.aufrufe)
        (auftrag.messen, auftrag.wahlAufGrafik) = (true, einstellung.aufGrafik)
        auftrag.denken = einstellung.denken
        let laufend = Laufend(UUID())
        // So viel Platz wie in einem neuen Chat.
        let lage = Pluginlage(
          frage: frage,
          zeichen: Gedaechtnis.platzFuerWerkzeug(
            belegt: Gedaechtnis.schaetzung(vorspann: auftrag) + Gedaechtnis.schaetzung(auftrag.frage),
            kontext: 32_768),
          dateien: [], melden: { laufend.melden($0) }, bestaetigen: { _ in false }, merker: Suchmerker())
        let benutzt = Merkliste()
        let ausfuehren = ausfuehrer(frage, laufend, lage, vorrat: vorrat, benutzt: benutzt)
        let (puffer, fertig) = (laufend.puffer, auftrag)
        zeigt = anzeige ? laufend : nil
        let zeigen = anzeige ? Task { await laufend.anzeigen() } : nil
        defer { zeigen?.cancel() }
        let spitzen = messer()
        defer { spitzen.aufgabe.cancel() }
        do {
          var beginn = ContinuousClock.now
          let antwort = try await betrieb.dran("Tempo, Zug-Aufgabe", stufe) {
            beginn = .now
            laeuft = "\(was), \(anzeige ? "mit" : "ohne") Anzeige"
          } _: { ki in
            await ki.verwerfen()
            return try await ki.antworten(fertig, ausfuehren: ausfuehren) { puffer.annehmen($0) }
          }
          // Ohne die Zeit fürs Suchen, die hängt am Netz und fällt nur beim ersten Lauf an.
          lauf[.dauer] = max(0, beginn.duration(to: .now) / .seconds(1) - benutzt.sekunden)
          if einstellung.werkzeuge { lauf[.aufrufe] = Double(benutzt.alle.count) }
          if anzeige { await laufend.ausschreiben() }
          if let messung = antwort.messung {
            lauf.dazu(messung)
            lauf[.tempo] = messung.tokenProSekunde
            lauf[.erstesWort] = max(0, messung.bisErstesWort - benutzt.sekunden)
            lauf[.gespraech] = messung.kv > 0 ? Double(messung.kv) : nil
            lauf.geraet = messung.geraet
            if anzeige, messung.token > 0 { lauf[.aufbereiten] = laufend.aufbereitet * 1000 / Double(messung.token) }
          }
          if antwort.ende != .fertig { lauf.fehler = "Die Antwort ist unvollständig" }
        } catch {
          try Task.checkCancellation()
          lauf.fehler = error.localizedDescription
        }
        lauf[.ram] = Double(spitzen.ram.hoechster)
        lauf[.grafik] = Double(spitzen.grafik.hoechster)
        lauf.waermeEnde = Geraet.waerme
        let gesucht = benutzt.alle.map { "[\($0.zeile)]\n" }.joined()
        lauf.antworten = [.init(frage: frage, text: gesucht + Reintext.kopieren(puffer.text))]
        if frage == Tempotest.zugfrage, lauf.fehler == nil {
          lauf[.richtig] = Tempotest.zugRichtig(puffer.text) ? 1 : 0
        }
        try Task.checkCancellation()
        eintragen(lauf, name)
        zeigt = nil
      }
    }
  }

  private func messer() -> (ram: Spitzenmesser, grafik: Spitzenmesser, aufgabe: Task<Void, Never>) {
    let (ram, grafik) = (Spitzenmesser(), Spitzenmesser { Self.grafikspeicher() })
    let aufgabe = Task.detached {
      while !Task.isCancelled {
        ram.messen()
        grafik.messen()
        try? await Task.sleep(for: .milliseconds(50))
      }
    }
    return (ram, grafik, aufgabe)
  }

  private func kontextLaeufe(_ name: String, _ einstellung: Tempotest.Einstellung) async throws {
    for groesse in Kontexttest.groessen {
      for (variante, nummer) in Tempotest.reihenfolge(einstellung.paar) {
        try await kaltWerden()
        betrieb.vergleicht = variante != .q4
        betrieb.messvorgabe = .init(kontext: groesse, genauigkeit: betrieb.genauigkeit)
        var ergebnis = Kontexttest.Ergebnis(groesse: groesse)
        var lauf = Tempotest.Lauf(variante: variante, teil: ergebnis.name, nummer: nummer)
        lauf.waermeStart = Geraet.waerme
        let spitzen = messer()
        defer { spitzen.aufgabe.cancel() }
        var messung: Antwortmessung?
        await messen(&ergebnis, einstellung.paar.stufe) {
          ($0.messen, $0.wahlAufGrafik, $0.denken) = (true, einstellung.aufGrafik, einstellung.denken)
        } gemessen: {
          messung = $0
        }
        betrieb.messvorgabe = nil
        try Task.checkCancellation()
        lauf.waermeEnde = Geraet.waerme
        lauf.fehler = ergebnis.fehler
        if let messung {
          lauf.dazu(messung)
          lauf.geraet = messung.geraet
        }
        lauf[.tempo] = ergebnis.tokenProSekunde
        if ergebnis.fehler == nil {
          lauf[.erstesWort] = ergebnis.bisErstesWort
          lauf[.dauer] = ergebnis.antwortzeit
          lauf[.gespraech] = (ergebnis.kv ?? 0) > 0 ? Double(ergebnis.kv ?? 0) : nil
          for (wert, gefunden) in zip([Tempotest.Wert.anfang, .mitte, .ende], ergebnis.gefunden) {
            lauf[wert] = gefunden ? 1 : 0
          }
          lauf[.notizen] = ergebnis.notizen.map(Double.init)
          lauf[.folge] = ergebnis.folgeRichtig.map { $0 ? 1 : 0 }
        }
        lauf[.laden] = ergebnis.ladezeit
        lauf[.ram] = Double(ergebnis.ramSpitze)
        lauf[.grafik] = Double(spitzen.grafik.hoechster)
        lauf.antworten = [.init(frage: "Fragen zum Text", text: ergebnis.antwort ?? "")]
        if let folge = ergebnis.folgeAntwort { lauf.antworten.append(.init(frage: Kontexttest.folgefrage, text: folge)) }
        eintragen(lauf, name)
      }
    }
  }

  private func fragenLaeufe(
    _ name: String, _ einstellung: Tempotest.Einstellung, _ fragen: [Testfrage], teil: String
  ) async throws {
    let vorrat = Suchvorrat()
    let stufe = einstellung.paar.stufe
    for (variante, nummer) in Tempotest.reihenfolge(einstellung.paar) {
      let was = "\(variante.name), Lauf \(nummer) von \(Tempotest.laeufe)"
      try await kaltWerden()
      try await bereitmachen(variante, stufe, was)
      var lauf = Tempotest.Lauf(variante: variante, teil: teil, nummer: nummer)
      lauf[.laden] = betrieb.ladezeit
      lauf.waermeStart = Geraet.waerme
      let spitzen = messer()
      defer { spitzen.aufgabe.cancel() }
      var (token, schreibdauer, dauer, entschieden, aufrufe) = (0, 0.0, 0.0, 0, 0)
      var ersteWoerter: [Double] = []
      for (stelle, frage) in fragen.enumerated() {
        laeuft = "\(was), Frage \(stelle + 1) von \(fragen.count)"
        let (ergebnis, messung) = await stellen(
          frage, stufe,
          einstellen: { ($0.messen, $0.wahlAufGrafik, $0.denken) = (true, einstellung.aufGrafik, einstellung.denken) },
          vorrat: vorrat)
        try Task.checkCancellation()
        if let messung {
          lauf.dazu(messung)
          if messung.tokenProSekunde != nil {
            token += messung.token
            schreibdauer += messung.schreibdauer
          }
          lauf.geraet = messung.geraet
          // Nach einer Suche hängt das erste Wort am Netz, deshalb zählen nur Fragen ohne.
          if ergebnis.aufrufe?.isEmpty != false { ersteWoerter.append(messung.bisErstesWort) }
          if let kv = messung.kv > 0 ? Double(messung.kv) : nil { lauf[.gespraech] = kv }
        }
        dauer += max(0, ergebnis.sekunden - ergebnis.suchzeit)
        aufrufe += ergebnis.aufrufe?.count ?? 0
        if ergebnis.richtigEntschieden { entschieden += 1 }
        let gesucht = (ergebnis.aufrufe ?? []).map { "[\($0.zeile)]\n" }.joined()
        lauf.antworten.append(
          .init(frage: frage.text, text: gesucht + Reintext.kopieren(ergebnis.antwort) + (ergebnis.fehler.map { " (\($0))" } ?? "")))
      }
      lauf[.tempo] = schreibdauer > 0 ? Double(token) / schreibdauer : nil
      lauf[.dauer] = dauer
      lauf[.erstesWort] = Tempotest.mitte(ersteWoerter)
      // Nur bei den 20 Fragen geht es darum, ob richtig gesucht wurde.
      if fragen == Testfrage.alle { lauf[.entschieden] = Double(entschieden) }
      lauf[.aufrufe] = Double(aufrufe)
      lauf[.ram] = Double(spitzen.ram.hoechster)
      lauf[.grafik] = Double(spitzen.grafik.hoechster)
      lauf.waermeEnde = Geraet.waerme
      eintragen(lauf, name)
    }
  }
}
