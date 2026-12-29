// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI

/// Alle Plugins mit Schalter, einem Satz dazu und was das iPhone verlässt.
struct Pluginseite: View {
  @Environment(Zentrale.self) private var zentrale
  @State private var schluessel = Schluesselbund.lesen(Tavily.schluesselname) ?? ""

  var body: some View {
    let verwaltung = zentrale.plugins
    Abschnittsseite(titel: "Plugins") {
      Text("\(AppInfo.name) entscheidet selbst, wann es ein Plugin braucht.")
        .foregroundStyle(Gestalt.Farbe.nebentext)
        .padding(.bottom, 14)
      Abschnitt {
        ForEach(verwaltung.alle, id: \.kennung) { plugin in
          VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
              Symbolkachel(symbol: plugin.symbol, an: verwaltung.istAn(plugin))
              Schalterzeile(
                titel: plugin.name,
                an: Binding(
                  get: { verwaltung.istAn(plugin) }, set: { ja in Task { await verwaltung.schalten(plugin, ja) } })
              )
              .font(Gestalt.Schrift.betont)
            }
            Text(plugin.zweck)
            Label {
              Text(plugin.daten)
            } icon: {
              Image(systemName: plugin.daten.hasPrefix("Alles bleibt") ? "iphone" : "arrow.up.right")
            }
            .font(Gestalt.Schrift.klein)
            .foregroundStyle(Gestalt.Farbe.nebentext)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Welche Daten \(Geraetename.den) verlassen: \(plugin.daten)")
            if let grund = verwaltung.hinweise[plugin.kennung] {
              Text(grund).font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.warnung)
            }
          }
          .padding(.vertical, 12)
        }
      }
      Abschnitt(
        titel: "Ersatz für die Websuche",
        fuss:
          "Nur nötig, wenn die Suche öfter ausfällt. Einen kostenlosen Schlüssel gibt es auf tavily.com. Er liegt im Schlüsselbund von \(Geraetename.system)."
      ) {
        SecureField("Eigener Tavily-Schlüssel", text: $schluessel, prompt: Text("Eigener Tavily-Schlüssel"))
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
          .onChange(of: schluessel) { _, neu in
            Schluesselbund.schreiben(
              neu.trimmingCharacters(in: .whitespacesAndNewlines), Tavily.schluesselname)
          }
      }
    }
  }
}
