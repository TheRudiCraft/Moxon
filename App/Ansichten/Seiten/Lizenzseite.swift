// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI

/// Kleine Seite mit den Lizenzen. Einzige Stelle in der App, die Modelle beim Namen nennt.
struct Lizenzseite: View {
  var body: some View {
    Abschnittsseite(titel: "Lizenzen") {
      Abschnitt(titel: "KI") {
        ForEach(Modell.Stufe.allCases.compactMap(\.modell)) { modell in
          Weiter(titel: modell.name, wert: modell.anbieter) {
            Textseite(titel: modell.lizenz, text: textdatei("Lizenz-Apache"))
          }
        }
      }
      Abschnitt(titel: "Bibliotheken") {
        ForEach(Self.bibliotheken) { gruppe in
          Weiter(titel: gruppe.namen) { Textseite(titel: "Lizenz", text: gruppe.text) }
        }
      }
      Abschnitt(titel: "Daten") {
        Text("Wikipedia: Texte unter CC BY-SA 4.0. Wetter: Open-Meteo.com unter CC BY 4.0. Orte: Apple Karten.")
          .foregroundStyle(Gestalt.Farbe.nebentext)
          .padding(.vertical, 12)
      }
    }
  }

  private struct Gruppe: Identifiable {
    let namen: String
    let text: String
    var id: String { namen }
  }

  /// Bibliotheken, die in der App stecken. Die Datei entsteht mit scripts/lizenzen.py.
  private static let bibliotheken: [Gruppe] = textdatei("Fremdlizenzen").components(separatedBy: "\n=====\n")
    .compactMap {
      guard let ende = $0.firstIndex(of: "\n") else { return nil }
      return Gruppe(
        namen: String($0[..<ende]), text: String($0[ende...]).trimmingCharacters(in: .newlines))
    }
}

private struct Textseite: View {
  let titel: String
  let text: String

  var body: some View {
    ScrollView {
      Text(text).font(.caption.monospaced()).foregroundStyle(Gestalt.Farbe.text)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Gestalt.Mass.rand)
    }
    .seite(titel)
  }
}

private func textdatei(_ name: String) -> String {
  let datei = Bundle.main.url(forResource: name, withExtension: "txt")
  return datei.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
}
