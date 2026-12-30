// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI
import UIKit

/// Wer fasst einen langen Chat am besten zusammen? Siehe App/Kern/Zusammenfasstest.swift.
struct Zusammenfassseite: View {
  @Environment(Zentrale.self) private var zentrale
  @State private var abgewaehlt: Set<Zusammenfasstest.Kandidat> = []

  private var gewaehlt: [Zusammenfasstest.Kandidat] {
    Zusammenfasstest.Kandidat.allCases.filter {
      !abgewaehlt.contains($0) && zentrale.pruefstand.zusammenfassHindernis($0) == nil
    }
  }

  var body: some View {
    let stand = zentrale.pruefstand
    Abschnittsseite(titel: "Zusammenfass-Test") {
      Text(
        "Alle bekommen denselben langen Chat und sollen ihn zusammenfassen. Die App zählt, wie viele der \(Zusammenfasstest.fakten.count) Fakten dabei sind. Apples Modell liest in Stücken, weil es sich wenig merken kann. „Direkt aus dem Chat“ heißt: Die KI hat den Chat schon im Speicher und wird nur ums Zusammenfassen gebeten, so wie später in der App."
      )
      .foregroundStyle(Gestalt.Farbe.nebentext)
      .padding(.bottom, 18)
      Abschnitt(titel: "Kandidaten") {
        ForEach(Zusammenfasstest.Kandidat.allCases) { kandidat in
          Toggle(
            isOn: Binding(
              get: { !abgewaehlt.contains(kandidat) && stand.zusammenfassHindernis(kandidat) == nil },
              set: { an in
                if an { abgewaehlt.remove(kandidat) } else { abgewaehlt.insert(kandidat) }
              })
          ) {
            VStack(alignment: .leading) {
              Text(stand.zusammenfassName(kandidat))
              if let grund = stand.zusammenfassHindernis(kandidat) {
                Text(grund).font(Gestalt.Schrift.winzig).foregroundStyle(Gestalt.Farbe.warnung)
              }
            }
          }
          .disabled(stand.laeuft != nil || stand.zusammenfassHindernis(kandidat) != nil)
        }
      }
      Abschnitt(titel: "Weitere Modelle laden", fuss: "Flaggschiff und Schnell lädst du wie gewohnt.") {
        ForEach(Zusammenfasstest.Kandidat.allCases.filter { $0.zweck != nil }) { kandidat in
          if let lager = stand.zusammenfassLager(kandidat) {
            Dateizeile(name: lager.modell.name, lager: lager)
          }
        }
      }
      if let laeuft = stand.laeuft {
        Button("Abbrechen") { stand.abbrechen() }.buttonStyle(Hauptknopf()).padding(.bottom, 10)
        Text(laeuft).font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.nebentext).monospacedDigit()
          .padding(.bottom, 18)
      } else {
        Button("Test starten") { stand.zusammenfassenTesten(gewaehlt) }
          .buttonStyle(Hauptknopf())
          .disabled(gewaehlt.isEmpty || zentrale.gespraech.antwortet)
          .padding(.bottom, 18)
      }
      if !stand.zusammenfassungen.isEmpty {
        Tabellenansicht(tabelle: Self.tabelle(stand.zusammenfassungen)).messeBreite().padding(.bottom, 12)
        Button("Alles als Datei teilen") { teilen(stand.zusammenfassungen) }
          .buttonStyle(Hauptknopf())
          .disabled(stand.laeuft != nil)
          .padding(.bottom, 18)
        ForEach(stand.zusammenfassungen, id: \.kandidat) { ergebnis in
          Text(ergebnis.name).font(Gestalt.Schrift.betont).padding(.bottom, 4)
          Text(ergebnis.fehler ?? ergebnis.zusammenfassung)
            .font(Gestalt.Schrift.winzig).foregroundStyle(Gestalt.Farbe.nebentext).textSelection(.enabled)
            .padding(.bottom, 14)
        }
      }
    }
  }

  private func teilen(_ ergebnisse: [Zusammenfasstest.Ergebnis]) {
    let kopf = "\(AppInfo.name) \(AppInfo.fassung), \(Geraet.typ), \(Geraet.system), "
      + Date().formatted(date: .numeric, time: .shortened)
    Teilblatt.datei("Zusammenfassen.txt", Zusammenfasstest.datei(kopf: kopf, ergebnisse))
  }

  private static func tabelle(_ ergebnisse: [Zusammenfasstest.Ergebnis]) -> Textaufbau.Tabelle {
    func zelle(_ text: String) -> [Textaufbau.Lauf] { [Textaufbau.Lauf(text: text)] }
    return Textaufbau.Tabelle(
      kopf: ["", "Fakten", "Sekunden"].map(zelle),
      seiten: [.links, .rechts, .rechts],
      zeilen: ergebnisse.map {
        [
          $0.name, $0.fehler == nil ? "\($0.gefunden)/\(Zusammenfasstest.fakten.count)" : "-",
          $0.fehler == nil ? Zusammenfasstest.zahl($0.sekunden) : "-",
        ].map(zelle)
      })
  }
}
