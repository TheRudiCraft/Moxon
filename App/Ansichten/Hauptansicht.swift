// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI
import UIKit

/// Seiten, die sich über den Chat legen.
enum Seite: String, Identifiable, CaseIterable {
  case bibliothek, plugins, einstellungen

  var id: String { rawValue }
  var name: String {
    switch self {
    case .bibliothek: "Bibliothek"
    case .plugins: "Plugins"
    case .einstellungen: "Einstellungen"
    }
  }
  var symbol: String {
    switch self {
    case .bibliothek: "photo.on.rectangle"
    case .plugins: "puzzlepiece.extension"
    case .einstellungen: "gearshape"
    }
  }
}

/// Der Chat und links daneben die Seitenleiste. Aufziehen geht mit dem Knopf oben oder per Wischen
/// von irgendwo im Chat.
struct Hauptansicht: View {
  @Environment(Zentrale.self) private var zentrale
  @State private var zug: CGFloat = 0

  var body: some View {
    @Bindable var zentrale = zentrale
    aufbau
      .background(Gestalt.Farbe.hintergrund, ignoresSafeAreaEdges: .all)
      .haptik(.impact(weight: .light, intensity: 0.6), wenn: zentrale.leisteOffen)
      .sheet(item: $zentrale.seite) { seite in
        switch seite {
        case .bibliothek: Blatt { Bibliothek() }
        case .plugins: Blatt { Pluginseite() }
        case .einstellungen: Blatt { Einstellungsseite() }
        }
      }
  }

  #if targetEnvironment(macCatalyst)
    @AppStorage(Mac.leiste) private var leisteSichtbar = true

    /// Am Mac ist Platz für beides nebeneinander.
    private var aufbau: some View {
      HStack(spacing: 0) {
        if leisteSichtbar {
          Seitenleiste(schliessen: {})
            .frame(width: Gestalt.Mass.seitenleisteMac)
          Gestalt.Farbe.linie.frame(width: 1).ignoresSafeArea()
        }
        Chatansicht(gespraech: zentrale.gespraech) {
          withAnimation(Gestalt.Bewegung.ruhig) { leisteSichtbar.toggle() }
        }
      }
      .onAppear { Mac.fensterEinrichten() }
    }
  #else
    private var aufbau: some View {
      GeometryReader { raum in
        let breite = min(Gestalt.Mass.seitenleiste, raum.size.width * 0.85)
        let weit = min(max((zentrale.leisteOffen ? breite : 0) + zug, 0), breite)
        ZStack(alignment: .leading) {
          Seitenleiste(schliessen: { leiste(false) })
            .frame(width: breite)
            .offset(x: (weit - breite) * 0.25)
            .accessibilityAction(.escape) { leiste(false) }
            .accessibilityHidden(!zentrale.leisteOffen)

          Chatansicht(gespraech: zentrale.gespraech, menue: { leiste(true) })
            .overlay {
              if weit > 0 {
                Gestalt.Farbe.hintergrund.opacity(0.55 * weit / breite)
                  .ignoresSafeArea()
                  .onTapGesture { leiste(false) }
                  .accessibilityHidden(true)
              }
            }
            .overlay(alignment: .leading) {
              Gestalt.Farbe.linie.frame(width: 1).ignoresSafeArea().opacity(weit > 0 ? 1 : 0)
            }
            .offset(x: weit)
            .accessibilityHidden(zentrale.leisteOffen)
        }
        .gesture(
          Wischgeste(offen: zentrale.leisteOffen) { weg in
            if zug == 0 { tastaturWeg() }
            zug = weg
          } fertig: { weg, tempo in
            let ziel = (zentrale.leisteOffen ? breite : 0) + weg + tempo * 0.15
            leiste(ziel > breite / 2)
          })
      }
    }
  #endif

  private func leiste(_ auf: Bool) {
    tastaturWeg()
    withAnimation(Gestalt.Bewegung.ruhig) {
      zentrale.leisteOffen = auf
      zug = 0
    }
  }
}

@MainActor
func tastaturWeg() {
  UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

/// Waagerechtes Wischen für die Seitenleiste. Senkrechtes Blättern und breite Tabellen gehen vor.
private struct Wischgeste: UIGestureRecognizerRepresentable {
  let offen: Bool
  let bewegt: (CGFloat) -> Void
  let fertig: (_ weg: CGFloat, _ tempo: CGFloat) -> Void

  func makeCoordinator(converter: CoordinateSpaceConverter) -> Helfer { Helfer() }

  func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
    let geste = UIPanGestureRecognizer()
    geste.maximumNumberOfTouches = 1
    geste.delegate = context.coordinator
    context.coordinator.offen = offen
    return geste
  }

  func updateUIGestureRecognizer(_ geste: UIPanGestureRecognizer, context: Context) {
    context.coordinator.offen = offen
  }

  func handleUIGestureRecognizerAction(_ geste: UIPanGestureRecognizer, context: Context) {
    let weg = geste.translation(in: geste.view).x
    switch geste.state {
    case .began, .changed: bewegt(weg)
    case .ended: fertig(weg, geste.velocity(in: geste.view).x)
    case .cancelled, .failed: fertig(0, 0)
    default: break
    }
  }

  final class Helfer: NSObject, UIGestureRecognizerDelegate {
    var offen = false

    func gestureRecognizerShouldBegin(_ geste: UIGestureRecognizer) -> Bool {
      guard let geste = geste as? UIPanGestureRecognizer, let ansicht = geste.view else { return false }
      let tempo = geste.velocity(in: ansicht)
      guard abs(tempo.x) > abs(tempo.y) * 1.3, offen ? tempo.x < 0 : tempo.x > 0 else { return false }
      // Steckt man mitten in einer breiten Tabelle, wischt man erst die zurück.
      var stelle = ansicht.hitTest(geste.location(in: ansicht), with: nil)
      while let jetzt = stelle, jetzt !== ansicht {
        if let rolle = jetzt as? UIScrollView, rolle.contentSize.width > rolle.bounds.width + 1,
          rolle.contentOffset.x > 1
        {
          return false
        }
        stelle = jetzt.superview
      }
      return true
    }

    func gestureRecognizer(
      _ geste: UIGestureRecognizer, shouldBeRequiredToFailBy andere: UIGestureRecognizer
    ) -> Bool {
      andere is UIPanGestureRecognizer && andere.view is UIScrollView
    }
  }
}
