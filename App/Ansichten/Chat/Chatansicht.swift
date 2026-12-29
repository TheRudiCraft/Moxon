// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI

/// Der offene Chat mit Kopfzeile, Verlauf und Eingabefeld.
struct Chatansicht: View {
  let gespraech: Gespraech
  let menue: () -> Void

  @Environment(Zentrale.self) private var zentrale
  @State private var benennt = false
  @State private var neuerName = ""
  @State private var loescht = false

  var body: some View {
    NavigationStack {
      ZStack {
        Group {
          if gespraech.chat.nachrichten.isEmpty {
            Leerchat(privat: gespraech.chat.privat) { gespraech.eingabe = $0 }
          } else {
            Verlaufsansicht(gespraech: gespraech)
          }
        }
        .id(gespraech.id)
        // Beim Wechsel des Chats blendet der neue ein.
        .transition(.asymmetric(insertion: .opacity, removal: .identity))
      }
      .animation(Gestalt.Bewegung.ruhig, value: gespraech.id)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(Gestalt.Farbe.hintergrund)
      .untereLeiste { Eingabefeld(gespraech: gespraech).id(gespraech.id).lesebreite() }
      #if targetEnvironment(macCatalyst)
        // Dateien und Bilder aus dem Finder einfach ins Fenster ziehen.
        .dropDestination(for: URL.self) { dateien, _ in
          for datei in dateien where datei.isFileURL {
            gespraech.anhaengen { try await Dateileser.anhang(aus: datei, archiv: $0) }
          }
          return true
        }
      #endif
      .navigationBarTitleDisplayMode(.inline)
      // Hinter dem Chatnamen darf beim Scrollen kein Text durchscheinen.
      .toolbarBackground(Gestalt.Farbe.hintergrund, for: .navigationBar)
      .toolbarBackgroundVisibility(.visible, for: .navigationBar)
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button(action: menue) { Image(systemName: "line.3.horizontal.decrease").symbolVariant(.none) }
            .accessibilityLabel("Menü")
            .tint(Gestalt.Farbe.text)
        }
        ToolbarItem(placement: .principal) { kopf }
        ToolbarItem(placement: .topBarTrailing) {
          Button { zentrale.neuerChat() } label: { Image(systemName: "square.and.pencil") }
            .accessibilityLabel("Neuer Chat")
            .tint(Gestalt.Farbe.text)
        }
      }
    }
    .alert("Chat umbenennen", isPresented: $benennt) {
      TextField("Name", text: $neuerName)
      Button("Sichern") { zentrale.umbenennen(gespraech.chat.id, neuerName) }
      Button("Abbrechen", role: .cancel) {}
    }
    .confirmationDialog("Diesen Chat löschen?", isPresented: $loescht, titleVisibility: .visible) {
      Button("Löschen", role: .destructive) { zentrale.loeschen(gespraech.chat.id) }
    }
  }

  private var kopf: some View {
    Menu {
      Section {
        ForEach(Modell.Stufe.allCases) { stufe in
          Toggle(isOn: Binding(get: { gespraech.chat.stufe == stufe }, set: { _ in gespraech.stufeWaehlen(stufe) })) {
            Text(stufe.name)
            Text(stufe.beschreibung)
          }
          .disabled(gespraech.antwortet)
        }
      }
      if !gespraech.chat.nachrichten.isEmpty, !gespraech.chat.privat {
        Section {
          Chatmenue(
            chat: gespraech.chat,
            umbenennen: {
              neuerName = gespraech.chat.titel
              benennt = true
            }, loeschen: { loescht = true })
        }
      }
    } label: {
      VStack(spacing: 1) {
        Text(gespraech.chat.anzeigetitel)
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(Gestalt.Farbe.text)
        HStack(spacing: 4) {
          Text(gespraech.chat.stufe.name)
          Image(systemName: "chevron.down").font(.system(size: 8, weight: .bold))
        }
        .font(.caption)
        .foregroundStyle(Gestalt.Farbe.nebentext)
      }
      .lineLimit(1)
      .frame(maxWidth: 220)
      .contentShape(.rect)
    }
    .buttonStyle(Drueckbar())
    .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    .accessibilityLabel("\(gespraech.chat.anzeigetitel), Stufe \(gespraech.chat.stufe.name)")
    .accessibilityHint("Öffnet die Auswahl der Stufe")
  }
}

/// Was man mit einem Chat machen kann. Steht im Titel und in der Seitenleiste.
struct Chatmenue: View {
  let chat: Unterhaltung
  let umbenennen: () -> Void
  let loeschen: () -> Void
  @Environment(Zentrale.self) private var zentrale

  var body: some View {
    knoepfe.tint(Gestalt.Farbe.text)
    Button("Löschen", systemImage: "trash", role: .destructive, action: loeschen).tint(Gestalt.Farbe.warnung)
  }

  @ViewBuilder
  private var knoepfe: some View {
    Button("Umbenennen", systemImage: "pencil", action: umbenennen)
    Button(chat.angeheftet ? "Lösen" : "Anheften", systemImage: chat.angeheftet ? "pin.slash" : "pin") {
      zentrale.anheften(chat.id, !chat.angeheftet)
    }
    if !zentrale.ordner.isEmpty {
      Menu("In einen Ordner", systemImage: "folder") {
        ForEach(zentrale.ordner) { ordner in
          Toggle(
            ordner.name,
            isOn: Binding(
              get: { chat.ordner == ordner.id },
              set: { zentrale.verschieben(chat.id, in: $0 ? ordner.id : nil) }))
        }
      }
    }
    Button("Exportieren", systemImage: "square.and.arrow.up") {
      if let datei = zentrale.exportieren(chat.id) { Teilblatt.zeigen([datei]) }
    }
  }
}

/// Ein leerer Chat zeigt das Zeichen, eine Frage und ein paar Anfänge zum Antippen.
private struct Leerchat: View {
  let privat: Bool
  let vorschlag: (String) -> Void
  @Environment(\.akzent) private var akzent

  /// Antippen schreibt den Anfang ins Eingabefeld, abschicken muss man selbst.
  private static let anfaenge = [
    ("lightbulb", "Erklär mir ganz einfach, "),
    ("pencil.line", "Hilf mir, eine Nachricht zu schreiben: "),
    ("fork.knife", "Gib mir Ideen fürs Abendessen mit "),
  ]

  var body: some View {
    // Mit Tastatur und großer Schrift ist nicht für alles Platz.
    ViewThatFits(in: .vertical) {
      inhalt(zeichen: true, alles: true, anfaenge: true)
      inhalt(zeichen: true, alles: true)
      inhalt(zeichen: false, alles: true)
      inhalt(zeichen: false, alles: false)
      Color.clear
    }
    .padding(.horizontal, Gestalt.Mass.rand + 4)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    .lesebreite()
    .contentShape(.rect)
    .onTapGesture(perform: tastaturWeg)
  }

  private func inhalt(zeichen: Bool, alles: Bool, anfaenge: Bool = false) -> some View {
    VStack(alignment: .leading, spacing: 22) {
      if zeichen { Moxonzeichen(groesse: 92, mitAuftritt: true).padding(.leading, -9) }
      Text(privat ? "Bleibt unter uns." : "Was gibt’s?")
        .font(Gestalt.Schrift.gruss)
        .foregroundStyle(Gestalt.Farbe.text)
        .accessibilityAddTraits(.isHeader)
      if privat, alles {
        Text("Dieser Chat wird nicht gespeichert. Sobald du ihn verlässt, ist er weg.")
          .font(Gestalt.Schrift.text)
          .foregroundStyle(Gestalt.Farbe.nebentext)
          .padding(.top, -10)
      }
      if anfaenge, !privat {
        VStack(alignment: .leading, spacing: 8) {
          ForEach(Self.anfaenge, id: \.1) { anfang in
            Button { vorschlag(anfang.1) } label: {
              HStack(spacing: 10) {
                Image(systemName: anfang.0).foregroundStyle(akzent.zweittext).frame(width: 22)
                  .accessibilityHidden(true)
                Text(anfang.1.trimmingCharacters(in: CharacterSet(charactersIn: " ,:")) + " …")
                  .foregroundStyle(Gestalt.Farbe.text).multilineTextAlignment(.leading)
              }
              .font(Gestalt.Schrift.klein)
              .padding(.horizontal, 14)
              .frame(minHeight: Gestalt.Mass.tippflaeche)
              .flaeche()
              .contentShape(.rect)
            }
            .buttonStyle(Drueckbar())
          }
        }
      }
    }
    .fixedSize(horizontal: false, vertical: true)
    .padding(.top, 12)
    .padding(.bottom, zeichen ? 40 : 20)
  }
}
