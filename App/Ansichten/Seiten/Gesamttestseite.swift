// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI
import UIKit

/// Ein Test für alles, siehe App/Kern/Gesamttest.swift.
struct Gesamttestseite: View {
  /// Ohne eigene Wahl die Gemma-Fassungen und Bolt.
  @State private var gewaehlt: Set<String>?
  @State private var auswahl = Gesamttest.Auswahl(wissen: true)
  @Environment(Zentrale.self) private var zentrale

  private var modelle: [Modelllager] { zentrale.pruefstand.gesamtModelle }

  private var wahl: Set<String> {
    gewaehlt ?? Set(
      modelle.filter { lager in
        (zentrale.betrieb.mtpPaare + zentrale.betrieb.versuchsPaare).contains { $0.modell === lager }
      }.map(\.modell.kennung))
  }

  /// Ohne eigene Wahl die eingestellte Speicherstufe.
  private var stufen: [Modell.Genauigkeit] { auswahl.stufen ?? [zentrale.betrieb.genauigkeit] }

  private var gewaehlteModelle: [Modelllager] { modelle.filter { wahl.contains($0.modell.kennung) } }

  /// Sonst würde dem Test etwas fehlen, ohne dass man es merkt.
  private var fehlt: [String] {
    zentrale.betrieb.mtpPaare.compactMap { paar in
      if paar.modell.stand != .bereit { return paar.modell.modell.name }
      if paar.hilfe.stand != .bereit { return "das Hilfsmodell für \(paar.modell.modell.name)" }
      return nil
    }
  }

  var body: some View {
    let pruefstand = zentrale.pruefstand
    let stand = pruefstand.gesamt
    let plan = Gesamttest.plan(
      gewaehlteModelle.map { pruefstand.gesamtAngabe($0) }, auswahl, genauigkeit: zentrale.betrieb.genauigkeit)
    let laeuft = pruefstand.laeuft != nil
    Abschnittsseite(titel: "Gesamttest") {
      // Während der Test läuft, stehen die Ergebnisse ganz oben statt unter den Einstellungen.
      if laeuft {
        HStack(spacing: 14) {
          Button("Abbrechen") { pruefstand.abbrechen() }.buttonStyle(Hauptknopf())
          Moxonzeichen(regung: .denkt, groesse: 26)
        }
        .padding(.bottom, 12)
        Text(pruefstand.laeuft ?? "")
          .font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.nebentext).monospacedDigit()
          .padding(.bottom, 12)
      } else {
        Text(
          "Jedes eingeschaltete Modell bekommt dieselben fünf Aufgaben: Rechnen, Zahlen merken, Knobelei, Erklären und eine E-Mail, dazu auf Wunsch 10 Wissensfragen. Der Test misst das Tempo, prüft die ersten drei und die Wissensfragen selbst und hebt jede Antwort auf. Leg \(Geraetename.den) hin und lass die App offen."
        )
        .foregroundStyle(Gestalt.Farbe.nebentext)
        .padding(.bottom, 18)
        if modelle.isEmpty {
          Text("Lade zuerst auf der Testseite ein Modell.").foregroundStyle(Gestalt.Farbe.warnung)
        } else {
          ForEach(modelle, id: \.modell.kennung) { lager in
            Toggle(lager.modell.name, isOn: Binding(
              get: { wahl.contains(lager.modell.kennung) },
              set: { an in
                var neu = wahl
                if an { neu.insert(lager.modell.kennung) } else { neu.remove(lager.modell.kennung) }
                gewaehlt = neu
              }))
          }
          .padding(.vertical, 3)
          if !fehlt.isEmpty {
            Text("Von Gemma noch nicht geladen: \(fehlt.joined(separator: ", ")). Das geht auf der Testseite unter \"MTP-Test\".")
              .font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.warnung)
              .padding(.top, 6)
          }
          Divider().padding(.vertical, 8)
          Group {
            Toggle("Auch mit Denken", isOn: $auswahl.denken)
            Toggle("Mit und ohne MTP", isOn: $auswahl.mtp)
            Toggle("Auch 10 Wissensfragen", isOn: Binding(
              get: { auswahl.wissen == true }, set: { auswahl.wissen = $0 }))
            Text("Speicherstufen, eine oder mehrere")
            HStack(spacing: 8) {
              ForEach(Modell.Genauigkeit.allCases) { stufe in
                Toggle(stufe.name, isOn: Binding(
                  get: { stufen.contains(stufe) },
                  set: { an in
                    auswahl.stufen = Modell.Genauigkeit.allCases.filter { $0 == stufe ? an : stufen.contains($0) }
                  }))
              }
            }
            .toggleStyle(.button)
            Stepper("Runden: \(auswahl.runden)", value: $auswahl.runden, in: 1...3)
          }
          .padding(.vertical, 3)
          Text(
            stufen.isEmpty
              ? "Wähle mindestens eine Speicherstufe."
              : "\(plan.count) Läufe, etwa \(Gesamttest.minuten(plan)) Minuten. Abbrechen und später weitermachen geht."
          )
          .font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.nebentext)
          .padding(.vertical, 10)
          Button("Test starten") { pruefstand.gesamtTesten(gewaehlteModelle, auswahl) }
            .buttonStyle(Hauptknopf())
            .disabled(plan.isEmpty || zentrale.gespraech.antwortet)
            .padding(.bottom, 12)
          if !stand.fertig, !stand.laeufe.isEmpty {
            Button("Weitermachen (\(stand.laeufe.count) von \(stand.plan.count) fertig)") { pruefstand.gesamtWeiter() }
              .buttonStyle(Hauptknopf())
              .disabled(zentrale.gespraech.antwortet)
              .padding(.bottom, 12)
          }
        }
      }
      if let lauf = stand.laeufe.last {
        Text(Gesamttest.zuletzt(lauf)).font(Gestalt.Schrift.klein).monospacedDigit().padding(.bottom, 12)
        Tabellenansicht(tabelle: Self.tabelle(Gesamttest.zeilen(stand.laeufe, neuesteZuerst: true)))
          .messeBreite().padding(.bottom, 12)
        Text(
          "Oben steht, was zuletzt gemessen wurde. Token je Sekunde auf dem warmen \(Geraetename.name), höher ist schneller. Richtig: geprüfte Antworten. Wärme: die heißeste Stufe dabei. Bremst: Der Haken heißt, \(Geraetename.system) hat mindestens einmal gebremst. Speicher: \(Set(stand.laeufe.map(\.schritt.genauigkeit)).map(\.name).sorted().joined(separator: ", ")). Alles je Lauf steht in der Datei."
        )
          .font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.nebentext)
          .padding(.bottom, 12)
        if let akku = Gesamttest.akku(stand.laeufe) {
          Text(akku).font(Gestalt.Schrift.klein).monospacedDigit().padding(.bottom, 12)
        }
        Button("Alles als Datei teilen") { teilen(stand) }
          .buttonStyle(Hauptknopf())
          .disabled(laeuft)
          .padding(.top, 10)
      }
    }
    .task { zentrale.pruefstand.gesamtLaden() }
  }

  private func teilen(_ stand: Gesamttest.Stand) {
    let betrieb = zentrale.betrieb
    let kopf = "\(AppInfo.name) \(AppInfo.fassung), \(Geraet.typ), \(Geraet.system), "
      + "Rechnet auf \(betrieb.rechenwerk.name), Kerne \(betrieb.kerne == 0 ? "Auto" : String(betrieb.kerne)), "
      + "Stromsparmodus \(ProcessInfo.processInfo.isLowPowerModeEnabled ? "an" : "aus"), "
      + Date().formatted(date: .numeric, time: .shortened)
    Teilblatt.datei("Gesamttest.txt", Gesamttest.datei(kopf: kopf, stand))
  }

  private static func tabelle(_ zeilen: [Gesamttest.Zeile]) -> Textaufbau.Tabelle {
    func zelle(_ text: String) -> [Textaufbau.Lauf] { [Textaufbau.Lauf(text: text)] }
    return Textaufbau.Tabelle(
      kopf: ["", "Token/s", "richtig", "Wärme", "bremst"].map(zelle),
      seiten: [.links, .rechts, .rechts, .links, .mitte],
      zeilen: zeilen.map {
        [
          // Untereinander, sonst passen die Spalten nicht auf das iPhone.
          $0.titel.replacingOccurrences(of: ", ", with: "\n"), $0.tempo.map(Gesamttest.zahl) ?? "-",
          $0.geprueft > 0 ? "\($0.richtig)/\($0.geprueft)" : "-", $0.waerme, $0.bremst ? "✓" : "-",
        ].map(zelle)
      })
  }
}
