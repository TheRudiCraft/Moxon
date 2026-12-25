import SwiftUI

/// Kleine Seite mit den Lizenzen. Einzige Stelle in der App, die das Modell beim Namen nennt.
struct Infoseite: View {
  @Environment(Chat.self) private var chat
  @Environment(\.dismiss) private var schliessen

  var body: some View {
    let modell = chat.lager.modell
    NavigationStack {
      List {
        Section {
          Text("\(AppInfo.name) läuft komplett auf deinem iPhone. Deine Chats verlassen das Gerät nicht.")
          Text("Die KI kann sich irren. Prüf wichtige Dinge lieber nach.")
        }
        Section("Lizenzen") {
          NavigationLink {
            Textseite(titel: modell.lizenz, datei: "Lizenz-Apache")
          } label: {
            eintrag("KI-Modell: \(modell.name)", "\(modell.anbieter), \(modell.lizenz)")
          }
          NavigationLink("Eingebaute Bibliotheken") { Fremdlizenzen() }
        }
        Section {
          LabeledContent("Version", value: AppInfo.fassung)
        }
      }
      .navigationTitle("Info")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar { Button("Fertig") { schliessen() } }
    }
  }

  private func eintrag(_ titel: String, _ zeile: String) -> some View {
    VStack(alignment: .leading, spacing: 2) {
      Text(titel)
      Text(zeile).font(.footnote).foregroundStyle(.secondary)
    }
  }
}

private struct Textseite: View {
  let titel: String
  let datei: String

  var body: some View {
    ScrollView {
      Text(textdatei(datei))
        .font(.caption.monospaced())
        .padding()
    }
    .navigationTitle(titel)
    .navigationBarTitleDisplayMode(.inline)
  }
}

/// Bibliotheken, die in der App stecken, mit ihren Lizenztexten.
/// Die Datei entsteht mit scripts/lizenzen.py.
private struct Fremdlizenzen: View {
  private struct Gruppe: Identifiable {
    let namen: String
    let text: String
    var id: String { namen }
  }

  @State private var gruppen: [Gruppe] = []

  var body: some View {
    List(gruppen) { gruppe in
      NavigationLink(gruppe.namen) {
        ScrollView {
          Text(gruppe.text).font(.caption.monospaced()).padding()
        }
      }
      .lineLimit(2)
    }
    .navigationTitle("Bibliotheken")
    .navigationBarTitleDisplayMode(.inline)
    .onAppear {
      gruppen = textdatei("Fremdlizenzen").components(separatedBy: "\n=====\n").compactMap {
        guard let ende = $0.firstIndex(of: "\n") else { return nil }
        return Gruppe(
          namen: String($0[..<ende]),
          text: String($0[ende...]).trimmingCharacters(in: .newlines))
      }
    }
  }
}

private func textdatei(_ name: String) -> String {
  let datei = Bundle.main.url(forResource: name, withExtension: "txt")
  return datei.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
}
