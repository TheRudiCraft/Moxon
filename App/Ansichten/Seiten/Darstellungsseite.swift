// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI

/// Feste Seite, auf der jede Art von Darstellung einmal vorkommt. Der Text steht in
/// App/Texte/Darstellung.md und nimmt denselben Weg wie eine Antwort.
struct Darstellungsseite: View {
  /// Lässt den Text wie eine Antwort entstehen, um zu sehen, ob dabei etwas aufblitzt.
  @State private var schreibt = false
  @State private var bloecke: [Textaufbau.Block] = []

  private static let text: String = {
    let datei = Bundle.main.url(forResource: "Darstellung", withExtension: "md")
    return datei.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
  }()

  var body: some View {
    ScrollView {
      Antworttext(bloecke: bloecke)
        .padding(.horizontal, Gestalt.Mass.rand)
        .padding(.vertical, 12)
    }
    .seite("Darstellung")
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Button(schreibt ? "Halt" : "Schreiben") { schreibt.toggle() }
      }
    }
    .task(id: schreibt) {
      let text = Self.text
      if schreibt {
        var laenge = 0
        while laenge < text.count, !Task.isCancelled {
          laenge += 9
          let stand = String(text.prefix(laenge))
          bloecke = await Task.detached { Textaufbau.bloecke(stand, offen: true) }.value
          try? await Task.sleep(for: .milliseconds(45))
        }
      }
      if !Task.isCancelled { bloecke = await Task.detached { Textaufbau.bloecke(text) }.value }
      schreibt = false
    }
  }
}

/// Die ganze Befehlsliste von katex.org zum Durchscrollen.
struct Formelliste: View {
  struct Eintrag: Decodable, Sendable {
    let name: String
    let formel: String
    /// Steht auf eigener Zeile.
    let gross: Bool
  }

  @State private var eintraege: [Eintrag] = Self.alle
  @State private var suche = ""

  static let alle: [Eintrag] = {
    guard let datei = Bundle.main.url(forResource: "KaTeX-Liste", withExtension: "json"),
      let inhalt = try? Data(contentsOf: datei)
    else { return [] }
    return (try? JSONDecoder().decode([Eintrag].self, from: inhalt)) ?? []
  }()

  var body: some View {
    let gezeigt = suche.isEmpty ? eintraege : eintraege.filter { $0.name.localizedCaseInsensitiveContains(suche) }
    ScrollView {
      LazyVStack(alignment: .leading, spacing: 0) {
        ForEach(Array(gezeigt.enumerated()), id: \.offset) { _, eintrag in
          HStack(alignment: .center, spacing: 14) {
            Text(eintrag.name).font(Gestalt.Schrift.code).foregroundStyle(Gestalt.Farbe.nebentext)
              .frame(width: 150, alignment: .leading)
            formel(eintrag)
          }
          .padding(.vertical, 9)
          Gestalt.Farbe.linie.frame(height: 1)
        }
      }
      .padding(.horizontal, Gestalt.Mass.rand)
      .environment(\.zeilenbreite, 200)
    }
    .foregroundStyle(Gestalt.Farbe.text)
    .searchable(text: $suche, prompt: "Befehl")
    .seite("\(gezeigt.count) Formelbefehle")
  }

  @ViewBuilder
  private func formel(_ eintrag: Eintrag) -> some View {
    if Formel.zeichenbar(eintrag.formel) == nil {
      VStack(alignment: .leading, spacing: 2) {
        Text(Formel.lesbar(eintrag.formel)).foregroundStyle(Gestalt.Farbe.text)
        Text("als Text").font(Gestalt.Schrift.winzig).foregroundStyle(Gestalt.Farbe.warnung)
      }
    } else if eintrag.gross {
      Formelzeile(latex: eintrag.formel)
    } else {
      Zeilen(laeufe: [Textaufbau.Lauf(text: eintrag.formel, art: .formel)], schrift: .text)
    }
  }
}
