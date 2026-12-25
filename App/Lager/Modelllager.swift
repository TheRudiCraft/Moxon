import Foundation
import Network
import Observation
import UIKit

/// Besorgt die Dateien der KI (Download oder Import) und weiß, ob sie da sind.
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

  enum Netz { case keins, wlan, mobil }

  let modell = Modell.klein
  private(set) var stand: Stand = .fehlt
  private(set) var geladen: Int64 = 0
  /// Bytes pro Sekunde über die letzten Sekunden.
  private(set) var tempo: Double = 0
  private(set) var netz: Netz = .wlan
  private(set) var fehler: String?
  /// Darf der laufende Download Mobilfunk oder einen Hotspot benutzen?
  private(set) var mobilErlaubt = false

  /// Hier liegen die fertigen Dateien.
  var ordner: URL { Ordner.modelle.appending(path: modell.kennung) }

  @ObservationIgnored private let teilordner: Teilordner
  @ObservationIgnored private var lader: Stuecklader!
  @ObservationIgnored private let netzbeobachter = NWPathMonitor()
  @ObservationIgnored private var messpunkte: [(zeit: Date, bytes: Int64)] = []

  /// Merkt sich über Neustarts hinweg, dass ein Download laufen soll. Der Wert sagt, womit.
  private static let merkerDownload = "download"

  init() {
    teilordner = Teilordner(
      ordner: Ordner.modelle.appending(path: modell.kennung + ".teil"), dateien: modell.dateien)
    let einstellungen = URLSessionConfiguration.background(
      withIdentifier: (Bundle.main.bundleIdentifier ?? "app") + ".download")
    einstellungen.isDiscretionary = false
    einstellungen.sessionSendsLaunchEvents = true
    einstellungen.httpMaximumConnectionsPerHost = 4
    lader = Stuecklader(
      adressen: modell.dateien.map(modell.adresse), kennung: modell.kennung, teilordner: teilordner,
      einstellungen: einstellungen
    ) { [weak self] ereignis in
      DispatchQueue.main.async { MainActor.assumeIsolated { self?.verarbeiten(ereignis) } }
    }

    netzbeobachter.pathUpdateHandler = { [weak self] pfad in
      let netz: Netz = pfad.status != .satisfied ? .keins : pfad.isExpensive ? .mobil : .wlan
      DispatchQueue.main.async { MainActor.assumeIsolated { self?.netz = netz } }
    }
    netzbeobachter.start(queue: DispatchQueue(label: "Netz"))

    geladen = lader.vorhandeneBytes
    if FileManager.default.fileExists(atPath: ordner.path) {
      stand = .bereit
    } else if let merker = UserDefaults.standard.string(forKey: Self.merkerDownload) {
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
    guard Geraet.speicherFrei > modell.bytes - geladen + 300_000_000 else {
      fehler = Dateipruefung.Fehler.keinPlatz.errorDescription
      return
    }
    self.mobilErlaubt = mobilErlaubt
    UserDefaults.standard.set(mobilErlaubt ? "mobil" : "wlan", forKey: Self.merkerDownload)
    messpunkte = []
    tempo = 0
    stand = .laedt
    Protokoll.gemeinsam.schreiben("Download startet bei \(geladen.alsGroesse), Netz \(netz)")
    lader.starten(mobilfunk: mobilErlaubt)
  }

  func pausieren() {
    guard stand == .laedt else { return }
    UserDefaults.standard.removeObject(forKey: Self.merkerDownload)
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

  /// Nur für die Testseite. Die KI muss vorher entladen sein.
  func loeschen() {
    try? FileManager.default.removeItem(at: ordner)
    lader.verwerfen()
    geladen = 0
    stand = .fehlt
    Protokoll.gemeinsam.schreiben("KI-Dateien gelöscht")
  }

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
      UserDefaults.standard.removeObject(forKey: Self.merkerDownload)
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
          stand = .bereit
        } else {
          stand = .pausiert
          lader.setzen(dateien: kaputt, erledigt: false)
          melden(Dateipruefung.Fehler.beschaedigt)
        }
      } catch {
        stand = .pausiert
        melden(error)
      }
      UserDefaults.standard.removeObject(forKey: Self.merkerDownload)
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
