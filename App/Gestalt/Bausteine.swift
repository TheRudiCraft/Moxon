import SwiftUI

// Wiederkehrende Teile der Oberfläche. Farben und Maße kommen aus Gestalt.swift.

/// Quadratischer Knopf in der Akzentfarbe mit abgeschnittener Ecke, etwa Senden.
struct Akzentknopf: View {
  let symbol: String
  let name: String
  var aktiv = true
  let aktion: () -> Void

  @Environment(\.akzent) private var akzent

  var body: some View {
    Button(action: aktion) {
      Image(systemName: symbol)
        .font(.system(size: 17, weight: .bold))
        .foregroundStyle(aktiv ? Gestalt.Farbe.aufAkzent : Gestalt.Farbe.nebentext)
        .contentTransition(.symbolEffect(.replace))
        .frame(width: 40, height: 40)
        .background(aktiv ? akzent.flaeche : Gestalt.Farbe.ruhend, in: Kante(.untenRechts, schnitt: 11))
        .frame(width: Gestalt.Mass.tippflaeche, height: Gestalt.Mass.tippflaeche)
        .contentShape(.rect)
    }
    .buttonStyle(Drueckbar())
    .disabled(!aktiv)
    .accessibilityLabel(name)
  }
}

/// Breiter Knopf mit Text in der Akzentfarbe.
struct Hauptknopf: ButtonStyle {
  @Environment(\.akzent) private var akzent
  @Environment(\.isEnabled) private var bedienbar

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(Gestalt.Schrift.betont)
      .foregroundStyle(bedienbar ? Gestalt.Farbe.aufAkzent : Gestalt.Farbe.nebentext)
      .padding(.horizontal, 20)
      .frame(minHeight: 46)
      .background(bedienbar ? akzent.flaeche : Gestalt.Farbe.ruhend, in: Kante())
      .opacity(configuration.isPressed ? 0.75 : 1)
      .contentShape(.rect)
  }
}

/// Knopf ohne Fläche. Meldet sich beim Drücken nur mit weniger Deckkraft.
struct Drueckbar: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.opacity(configuration.isPressed ? 0.5 : 1)
  }
}

/// Kleines Symbol zum Antippen, etwa Kopieren unter einer Antwort.
struct Symbolknopf: View {
  let symbol: String
  let name: String
  var farbe = Gestalt.Farbe.nebentext
  let aktion: () -> Void

  var body: some View {
    Button(action: aktion) {
      Image(systemName: symbol)
        .font(.system(.callout).weight(.medium))
        .foregroundStyle(farbe)
        .contentTransition(.symbolEffect(.replace))
        .frame(minWidth: Gestalt.Mass.tippflaeche, minHeight: Gestalt.Mass.tippflaeche)
        .contentShape(.rect)
    }
    .buttonStyle(Drueckbar())
    .accessibilityLabel(name)
  }
}

/// Kopiert Text und bestätigt das kurz mit einem Haken.
struct Kopierknopf: View {
  var name = "Kopieren"
  let text: () -> String
  @State private var kopiert = 0
  @State private var haken = false

  var body: some View {
    Symbolknopf(symbol: haken ? "checkmark" : "square.on.square", name: haken ? "Kopiert" : name) {
      UIPasteboard.general.string = text()
      kopiert += 1
    }
    .sensoryFeedback(.success, trigger: kopiert)
    .task(id: kopiert) {
      guard kopiert > 0 else { return }
      haken = true
      try? await Task.sleep(for: .seconds(1.6))
      haken = false
    }
  }
}

extension View {
  /// Echtes Liquid Glass ab iOS 26, darunter eine ruhige Fläche mit feinem Rand.
  @ViewBuilder
  func glas(in form: some InsettableShape) -> some View {
    if #available(iOS 26, *) {
      glassEffect(.regular, in: form)
    } else {
      background(Gestalt.Farbe.flaeche, in: form)
        .overlay { form.strokeBorder(Gestalt.Farbe.linie) }
    }
  }

  /// Leiste am unteren Rand, unter der der Inhalt weich ausläuft.
  @ViewBuilder
  func untereLeiste(@ViewBuilder _ inhalt: () -> some View) -> some View {
    if #available(iOS 26, *) {
      safeAreaBar(edge: .bottom, spacing: 0, content: inhalt)
    } else {
      safeAreaInset(edge: .bottom, spacing: 0) {
        inhalt().background(Gestalt.Farbe.hintergrund.opacity(0.94), ignoresSafeAreaEdges: .bottom)
      }
    }
  }

  /// Seite in Moxons Farben mit Titel oben, für alles, was sich über den Chat legt.
  func seite(_ titel: String) -> some View {
    scrollContentBackground(.hidden)
      .background(Gestalt.Farbe.hintergrund)
      .navigationTitle(titel)
      .navigationBarTitleDisplayMode(.inline)
  }
}

/// Legt eine Seite mit Fertig-Knopf über den Chat.
struct Blatt<Inhalt: View>: View {
  @ViewBuilder var inhalt: Inhalt
  @Environment(\.dismiss) private var schliessen

  var body: some View {
    NavigationStack {
      inhalt.toolbar {
        ToolbarItem(placement: .confirmationAction) {
          Button("Fertig", systemImage: "xmark") { schliessen() }
            .labelStyle(.iconOnly)
            .accessibilityLabel("Schließen")
        }
      }
    }
    .presentationBackground(Gestalt.Farbe.hintergrund)
  }
}
