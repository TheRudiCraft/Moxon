// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import UIKit

#if canImport(FoundationModels)
  import FoundationModels
#endif

/// Führt den Zusammenfass-Test aus, siehe App/Kern/Zusammenfasstest.swift.
extension Pruefstand {
  /// Das Lager zu einem Kandidaten. `nil` bei Apples Modell, das gehört zum Gerät.
  func zusammenfassLager(_ kandidat: Zusammenfasstest.Kandidat) -> Modelllager? {
    switch kandidat {
    case .flaggschiff: betrieb.lager[.mittel]
    case .schnell: betrieb.lager[.klein]
    case .apple: nil
    case .schnellQ2: betrieb.versuchslager.first { $0.modell.zweck == Modell.kleinQ2.zweck }
    case .schnellQAT: betrieb.versuchslager.first { $0.modell.zweck == Modell.kleinQAT.zweck }
    case .schnellQATGoogle: betrieb.versuchslager.first { $0.modell.zweck == Modell.kleinQATGoogle.zweck }
    }
  }

  func zusammenfassName(_ kandidat: Zusammenfasstest.Kandidat) -> String {
    switch kandidat {
    case .flaggschiff: "Flaggschiff"
    case .schnell: "Schnell"
    case .apple: "Apples Modell"
    case .schnellQ2: "Schnell Q2"
    case .schnellQAT: "Schnell QAT unsloth"
    case .schnellQATGoogle: "Schnell QAT Google"
    }
  }

  /// Warum ein Kandidat gerade nicht antreten kann, sonst `nil`.
  func zusammenfassHindernis(_ kandidat: Zusammenfasstest.Kandidat) -> String? {
    if kandidat == .apple { return Self.appleHindernis }
    return zusammenfassLager(kandidat)?.stand == .bereit ? nil : "noch nicht geladen"
  }

  private static var appleHindernis: String? {
    #if canImport(FoundationModels)
      if #available(iOS 26, *) {
        switch SystemLanguageModel.default.availability {
        case .available: return nil
        case .unavailable(let grund): return "nicht verfügbar (\(grund))"
        }
      }
    #endif
    return "gibt es hier nicht"
  }

  func zusammenfassenTesten(_ kandidaten: [Zusammenfasstest.Kandidat]) {
    guard laeuft == nil else { return }
    laeuft = "Bereitet vor"
    aufgabe = Task {
      UIApplication.shared.isIdleTimerDisabled = true
      await normal {
        for kandidat in kandidaten where zusammenfassHindernis(kandidat) == nil {
          let ergebnis = await zusammenfassung(kandidat)
          if Task.isCancelled { break }
          zusammenfassungen = zusammenfassungen.filter { $0.kandidat != kandidat } + [ergebnis]
          sichern(zusammenfassungen, "zusammenfasstest")
        }
        await betrieb.versuchen(nil)
        await betrieb.entladen(alles: true)
      }
      UIApplication.shared.isIdleTimerDisabled = false
      laeuft = nil
      betrieb.vorladen()
    }
  }

  private func zusammenfassung(_ kandidat: Zusammenfasstest.Kandidat) async -> Zusammenfasstest.Ergebnis {
    var ergebnis = Zusammenfasstest.Ergebnis(kandidat: kandidat, name: zusammenfassName(kandidat))
    let was = "Zusammenfassen: \(ergebnis.name)"
    laeuft = was
    do {
      if kandidat == .apple {
        let stuecke = Zusammenfasstest.stuecke(hoechstens: 4500)
        let beginn = ContinuousClock.now
        var bisher: String? = nil
        for (stelle, teil) in stuecke.enumerated() {
          laeuft = "\(was), Teil \(stelle + 1) von \(stuecke.count)"
          bisher = try await Self.mitApple(Zusammenfasstest.auftrag(bisher: bisher, teil: teil))
          try Task.checkCancellation()
        }
        ergebnis.sekunden = beginn.duration(to: .now) / .seconds(1)
        ergebnis.stuecke = stuecke.count
        ergebnis.zusammenfassung = bisher ?? ""
      } else if let lager = zusammenfassLager(kandidat) {
        await betrieb.versuchen(kandidat == .flaggschiff || kandidat == .schnell ? nil : lager)
        // Jeder beginnt mit leerem RAM, das Laden zählt bei allen gleich mit.
        await betrieb.entladen(alles: true)
        var auftrag = Auftrag(
          chat: UUID(),
          frage: Nachricht(
            rolle: .ich,
            text: Zusammenfasstest.auftrag(bisher: nil, teil: Zusammenfasstest.gespraechstext(Zusammenfasstest.verlauf))),
          anweisung: Zusammenfasstest.anweisung)
        auftrag.hoechstens = Zusammenfasstest.token
        let fertig = auftrag
        let gesammelt = Textsammler()
        let beginn = ContinuousClock.now
        let antwort = try await betrieb.dran("Zusammenfass-Test", kandidat == .flaggschiff ? .mittel : .klein) {
          laeuft = was
        } _: { ki in
          await ki.verwerfen()
          return try await ki.antworten(fertig, ausfuehren: { _ in "" }) { gesammelt.nehmen($0) }
        }
        ergebnis.sekunden = beginn.duration(to: .now) / .seconds(1)
        ergebnis.ladezeit = betrieb.ladezeit
        ergebnis.tokenProSekunde = antwort.messung?.tokenProSekunde
        ergebnis.zusammenfassung = gesammelt.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if antwort.ende != .fertig { ergebnis.fehler = "Die Zusammenfassung ist nicht fertig geworden" }
      }
      if ergebnis.zusammenfassung.isEmpty, ergebnis.fehler == nil { ergebnis.fehler = "Es kam kein Text" }
    } catch {
      ergebnis.fehler = error.localizedDescription
    }
    Protokoll.gemeinsam.schreiben(
      "\(was): \(ergebnis.fehler ?? "\(ergebnis.gefunden) von \(Zusammenfasstest.fakten.count) Fakten, \(Int(ergebnis.sekunden)) s")")
    return ergebnis
  }

  /// Ein Stück mit Apples eingebautem Modell. Jedes Mal eine neue Sitzung, sein Gedächtnis ist klein.
  private nonisolated static func mitApple(_ frage: String) async throws -> String {
    #if canImport(FoundationModels)
      if #available(iOS 26, *) {
        let sitzung = LanguageModelSession(instructions: Zusammenfasstest.anweisung)
        return try await sitzung.respond(to: frage).content
      }
    #endif
    throw Antriebsfehler.nichtGeladen
  }
}
