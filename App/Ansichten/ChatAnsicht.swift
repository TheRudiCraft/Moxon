import SwiftUI
import UIKit

struct ChatAnsicht: View {
  @Environment(Chat.self) private var chat
  @State private var zeigtInfo = false
  @FocusState private var tippt: Bool

  var body: some View {
    NavigationStack {
      Verlauf()
        .safeAreaInset(edge: .bottom, spacing: 0) { Eingabeleiste(tippt: $tippt) }
        .toolbar {
          ToolbarItem(placement: .topBarLeading) {
            Button("Info", systemImage: "info.circle") { zeigtInfo = true }
          }
          ToolbarItem(placement: .principal) { Titel() }
          ToolbarItem(placement: .topBarTrailing) {
            Button("Neuer Chat", systemImage: "square.and.pencil") {
              chat.neuerChat()
              tippt = true
            }
            .disabled(chat.nachrichten.isEmpty)
          }
        }
        .navigationBarTitleDisplayMode(.inline)
    }
    .sheet(isPresented: $zeigtInfo) { Infoseite() }
  }
}

/// App-Name oben. Lange drücken öffnet die versteckte Testseite.
struct Titel: View {
  @State private var zeigtTest = false

  var body: some View {
    Text(AppInfo.name)
      .font(.headline)
      .padding(.horizontal, 24)
      .padding(.vertical, 8)
      .contentShape(.rect)
      .onLongPressGesture(minimumDuration: 1) { zeigtTest = true }
      .sensoryFeedback(.impact, trigger: zeigtTest) { _, neu in neu }
      .sheet(isPresented: $zeigtTest) { Testseite() }
  }
}

private struct Verlauf: View {
  @Environment(Chat.self) private var chat
  @State private var stelle = ScrollPosition(edge: .bottom)
  /// Folgt der Antwort nach unten, bis man selbst nach oben scrollt.
  @State private var folgt = true
  @State private var untenZuSehen = true
  @State private var fingerScrollt = false

  var body: some View {
    ScrollView {
      VStack(spacing: 18) {
        ForEach(chat.nachrichten) { Nachrichtenzeile(nachricht: $0) }
      }
      // Ohne Nachrichten wäre der Verlauf sonst nur so schmal wie sein Rand.
      .frame(maxWidth: .infinity)
      .padding()
    }
    .scrollPosition($stelle)
    .scrollDismissesKeyboard(.interactively)
    .onScrollPhaseChange { _, phase in
      fingerScrollt = phase == .interacting || phase == .decelerating
    }
    .onScrollGeometryChange(for: Bool.self) { lage in
      lage.contentSize.height + lage.contentInsets.bottom - lage.visibleRect.maxY < 60
    } action: { _, unten in
      untenZuSehen = unten
      if fingerScrollt { folgt = unten }
    }
    .onChange(of: chat.nachrichten.last?.text) {
      if folgt { stelle.scrollTo(edge: .bottom) }
    }
    .onChange(of: chat.nachrichten.count) {
      folgt = true
      withAnimation { stelle.scrollTo(edge: .bottom) }
    }
    .overlay {
      if chat.nachrichten.isEmpty {
        Text("Was gibt's?")
          .font(.title2.weight(.semibold))
          .foregroundStyle(.secondary)
      }
    }
    .overlay(alignment: .bottom) {
      if !folgt, !untenZuSehen {
        Button("Nach unten", systemImage: "arrow.down") {
          folgt = true
          withAnimation { stelle.scrollTo(edge: .bottom) }
        }
        .labelStyle(.iconOnly)
        .padding(10)
        .background(.regularMaterial, in: .circle)
        .padding(.bottom, 10)
      }
    }
  }
}

private struct Nachrichtenzeile: View {
  let nachricht: Nachricht

  var body: some View {
    switch nachricht.rolle {
    case .ich:
      Text(nachricht.text)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 18))
        .contextMenu {
          Button("Kopieren", systemImage: "doc.on.doc") {
            UIPasteboard.general.string = nachricht.text
          }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.leading, 48)
    case .ki:
      VStack(alignment: .leading, spacing: 8) {
        if nachricht.stand == .laeuft, nachricht.text.isEmpty {
          ProgressView()
        } else if !nachricht.text.isEmpty {
          Text(nachricht.text)
        }
        if let zusatz {
          Text(zusatz)
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
        if nachricht.stand != .laeuft, !nachricht.text.isEmpty {
          Kopierknopf(text: nachricht.text)
            .labelStyle(.iconOnly)
            .font(.footnote)
            .foregroundStyle(.secondary)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
  }

  private var zusatz: String? {
    switch nachricht.stand {
    case .fertig, .laeuft: nil
    case .gestoppt: "Gestoppt"
    case .abgeschnitten: "Hier war Schluss, die Antwort wurde zu lang. Schreib einfach \"weiter\"."
    case .fehler(let text): text
    }
  }
}

private struct Kopierknopf: View {
  let text: String
  @State private var kopiert = false

  var body: some View {
    Button(kopiert ? "Kopiert" : "Kopieren", systemImage: kopiert ? "checkmark" : "doc.on.doc") {
      UIPasteboard.general.string = text
      kopiert = true
    }
    // Größere Fläche zum Antippen, ohne dass der Knopf größer aussieht.
    .padding(.vertical, 6)
    .padding(.trailing, 12)
    .contentShape(.rect)
    .sensoryFeedback(.success, trigger: kopiert) { _, neu in neu }
    .task(id: kopiert) {
      guard kopiert else { return }
      try? await Task.sleep(for: .seconds(1.5))
      kopiert = false
    }
  }
}

private struct Eingabeleiste: View {
  @Environment(Chat.self) private var chat
  @FocusState.Binding var tippt: Bool

  var body: some View {
    @Bindable var chat = chat
    VStack(alignment: .leading, spacing: 8) {
      Statuszeile()
      HStack(alignment: .bottom, spacing: 8) {
        TextField("Nachricht", text: $chat.eingabe, axis: .vertical)
          .lineLimit(1...6)
          .focused($tippt)
          .padding(.horizontal, 14)
          .padding(.vertical, 9)
          .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 20))
        if chat.beschaeftigt {
          knopf("Stopp", "stop.fill") { chat.stoppen() }
        } else {
          knopf("Senden", "arrow.up") { chat.senden() }
            .disabled(!chat.kannSenden)
        }
      }
    }
    .padding(.horizontal)
    .padding(.vertical, 8)
    .background(.bar)
  }

  private func knopf(_ titel: String, _ bild: String, _ aktion: @escaping () -> Void) -> some View {
    Button(action: aktion) {
      Image(systemName: bild)
        .font(.body.weight(.semibold))
        .frame(width: 28, height: 28)
    }
    .buttonStyle(.borderedProminent)
    .buttonBorderShape(.circle)
    .accessibilityLabel(titel)
  }
}

/// Sagt über dem Eingabefeld, wenn die KI noch nicht so weit ist.
private struct Statuszeile: View {
  @Environment(Chat.self) private var chat

  var body: some View {
    Group {
      switch chat.kiStand {
      case .aus, .laedt:
        HStack(spacing: 8) {
          ProgressView()
          Text("KI startet …")
        }
      case .fehler(let text):
        HStack {
          Text(text)
          Spacer()
          Button("Nochmal versuchen") { chat.laden() }
            .fontWeight(.semibold)
        }
      case .bereit:
        if let hinweis = chat.hinweis { Text(hinweis) }
      }
    }
    .font(.footnote)
    .foregroundStyle(.secondary)
  }
}
