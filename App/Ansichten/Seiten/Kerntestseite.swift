// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI

/// Misst auf Knopfdruck, mit welchen Kernen und welchem Gesprächsspeicher ein MoE-Modell am
/// schnellsten ist.
struct Kerntestseite: View {
  @State private var zweck = ""
  @Environment(Zentrale.self) private var zentrale

  private var moe: [Modelllager] {
    zentrale.betrieb.versuchslager.filter { $0.modell.expertenAufSpeicher && $0.stand == .bereit }
  }

  private var lager: Modelllager? { moe.first { $0.modell.zweck == zweck } ?? moe.first }

  var body: some View {
    let stand = zentrale.pruefstand
    let laeufe = lager.map { stand.kerne($0) } ?? []
    Abschnittsseite(titel: "Kerne-Test") {
      Text(
        "Probiert 2, 4 und 6 Kerne, jeweils mit 8 und 4 Bit Gesprächsspeicher, dreimal und abwechselnd. Jeder Lauf schreibt gleich viel. Dauert etwa 10 bis 35 Minuten. Leg das iPhone hin, nicht ans Ladegerät, und lass die App offen."
      )
      .foregroundStyle(Gestalt.Farbe.nebentext)
      .padding(.bottom, 18)
      if let lager {
        Picker("Modell", selection: Binding(get: { lager.modell.zweck }, set: { zweck = $0 })) {
          ForEach(moe, id: \.modell.zweck) { Text($0.modell.name).tag($0.modell.zweck) }
        }
        .disabled(stand.laeuft != nil)
        .padding(.bottom, 12)
        HStack(spacing: 14) {
          Button(stand.laeuft == nil ? "Test starten" : "Abbrechen") {
            if stand.laeuft == nil { stand.kerneTesten(lager) } else { stand.abbrechen() }
          }
          .buttonStyle(Hauptknopf())
          .disabled(stand.laeuft == nil && zentrale.gespraech.antwortet)
          if let laeuft = stand.laeuft {
            Moxonzeichen(regung: .denkt, groesse: 26)
            Text(laeuft).font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.nebentext).monospacedDigit()
          }
        }
        .padding(.bottom, 24)
        if !laeufe.isEmpty {
          Text(Kerntest.fazit(laeufe)).padding(.bottom, 12)
          Tabellenansicht(tabelle: Self.tabelle(Kerntest.zeilen(laeufe))).messeBreite().padding(.bottom, 12)
          Text("Schreiben und Lesen in Token je Sekunde, höher ist schneller.")
            .font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.nebentext)
        }
      } else {
        Text("Lade zuerst auf der Testseite eines der MoE-Versuchsmodelle.")
          .foregroundStyle(Gestalt.Farbe.warnung)
      }
    }
    .toolbar {
      if let lager, !laeufe.isEmpty {
        ToolbarItem(placement: .topBarTrailing) {
          Kopierknopf(name: "Ergebnis kopieren") {
            "\(AppInfo.name) \(AppInfo.fassung), \(Geraet.typ), \(lager.modell.name)\n" + Kerntest.bericht(laeufe)
          }
        }
      }
    }
  }

  private static func tabelle(_ zeilen: [Kerntest.Zeile]) -> Textaufbau.Tabelle {
    func zelle(_ text: String) -> [Textaufbau.Lauf] { [Textaufbau.Lauf(text: text)] }
    return Textaufbau.Tabelle(
      kopf: ["", "Schreiben", "von bis", "Lesen"].map(zelle),
      seiten: [.links, .rechts, .rechts, .rechts],
      zeilen: zeilen.map { zeile in
        [
          zeile.einstellung.name, Kerntest.zahl(zeile.schreiben),
          "\(Kerntest.zahl(zeile.niedrigster)) bis \(Kerntest.zahl(zeile.hoechster))",
          zeile.lesen.map(Kerntest.zahl) ?? "",
        ].map(zelle)
      })
  }
}
