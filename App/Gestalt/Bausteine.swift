// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI

// Wiederkehrende Teile der Oberfläche. Farben und Maße kommen aus Gestalt.swift.

/// Ein Symbol auf einer kleinen kantigen Kachel.
struct Symbolkachel: View {
  let symbol: String
  var an = true
  @Environment(\.akzent) private var akzent

  var body: some View {
    Image(systemName: symbol)
      .font(.system(size: 16, weight: .semibold))
      .foregroundStyle(an ? Gestalt.Farbe.aufAkzent : Gestalt.Farbe.nebentext)
      .frame(width: 34, height: 34)
      .background(an ? akzent.zweit : Gestalt.Farbe.ruhend, in: Kante(schnitt: 9))
      .animation(Gestalt.Bewegung.schnell, value: an)
      .accessibilityHidden(true)
  }
}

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
        // Ein kleiner Hüpfer, sobald man abschicken kann.
        .symbolEffect(.bounce, value: aktiv)
        .frame(width: 40, height: 40)
        .background(aktiv ? akzent.flaeche : Gestalt.Farbe.ruhend, in: Kante(.untenRechts, schnitt: 11))
        .animation(Gestalt.Bewegung.schnell, value: aktiv)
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
      .modifier(Nachgeben(gedrueckt: configuration.isPressed, deckkraft: 0.8))
      .contentShape(.rect)
  }
}

/// Knopf ohne Fläche. Gibt beim Drücken nach und federt zurück.
struct Drueckbar: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label.modifier(Nachgeben(gedrueckt: configuration.isPressed, deckkraft: 0.55))
  }
}

private struct Nachgeben: ViewModifier {
  let gedrueckt: Bool
  let deckkraft: Double
  @Environment(\.accessibilityReduceMotion) private var ohneBewegung

  func body(content: Content) -> some View {
    content
      .opacity(gedrueckt ? deckkraft : 1)
      .scaleEffect(gedrueckt && !ohneBewegung ? Gestalt.Bewegung.gedrueckt : 1)
      .animation(gedrueckt ? nil : Gestalt.Bewegung.federnd, value: gedrueckt)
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
    .haptik(.success, wenn: kopiert)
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
      // Leicht getönt, sonst wird das Glas im Dunkeln grau statt blau.
      glassEffect(.regular.tint(Gestalt.Farbe.flaeche.opacity(0.72)), in: form)
    } else {
      background(Gestalt.Farbe.flaeche, in: form)
        .overlay { form.strokeBorder(Gestalt.Farbe.linie) }
    }
  }

  /// Blendet einmal weich ein, wenn `neu` beim ersten Erscheinen wahr ist. Was schon länger da
  /// ist, steht sofort.
  func erscheinen(wenn neu: @escaping () -> Bool, von weg: CGFloat = 0) -> some View {
    modifier(Erscheinen(neu: neu, weg: weg))
  }

  /// Fläche in der Form der App, etwa für eigene Nachrichten und Code.
  func flaeche(_ form: Kante = Kante()) -> some View {
    background {
      form.fill(Gestalt.Farbe.flaeche).overlay { form.strokeBorder(Gestalt.Farbe.flaechenrand) }
    }
  }

  /// Leiste am unteren Rand, unter der der Inhalt weich ausläuft.
  @ViewBuilder
  func untereLeiste(@ViewBuilder _ inhalt: () -> some View) -> some View {
    if #available(iOS 26, *) {
      safeAreaBar(edge: .bottom, spacing: 0) {
        inhalt().background {
          // Unter dem Eingabefeld soll kein halber Satz mehr hervorschauen.
          LinearGradient(
            stops: [
              .init(color: Gestalt.Farbe.hintergrund.opacity(0), location: 0),
              .init(color: Gestalt.Farbe.hintergrund.opacity(0.9), location: 0.6),
              .init(color: Gestalt.Farbe.hintergrund, location: 0.8),
            ], startPoint: .top, endPoint: .bottom
          )
          .ignoresSafeArea(edges: .bottom)
          .allowsHitTesting(false)
        }
      }
      .scrollEdgeEffectStyle(.soft, for: .bottom)
      .scrollEdgeEffectStyle(.hard, for: .top)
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

/// Legt eine Seite über den Chat.
struct Blatt<Inhalt: View>: View {
  @ViewBuilder var inhalt: Inhalt
  @Environment(\.dismiss) private var schliessen

  var body: some View {
    NavigationStack {
      inhalt.toolbar {
        // Links, da steht auf Unterseiten auch der Pfeil zurück.
        ToolbarItem(placement: .cancellationAction) {
          Button("Schließen", systemImage: "xmark") { schliessen() }
            .labelStyle(.iconOnly)
            .tint(Gestalt.Farbe.text)
            // Schließt auch mit der Esc-Taste.
            .keyboardShortcut(.cancelAction)
        }
      }
    }
    .presentationBackground(Gestalt.Farbe.hintergrund)
  }
}

/// Überschrift und darunter Zeilen mit feinen Trennlinien. Damit sind alle Seiten gebaut.
struct Abschnitt<Inhalt: View>: View {
  var titel: String?
  var fuss: String?
  @ViewBuilder var inhalt: Inhalt

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      if let titel {
        Text(titel).font(Gestalt.Schrift.abschnitt).foregroundStyle(Gestalt.Farbe.nebentext)
          .padding(.bottom, 8)
          .accessibilityAddTraits(.isHeader)
      }
      // Jede Gruppe liegt auf einer eigenen Fläche, so sieht man, was zusammengehört.
      VStack(alignment: .leading, spacing: 0) {
        Group(subviews: inhalt) { zeilen in
          ForEach(zeilen) { zeile in
            zeile.frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
            if zeile.id != zeilen.last?.id { Gestalt.Farbe.linie.frame(height: 1) }
          }
        }
      }
      .padding(.horizontal, Gestalt.Mass.innen)
      .flaeche(Kante([.obenLinks, .untenRechts], schnitt: 14))
      if let fuss {
        Text(fuss).font(Gestalt.Schrift.winzig).foregroundStyle(Gestalt.Farbe.nebentext)
          .padding(.top, 6)
      }
    }
    .padding(.bottom, 24)
  }
}

/// Seite aus Abschnitten, für alles, was sich über den Chat legt.
struct Abschnittsseite<Inhalt: View>: View {
  let titel: String
  @ViewBuilder var inhalt: Inhalt

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 0) { inhalt }
        .padding(.horizontal, Gestalt.Mass.rand)
        .padding(.top, 12)
    }
    .font(Gestalt.Schrift.text)
    .foregroundStyle(Gestalt.Farbe.text)
    .seite(titel)
  }
}

/// Zeile, die zu einer weiteren Seite führt.
struct Weiter<Ziel: View>: View {
  let titel: String
  var wert = ""
  @ViewBuilder var ziel: () -> Ziel

  var body: some View {
    NavigationLink {
      ziel()
    } label: {
      HStack(spacing: 8) {
        Text(titel)
        Spacer(minLength: 12)
        Text(wert).foregroundStyle(Gestalt.Farbe.nebentext).lineLimit(1)
        Image(systemName: "chevron.right").font(.footnote.weight(.semibold))
          .foregroundStyle(Gestalt.Farbe.nebentext)
      }
      .frame(minHeight: 50)
      .contentShape(.rect)
    }
    .buttonStyle(Drueckbar())
  }
}

/// Bezeichnung links, Wert rechts.
struct Wertzeile: View {
  let titel: String
  let wert: String

  init(_ titel: String, _ wert: String) {
    self.titel = titel
    self.wert = wert
  }

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 12) {
      Text(titel)
      Spacer(minLength: 8)
      Text(wert).foregroundStyle(Gestalt.Farbe.nebentext).multilineTextAlignment(.trailing)
    }
    .padding(.vertical, 8)
    .accessibilityElement(children: .combine)
  }
}

/// Teilt Text oder Dateien über das Blatt von iOS.
@MainActor
enum Teilblatt {
  static func zeigen(_ dinge: [Any]) {
    let blatt = UIActivityViewController(activityItems: dinge, applicationActivities: nil)
    vorzeigen(blatt) { oben in
      // Am Mac und iPad ist das ein kleines Fenster. Ohne Anker stürzt die App dabei ab.
      blatt.popoverPresentationController?.sourceView = oben
      blatt.popoverPresentationController?.sourceRect = CGRect(x: oben.bounds.midX, y: oben.bounds.midY, width: 0, height: 0)
      blatt.popoverPresentationController?.permittedArrowDirections = []
    }
  }

  private static func vorzeigen(_ blatt: UIViewController, vorher: (UIView) -> Void = { _ in }) {
    let fenster = UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
    guard var oben = fenster?.rootViewController else { return }
    while let naechste = oben.presentedViewController { oben = naechste }
    vorher(oben.view)
    oben.present(blatt, animated: true)
  }

  /// Legt den Text als Datei ab und teilt sie.
  static func datei(_ name: String, _ inhalt: String) {
    let ziel = FileManager.default.temporaryDirectory.appending(path: name)
    do {
      try inhalt.write(to: ziel, atomically: true, encoding: .utf8)
      #if targetEnvironment(macCatalyst)
        // Am Mac ein normales „Sichern unter“, das Teilen-Fenster legt dort keine Datei ab.
        vorzeigen(UIDocumentPickerViewController(forExporting: [ziel], asCopy: true))
      #else
        zeigen([ziel])
      #endif
    } catch {
      Protokoll.gemeinsam.schreiben("Datei nicht geschrieben: \(error)")
    }
  }
}

extension View {
  /// Spürbare Rückmeldung, wenn sich `wert` ändert. Lässt sich in den Einstellungen abschalten.
  func haptik(_ art: SensoryFeedback, wenn wert: some Equatable) -> some View {
    modifier(Haptik(art: art, wert: wert))
  }
}

private struct Haptik<Wert: Equatable>: ViewModifier {
  let art: SensoryFeedback
  let wert: Wert
  @Environment(Zentrale.self) private var zentrale

  func body(content: Content) -> some View {
    content.sensoryFeedback(trigger: wert) { _, _ in zentrale.einstellungen.haptik ? art : nil }
  }
}

/// Seitlich wischbar, sobald der Inhalt breiter ist als der Platz. Wo es weitergeht, läuft er aus.
struct Seitlich<Inhalt: View>: View {
  @ViewBuilder let inhalt: Inhalt

  var body: some View {
    ScrollView(.horizontal) { inhalt }
      .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
      .scrollIndicators(.hidden)
      .modifier(Auslauf())
      // Formeln, Tabellen und Code laufen immer von links nach rechts.
      .environment(\.layoutDirection, .leftToRight)
  }
}

private struct Auslauf: ViewModifier {
  @State private var links = false
  @State private var rechts = false

  func body(content: Content) -> some View {
    content
      .onScrollGeometryChange(for: Bool.self) { mass in
        mass.contentOffset.x > 4
      } action: { _, neu in
        links = neu
      }
      .onScrollGeometryChange(for: Bool.self) { mass in
        mass.contentSize.width - mass.contentOffset.x - mass.containerSize.width > 4
      } action: { _, neu in
        rechts = neu
      }
      .mask {
        HStack(spacing: 0) {
          rand(links, .leading, .trailing)
          Color.black
          rand(rechts, .trailing, .leading)
        }
      }
  }

  private func rand(_ blass: Bool, _ aussen: UnitPoint, _ innen: UnitPoint) -> some View {
    LinearGradient(
      colors: [Color.black.opacity(blass ? 0 : 1), Color.black], startPoint: aussen, endPoint: innen
    )
    .frame(width: 26)
  }
}

private struct Erscheinen: ViewModifier {
  let neu: () -> Bool
  let weg: CGFloat
  /// Beginnt unsichtbar. Zweimal im selben Augenblick umzustellen ergäbe keine Bewegung.
  @State private var da = false
  @Environment(\.accessibilityReduceMotion) private var ohneBewegung

  func body(content: Content) -> some View {
    content
      .opacity(da ? 1 : 0)
      .offset(y: da || ohneBewegung ? 0 : weg)
      .onAppear {
        guard !da else { return }
        if neu() {
          withAnimation(Gestalt.Bewegung.ruhig.delay(0.05)) { da = true }
        } else {
          da = true
        }
      }
  }
}
