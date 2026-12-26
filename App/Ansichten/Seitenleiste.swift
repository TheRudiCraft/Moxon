// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI

/// Links neben dem Chat: suchen, neue Chats, Angeheftetes, Ordner und der Verlauf.
struct Seitenleiste: View {
  let schliessen: () -> Void

  @Environment(Zentrale.self) private var zentrale
  @Environment(\.dynamicTypeSize) private var schriftgroesse
  @Environment(\.akzent) private var akzent
  @State private var suche = ""
  @State private var offeneOrdner: Set<UUID> = []
  @State private var benannt: Benannt?
  @State private var name = ""
  @State private var geloescht: Unterhaltung?
  @FocusState private var sucht: Bool

  private enum Benannt { case chat(UUID), ordner(UUID), neuerOrdner }

  var body: some View {
    VStack(spacing: 0) {
      suchfeld
      ScrollView {
        LazyVStack(alignment: .leading, spacing: 0) {
          if suche.trimmingCharacters(in: .whitespaces).isEmpty { uebersicht } else { funde }
        }
        .padding(.horizontal, 10)
        .padding(.bottom, 24)
      }
      .scrollDismissesKeyboard(.immediately)
      if !sucht {
        Gestalt.Farbe.linie.frame(height: 1)
        VStack(alignment: .leading, spacing: 0) {
          ForEach(Seite.allCases) { seite in
            zeile(seite.name, symbol: seite.symbol) { zentrale.seite = seite }
          }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
      }
    }
    .background(Gestalt.Farbe.hintergrund, ignoresSafeAreaEdges: .all)
    .alert(alarmtitel, isPresented: Binding(get: { benannt != nil }, set: { if !$0 { benannt = nil } })) {
      TextField("Name", text: $name)
      Button("Sichern", action: benennen)
      Button("Abbrechen", role: .cancel) {}
    }
    .confirmationDialog(
      "\u{201E}\(geloescht?.anzeigetitel ?? "")\u{201C} löschen?",
      isPresented: Binding(get: { geloescht != nil }, set: { if !$0 { geloescht = nil } }), titleVisibility: .visible
    ) {
      Button("Löschen", role: .destructive) { geloescht.map { zentrale.loeschen($0.id) } }
    }
    .onChange(of: zentrale.leisteOffen) { _, offen in if !offen { suche = "" } }
  }

  private var suchfeld: some View {
    HStack(spacing: 10) {
      Image(systemName: "magnifyingglass").foregroundStyle(Gestalt.Farbe.nebentext).accessibilityHidden(true)
      TextField(
        "Suche", text: $suche, prompt: Text("Alle Chats durchsuchen").foregroundStyle(Gestalt.Farbe.nebentext)
      )
      .focused($sucht)
      .submitLabel(.search)
      .autocorrectionDisabled()
      if !suche.isEmpty {
        Button { suche = "" } label: { Image(systemName: "xmark").foregroundStyle(Gestalt.Farbe.nebentext) }
          .accessibilityLabel("Suche leeren")
      }
    }
    .font(Gestalt.Schrift.text)
    .foregroundStyle(Gestalt.Farbe.text)
    .padding(.horizontal, 14)
    .frame(minHeight: 46)
    .flaeche(Kante(.obenLinks))
    .padding(.horizontal, 14)
    .padding(.top, 8)
    .padding(.bottom, 10)
  }

  // MARK: Übersicht

  @ViewBuilder
  private var uebersicht: some View {
    zeile("Neuer Chat", symbol: "square.and.pencil", schrift: Gestalt.Schrift.betont) {
      zentrale.neuerChat()
      schliessen()
    }
    zeile("Privater Chat", symbol: "eye.slash") {
      zentrale.neuerChat(privat: true)
      schliessen()
    }

    let angeheftet = zentrale.chats.filter(\.angeheftet).sorted { $0.geaendert > $1.geaendert }
    if !angeheftet.isEmpty {
      ueberschrift("Angeheftet")
      ForEach(angeheftet) { chatzeile($0) }
    }

    HStack {
      ueberschrift("Ordner")
      Spacer()
      Symbolknopf(symbol: "plus", name: "Neuer Ordner") {
        name = ""
        benannt = .neuerOrdner
      }
      .padding(.top, 14)
    }
    ForEach(zentrale.ordner) { ordner in
      let chats = zentrale.chats.filter { $0.ordner == ordner.id }.sorted { $0.geaendert > $1.geaendert }
      ordnerzeile(ordner, anzahl: chats.count)
      if offeneOrdner.contains(ordner.id) {
        ForEach(chats) { chatzeile($0, eingerueckt: true) }
        if chats.isEmpty {
          Text("Noch leer. Halte einen Chat gedrückt, um ihn hierher zu legen.")
            .font(Gestalt.Schrift.winzig).foregroundStyle(Gestalt.Farbe.nebentext)
            .padding(.leading, 26).padding(.bottom, 10)
        }
      }
    }

    ForEach(Verlauf.gruppen(zentrale.chats.filter { !$0.angeheftet && $0.ordner == nil }, heute: Date())) { gruppe in
      ueberschrift(gruppe.titel)
      ForEach(gruppe.chats) { chatzeile($0) }
    }
  }

  // MARK: Suche

  @ViewBuilder
  private var funde: some View {
    let treffer = Chatsuche.suchen(suche, in: zentrale.chats)
    if treffer.isEmpty {
      Text("Nichts gefunden").font(Gestalt.Schrift.text).foregroundStyle(Gestalt.Farbe.nebentext)
        .padding(.horizontal, 10).padding(.top, 12)
    }
    ForEach(treffer) { fund in
      Button {
        zentrale.oeffnen(fund.chat.id, bei: fund.nachricht)
        schliessen()
      } label: {
        VStack(alignment: .leading, spacing: 3) {
          Text(fund.chat.anzeigetitel).font(Gestalt.Schrift.text).foregroundStyle(Gestalt.Farbe.text).lineLimit(zeilen).multilineTextAlignment(.leading)
          if let ausschnitt = fund.ausschnitt {
            Text(ausschnitt).font(Gestalt.Schrift.winzig).foregroundStyle(Gestalt.Farbe.nebentext).lineLimit(2)
          }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 9)
        .contentShape(.rect)
      }
      .buttonStyle(Drueckbar())
    }
  }

  // MARK: Zeilen

  /// Bei sehr großer Schrift wäre von einem langen Namen sonst kaum etwas zu lesen.
  private var zeilen: Int { schriftgroesse.isAccessibilitySize ? 2 : 1 }

  private func ueberschrift(_ text: String) -> some View {
    Text(text).font(Gestalt.Schrift.abschnitt).foregroundStyle(Gestalt.Farbe.nebentext)
      .padding(.horizontal, 10)
      .padding(.top, 22)
      .padding(.bottom, 4)
      .accessibilityAddTraits(.isHeader)
  }

  private func zeile(
    _ text: String, symbol: String, schrift: Font = Gestalt.Schrift.text, aktion: @escaping () -> Void
  ) -> some View {
    Button(action: aktion) {
      HStack(spacing: 12) {
        Image(systemName: symbol).foregroundStyle(akzent.zweittext).frame(width: 24).accessibilityHidden(true)
        Text(text).font(schrift).foregroundStyle(Gestalt.Farbe.text)
      }
      .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
      .padding(.horizontal, 10)
      .contentShape(.rect)
    }
    .buttonStyle(Drueckbar())
  }

  private func chatzeile(_ chat: Unterhaltung, eingerueckt: Bool = false) -> some View {
    let offen = chat.id == zentrale.gespraech.chat.id
    return Button {
      zentrale.oeffnen(chat.id)
      schliessen()
    } label: {
      HStack(spacing: 8) {
        Text(chat.anzeigetitel).font(Gestalt.Schrift.text).foregroundStyle(Gestalt.Farbe.text).lineLimit(zeilen).multilineTextAlignment(.leading)
        Spacer(minLength: 0)
        if zentrale.istAmAntworten(chat.id) { Moxonzeichen(regung: .schreibt, groesse: 20) }
      }
      .frame(minHeight: 46)
      .padding(.leading, eingerueckt ? 26 : 10)
      .padding(.trailing, 10)
      .background { if offen { Color.clear.flaeche() } }
      .contentShape(.rect)
    }
    .buttonStyle(Drueckbar())
    .contentShape(.contextMenuPreview, Kante())
    .contextMenu {
      Chatmenue(
        chat: chat,
        umbenennen: {
          name = chat.titel
          benannt = .chat(chat.id)
        }, loeschen: { geloescht = chat })
    }
    .accessibilityAddTraits(offen ? .isSelected : [])
  }

  private func ordnerzeile(_ ordner: Chatordner, anzahl: Int) -> some View {
    let offen = offeneOrdner.contains(ordner.id)
    return Button {
      withAnimation(Gestalt.Bewegung.ruhig) {
        if offen { offeneOrdner.remove(ordner.id) } else { offeneOrdner.insert(ordner.id) }
      }
    } label: {
      HStack(spacing: 8) {
        Text(ordner.name).foregroundStyle(Gestalt.Farbe.text).lineLimit(zeilen).multilineTextAlignment(.leading)
        Spacer(minLength: 0)
        Text(anzahl, format: .number).foregroundStyle(Gestalt.Farbe.nebentext).monospacedDigit()
        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
          .foregroundStyle(Gestalt.Farbe.nebentext)
          .rotationEffect(.degrees(offen ? 90 : 0))
      }
      .font(Gestalt.Schrift.text)
      .frame(minHeight: 46)
      .padding(.horizontal, 10)
      .contentShape(.rect)
    }
    .buttonStyle(Drueckbar())
    .contextMenu {
      Button("Umbenennen", systemImage: "pencil") {
        name = ordner.name
        benannt = .ordner(ordner.id)
      }
      .tint(Gestalt.Farbe.text)
      Button("Ordner löschen", systemImage: "trash", role: .destructive) { zentrale.ordnerLoeschen(ordner.id) }
        .tint(Gestalt.Farbe.warnung)
    }
    .accessibilityLabel("Ordner \(ordner.name), \(anzahl) \(anzahl == 1 ? "Chat" : "Chats")")
    .accessibilityValue(offen ? "aufgeklappt" : "zugeklappt")
  }

  // MARK: Namen

  private var alarmtitel: String {
    switch benannt {
    case .chat: "Chat umbenennen"
    case .ordner: "Ordner umbenennen"
    case .neuerOrdner, nil: "Neuer Ordner"
    }
  }

  private func benennen() {
    switch benannt {
    case .chat(let id): zentrale.umbenennen(id, name)
    case .ordner(let id): zentrale.ordnerUmbenennen(id, name)
    case .neuerOrdner: if let neu = zentrale.ordnerAnlegen(name) { offeneOrdner.insert(neu.id) }
    case nil: break
    }
  }
}
