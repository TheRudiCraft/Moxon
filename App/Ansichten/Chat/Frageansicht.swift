// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import QuickLook
import SwiftUI

/// Eigene Nachricht, rechts auf einer Fläche. Darüber Bilder und Dateien.
struct Frageansicht: View {
  let nachricht: Nachricht
  let gespraech: Gespraech
  @State private var ganz = false
  @State private var waehltAus = false
  @Environment(\.akzent) private var akzent

  private var lang: Bool { nachricht.text.count > 900 || nachricht.text.count(where: \.isNewline) > 18 }

  var body: some View {
    VStack(alignment: .trailing, spacing: 8) {
      if !nachricht.anhaenge.isEmpty { Anhangreihe(anhaenge: nachricht.anhaenge) }
      if !nachricht.text.isEmpty {
        VStack(alignment: .leading, spacing: 10) {
          Text(verbatim: nachricht.text)
            .font(Gestalt.Schrift.text)
            .lineSpacing(3)
            .lineLimit(lang && !ganz ? 14 : nil)
          if lang {
            Button(ganz ? "Weniger" : "Alles zeigen") {
              withAnimation(Gestalt.Bewegung.ruhig) { ganz.toggle() }
            }
            .font(Gestalt.Schrift.abschnitt)
            .foregroundStyle(Gestalt.Farbe.nebentext)
          }
        }
        .foregroundStyle(Gestalt.Farbe.text)
        .padding(.horizontal, Gestalt.Mass.innen)
        .padding(.vertical, 12)
        // Ein Hauch Hauptfarbe hebt die eigene Nachricht ab.
        .background(akzent.flaeche.opacity(0.11), in: Kante())
        .flaeche()
        .environment(\.layoutDirection, Schreibrichtung.von(nachricht.text))
        .contentShape(.contextMenuPreview, Kante())
        .contextMenu {
          Group {
            Button("Kopieren", systemImage: "square.on.square") { UIPasteboard.general.string = nachricht.text }
            Button("Text auswählen", systemImage: "character.cursor.ibeam") { waehltAus = true }
            if !gespraech.antwortet {
              Button("Bearbeiten", systemImage: "pencil") { gespraech.bearbeiten(nachricht) }
            }
          }
          .tint(Gestalt.Farbe.text)
        }
      }
    }
    .frame(maxWidth: 340, alignment: .trailing)
    .frame(maxWidth: .infinity, alignment: .trailing)
    .erscheinen(wenn: { gespraech.istFrisch(nachricht.id) }, von: 28)
    .accessibilityElement(children: .contain)
    .accessibilityLabel("Du")
    .accessibilityAction(named: "Bearbeiten") { gespraech.bearbeiten(nachricht) }
    .sheet(isPresented: $waehltAus) { Blatt { Textauswahl(text: nachricht.text) } }
  }
}

/// Bilder und Dateien einer Nachricht. Antippen öffnet sie groß.
struct Anhangreihe: View {
  let anhaenge: [Anhang]
  /// Nur im Eingabefeld.
  var entfernen: ((Anhang) -> Void)?
  @Environment(Zentrale.self) private var zentrale
  @State private var offen: URL?

  var body: some View {
    ScrollView(.horizontal) {
      HStack(spacing: 8) {
        ForEach(anhaenge) { anhang in
          Button { offen = zentrale.archiv.adresse(anhang) } label: {
            if anhang.art == .bild {
              Vorschaubild(datei: zentrale.archiv.adresse(anhang))
                .frame(width: seite, height: seite)
                .clipShape(Kante(schnitt: entfernen == nil ? Gestalt.Mass.schnitt : 8))
                .accessibilityLabel("Bild")
            } else {
              Dateischild(name: anhang.name, imFeld: entfernen != nil)
            }
          }
          .buttonStyle(Drueckbar())
          .overlay(alignment: .topTrailing) {
            if let entfernen {
              Button { entfernen(anhang) } label: {
                Image(systemName: "xmark").font(.system(size: 10, weight: .bold))
                  .foregroundStyle(Gestalt.Farbe.hintergrund)
                  .frame(width: 22, height: 22)
                  .background(Gestalt.Farbe.text, in: Kante(.untenLinks, schnitt: 7))
                  .frame(width: 40, height: 40, alignment: .topTrailing)
                  .contentShape(.rect)
              }
              .accessibilityLabel("\(anhang.name) entfernen")
            }
          }
        }
      }
    }
    .scrollIndicators(.hidden)
    .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
    .defaultScrollAnchor(entfernen == nil ? .trailing : .leading)
    .fixedSize(horizontal: false, vertical: true)
    .quickLookPreview($offen)
  }

  private var seite: CGFloat { entfernen != nil ? 64 : anhaenge.count == 1 ? 220 : 130 }
}

struct Dateischild: View {
  let name: String
  /// Im Eingabefeld ist es so hoch wie die Bilder und lässt rechts Platz zum Entfernen.
  var imFeld = false
  @Environment(\.akzent) private var akzent

  var body: some View {
    HStack(spacing: 10) {
      Image(systemName: "doc.text").foregroundStyle(akzent.zweittext)
      Text(name).font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.text)
        .lineLimit(1).truncationMode(.middle)
    }
    .padding(.leading, 14)
    .padding(.trailing, imFeld ? 32 : 14)
    .frame(maxWidth: 240, minHeight: imFeld ? 64 : 46)
    .background { if imFeld { Kante(schnitt: 8).fill(Gestalt.Farbe.ruhend) } else { Color.clear.flaeche(Kante(schnitt: 8)) } }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Datei \(name)")
  }
}

/// Kleines Bild, abseits der Oberfläche geladen.
struct Vorschaubild: View {
  let datei: URL
  @State private var bild: UIImage?

  var body: some View {
    Gestalt.Farbe.linie
      .overlay {
        if let bild { Image(uiImage: bild).resizable().scaledToFill() }
      }
      .clipped()
      .task(id: datei) {
        guard bild == nil else { return }
        bild = await UIImage(contentsOfFile: datei.path)?.byPreparingThumbnail(ofSize: CGSize(width: 660, height: 660))
      }
  }
}
