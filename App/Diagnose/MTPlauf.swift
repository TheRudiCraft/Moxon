// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import UIKit

/// Führt den MTP-Dauertest aus, siehe App/Kern/MTPtest.swift.
extension Pruefstand {
  typealias MTPpaar = (modell: Modelllager, hilfe: Modelllager)

  /// Je Modell und Aufgabe eigene Ergebnisse.
  private func mtpName(_ lager: Modelllager, _ aufgabe: MTPtest.Aufgabe) -> String {
    lager.modell.zweck + "." + aufgabe.rawValue
  }

  func mtpLaeufe(_ lager: Modelllager, _ aufgabe: MTPtest.Aufgabe) -> [MTPtest.Lauf] {
    let name = mtpName(lager, aufgabe)
    return mtplaeufe[name] ?? lesen("mtptest." + name) ?? []
  }

  func mtpTesten(_ paar: MTPpaar, _ art: MTPtest.Aufgabe) {
    guard laeuft == nil else { return }
    laeuft = "Bereitet vor"
    let name = mtpName(paar.modell, art)
    mtplaeufe[name] = []
    sichern([MTPtest.Lauf](), "mtptest." + name)
    aufgabe = Task {
      UIApplication.shared.isIdleTimerDisabled = true
      await betrieb.versuchen(paar.modell)
      do {
        // Beide Fassungen einmal ungemessen: Beim ersten Mal baut die Grafikeinheit noch ihre
        // Programme. Danach abkühlen, damit der Test bei beiden gleich beginnt.
        for mit in [false, true] {
          _ = try await mtpLauf(paar, art, mit: mit, was: "Läuft sich warm", token: 16)
        }
        betrieb.mtpVorgabe = nil
        try await kaltWerden()
        var laeufe: [MTPtest.Lauf] = []
        while MTPtest.weiter(laeufe, art) {
          let mit = MTPtest.mit(laeufe.count)
          let heiss = laeufe.filter { $0.gilt && $0.zustand == .heiss }
          let was = "Lauf \(laeufe.count + 1), \(mit ? "mit" : "ohne") MTP. Heiß gemessen: "
            + "\(heiss.filter { !$0.mit }.count) ohne, \(heiss.filter(\.mit).count) mit, nötig je \(MTPtest.heisseLaeufe)"
          let lauf = try await mtpLauf(paar, art, mit: mit, was: was, token: art.token)
          try Task.checkCancellation()
          laeufe.append(lauf)
          mtplaeufe[name] = laeufe
          sichern(laeufe, "mtptest." + name)
          CFPreferencesAppSynchronize(kCFPreferencesCurrentApplication)
          Protokoll.gemeinsam.schreiben(
            "MTP-Test Lauf \(laeufe.count), \(mit ? "mit" : "ohne"), \(lauf.zustand.name): "
              + "\(lauf.schreiben.map(MTPtest.zahl) ?? "-") Token/s")
        }
      } catch {
        Protokoll.gemeinsam.schreiben("MTP-Test abgebrochen: \(error)")
      }
      betrieb.mtpVorgabe = nil
      await betrieb.entladen(alles: true)
      await betrieb.versuchen(nil)
      UIApplication.shared.isIdleTimerDisabled = false
      laeuft = nil
      betrieb.vorladen()
    }
  }

  /// Ein Lauf: das Modell mit oder ohne Hilfsmodell frisch laden und die Frage beantworten. Der
  /// Schalter auf der Testseite bleibt dabei, wie er ist.
  private func mtpLauf(
    _ paar: MTPpaar, _ art: MTPtest.Aufgabe, mit: Bool, was: String, token: Int
  ) async throws -> MTPtest.Lauf {
    betrieb.mtpVorgabe = mit
    await betrieb.entladen(alles: true)
    var auftrag = Auftrag(
      chat: UUID(), frage: Nachricht(rolle: .ich, text: art.frage),
      anweisung: Anweisungstext.fertig([], eigene: ""))
    (auftrag.denken, auftrag.hoechstens) = (art.denken, token)
    let zustand: MTPtest.Zustand =
      switch ProcessInfo.processInfo.thermalState {
      case .nominal: .kuehl
      case .fair: .warm
      default: .heiss
      }
    var lauf = MTPtest.Lauf(mit: mit, zustand: zustand)
    do {
      let fertig = auftrag
      let antwort = try await betrieb.dran("MTP-Test", .klein) {
        laeuft = was
      } _: { ki in
        await ki.verwerfen()
        return try await ki.antworten(fertig, ausfuehren: { _ in "" }) { _ in }
      }
      if let messung = antwort.messung {
        lauf.schreiben = messung.tokenProSekunde
        (lauf.geraten, lauf.getroffen) = (messung.mtpGeraten, messung.mtpGetroffen)
      }
      if lauf.schreiben == nil {
        lauf.fehler = "Keine Messung"
      } else if mit, lauf.geraten == 0 {
        // Sonst stünde unter "mit MTP" ein Wert, bei dem das Hilfsmodell gar nicht lief.
        lauf.fehler = "Das Hilfsmodell hat nicht mitgerechnet"
      }
    } catch {
      try Task.checkCancellation()
      lauf.fehler = error.localizedDescription
    }
    lauf.waermeEnde = Geraet.waerme
    return lauf
  }
}
