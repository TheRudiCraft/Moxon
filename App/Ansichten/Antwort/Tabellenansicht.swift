// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI

/// Tabelle mit feinen Linien. Breite Tabellen kann man seitlich wischen.
struct Tabellenansicht: View {
  let tabelle: Textaufbau.Tabelle
  @Environment(\.zeilenbreite) private var breite

  var body: some View {
    let spalten = max(1, tabelle.kopf.count)
    Seitlich {
      Tabellenraster(spalten: spalten, mindestbreite: breite) {
        ForEach(0..<spalten, id: \.self) { spalte in
          zelle(tabelle.kopf[spalte], spalte, kopf: true)
        }
        ForEach(Array(tabelle.zeilen.enumerated()), id: \.offset) { _, zeile in
          ForEach(0..<spalten, id: \.self) { spalte in
            zelle(spalte < zeile.count ? zeile[spalte] : [], spalte, kopf: false)
          }
        }
      }
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel("Tabelle mit \(tabelle.zeilen.count) Zeilen und \(spalten) Spalten")
  }

  private func zelle(_ laeufe: [Textaufbau.Lauf], _ spalte: Int, kopf: Bool) -> some View {
    let seite = spalte < tabelle.seiten.count ? tabelle.seiten[spalte] : .links
    let (waagerecht, text): (HorizontalAlignment, TextAlignment) =
      switch seite {
      case .links: (.leading, .leading)
      case .mitte: (.center, .center)
      case .rechts: (.trailing, .trailing)
      }
    return Zeilen(laeufe: laeufe, schrift: kopf ? .kopfzelle : .zelle, fuellend: false)
      .foregroundStyle(kopf ? Gestalt.Farbe.nebentext : Gestalt.Farbe.text)
      .multilineTextAlignment(text)
      .padding(.vertical, 9)
      .padding(.trailing, spalte == tabelle.kopf.count - 1 ? 0 : 18)
      .frame(
        maxWidth: .infinity, maxHeight: .infinity,
        alignment: Alignment(horizontal: waagerecht, vertical: kopf ? .bottom : .top))
      .overlay(alignment: .bottom) { Rectangle().fill(Gestalt.Farbe.linie).frame(height: 1) }
      .accessibilityLabel(
        kopf || spalte >= tabelle.kopf.count
          ? Reintext.zeile(laeufe) : "\(Reintext.zeile(tabelle.kopf[spalte])): \(Reintext.zeile(laeufe))")
  }
}

/// Verteilt Spalten nach ihrem Inhalt. Lange Texte brechen um, statt die Tabelle endlos breit
/// zu machen, und schmale Tabellen füllen die ganze Breite.
private struct Tabellenraster: Layout {
  let spalten: Int
  let mindestbreite: CGFloat
  private let hoechstens: CGFloat = 230

  struct Speicher {
    var breiten: [CGFloat] = []
    var hoehen: [CGFloat] = []
  }

  func makeCache(subviews: Subviews) -> Speicher { berechnen(subviews) }
  func updateCache(_ cache: inout Speicher, subviews: Subviews) { cache = berechnen(subviews) }

  private func berechnen(_ zellen: Subviews) -> Speicher {
    var breiten = [CGFloat](repeating: 30, count: spalten)
    for (nummer, zelle) in zellen.enumerated() {
      let wunsch = min(hoechstens, zelle.sizeThatFits(.unspecified).width.rounded(.up))
      breiten[nummer % spalten] = max(breiten[nummer % spalten], wunsch)
    }
    let summe = breiten.reduce(0, +)
    if summe < mindestbreite { breiten = breiten.map { $0 + (mindestbreite - summe) * $0 / summe } }
    var hoehen: [CGFloat] = []
    for (nummer, zelle) in zellen.enumerated() {
      let hoehe = zelle.sizeThatFits(ProposedViewSize(width: breiten[nummer % spalten], height: nil)).height
      if nummer % spalten == 0 { hoehen.append(hoehe) } else { hoehen[hoehen.count - 1] = max(hoehen.last!, hoehe) }
    }
    return Speicher(breiten: breiten, hoehen: hoehen)
  }

  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Speicher) -> CGSize {
    CGSize(width: cache.breiten.reduce(0, +), height: cache.hoehen.reduce(0, +))
  }

  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Speicher) {
    var y = bounds.minY
    for zeile in cache.hoehen.indices {
      var x = bounds.minX
      for spalte in 0..<spalten {
        let nummer = zeile * spalten + spalte
        guard nummer < subviews.count else { return }
        subviews[nummer].place(
          at: CGPoint(x: x, y: y),
          proposal: ProposedViewSize(width: cache.breiten[spalte], height: cache.hoehen[zeile]))
        x += cache.breiten[spalte]
      }
      y += cache.hoehen[zeile]
    }
  }
}
