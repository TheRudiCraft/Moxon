// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import Metal
import Observation
import UIKit

/// Führt den Kontext-Test und die 20 Fragen aus. Läuft weiter, wenn man die Testseite schließt.
@MainActor
@Observable
final class Pruefstand {
  /// Was gerade läuft, zum Beispiel "16K, liest". `nil`, wenn nichts läuft.
  var laeuft: String?
  /// Die Antwort, die beim Tempo-Vergleich gerade mit Anzeige entsteht.
  var zeigt: Laufend?
  /// Ergebnisse des Tempo-Vergleichs, siehe Tempolauf.swift.
  var tempolaeufe: [String: [Tempotest.Lauf]] = [:]
  /// Ergebnisse des Kerne-Tests je Modell, siehe Kernlauf.swift.
  var kernlaeufe: [String: [Kerntest.Lauf]] = [:]
  var kernpruefungen: [String: [Kerntest.Pruefung]] = [:]
  /// Stand des Gesamttests, siehe Gesamtlauf.swift.
  var gesamtstand: Gesamttest.Stand?
  /// Ergebnisse je Stufe und Technik, damit MLX und llama.cpp nebeneinander stehen bleiben.
  private var kontexte: [String: [Kontexttest.Ergebnis]] = [:]
  private var antworten: [String: [Testfrage.Ergebnis]] = [:]
  private var vergleiche: [String: Vergleich] = [:]
  /// Bei welcher Größe die App beim letzten Mal abgestürzt ist.
  private(set) var abgestuerztBei: String?

  @ObservationIgnored let betrieb: KIBetrieb
  @ObservationIgnored let plugins: Pluginverwaltung
  @ObservationIgnored var aufgabe: Task<Void, Never>?
  @ObservationIgnored private let ablage = UserDefaults.standard

  private static let merker = "kontexttest.laeuft"

  init(betrieb: KIBetrieb, plugins: Pluginverwaltung) {
    self.betrieb = betrieb
    self.plugins = plugins
    for technik in Modell.Technik.allCases {
      for stufe in Modell.Stufe.allCases {
        let schluessel = Self.schluessel(stufe, technik)
        for genauigkeit in Modell.Genauigkeit.allCases {
          let name = Self.kontextname(stufe, technik, genauigkeit)
          kontexte[name] = lesen("kontexttest." + name) ?? []
        }
        antworten[schluessel] = lesen(Self.fragenname(schluessel)) ?? []
        vergleiche[schluessel] = lesen("vergleich." + schluessel)
      }
    }
    for aufgabe in Tempotest.Aufgabe.allCases {
      for einstellung in Tempotest.Einstellung.alle(aufgabe) {
        let name = einstellung.name(aufgabe)
        tempolaeufe[name] = lesen(name) ?? []
      }
    }
    nachAbsturz()
  }

  func kontext(
    _ stufe: Modell.Stufe, _ technik: Modell.Technik, _ genauigkeit: Modell.Genauigkeit = .voll
  ) -> [Kontexttest.Ergebnis] {
    kontexte[Self.kontextname(stufe, technik, genauigkeit)] ?? []
  }

  private static func kontextname(
    _ stufe: Modell.Stufe, _ technik: Modell.Technik, _ genauigkeit: Modell.Genauigkeit
  ) -> String {
    schluessel(stufe, technik) + (genauigkeit == .voll ? "" : "." + genauigkeit.rawValue)
  }

  func fragen(_ stufe: Modell.Stufe, _ technik: Modell.Technik) -> [Testfrage.Ergebnis] {
    antworten[Self.schluessel(stufe, technik)] ?? []
  }

  func vergleich(_ stufe: Modell.Stufe, _ technik: Modell.Technik) -> Vergleich? {
    vergleiche[Self.schluessel(stufe, technik)]
  }

  /// MLX behält die alten Namen, so bleiben frühere Ergebnisse erhalten.
  private static func schluessel(_ stufe: Modell.Stufe, _ technik: Modell.Technik) -> String {
    technik == .mlx ? stufe.rawValue : "\(stufe.rawValue).\(technik.rawValue)"
  }

  private static func fragenname(_ schluessel: String) -> String {
    schluessel == Modell.Stufe.klein.rawValue ? "testfragen" : "testfragen." + schluessel
  }

  /// Rechnet mit der gewählten Technik und stellt danach die alte wieder ein.
  func mit(_ technik: Modell.Technik, _ stufe: Modell.Stufe, _ arbeit: () async -> Void) async {
    let vorher = betrieb.wahl[stufe]
    // Tests laufen nie mit einem Versuchsmodell.
    await betrieb.versuchen(nil)
    await betrieb.waehlen(technik, fuer: stufe, merken: false)
    await arbeit()
    await betrieb.waehlen(vorher, fuer: stufe, merken: false)
  }

  /// Steht der Merker noch da, hat iOS die App mitten im Test beendet.
  private func nachAbsturz() {
    guard let merker = ablage.string(forKey: Self.merker) else { return }
    ablage.removeObject(forKey: Self.merker)
    let teile = merker.split(separator: "|")
    guard teile.count >= 2, let stufe = Modell.Stufe(rawValue: String(teile[0])), let groesse = Int(teile[1])
    else { return }
    let technik = teile.count > 2 ? Modell.Technik(rawValue: String(teile[2])) ?? .mlx : .mlx
    let genauigkeit = teile.count > 3 ? Modell.Genauigkeit(rawValue: String(teile[3])) ?? .voll : .voll
    var ergebnis = Kontexttest.Ergebnis(groesse: groesse)
    ergebnis.genauigkeit = genauigkeit.rawValue
    ergebnis.fehler = "Die App ist dabei abgestürzt, vermutlich zu wenig RAM"
    eintragen(ergebnis, stufe, technik, genauigkeit)
    abgestuerztBei = "\(stufe.name), \(ergebnis.name)"
  }

  func abbrechen() { aufgabe?.cancel() }

  // MARK: Kontext-Test

  func kontextTesten(
    _ stufe: Modell.Stufe, _ technik: Modell.Technik, _ genauigkeit: Modell.Genauigkeit = .voll,
    _ groessen: [Int] = Kontexttest.groessen
  ) {
    guard laeuft == nil else { return }
    laeuft = "Bereitet vor"
    abgestuerztBei = nil
    for groesse in groessen {
      kontexte[Self.kontextname(stufe, technik, genauigkeit)]?.removeAll { $0.groesse == groesse }
    }
    aufgabe = Task {
      await mit(technik, stufe) {
      do {
        for (nummer, groesse) in groessen.enumerated() {
          if nummer > 0 { try await abkuehlen() }
          var ergebnis = Kontexttest.Ergebnis(groesse: groesse)
          ergebnis.genauigkeit = genauigkeit.rawValue
          laeuft = "\(ergebnis.name), lädt"
          ablage.set("\(stufe.rawValue)|\(groesse)|\(technik.rawValue)|\(genauigkeit.rawValue)", forKey: Self.merker)
          // Gleich auf den Speicher schreiben, sonst weiß die App nach einem Absturz nichts davon.
          CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication)
          await betrieb.entladen(alles: true)
          betrieb.messvorgabe = .init(kontext: groesse, genauigkeit: genauigkeit)
          await messen(&ergebnis, stufe)
          betrieb.messvorgabe = nil
          await betrieb.entladen(alles: true)
          ablage.removeObject(forKey: Self.merker)
          eintragen(ergebnis, stufe, technik, genauigkeit)
          try Task.checkCancellation()
        }
      } catch is CancellationError {
      } catch {
        Protokoll.gemeinsam.schreiben("Kontext-Test abgebrochen: \(error)")
      }
      }
      betrieb.messvorgabe = nil
      ablage.removeObject(forKey: Self.merker)
      UIApplication.shared.isIdleTimerDisabled = false
      laeuft = nil
      betrieb.vorladen()
    }
  }

  /// Der Text steht wirklich im Chat, die Größe ist also nicht nur eingestellt. Jede Größe fängt
  /// mit anderen Worten an, damit die KI nichts vom letzten Mal wiederverwenden kann.
  private nonisolated static func auftrag(absaetze: Int, chat: UUID = UUID()) -> Auftrag {
    let frage = Kontexttest.ganzeFrage(absaetze: absaetze)
    var auftrag = Auftrag(
      chat: chat,
      frage: Nachricht(
        rolle: .ich, text: "Heft mit \(absaetze) Notizen:\n\(Kontexttest.text(absaetze: absaetze))\n\n\(frage)"),
      anweisung: "Du beantwortest Fragen zu einem Text auf Deutsch.")
    auftrag.reserve = Kontexttest.reserve
    return auftrag
  }

  func messen(
    _ ergebnis: inout Kontexttest.Ergebnis, _ stufe: Modell.Stufe, einstellen: (inout Auftrag) -> Void = { _ in },
    gemessen: (Antwortmessung) -> Void = { _ in }
  ) async {
    // Der Höchstwert beim Lesen zählt, nicht nur der am Ende.
    let spitze = Spitzenmesser()
    let messer = Task.detached {
      while !Task.isCancelled {
        spitze.messen()
        try? await Task.sleep(for: .milliseconds(50))
      }
    }
    defer { messer.cancel() }
    let (puffer, name, groesse) = (Antwortpuffer(), ergebnis.name, ergebnis.groesse)
    var beginn = ContinuousClock.now
    do {
      // Die Länge wird mit der geladenen KI wirklich gezählt, nicht geschätzt.
      let (absaetze, token) = try await betrieb.dran("Kontext-Test \(name), zählt", stufe) {
        laeuft = "\(name), zählt den Text"
      } _: { ki in
        guard
          let absaetze = await Kontexttest.absaetze(
            hoechstens: groesse - Kontexttest.frei, zaehlen: { await ki.zaehlen(Self.auftrag(absaetze: $0)) })
        else { throw Antriebsfehler.nichtGeladen }
        return (absaetze, await ki.zaehlen(Self.auftrag(absaetze: absaetze)))
      }
      ergebnis.testtext = token
      var vorbereitet = Self.auftrag(absaetze: absaetze)
      einstellen(&vorbereitet)
      let erste = vorbereitet
      let antwort = try await betrieb.dran("Kontext-Test \(name)", stufe) {
        beginn = .now
        laeuft = "\(name), liest und antwortet"
      } _: { ki in
        try await ki.antworten(erste) { _ in "" } ereignis: {
          puffer.annehmen($0)
        }
      }
      ergebnis.antwortzeit = beginn.duration(to: .now) / .seconds(1)
      if let messung = antwort.messung {
        ergebnis.gelesen = messung.gelesen
        ergebnis.bisErstesWort = messung.bisErstesWort
        ergebnis.tokenProSekunde = messung.tokenProSekunde
        ergebnis.kv = messung.kv
        betrieb.merken(messung, art: "Kontext-Test \(name)", ende: antwort.ende)
        gemessen(messung)
      } else {
        ergebnis.fehler = "Abgebrochen, bevor die Antwort fertig war"
      }
      ergebnis.gefunden = Kontexttest.gefunden(puffer.text)
      ergebnis.notizen = Kontexttest.notizenRichtig(puffer.text, absaetze: absaetze)
      ergebnis.antwort = Reintext.kopieren(puffer.text)
      if antwort.messung != nil {
        laeuft = "\(name), Folgefrage"
        var folge = erste
        folge.verlauf = [erste.frage, Nachricht(rolle: .ki, text: puffer.text)]
        folge.frage = Nachricht(rolle: .ich, text: Kontexttest.folgefrage)
        let (auftrag, folgetext) = (folge, Antwortpuffer())
        let zweite = try await betrieb.dran("Kontext-Test \(name), Folgefrage", stufe) { ki in
          try await ki.antworten(auftrag) { _ in "" } ereignis: { folgetext.annehmen($0) }
        }
        if let messung = zweite.messung {
          ergebnis.folgeRichtig = Kontexttest.gefunden(folgetext.text)[0]
          ergebnis.folgeAntwort = Reintext.kopieren(folgetext.text)
          ergebnis.folgeGelesen = messung.gelesen
          ergebnis.folgeBehalten = messung.wiederverwendet
          ergebnis.folgeErstesWort = messung.bisErstesWort
        }
      }
    } catch {
      ergebnis.fehler = error is CancellationError ? "Abgebrochen" : error.localizedDescription
    }
    ergebnis.ladezeit = betrieb.ladezeit ?? 0
    ergebnis.ramSpitze = spitze.hoechster
    ergebnis.ramGrenze = Geraet.ramGrenze
    ergebnis.waerme = Geraet.waerme
  }

  /// Kurze Pause, bei Hitze länger. Sonst misst man nur noch, wie stark iOS bremst.
  func abkuehlen() async throws {
    for sekunde in 0..<120 {
      let heiss = ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
      if sekunde >= 15, !heiss { return }
      laeuft = heiss ? "Pause, \(Geraetename.der) ist heiß" : "Pause, noch \(15 - sekunde) s"
      UIApplication.shared.isIdleTimerDisabled = true
      try await Task.sleep(for: .seconds(1))
    }
  }

  private func eintragen(
    _ ergebnis: Kontexttest.Ergebnis, _ stufe: Modell.Stufe, _ technik: Modell.Technik,
    _ genauigkeit: Modell.Genauigkeit
  ) {
    var liste = kontext(stufe, technik, genauigkeit).filter { $0.groesse != ergebnis.groesse } + [ergebnis]
    liste.sort { $0.groesse < $1.groesse }
    let name = Self.kontextname(stufe, technik, genauigkeit)
    kontexte[name] = liste
    sichern(liste, "kontexttest." + name)
    CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication)
  }

  // MARK: MLX gegen llama.cpp

  struct Vergleich: Equatable, Codable {
    let technik: Modell.Technik
    var ladezeit: Double?
    var erstesWort: Double?
    var tokenProSekunde: Double?
    var token = 0
    /// Höchstwert dessen, was iOS der App anrechnet.
    var ramSpitze: Int64 = 0
    /// Höchstwert des Speichers, den die Grafikeinheit belegt hat.
    var grafik: Int64 = 0
    /// Um so viel ist der freie Speicher höchstens gesunken.
    var verbraucht: Int64 = 0
    var antwort = ""
    var fehler: String?
    var frage: String?
    var waerme: String?
  }

  /// Stellt dieselbe Frage mit jeder gewählten Technik, jedes Mal frisch geladen.
  func vergleichen(_ stufe: Modell.Stufe, _ techniken: [Modell.Technik], frage: String) {
    guard laeuft == nil else { return }
    laeuft = "Bereitet vor"
    for technik in techniken { vergleiche[Self.schluessel(stufe, technik)] = nil }
    aufgabe = Task {
      for (nummer, technik) in techniken.enumerated() where !Task.isCancelled {
        let schluessel = Self.schluessel(stufe, technik)
        var ergebnis = Vergleich(technik: technik, frage: frage)
        if betrieb.dateien(stufe, technik)?.stand != .bereit {
          ergebnis.fehler = "Dateien nicht geladen, das geht auf der Testseite"
        } else {
          if nummer > 0 { try? await abkuehlen() }
          if Task.isCancelled { break }
          laeuft = "\(technik.name), lädt"
          // Stürzt die App jetzt ab, steht das beim nächsten Start hier.
          ergebnis.fehler = "Die App ist dabei beendet worden, vermutlich zu wenig RAM"
          sichern(ergebnis, "vergleich." + schluessel)
          CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication)
          await mit(technik, stufe) { ergebnis = await vergleichslauf(stufe, technik, frage: frage) }
        }
        vergleiche[schluessel] = ergebnis
        sichern(ergebnis, "vergleich." + schluessel)
      }
      UIApplication.shared.isIdleTimerDisabled = false
      laeuft = nil
    }
  }

  private func vergleichslauf(_ stufe: Modell.Stufe, _ technik: Modell.Technik, frage: String) async -> Vergleich {
    var ergebnis = Vergleich(technik: technik, frage: frage)
    await betrieb.entladen()
    let (spitze, grafik) = (Spitzenmesser(), Spitzenmesser { Int64(MTLCreateSystemDefaultDevice()?.currentAllocatedSize ?? 0) })
    let freiVorher = Geraet.ramFrei
    let frei = Spitzenmesser { freiVorher - Geraet.ramFrei }
    let messer = Task.detached {
      while !Task.isCancelled {
        spitze.messen()
        grafik.messen()
        frei.messen()
        try? await Task.sleep(for: .milliseconds(50))
      }
    }
    defer { messer.cancel() }
    let puffer = Antwortpuffer()
    let auftrag = Auftrag(
      chat: UUID(), frage: Nachricht(rolle: .ich, text: frage),
      anweisung: Anweisungstext.fertig([], eigene: "", fuer: betrieb.aktiv(stufe)?.modell ?? stufe.modell))
    do {
      let antwort = try await betrieb.dran("Vergleich \(technik.name)", stufe) {
        laeuft = "\(technik.name), antwortet"
      } _: { ki in
        try await ki.antworten(auftrag) { _ in "" } ereignis: { puffer.annehmen($0) }
      }
      ergebnis.ladezeit = betrieb.ladezeit
      if let messung = antwort.messung {
        ergebnis.erstesWort = messung.bisErstesWort
        ergebnis.tokenProSekunde = messung.tokenProSekunde
        ergebnis.token = messung.token
        betrieb.merken(messung, art: "Vergleich \(technik.name)", ende: antwort.ende)
      }
      // Eine Antwort, die nicht zu Ende ging, darf nicht wie eine fertige aussehen.
      switch antwort.ende {
      case .fertig: if antwort.messung == nil { ergebnis.fehler = "Abgebrochen" }
      case .gestoppt: ergebnis.fehler = "Abgebrochen, die Antwort ist unvollständig"
      case .abgeschnitten: ergebnis.fehler = "Abgeschnitten, die Antwort ist unvollständig"
      }
    } catch {
      let grund = error is CancellationError ? "" : " \(error.localizedDescription)"
      ergebnis.fehler = "Abgebrochen, die Antwort ist unvollständig.\(grund)"
    }
    ergebnis.waerme = Geraet.waerme
    spitze.messen()
    grafik.messen()
    frei.messen()
    ergebnis.ramSpitze = spitze.hoechster
    ergebnis.grafik = grafik.hoechster
    ergebnis.verbraucht = frei.hoechster
    ergebnis.antwort = Reintext.kopieren(puffer.text)
    return ergebnis
  }

  // MARK: 20 Fragen

  /// Stellt jede Frage in einem frischen Chat, mit denselben Plugins und Regeln wie sonst auch.
  func fragenStellen(_ stufe: Modell.Stufe, _ technik: Modell.Technik, _ auswahl: [Testfrage] = Testfrage.alle) {
    guard laeuft == nil else { return }
    let schluessel = Self.schluessel(stufe, technik)
    antworten[schluessel] = []
    laeuft = "Bereitet vor"
    aufgabe = Task {
      await mit(technik, stufe) {
        for (nummer, frage) in auswahl.enumerated() where !Task.isCancelled {
          laeuft = "Frage \(nummer + 1) von \(auswahl.count)"
          antworten[schluessel]?.append(await stellen(frage, stufe).ergebnis)
          sichern(fragen(stufe, technik), Self.fragenname(schluessel))
        }
      }
      laeuft = nil
    }
  }

  /// Mit `vorrat` bekommt jede Frage beim zweiten Mal dieselben Suchergebnisse wie beim ersten.
  func stellen(
    _ frage: Testfrage, _ stufe: Modell.Stufe, einstellen: (inout Auftrag) -> Void = { _ in },
    vorrat: Suchvorrat? = nil
  ) async -> (ergebnis: Testfrage.Ergebnis, messung: Antwortmessung?) {
    let (laufend, plugins) = (Laufend(UUID()), plugins)
    let werkzeuge = plugins.werkzeuge(dateien: [])
    let nachricht = Nachricht(rolle: .ich, text: frage.text)
    var vorbereitet = Auftrag(
      chat: UUID(), frage: nachricht,
      anweisung: Anweisungstext.fertig(werkzeuge, eigene: "", fuer: betrieb.aktiv(stufe)?.modell ?? stufe.modell),
      werkzeuge: werkzeuge,
      aufrufe: Schritte.aufrufe)
    einstellen(&vorbereitet)
    let auftrag = vorbereitet
    // So viel Platz wie in einem neuen Chat.
    let modell = betrieb.lager[stufe]?.modell ?? stufe.modell
    let lage = Pluginlage(
      frage: frage.text,
      zeichen: Gedaechtnis.platzFuerWerkzeug(
        belegt: Gedaechtnis.schaetzung(vorspann: auftrag) + Gedaechtnis.schaetzung(nachricht),
        kontext: modell.technik == .llama ? max(modell.kontext, 32_768) : modell.kontext),
      dateien: [], melden: { laufend.melden($0) }, bestaetigen: { _ in false },
      merker: Suchmerker())
    let benutzt = Merkliste()
    let ausfuehren = ausfuehrer(frage.text, laufend, lage, vorrat: vorrat, benutzt: benutzt)
    var (beginn, fehler) = (ContinuousClock.now, String?.none)
    var messung: Antwortmessung?
    do {
      let ergebnis = try await betrieb.dran("Testfrage", stufe) { beginn = .now } _: { ki in
        try await ki.antworten(auftrag, ausfuehren: ausfuehren) { laufend.puffer.annehmen($0) }
      }
      if ergebnis.ende == .gestoppt { fehler = "abgebrochen" }
      messung = ergebnis.messung
      if let messung { betrieb.merken(messung, art: "Testfrage", ende: ergebnis.ende) }
    } catch {
      fehler = error is CancellationError ? "abgebrochen" : error.localizedDescription
    }
    let ergebnis = Testfrage.Ergebnis(
      frage: frage.text, brauchtSuche: frage.brauchtSuche, werkzeuge: benutzt.alle.map(\.werkzeug),
      sekunden: beginn.duration(to: .now) / .seconds(1),
      suchzeit: laufend.schritte.compactMap(\.dauer).reduce(0, +),
      antwort: laufend.puffer.text.trimmingCharacters(in: .whitespacesAndNewlines), fehler: fehler,
      aufrufe: benutzt.alle)
    return (ergebnis, messung)
  }

  /// Führt in den Tests die Werkzeuge wie im Chat aus. Mit `vorrat` bekommt dieselbe Frage beim
  /// zweiten Mal dieselben Ergebnisse wie beim ersten.
  func ausfuehrer(
    _ frage: String, _ laufend: Laufend, _ lage: Pluginlage, vorrat: Suchvorrat?, benutzt: Merkliste
  ) -> @Sendable (Werkzeugaufruf) async -> String {
    let plugins = plugins
    return { aufruf in
      let beginn = ContinuousClock.now
      // Rechnen nie aus dem Vorrat, die Rechnung kann jedes Mal eine andere sein.
      let platz = aufruf.werkzeug == "rechner" ? nil : "\(frage)|\(aufruf.werkzeug)|\(benutzt.alle.count)"
      let ergebnis: String
      if let platz, let alt = vorrat?[platz] {
        ergebnis = alt
      } else {
        ergebnis = await laufend.ausfuehren(aufruf, plugins, lage)
        if let platz { vorrat?[platz] = ergebnis }
      }
      benutzt.dazu(
        .init(werkzeug: aufruf.werkzeug, angaben: aufruf.angaben, ergebnis: ergebnis),
        sekunden: beginn.duration(to: .now) / .seconds(1))
      return ergebnis
    }
  }

  // MARK: Speichern

  func lesen<Wert: Decodable>(_ name: String) -> Wert? {
    ablage.data(forKey: name).flatMap { try? JSONDecoder().decode(Wert.self, from: $0) }
  }

  func sichern(_ wert: some Encodable, _ name: String) {
    ablage.set(try? JSONEncoder().encode(wert), forKey: name)
  }
}

final class Spitzenmesser: @unchecked Sendable {
  private let sperre = NSLock()
  private var wert = Int64.min
  private let lesen: () -> Int64
  init(_ lesen: @escaping () -> Int64 = { Geraet.ram().jetzt }) { self.lesen = lesen }
  var hoechster: Int64 { sperre.withLock { max(0, wert) } }
  func messen() {
    let jetzt = lesen()
    sperre.withLock { wert = max(wert, jetzt) }
  }
}

final class Merkliste: @unchecked Sendable {
  private let sperre = NSLock()
  private var liste: [Testfrage.Aufruf] = []
  private var zeit = 0.0
  var alle: [Testfrage.Aufruf] { sperre.withLock { liste } }
  /// So lange haben die Werkzeuge zusammen gebraucht.
  var sekunden: Double { sperre.withLock { zeit } }
  func dazu(_ aufruf: Testfrage.Aufruf, sekunden: Double) {
    sperre.withLock {
      liste.append(aufruf)
      zeit += sekunden
    }
  }
}

/// Suchergebnisse, die sich beide Fassungen beim Tempo-Vergleich teilen.
final class Suchvorrat: @unchecked Sendable {
  private let sperre = NSLock()
  private var inhalt: [String: String] = [:]

  subscript(_ name: String) -> String? {
    get { sperre.withLock { inhalt[name] } }
    set { sperre.withLock { inhalt[name] = newValue } }
  }
}
