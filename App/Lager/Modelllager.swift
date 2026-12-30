// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import Observation

/// Besorgt die Dateien eines Modells (Download oder Import) und weiß, ob sie da sind.
@MainActor
@Observable
final class Modelllager {
  enum Stand: Equatable {
    case fehlt
    case laedt
    case pausiert
    case prueft
    case importiert
    case bereit
  }

  let modell: Modell
  private(set) var stand: Stand = .fehlt
  private(set) var geladen: Int64 = 0
  /// Bytes pro Sekunde über die letzten Sekunden.
  private(set) var tempo: Double = 0
  private(set) var fehler: String?
  /// Darf der laufende Download Mobilfunk oder einen Hotspot benutzen?
  private(set) var mobilErlaubt = false

  /// Wird gerufen, wenn ein Download oder Import fertig geworden ist.
  @ObservationIgnored var fertig: (() -> Void)?
  /// Wird gerufen, wenn die Dateien gelöscht wurden.
  @ObservationIgnored var geloescht: (() -> Void)?

  /// Hier liegen die fertigen Dateien.
  var ordner: URL { Ordner.modelle.appending(path: modell.kennung) }

  @ObservationIgnored private let teilordner: Teilordner
  @ObservationIgnored private var lader: Stuecklader!
  @ObservationIgnored private var messpunkte: [(zeit: Date, bytes: Int64)] = []

  /// Merkt sich über Neustarts hinweg, dass ein Download laufen soll. Der Wert sagt, womit.
  @ObservationIgnored private let merkerDownload: String

  /// Unter diesem Namen meldet iOS der App, dass ein Download fertig ist.
  /// Gesetzt, solange nach einem Download der gespeicherte Start noch nicht vorbereitet ist.
  static func merkerVorbereiten(_ modell: Modell) -> String { "vorbereiten.\(modell.kennung)" }

  static func sitzungsname(_ modell: Modell) -> String {
    (Bundle.main.bundleIdentifier ?? "app") + ".download" + modell.lagerzusatz
  }

  init(_ modell: Modell) {
    self.modell = modell
    merkerDownload = "download" + modell.lagerzusatz
    teilordner = Teilordner(
      ordner: Ordner.modelle.appending(path: modell.kennung + ".teil"), dateien: modell.dateien)
    let einstellungen = URLSessionConfiguration.background(withIdentifier: Self.sitzungsname(modell))
    einstellungen.isDiscretionary = false
    einstellungen.sessionSendsLaunchEvents = true
    einstellungen.httpMaximumConnectionsPerHost = 4
    lader = Stuecklader(
      adressen: modell.dateien.map(modell.adresse), kennung: modell.kennung, teilordner: teilordner,
      einstellungen: einstellungen
    ) { [weak self] ereignis in
      DispatchQueue.main.async { MainActor.assumeIsolated { self?.verarbeiten(ereignis) } }
    }

    geladen = lader.vorhandeneBytes
    if FileManager.default.fileExists(atPath: ordner.path) {
      stand = .bereit
    } else if let merker = UserDefaults.standard.string(forKey: merkerDownload) {
      // Kurz warten: iOS meldet zuerst, was fertig wurde, während die App zu war.
      stand = .laedt
      mobilErlaubt = merker == "mobil"
      Task {
        try? await Task.sleep(for: .seconds(1.5))
        if stand == .laedt { lader.starten(mobilfunk: mobilErlaubt) }
      }
    } else if geladen > 0 {
      stand = .pausiert
    }
  }

  func laden(mobilErlaubt: Bool) {
    fehler = nil
    guard Geraet.speicherFrei > modell.bytes - geladen + modell.zusatzPlatz + 300_000_000 else {
      fehler = Dateipruefung.Fehler.keinPlatz.errorDescription
      return
    }
    self.mobilErlaubt = mobilErlaubt
    UserDefaults.standard.set(mobilErlaubt ? "mobil" : "wlan", forKey: merkerDownload)
    messpunkte = []
    tempo = 0
    stand = .laedt
    Protokoll.gemeinsam.schreiben("Download \(modell.stufe.name) startet bei \(geladen.alsGroesse), Netz \(Netz.gemeinsam.stand)")
    lader.starten(mobilfunk: mobilErlaubt)
  }

  /// Holt eine kleine Zusatzdatei von selbst, wenn sie noch ganz fehlt.
  func nachladen(mobilErlaubt: Bool) {
    guard stand == .fehlt else { return }
    #if !targetEnvironment(simulator)
      laden(mobilErlaubt: mobilErlaubt)
    #endif
  }

  func pausieren() {
    guard stand == .laedt else { return }
    UserDefaults.standard.removeObject(forKey: merkerDownload)
    stand = .pausiert
    lader.pausieren()
    Protokoll.gemeinsam.schreiben("Download pausiert bei \(geladen.alsGroesse)")
  }

  /// Nimmt an, was passt. Fehlt danach noch etwas, geht es mit "Weiter" aus dem Netz.
  func importieren(_ auswahl: [URL]) {
    guard [.fehlt, .pausiert, .laedt].contains(stand) else { return }
    pausieren()
    fehler = nil
    let vorher = stand
    stand = .importiert
    Protokoll.gemeinsam.schreiben("Import startet")
    Task { [teilordner] in
      do {
        let gefunden = try await Task.detached(priority: .userInitiated) {
          try Dateipruefung.importieren(auswahl, in: teilordner)
        }.value
        Protokoll.gemeinsam.schreiben("Import fertig, \(gefunden.count) von \(modell.dateien.count) Dateien")
        stand = .pausiert
        lader.setzen(dateien: gefunden, erledigt: true)
      } catch {
        melden(error)
        stand = vorher
      }
    }
  }

  /// Zwischen 0 und 1.
  var anteil: Double { Double(geladen) / Double(max(1, modell.bytes)) }

  /// Die KI muss vorher entladen sein.
  func loeschen() {
    try? FileManager.default.removeItem(at: ordner)
    Chatstand.alleLoeschen()
    lader.verwerfen()
    geladen = 0
    stand = .fehlt
    Protokoll.gemeinsam.schreiben("KI-Dateien gelöscht")
    geloescht?()
  }

  #if targetEnvironment(simulator)
    /// Die Attrappe braucht keine Dateien.
    func vortaeuschen(_ stand: Stand, geladen: Int64 = 0) {
      self.stand = stand
      self.geladen = geladen
    }
  #endif

  func appWirdVerlassen() { lader.verlassen() }

  func appIstZurueck() {
    messpunkte = []
    lader.zurueck()
  }

  func hintergrundEreignisse(fertig: @escaping @Sendable () -> Void) {
    lader.hintergrundEreignisse(fertig: fertig)
  }

  private func verarbeiten(_ ereignis: Stuecklader.Ereignis) {
    switch ereignis {
    case .fortschritt(let bytes):
      guard stand == .laedt || stand == .pausiert else { return }
      geladen = bytes
      tempoMessen()
      // Nach einem Import kann schon alles da sein.
      if stand == .pausiert, bytes == modell.bytes { uebernehmen() }
    case .vollstaendig:
      guard stand == .laedt else { return }
      uebernehmen()
    case .fehler(let grund):
      guard stand == .laedt else { return }
      UserDefaults.standard.removeObject(forKey: merkerDownload)
      stand = .pausiert
      switch grund {
      case .keinPlatz: fehler = Dateipruefung.Fehler.keinPlatz.errorDescription
      case .abgebrochen: fehler = "Der Download hat nicht geklappt. Tippe auf Weiter."
      }
      Protokoll.gemeinsam.schreiben("Download gescheitert: \(grund)")
    }
  }

  private func uebernehmen() {
    stand = .prueft
    Protokoll.gemeinsam.schreiben("Alles da, Prüfsummen werden verglichen")
    Task { [teilordner, ordner] in
      do {
        let kaputt = try await Task.detached(priority: .userInitiated) {
          let kaputt = try Dateipruefung.beschaedigte(in: teilordner)
          if kaputt.isEmpty { try teilordner.abschliessen(als: ordner) }
          return kaputt
        }.value
        if kaputt.isEmpty {
          Protokoll.gemeinsam.schreiben("Prüfsummen stimmen")
          lader.verwerfen()
          UserDefaults.standard.set(true, forKey: Self.merkerVorbereiten(modell))
          stand = .bereit
          fertig?()
        } else {
          stand = .pausiert
          lader.setzen(dateien: kaputt, erledigt: false)
          melden(Dateipruefung.Fehler.beschaedigt)
        }
      } catch {
        stand = .pausiert
        melden(error)
      }
      UserDefaults.standard.removeObject(forKey: merkerDownload)
    }
  }

  private func melden(_ grund: Error) {
    fehler =
      (grund as? Dateipruefung.Fehler)?.errorDescription ?? "Das hat nicht geklappt. Versuch es noch einmal."
    Protokoll.gemeinsam.schreiben("Fehler bei den KI-Dateien: \(grund)")
  }

  private func tempoMessen() {
    let jetzt = Date()
    messpunkte.append((jetzt, geladen))
    messpunkte.removeAll { jetzt.timeIntervalSince($0.zeit) > 6 }
    guard let erster = messpunkte.first, jetzt.timeIntervalSince(erster.zeit) > 1 else { return }
    tempo = max(0, Double(geladen - erster.bytes) / jetzt.timeIntervalSince(erster.zeit))
  }
}
