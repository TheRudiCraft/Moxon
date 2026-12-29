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

  func pruefungen(_ lager: Modelllager) -> [Kerntest.Pruefung] {
    let zweck = lager.modell.zweck
    return kernpruefungen[zweck] ?? lesen("kernpruefung." + zweck) ?? []
  }

  func kerneTesten(_ lager: Modelllager, alle: Bool) {
    guard laeuft == nil else { return }
    laeuft = "Bereitet vor"
    let zweck = lager.modell.zweck
    kernlaeufe[zweck] = []
    sichern([Kerntest.Lauf](), "kerntest." + zweck)
    kernpruefungen[zweck] = []
    sichern([Kerntest.Pruefung](), "kernpruefung." + zweck)
    aufgabe = Task {
      UIApplication.shared.isIdleTimerDisabled = true
      await betrieb.versuchen(lager)
      do {
        // Ein Lauf ohne Messung: Danach liegen die gebrauchten Experten im Zwischenspeicher von
        // iOS, sonst wäre der erste gemessene Lauf langsamer als alle anderen.
        let folge = Kerntest.reihenfolge(alle: alle)
        _ = try await kernlauf(lager, folge[folge.count - 1].einstellung, 0, "Aufwärmen")
        for (stelle, schritt) in folge.enumerated() {
          let was = "Lauf \(stelle + 1) von \(folge.count): \(schritt.einstellung.name)"
          let lauf = try await kernlauf(lager, schritt.einstellung, schritt.runde, was)
          try Task.checkCancellation()
          kernlaeufe[zweck, default: []].append(lauf)
          sichern(kernlaeufe[zweck] ?? [], "kerntest." + zweck)
          Protokoll.gemeinsam.schreiben(
            "Kerne-Test \(was), Schreiben \(lauf.schreiben.map(Kerntest.zahl) ?? "-"), Lesen \(lauf.lesen.map(Kerntest.zahl) ?? "-")")
        }
        // Die Qualität hängt am Gesprächsspeicher, nicht an den Kernen.
        for genauigkeit in Kerntest.stufen(alle: alle) {
          for frage in Kerntest.prueffragen {
            let pruefung = try await kernpruefung(lager, genauigkeit, frage)
            try Task.checkCancellation()
            kernpruefungen[zweck, default: []].append(pruefung)
            sichern(kernpruefungen[zweck] ?? [], "kernpruefung." + zweck)
          }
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
    let ergebnis = try await kernantwort(Kerntest.frage, hoechstens: Kerntest.token, was)
    lauf.antwort = ergebnis.antwort
    if let messung = ergebnis.messung {
      lauf.messung = messung.zeile
      lauf.schreiben = messung.tokenProSekunde
      // Mit Gedanken davor zählt die Zeit bis zum ersten Wort nicht mehr als Lesezeit.
      if messung.gedacht == 0, messung.bisErstesWort > 0 {
        lauf.lesen = Double(messung.gelesen) / messung.bisErstesWort
      }
    }
    lauf.fehler = ergebnis.fehler ?? (lauf.schreiben == nil ? "Keine Messung" : nil)
    lauf.waermeEnde = Geraet.waerme
    return lauf
  }

  /// Eine längere Antwort zum Ansehen, ohne Abkühlen: Hier zählt nicht das Tempo.
  private func kernpruefung(
    _ lager: Modelllager, _ genauigkeit: Modell.Genauigkeit, _ frage: (name: String, frage: String)
  ) async throws -> Kerntest.Pruefung {
    betrieb.messvorgabe = .init(kontext: lager.modell.kontext, genauigkeit: genauigkeit, kerne: 6)
    await betrieb.entladen(alles: true)
    let ergebnis = try await kernantwort(
      frage.frage, hoechstens: Kerntest.pruefToken, "Prüffrage \(frage.name), \(genauigkeit.name)")
    return Kerntest.Pruefung(
      genauigkeit: genauigkeit, name: frage.name, frage: frage.frage, antwort: ergebnis.antwort,
      messung: ergebnis.messung?.zeile, fehler: ergebnis.fehler)
  }

  private func kernantwort(
    _ frage: String, hoechstens: Int, _ was: String
  ) async throws -> (antwort: String, messung: Antwortmessung?, fehler: String?) {
    var auftrag = Auftrag(
      chat: UUID(), frage: Nachricht(rolle: .ich, text: frage),
      anweisung: Anweisungstext.fertig([], eigene: "", fuer: betrieb.aktiv(.klein)?.modell ?? Modell.Stufe.klein.modell))
    auftrag.hoechstens = hoechstens
    let gesammelt = Textsammler()
    do {
      let fertig = auftrag
      let antwort = try await betrieb.dran("Kerne-Test", .klein) {
        laeuft = was
      } _: { ki in
        await ki.verwerfen()
        return try await ki.antworten(fertig, ausfuehren: { _ in "" }) { gesammelt.nehmen($0) }
      }
      return (gesammelt.text, antwort.messung, nil)
    } catch {
      try Task.checkCancellation()
      return (gesammelt.text, nil, error.localizedDescription)
    }
  }
}

/// Fängt den Antworttext auf, der stückweise ankommt.
final class Textsammler: @unchecked Sendable {
  private let sperre = NSLock()
  private var inhalt = ""
  private var denkinhalt = ""

  var text: String { sperre.withLock { inhalt } }
  var gedanken: String { sperre.withLock { denkinhalt } }

  func nehmen(_ ereignis: Ereignis) {
    sperre.withLock {
      switch ereignis {
      case .text(let stueck): inhalt += stueck
      case .vonVorn: (inhalt, denkinhalt) = ("", "")
      case .gedanke(let stueck): denkinhalt += stueck
      case .gedankenNeu(let alles): denkinhalt = alles
      }
    }
  }
}
