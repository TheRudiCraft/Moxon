// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI

/// Alles, was sich die KI gemerkt hat, mit Löschen.
struct Gedaechtnisseite: View {
  @Environment(Zentrale.self) private var zentrale
  @State private var loeschtAlles = false

  var body: some View {
    let speicher = zentrale.merkliste
    let eintraege = speicher.liste.eintraege
    Abschnittsseite(titel: "Gedächtnis") {
      Text(
        "Das weiß \(AppInfo.name) über dich. Es bleibt auf dem \(Geraetename.name). Ein- und ausschalten kannst du es bei den Plugins."
      )
      .foregroundStyle(Gestalt.Farbe.nebentext)
      .padding(.bottom, 14)
      if eintraege.isEmpty {
        Text("Noch nichts gemerkt.").foregroundStyle(Gestalt.Farbe.nebentext)
      } else {
        Abschnitt {
          ForEach(eintraege) { eintrag in
            HStack(spacing: 12) {
              Text(eintrag.text).textSelection(.enabled)
              Spacer(minLength: 0)
              Button {
                speicher.vergessen(eintrag.id)
              } label: {
                Image(systemName: "trash").frame(width: Gestalt.Mass.tippflaeche, height: Gestalt.Mass.tippflaeche)
              }
              .buttonStyle(.borderless)
              .foregroundStyle(Gestalt.Farbe.warnung)
              .accessibilityLabel("Vergessen: \(eintrag.text)")
            }
          }
          Button("Alles vergessen") { loeschtAlles = true }
            .foregroundStyle(Gestalt.Farbe.warnung)
        }
      }
    }
    .confirmationDialog(
      "Alles Gemerkte löschen? Das lässt sich nicht rückgängig machen.", isPresented: $loeschtAlles,
      titleVisibility: .visible
    ) {
      Button("Alles vergessen", role: .destructive) { speicher.alleVergessen() }
    }
  }
}
