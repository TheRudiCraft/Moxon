// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import Observation

/// Die Antwort, die gerade entsteht, so wie man sie sieht.
@MainActor
@Observable
final class Laufend {
  enum Phase: Equatable {
    /// Eine andere Antwort ist noch dran.
    case wartet
    /// Die KI wird erst geladen.
    case startet
    case bild
    case liest
    case denkt
    case werkzeug(String)
    case schreibt

    var text: String {
      switch self {
      case .wartet: "Gleich dran"
      case .startet: "Wacht auf"
      case .bild: "Sieht sich das Bild an"
      case .liest: "Liest"
      case .denkt: "Denkt nach"
      case .werkzeug(let was): was
      case .schreibt: "Schreibt"
      }
    }

    var regung: Gestalt.Regung {
      switch self {
      case .wartet, .startet, .bild, .liest, .denkt: .denkt
      case .werkzeug: .sucht
      case .schreibt: .schreibt
      }
    }
  }

  /// Kennung der Nachricht im Chat.
  let id: UUID
  var phase = Phase.wartet
  private(set) var bloecke: [Textaufbau.Block] = []
  private(set) var gedanken = ""
  private(set) var gedankenbloecke: [Textaufbau.Block] = []
  private(set) var denkdauer: Double?
  private(set) var schritte: [Schritt] = []
  /// Was die App selbst unter die Antwort schreibt, nach dem Einzelprüfen.
  var fussnote: String?
  private(set) var quellen: [Quelle] = []
  /// Wartet auf ein Ja oder Nein, zum Beispiel für einen Termin.
  private(set) var vorschlag: Vorschlag?

  @ObservationIgnored let puffer = Antwortpuffer()
  @ObservationIgnored var ende = Antwortende.fertig
  @ObservationIgnored var vonHandGestoppt = false
  @ObservationIgnored var rechnet = false
  @ObservationIgnored private var gezeigt = 0
  /// So lange wurde bisher Text für die Anzeige aufbereitet, für den Tempo-Vergleich.
  @ObservationIgnored private(set) var aufbereitet = 0.0
  @ObservationIgnored private var denktSeit: ContinuousClock.Instant?

  init(_ id: UUID) { self.id = id }

  // MARK: Text

  /// Holt den Text aus der KI ab und zeigt ihn gleichmäßig an. Die KI liefert stoßweise, deshalb
  /// läuft die Anzeige ein kleines Stück hinterher und holt sanft auf.
  func anzeigen() async {
    while !Task.isCancelled {
      let (text, neueGedanken) = (puffer.text, puffer.gedanken)
      if text.count < gezeigt {
        // Die KI hat von vorn angefangen.
        gezeigt = 0
        bloecke = []
      }
      if neueGedanken.count != gedanken.count {
        if denktSeit == nil { denktSeit = .now }
        if case .werkzeug = phase {} else if text.isEmpty { phase = .denkt }
        gedanken = neueGedanken
        gedankenbloecke = await zerlegen(neueGedanken)
      }
      if !text.isEmpty {
        gedankenBeenden()
        if case .werkzeug = phase {} else { phase = .schreibt }
        let rest = text.count - gezeigt
        if rest > 0 {
          gezeigt += min(rest, max(2, Int((Double(rest) * 0.3).rounded(.up))))
          let neue = await zerlegen(String(text.prefix(gezeigt)))
          if neue != bloecke { bloecke = neue }
        }
      }
      try? await Task.sleep(for: .milliseconds(45))
    }
  }

  /// Zeigt den Rest, bevor die fertige Nachricht an die Stelle tritt.
  func ausschreiben() async {
    gedankenBeenden()
    for _ in 0..<12 where gezeigt < puffer.text.count && !puffer.text.isEmpty {
      try? await Task.sleep(for: .milliseconds(40))
    }
  }

  private func zerlegen(_ text: String) async -> [Textaufbau.Block] {
    let (neue, sekunden) = await Task.detached(priority: .userInitiated) {
      let beginn = ContinuousClock.now
      let bloecke = Textaufbau.bloecke(text, offen: true)
      return (bloecke, beginn.duration(to: .now) / .seconds(1))
    }.value
    aufbereitet += sekunden
    return neue
  }

  private func gedankenBeenden() {
    guard let denktSeit, denkdauer == nil else { return }
    denkdauer = denktSeit.duration(to: .now) / .seconds(1)
  }

  func vonVorn() {
    puffer.leeren()
    gezeigt = 0
    bloecke = []
    gedanken = ""
    gedankenbloecke = []
    denkdauer = nil
    denktSeit = nil
    schritte = []
    quellen = []
    fussnote = nil
  }

  // MARK: Werkzeuge

  /// Läuft, während die KI wartet.
  func ausfuehren(_ aufruf: Werkzeugaufruf, _ plugins: Pluginverwaltung, _ lage: Pluginlage) async -> String {
    rechnet = false
    let beginn = ContinuousClock.now
    let schritt = Schritt(plugin: plugins.plugin(fuer: aufruf.werkzeug)?.kennung ?? "", text: "")
    schritte.append(schritt)
    let ergebnis = await plugins.ausfuehren(aufruf, lage)
    if let stelle = schritte.firstIndex(where: { $0.id == schritt.id }) {
      schritte[stelle].stand = ergebnis.geklappt ? .fertig : .fehler
      schritte[stelle].dauer = beginn.duration(to: .now) / .seconds(1)
      if schritte[stelle].text.isEmpty { schritte.remove(at: stelle) }
    }
    for quelle in ergebnis.quellen where !quellen.contains(where: { $0.adresse == quelle.adresse }) {
      quellen.append(quelle)
    }
    phase = .liest
    rechnet = true
    return ergebnis.text
  }

  /// Ein Plugin sagt, was es gerade tut.
  func melden(_ text: String) {
    phase = .werkzeug(text)
    if !schritte.isEmpty { schritte[schritte.count - 1].text = text }
  }

  func fragen(_ vorschlag: Vorschlag) async -> Bool {
    if vonHandGestoppt { return false }
    self.vorschlag = vorschlag
    defer { self.vorschlag = nil }
    return await vorschlag.warten()
  }
}

/// Nimmt an, was die KI liefert, bis die Oberfläche es abholt.
final class Antwortpuffer: @unchecked Sendable {
  private let sperre = NSLock()
  private var gesammelt = ""
  private var gedacht = ""

  var text: String { sperre.withLock { gesammelt } }
  var gedanken: String { sperre.withLock { gedacht } }

  func annehmen(_ ereignis: Ereignis) {
    sperre.withLock {
      switch ereignis {
      case .text(let stueck): gesammelt += stueck
      case .gedanke(let stueck): gedacht += stueck
      case .gedankenNeu(let alles): gedacht = alles
      case .vonVorn:
        gesammelt = ""
        gedacht = ""
      }
    }
  }

  func leeren() { annehmen(.vonVorn) }
}

/// Etwas, das erst nach einem Ja passiert, etwa ein neuer Termin.
@MainActor
@Observable
final class Vorschlag: Identifiable {
  let symbol: String
  let titel: String
  /// Zum Beispiel Zeit und Ort.
  let zeilen: [String]
  let ja: String
  @ObservationIgnored private var antwort: Bool?
  @ObservationIgnored private var wartet: CheckedContinuation<Bool, Never>?

  init(symbol: String, titel: String, zeilen: [String], ja: String) {
    self.symbol = symbol
    self.titel = titel
    self.zeilen = zeilen
    self.ja = ja
  }

  func warten() async -> Bool {
    if let antwort { return antwort }
    return await withCheckedContinuation { wartet = $0 }
  }

  func antworten(_ ja: Bool) {
    guard antwort == nil else { return }
    antwort = ja
    wartet?.resume(returning: ja)
    wartet = nil
  }
}
