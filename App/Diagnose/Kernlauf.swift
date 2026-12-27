// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import UIKit

/// Führt den Kerne-Test aus, siehe App/Kern/Kerntest.swift.
extension Pruefstand {
  func kerne(_ lager: Modelllager) -> [Kerntest.Lauf] {
    let zweck = lager.modell.zweck
    return kernlaeufe[zweck] ?? lesen("kerntest." + zweck) ?? []
  }

  func kerneTesten(_ lager: Modelllager) {
    guard laeuft == nil else { return }
    laeuft = "Bereitet vor"
    let zweck = lager.modell.zweck
    kernlaeufe[zweck] = []
    sichern([Kerntest.Lauf](), "kerntest." + zweck)
    aufgabe = Task {
      UIApplication.shared.isIdleTimerDisabled = true
      await betrieb.versuchen(lager)
      do {
        // Ein Lauf ohne Messung: Danach liegen die gebrauchten Experten im Zwischenspeicher von
        // iOS, sonst wäre der erste gemessene Lauf langsamer als alle anderen.
        _ = try await kernlauf(lager, Kerntest.einstellungen[Kerntest.einstellungen.count - 1], 0, "Aufwärmen")
        let folge = Kerntest.reihenfolge()
        for (stelle, schritt) in folge.enumerated() {
          let was = "Lauf \(stelle + 1) von \(folge.count): \(schritt.einstellung.name)"
          let lauf = try await kernlauf(lager, schritt.einstellung, schritt.runde, was)
          try Task.checkCancellation()
          kernlaeufe[zweck, default: []].append(lauf)
          sichern(kernlaeufe[zweck] ?? [], "kerntest." + zweck)
          Protokoll.gemeinsam.schreiben(
            "Kerne-Test \(was), Schreiben \(lauf.schreiben.map(Kerntest.zahl) ?? "-"), Lesen \(lauf.lesen.map(Kerntest.zahl) ?? "-")")
        }
      } catch {
        Protokoll.gemeinsam.schreiben("Kerne-Test abgebrochen: \(error)")
      }
      betrieb.messvorgabe = nil
      await betrieb.entladen(alles: true)
      await betrieb.versuchen(nil)
      UIApplication.shared.isIdleTimerDisabled = false
      laeuft = nil
      betrieb.vorladen()
    }
  }

  /// Ein Lauf: abkühlen lassen, das Modell mit dieser Einstellung frisch laden und die Frage
  /// beantworten. Die eigene Wahl unter "Rechnen" bleibt dabei unberührt.
  private func kernlauf(
    _ lager: Modelllager, _ einstellung: Kerntest.Einstellung, _ runde: Int, _ was: String
  ) async throws -> Kerntest.Lauf {
    betrieb.messvorgabe = .init(
      kontext: lager.modell.kontext, genauigkeit: einstellung.genauigkeit, kerne: einstellung.kerne)
    try await kaltWerden(hoechstens: 90)
    var lauf = Kerntest.Lauf(einstellung: einstellung, runde: runde)
    lauf.waermeStart = Geraet.waerme
    var auftrag = Auftrag(
      chat: UUID(), frage: Nachricht(rolle: .ich, text: Kerntest.frage),
      anweisung: Anweisungstext.fertig([], eigene: ""))
    auftrag.hoechstens = Kerntest.token
    do {
      let fertig = auftrag
      let antwort = try await betrieb.dran("Kerne-Test", .klein) {
        laeuft = was
      } _: { ki in
        await ki.verwerfen()
        return try await ki.antworten(fertig, ausfuehren: { _ in "" }) { _ in }
      }
      if let messung = antwort.messung {
        lauf.schreiben = messung.tokenProSekunde
        // Mit Gedanken davor zählt die Zeit bis zum ersten Wort nicht mehr als Lesezeit.
        if messung.gedacht == 0, messung.bisErstesWort > 0 {
          lauf.lesen = Double(messung.gelesen) / messung.bisErstesWort
        }
      }
      if lauf.schreiben == nil { lauf.fehler = "Keine Messung" }
    } catch {
      try Task.checkCancellation()
      lauf.fehler = error.localizedDescription
    }
    lauf.waermeEnde = Geraet.waerme
    return lauf
  }
}
