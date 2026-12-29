// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI

/// Der Verlauf. Eine neue Frage rückt nach oben, die Antwort wächst darunter, und die Ansicht
/// bleibt dabei stehen. Wer mitlesen will, tippt auf den Pfeil nach unten.
struct Verlaufsansicht: View {
  let gespraech: Gespraech

  @State private var platz: CGFloat = 0
  @State private var weiterUnten = false
  /// Bleibt am Ende, bis man selbst blättert.
  @State private var folgt = false
  @State private var alle = false

  /// So viele Nachrichten zeigt ein langer Chat zuerst.
  private static let anfangs = 30
  private static let ende = "ende"
  /// Abstand zur Kopfzeile.
  private static let oben: CGFloat = 12

  var body: some View {
    let nachrichten = gespraech.chat.nachrichten
    let letzteFrage = nachrichten.lastIndex { $0.rolle == .ich } ?? 0
    let erste = alle ? 0 : max(0, min(letzteFrage, nachrichten.count - Self.anfangs))
    ScrollViewReader { rolle in
      ScrollView {
        VStack(alignment: .leading, spacing: Gestalt.Mass.nachricht) {
          if erste > 0 {
            Button("Frühere Nachrichten zeigen") { alle = true }
              .font(Gestalt.Schrift.klein)
              .foregroundStyle(Gestalt.Farbe.nebentext)
              .frame(maxWidth: .infinity, minHeight: Gestalt.Mass.tippflaeche)
          }
          ForEach(nachrichten[erste..<letzteFrage]) { zeile($0, letzte: false) }
          // Die letzte Runde ist mindestens so hoch wie der Platz. Nur so kann die Frage ganz
          // nach oben rücken, bevor die Antwort da ist.
          VStack(alignment: .leading, spacing: Gestalt.Mass.nachricht) {
            ForEach(nachrichten[letzteFrage...]) { zeile($0, letzte: $0.id == nachrichten.last?.id) }
          }
          .frame(
            maxWidth: .infinity, minHeight: gespraech.ebenGestellt == nil ? nil : max(0, platz - Self.oben - 1),
            alignment: .topLeading)
        }
        .padding(.horizontal, Gestalt.Mass.rand)
        .padding(.top, Self.oben)
        .overlay(alignment: .bottom) { Color.clear.frame(height: 1).id(Self.ende) }
        .lesebreite()
      }
      .defaultScrollAnchor(gespraech.ebenGestellt == nil ? .bottom : .top, for: .initialOffset)
      .scrollDismissesKeyboard(.interactively)
      .onTapGesture(perform: tastaturWeg)
      // Der sichtbare Platz zwischen Kopfzeile und Eingabefeld.
      .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { platz = $0 }
      .onScrollGeometryChange(for: Bool.self) { [platz = platz] in
        $0.contentSize.height - $0.contentOffset.y - $0.contentInsets.top - platz > 60
      } action: { _, neu in
        withAnimation(Gestalt.Bewegung.schnell) { weiterUnten = neu }
      }
      .onScrollPhaseChange { _, neu in
        if neu == .interacting || neu == .tracking { folgt = false }
      }
      .onChange(of: gespraech.ebenGestellt) { _, frage in
        folgt = false
        guard let frage else { return }
        // Erst muss der neue Platz unten da sein.
        Task {
          try? await Task.sleep(for: .milliseconds(30))
          withAnimation(Gestalt.Bewegung.ruhig) { rolle.scrollTo(frage, anchor: .top) }
        }
      }
      .onChange(of: gespraech.laufend?.bloecke) {
        if folgt { withAnimation(Gestalt.Bewegung.schnell) { rolle.scrollTo(Self.ende, anchor: .bottom) } }
      }
      .onChange(of: gespraech.sprungziel, initial: true) { _, ziel in
        guard let ziel else { return }
        alle = true
        Task {
          try? await Task.sleep(for: .milliseconds(60))
          rolle.scrollTo(ziel, anchor: .top)
          gespraech.sprungziel = nil
        }
      }
      .overlay(alignment: .bottom) {
        if weiterUnten, !folgt {
          Button {
            folgt = gespraech.antwortet
            withAnimation(Gestalt.Bewegung.ruhig) { rolle.scrollTo(Self.ende, anchor: .bottom) }
          } label: {
            Image(systemName: "arrow.down")
              .font(.system(size: 16, weight: .semibold))
              .foregroundStyle(Gestalt.Farbe.text)
              .frame(width: 42, height: 42)
              .glas(in: Kante(schnitt: 11))
              .contentShape(.rect)
          }
          .buttonStyle(Drueckbar())
          .padding(.bottom, 12)
          .transition(.opacity.combined(with: .scale(scale: 0.7)))
          .accessibilityLabel("Nach unten")
        }
      }
    }
  }

  @ViewBuilder
  private func zeile(_ nachricht: Nachricht, letzte: Bool) -> some View {
    Group {
      if nachricht.rolle == .ich {
        Frageansicht(nachricht: nachricht, gespraech: gespraech)
      } else if let laufend = gespraech.laufend, laufend.id == nachricht.id {
        LaufendeAntwort(laufend: laufend)
      } else {
        Antwortansicht(nachricht: nachricht, gespraech: gespraech, letzte: letzte)
      }
    }
    .id(nachricht.id)
  }
}
