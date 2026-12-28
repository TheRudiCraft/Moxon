// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI

/// Ein Chat wie der normale, nur zum Ausprobieren eines Versuchsmodells. Verlauf, Darstellung und
/// Eingabefeld sind dieselben, gespeichert wird nichts, und die normalen Chats bleiben, wie sie sind.
struct Testchat: View {
  @Environment(Zentrale.self) private var zentrale
  let name: String
  /// Fehlt, solange noch auf das Versuchsmodell umgeschaltet wird.
  let gespraech: Gespraech?

  var body: some View {
    Group {
      if let gespraech {
        Group {
          if gespraech.chat.nachrichten.isEmpty {
            Text(
              "Schreib etwas zum Testen. Nichts davon wird gespeichert, ohne Suche und Plugins."
                + (zentrale.betrieb.stand == .laedt ? "\n\nDie KI lädt noch." : ""))
              .font(Gestalt.Schrift.text)
              .foregroundStyle(Gestalt.Farbe.nebentext)
              .multilineTextAlignment(.center)
              .padding(Gestalt.Mass.rand)
              .frame(maxWidth: .infinity, maxHeight: .infinity)
              .contentShape(.rect)
              .onTapGesture(perform: tastaturWeg)
          } else {
            Verlaufsansicht(gespraech: gespraech)
          }
        }
        .untereLeiste { Eingabefeld(gespraech: gespraech) }
      } else {
        // Nie nur ein Ladekreis: Man soll sehen, worauf er wartet.
        VStack(spacing: Gestalt.Mass.rand) {
          ProgressView()
          Text(
            "Die KI ist noch beschäftigt: \(zentrale.betrieb.laeuft ?? "sie schaltet um"). "
              + "Geht es nicht weiter, die App einmal ganz schließen und neu öffnen."
          )
          .font(Gestalt.Schrift.klein)
          .foregroundStyle(Gestalt.Farbe.nebentext)
          .multilineTextAlignment(.center)
        }
        .padding(Gestalt.Mass.rand)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
      }
    }
    .background(Gestalt.Farbe.hintergrund)
    .navigationTitle(name)
    .navigationBarTitleDisplayMode(.inline)
  }
}
