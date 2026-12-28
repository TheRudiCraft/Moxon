// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI

/// Misst auf Knopfdruck, ob MTP auch auf dem heißen iPhone schneller ist.
struct MTPtestseite: View {
  @State private var zweck = ""
  @State private var art = MTPtest.Aufgabe.rechnen
  @Environment(Zentrale.self) private var zentrale

  private var paare: [Pruefstand.MTPpaar] {
    zentrale.betrieb.mtpPaare.filter { $0.modell.stand == .bereit && $0.hilfe.stand == .bereit }
  }

  private var paar: Pruefstand.MTPpaar? { paare.first { $0.modell.modell.zweck == zweck } ?? paare.first }

  var body: some View {
    let stand = zentrale.pruefstand
    let laeufe = paar.map { stand.mtpLaeufe($0.modell, art) } ?? []
    Abschnittsseite(titel: "MTP-Dauertest") {
      Text(
        "Lässt abwechselnd mit und ohne MTP schreiben, ohne Pause zum Abkühlen, bis beide viermal auf dem heißen iPhone gelaufen sind. Dauert etwa \(art.dauer), Abbrechen geht jederzeit. Leg das iPhone hin, nicht ans Ladegerät, und lass die App offen."
      )
      .foregroundStyle(Gestalt.Farbe.nebentext)
      .padding(.bottom, 18)
      if let paar {
        Picker("Modell", selection: Binding(get: { paar.modell.modell.zweck }, set: { zweck = $0 })) {
          ForEach(paare, id: \.modell.modell.zweck) { Text($0.modell.modell.name).tag($0.modell.modell.zweck) }
        }
        .disabled(stand.laeuft != nil)
        .padding(.bottom, 12)
        Picker("Aufgabe", selection: $art) {
          ForEach(MTPtest.Aufgabe.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        .pickerStyle(.segmented)
        .disabled(stand.laeuft != nil)
        .padding(.bottom, 12)
        HStack(spacing: 14) {
          Button(stand.laeuft == nil ? "Test starten" : "Abbrechen") {
            if stand.laeuft == nil { stand.mtpTesten(paar, art) } else { stand.abbrechen() }
          }
          .buttonStyle(Hauptknopf())
          .disabled(stand.laeuft == nil && zentrale.gespraech.antwortet)
          if stand.laeuft != nil { Moxonzeichen(regung: .denkt, groesse: 26) }
        }
        .padding(.bottom, 12)
        if let laeuft = stand.laeuft {
          Text(laeuft).font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.nebentext).monospacedDigit()
            .padding(.bottom, 12)
        }
        if !laeufe.isEmpty {
          Text(MTPtest.fazit(laeufe)).padding(.bottom, 12)
          Tabellenansicht(tabelle: Self.tabelle(MTPtest.zeilen(laeufe))).messeBreite().padding(.bottom, 12)
          Text("Token je Sekunde, höher ist schneller. Die Wärme ist die beim Start des Laufs.")
            .font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.nebentext)
        }
      } else {
        Text("Lade zuerst auf der Testseite unter \"MTP-Test\" ein Modell und sein Hilfsmodell.")
          .foregroundStyle(Gestalt.Farbe.warnung)
      }
    }
    .toolbar {
      if let paar, !laeufe.isEmpty {
        ToolbarItem(placement: .topBarTrailing) {
          Kopierknopf(name: "Ergebnis kopieren") {
            "\(AppInfo.name) \(AppInfo.fassung), \(Geraet.typ), \(paar.modell.modell.name), \(art.name)\n" + MTPtest.bericht(laeufe)
          }
        }
      }
    }
  }

  private static func tabelle(_ zeilen: [MTPtest.Zeile]) -> Textaufbau.Tabelle {
    func zelle(_ text: String) -> [Textaufbau.Lauf] { [Textaufbau.Lauf(text: text)] }
    return Textaufbau.Tabelle(
      kopf: ["", "Token/s", "von bis", "Läufe"].map(zelle),
      seiten: [.links, .rechts, .rechts, .rechts],
      zeilen: zeilen.map { zeile in
        [
          zeile.name, MTPtest.zahl(zeile.schreiben),
          "\(MTPtest.zahl(zeile.niedrigster)) bis \(MTPtest.zahl(zeile.hoechster))",
          String(zeile.laeufe),
        ].map(zelle)
      })
  }
}
