// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import QuickLook
import SwiftUI

/// Alle Bilder und Dateien aus den Chats.
struct Bibliothek: View {
  private enum Art: String, CaseIterable, Identifiable {
    case bilder = "Bilder"
    case dateien = "Dateien"
    var id: String { rawValue }
  }

  private struct Fund: Identifiable {
    let anhang: Anhang
    let chat: Unterhaltung
    let nachricht: UUID
    var id: UUID { anhang.id }
  }

  @Environment(Zentrale.self) private var zentrale
  @Environment(\.dismiss) private var schliessen
  @State private var art = Art.bilder
  @State private var offen: URL?
  @State private var geloescht: Fund?

  var body: some View {
    let alle = zentrale.chats.sorted { $0.geaendert > $1.geaendert }.flatMap { chat in
      chat.nachrichten.reversed().flatMap { nachricht in
        nachricht.anhaenge.map { Fund(anhang: $0, chat: chat, nachricht: nachricht.id) }
      }
    }
    let funde = alle.filter { ($0.anhang.art == .bild) == (art == .bilder) }
    ScrollView {
      Picker("Art", selection: $art) { ForEach(Art.allCases) { Text($0.rawValue).tag($0) } }
        .pickerStyle(.segmented)
        .padding(.horizontal, Gestalt.Mass.rand)
        .padding(.vertical, 12)
      if funde.isEmpty {
        Text(
          art == .bilder
            ? "Bilder, die du in einen Chat schickst, findest du hier wieder."
            : "PDFs und andere Dateien, die du in einen Chat schickst, findest du hier wieder."
        )
        .font(Gestalt.Schrift.text)
        .foregroundStyle(Gestalt.Farbe.nebentext)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Gestalt.Mass.rand)
        .padding(.top, 12)
      } else if art == .bilder {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
          ForEach(funde) { fund in
            knopf(fund) {
              Vorschaubild(datei: zentrale.archiv.adresse(fund.anhang)).aspectRatio(1, contentMode: .fit)
                .clipShape(Kante(schnitt: 10))
            }
            .accessibilityLabel("Bild aus \(fund.chat.anzeigetitel)")
          }
        }
        .padding(.horizontal, Gestalt.Mass.rand)
      } else {
        LazyVStack(alignment: .leading, spacing: 0) {
          ForEach(funde) { fund in
            knopf(fund) {
              HStack(spacing: 14) {
                Image(systemName: "doc.text").foregroundStyle(Gestalt.Farbe.nebentext)
                VStack(alignment: .leading, spacing: 2) {
                  Text(fund.anhang.name).foregroundStyle(Gestalt.Farbe.text).lineLimit(1).truncationMode(.middle)
                  Text(fund.chat.anzeigetitel).font(Gestalt.Schrift.winzig)
                    .foregroundStyle(Gestalt.Farbe.nebentext).lineLimit(1)
                }
                Spacer(minLength: 0)
              }
              .frame(minHeight: 60)
            }
            Gestalt.Farbe.linie.frame(height: 1)
          }
        }
        .padding(.horizontal, Gestalt.Mass.rand)
      }
    }
    .seite("Bibliothek")
    .quickLookPreview($offen)
    .confirmationDialog(
      "Aus der Bibliothek und dem Chat löschen?",
      isPresented: Binding(get: { geloescht != nil }, set: { if !$0 { geloescht = nil } }), titleVisibility: .visible
    ) {
      Button("Löschen", role: .destructive) {
        geloescht.map { zentrale.anhangLoeschen($0.anhang, aus: $0.chat.id) }
      }
    }
  }

  private func knopf(_ fund: Fund, @ViewBuilder _ inhalt: () -> some View) -> some View {
    let datei = zentrale.archiv.adresse(fund.anhang)
    return Button { offen = datei } label: { inhalt().contentShape(.rect) }
      .buttonStyle(Drueckbar())
      .contextMenu {
        Button("Zum Chat", systemImage: "bubble.left") {
          zentrale.oeffnen(fund.chat.id, bei: fund.nachricht)
          zentrale.leisteOffen = false
          schliessen()
        }
        Button("Teilen", systemImage: "square.and.arrow.up") { Teilblatt.zeigen([datei]) }
        Button("Löschen", systemImage: "trash", role: .destructive) { geloescht = fund }
      }
  }
}
