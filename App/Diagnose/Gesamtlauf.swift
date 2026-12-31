// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import UIKit

/// Führt den Gesamttest aus, siehe App/Kern/Gesamttest.swift.
extension Pruefstand {
  private static let gesamtdatei = URL.applicationSupportDirectory.appending(path: "gesamttest.json")

  /// Der laufende oder zuletzt gemachte Test.
  var gesamt: Gesamttest.Stand { gesamtstand ?? Gesamttest.Stand() }

  /// Holt den gespeicherten Stand, einmal je App-Start.
  func gesamtLaden() {
    guard gesamtstand == nil, let daten = try? Data(contentsOf: Self.gesamtdatei) else { return }
    gesamtstand = try? JSONDecoder().decode(Gesamttest.Stand.self, from: daten)
  }

  private func merkeGesamt(_ stand: Gesamttest.Stand) {
    gesamtstand = stand
    // Eine eigene Datei: Antworten und Gedanken werden zu groß für die Einstellungen.
    try? JSONEncoder().encode(stand).write(to: Self.gesamtdatei, options: .atomic)
  }

  /// Alle geladenen Modelle, die Gemma-Fassungen zuerst.
  var gesamtModelle: [Modelllager] {
    (betrieb.mtpPaare.map(\.modell) + betrieb.versuchslager.filter { lager in
      !betrieb.mtpPaare.contains { $0.modell === lager }
    }).filter { $0.stand == .bereit }
  }

  func gesamtAngabe(_ lager: Modelllager) -> Gesamttest.Modellangabe {
    let chatml = lager.modell.chatml
    let denkweisen: [Bool] =
      if let chatml { chatml.schaltbar ? [false, true] : [chatml.denktImmer] } else { [false, true] }
    let paar = (betrieb.mtpPaare + betrieb.versuchsPaare).first { $0.modell === lager }
    return .init(
      kennung: lager.modell.kennung, name: lager.modell.name, denkweisen: denkweisen,
      hatMTP: paar?.hilfe.stand == .bereit, hatStufen: lager.modell.tensorfold == nil)
  }

  /// Beginnt von vorn.
  func gesamtTesten(_ lager: [Modelllager], _ auswahl: Gesamttest.Auswahl) {
    guard laeuft == nil else { return }
    var stand = Gesamttest.Stand(auswahl: auswahl)
    stand.plan = Gesamttest.plan(lager.map { gesamtAngabe($0) }, auswahl, genauigkeit: betrieb.genauigkeit)
    merkeGesamt(stand)
    gesamtWeiter()
  }

  /// Macht da weiter, wo der Test unterbrochen wurde.
  func gesamtWeiter() {
    guard laeuft == nil, !gesamt.fertig, !gesamt.plan.isEmpty else { return }
    laeuft = "Bereitet vor"
    aufgabe = Task {
      UIApplication.shared.isIdleTimerDisabled = true
      UIDevice.current.isBatteryMonitoringEnabled = true
      var stand = gesamt
      stand.aufraeumen()
      do {
        while !stand.fertig {
          let schritt = stand.plan[stand.laeufe.count]
          // Bei der höchsten Stufe beendet iOS sonst womöglich die App.
          while ProcessInfo.processInfo.thermalState == .critical {
            laeuft = "\(Geraetename.derAmSatzanfang) ist zu heiß, Pause"
            try await Task.sleep(for: .seconds(10))
          }
          stand.beginnen()
          merkeGesamt(stand)
          let was = "Lauf \(stand.laeufe.count + 1) von \(stand.plan.count): \(Gesamttest.kurzname(schritt.name)), "
            + "\(schritt.aufgabe), \(schritt.denken ? "mit" : "ohne") Denken"
            + (schritt.mtp.map { $0 ? ", mit MTP" : ", ohne MTP" } ?? "")
          laeuft = was
          let lauf = try await gesamtLauf(schritt, was)
          try Task.checkCancellation()
          stand.eintragen(lauf)
          merkeGesamt(stand)
          Protokoll.gemeinsam.schreiben("Gesamttest \(was): \(lauf.tempo.map(Gesamttest.zahl) ?? lauf.fehler ?? "-")")
        }
      } catch {
        // Von Hand abgebrochen: Der angefangene Lauf kommt beim Weitermachen noch einmal.
        (stand.offen, stand.versuche) = (nil, 0)
        merkeGesamt(stand)
        Protokoll.gemeinsam.schreiben("Gesamttest abgebrochen: \(error)")
      }
      (betrieb.mtpVorgabe, betrieb.genauigkeitVorgabe) = (nil, nil)
      await betrieb.entladen(alles: true)
      await betrieb.versuchen(nil)
      UIApplication.shared.isIdleTimerDisabled = false
      laeuft = nil
      betrieb.vorladen()
    }
  }

  private func gesamtLauf(_ schritt: Gesamttest.Schritt, _ was: String) async throws -> Gesamttest.Lauf {
    var lauf = Gesamttest.Lauf(schritt: schritt)
    guard let lager = gesamtModelle.first(where: { $0.modell.kennung == schritt.modell }),
      let aufgabe = (Gesamttest.aufgaben + Gesamttest.wissen).first(where: { $0.name == schritt.aufgabe })
    else {
      lauf.fehler = "Das Modell ist nicht mehr da"
      return lauf
    }
    (betrieb.mtpVorgabe, betrieb.genauigkeitVorgabe) = (schritt.mtp ?? false, schritt.genauigkeit)
    await betrieb.versuchen(lager)
    var auftrag = Auftrag(
      chat: UUID(), frage: Nachricht(rolle: .ich, text: aufgabe.frage),
      anweisung: Anweisungstext.fertig([], eigene: "", fuer: lager.modell))
    (auftrag.denken, auftrag.hoechstens) = (schritt.denken, Gesamttest.token(denken: schritt.denken))
    lauf.waermeStart = Geraet.waerme
    (lauf.laedt, lauf.akkuStart) = (Geraet.laedt, Geraet.akku)
    let gesammelt = Textsammler()
    do {
      let fertig = auftrag
      let antwort = try await betrieb.dran("Gesamttest", .klein) {
        laeuft = was
      } _: { ki in
        await ki.verwerfen()
        return try await ki.antworten(fertig, ausfuehren: { _ in "" }) { gesammelt.nehmen($0) }
      }
      lauf.ende =
        switch antwort.ende {
        case .fertig: "fertig"
        case .gestoppt: "gestoppt"
        case .abgeschnitten: "abgeschnitten"
        }
      // TensorFold meldet das Ende nicht selbst.
      if lauf.ende == "fertig", antwort.messung.map({ $0.token >= fertig.hoechstens }) == true {
        lauf.ende = "abgeschnitten"
      }
      if let messung = antwort.messung {
        lauf.messung = messung.zeile
        lauf.tempo = messung.tokenProSekunde
        lauf.erstesWort = messung.bisErstesWort
        (lauf.token, lauf.gedacht) = (messung.token, messung.gedacht)
        (lauf.geraten, lauf.getroffen) = (messung.mtpGeraten, messung.mtpGetroffen)
      }
      // Sonst stünde unter "mit MTP" ein Wert, bei dem das Hilfsmodell gar nicht lief.
      if schritt.mtp == true, lauf.geraten == 0 { lauf.fehler = "Das Hilfsmodell hat nicht mitgerechnet" }
    } catch {
      try Task.checkCancellation()
      lauf.fehler = error.localizedDescription
    }
    lauf.antwort = gesammelt.text
    lauf.gedanken = gesammelt.gedanken
    (lauf.waermeEnde, lauf.akkuEnde) = (Geraet.waerme, Geraet.akku)
    lauf.laedt = lauf.laedt || Geraet.laedt
    return lauf
  }
}
