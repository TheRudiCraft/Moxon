import SwiftUI
import UniformTypeIdentifiers

/// Erster Start: die KI laden oder aus der Dateien-App holen.
struct Einrichtung: View {
  @Environment(Chat.self) private var chat
  @State private var fragtMobil = false
  @State private var waehltDatei = false

  private var lager: Modelllager { chat.lager }

  var body: some View {
    VStack(spacing: 20) {
      Titel()
      Spacer()
      Image(systemName: "bubble.left.and.text.bubble.right")
        .font(.system(size: 56))
        .foregroundStyle(.tint)
      Text("Deine KI auf dem iPhone")
        .font(.title2.bold())
      Text(
        "Sie läuft komplett auf deinem Gerät, auch ohne Internet. Dafür werden einmal \(lager.modell.bytes.alsGroesse) geladen. Am besten hast du 5 GB frei."
      )
      .multilineTextAlignment(.center)
      .foregroundStyle(.secondary)
      Spacer()
      fortschritt
      if let fehler = lager.fehler {
        Text(fehler)
          .font(.footnote)
          .foregroundStyle(.red)
          .multilineTextAlignment(.center)
      }
      knoepfe
    }
    .padding(24)
    .confirmationDialog(
      "Du bist nicht im WLAN. Trotzdem laden?", isPresented: $fragtMobil, titleVisibility: .visible
    ) {
      Button("Über mobile Daten laden") { lager.laden(mobilErlaubt: true) }
      Button("Auf WLAN warten") { lager.laden(mobilErlaubt: false) }
    } message: {
      Text("Es sind noch \((lager.modell.bytes - lager.geladen).alsGroesse).")
    }
    .fileImporter(
      isPresented: $waehltDatei, allowedContentTypes: [.folder, .item], allowsMultipleSelection: true
    ) { ergebnis in
      if case .success(let auswahl) = ergebnis { lager.importieren(auswahl) }
    }
  }

  @ViewBuilder private var fortschritt: some View {
    switch lager.stand {
    case .laedt, .pausiert:
      VStack(spacing: 8) {
        ProgressView(value: Double(lager.geladen), total: Double(lager.modell.bytes))
        Text(fortschrittstext)
          .font(.footnote.monospacedDigit())
          .foregroundStyle(.secondary)
      }
    case .prueft:
      ProgressView("Wird geprüft …")
    case .importiert:
      ProgressView("Wird übernommen …")
    case .fehlt, .bereit:
      EmptyView()
    }
  }

  @ViewBuilder private var knoepfe: some View {
    switch lager.stand {
    case .fehlt, .pausiert:
      Button {
        if lager.netz == .mobil {
          fragtMobil = true
        } else {
          lager.laden(mobilErlaubt: false)
        }
      } label: {
        Text(lager.stand == .fehlt ? "Laden" : "Weiter")
          .frame(maxWidth: .infinity)
      }
      .buttonStyle(.borderedProminent)
      .controlSize(.large)
      Button("Aus Dateien holen") { waehltDatei = true }
    case .laedt:
      Button {
        lager.pausieren()
      } label: {
        Text("Pause").frame(maxWidth: .infinity)
      }
      .buttonStyle(.bordered)
      .controlSize(.large)
      Text("Du kannst die App dabei verlassen, der Download läuft weiter.")
        .font(.footnote)
        .foregroundStyle(.secondary)
        .multilineTextAlignment(.center)
    case .prueft, .importiert, .bereit:
      EmptyView()
    }
  }

  private var fortschrittstext: String {
    var teile = ["\(lager.geladen.alsGroesse) von \(lager.modell.bytes.alsGroesse)"]
    if lager.stand == .laedt {
      if lager.netz == .keins {
        teile.append("wartet auf Internet")
      } else if lager.netz == .mobil, !lager.mobilErlaubt {
        teile.append("wartet auf WLAN")
      } else if lager.tempo > 0 {
        teile.append("\(Int64(lager.tempo).alsGroesse)/s")
        let rest = Double(lager.modell.bytes - lager.geladen) / lager.tempo
        teile.append(rest < 90 ? "gleich fertig" : "noch etwa \(Int((rest / 60).rounded())) Min.")
      }
    }
    return teile.joined(separator: ", ")
  }
}
