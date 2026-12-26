// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI

/// Zeigt das Zeichen und lässt es sich bewegen. Punkte und Bewegungen stehen in Gestalt.swift.
struct Moxonzeichen: View {
  var regung = Gestalt.Regung.ruhe
  var groesse: CGFloat = 26
  /// Die Klingen fallen beim Erscheinen nacheinander an ihren Platz.
  var mitAuftritt = false

  @Environment(\.akzent) private var akzent
  @Environment(\.accessibilityReduceMotion) private var ohneBewegung
  /// Läuft beim Zurückkehren in die Ruhe noch kurz weiter.
  @State private var letzte = Gestalt.Regung.ruhe
  @State private var staerke = 0.0
  @State private var gelandet = [false, false, false, false]

  var body: some View {
    ZStack {
      if mitAuftritt, !ohneBewegung {
        // Jede Klinge ist ein eigenes Bild, damit sie für sich fallen kann.
        ForEach(0..<Gestalt.zeichen.count, id: \.self) { klinge in
          bild(nur: klinge)
            .offset(y: gelandet[klinge] ? 0 : -Gestalt.Bewegung.fallhoehe * groesse / 124)
            .opacity(gelandet[klinge] ? 1 : 0)
            .animation(Gestalt.Bewegung.auftritt(klinge), value: gelandet[klinge])
        }
      } else {
        bild(nur: nil)
      }
    }
    .frame(width: groesse, height: groesse)
    .onAppear { gelandet = [true, true, true, true] }
    .onChange(of: regung, initial: true) { _, neu in
      if neu != .ruhe { letzte = neu }
      withAnimation(Gestalt.Bewegung.ruhig) { staerke = neu == .ruhe ? 0 : 1 }
    }
    .accessibilityHidden(true)
  }

  private func bild(nur: Int?) -> some View {
    TimelineView(.animation(minimumInterval: 1 / 60, paused: regung == .ruhe)) { zeit in
      Zeichenbild(
        regung: letzte, t: zeit.date.timeIntervalSinceReferenceDate, ohneBewegung: ohneBewegung,
        farbe: akzent.flaeche, zweit: akzent.zweit, nur: nur, staerke: staerke)
    }
  }
}

private struct Zeichenbild: View, Animatable {
  let regung: Gestalt.Regung
  let t: Double
  let ohneBewegung: Bool
  let farbe: Color
  let zweit: Color
  /// Nur diese Klinge zeichnen, `nil` heißt alle.
  let nur: Int?
  var staerke: Double

  var animatableData: Double {
    get { staerke }
    set { staerke = newValue }
  }

  var body: some View {
    Canvas { bild, groesse in
      // Etwas Luft am Rand, damit nichts abgeschnitten wird, wenn sich die Klingen bewegen.
      let mass = min(groesse.width, groesse.height) / 124
      let rand = (min(groesse.width, groesse.height) - 100 * mass) / 2
      for (nummer, punkte) in Gestalt.zeichen.enumerated() where nur == nil || nur == nummer {
        let versatz = ohneBewegung ? .zero : Gestalt.versatz(nummer, regung, t: t)
        let ecken = punkte.map {
          CGPoint(
            x: rand + ($0.x + versatz.width * staerke) * mass,
            y: rand + ($0.y + versatz.height * staerke) * mass)
        }
        var pfad = Path()
        pfad.addLines(ecken)
        pfad.closeSubpath()
        let deckkraft = ohneBewegung ? Gestalt.deckkraft(nummer, regung, t: t) : 1
        let ton = Gestalt.istInnen(nummer) ? zweit : farbe
        bild.fill(pfad, with: .color(ton.opacity(1 - (1 - deckkraft) * staerke)))
      }
    }
  }
}
