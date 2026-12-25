import SwiftUI
import UIKit

/// Versteckte Seite mit Messwerten und Protokoll. Öffnet sich mit langem Druck auf den App-Namen.
struct Testseite: View {
  @Environment(Chat.self) private var chat
  @Environment(\.dismiss) private var schliessen
  @State private var fragtLoeschen = false

  var body: some View {
    NavigationStack {
      TimelineView(.periodic(from: .now, by: 1)) { _ in
        List {
          Section("Letzte Antwort") {
            if let letzte = chat.messungen.last {
              LabeledContent("Tempo", value: tempo(letzte.werte))
              LabeledContent("Bis zum ersten Wort", value: sekunden(letzte.werte.bisErstesWort))
              LabeledContent("Länge", value: "\(letzte.werte.token) Token")
              LabeledContent("Neu gelesen", value: "\(letzte.werte.gelesen) Token")
              LabeledContent("Aus dem Speicher", value: "\(letzte.werte.wiederverwendet) Token")
              LabeledContent(
                "Gespräch", value: "\(letzte.werte.gespraech) von \(chat.lager.modell.kontext) Token")
              LabeledContent("RAM dabei", value: letzte.werte.ramSpitze.alsGroesse)
              LabeledContent("Gemessen bei", value: letzte.art)
            } else {
              Text("Noch keine Messung").foregroundStyle(.secondary)
            }
            Button(chat.beschaeftigt ? "Läuft …" : "Testlauf starten") { chat.testlauf() }
              .disabled(chat.kiStand != .bereit || chat.beschaeftigt)
          }
          Section("RAM der App") {
            let ram = Geraet.ram()
            LabeledContent("Jetzt", value: ram.jetzt.alsGroesse)
            LabeledContent("Höchstwert seit Start", value: ram.spitze.alsGroesse)
            LabeledContent("Noch frei", value: Geraet.ramFrei.alsGroesse)
            LabeledContent("Grenze von iOS", value: (ram.jetzt + Geraet.ramFrei).alsGroesse)
            LabeledContent("Mehr RAM im Profil", value: Geraet.mehrRamImProfil ? "ja" : "nein")
          }
          Section("Zustand") {
            LabeledContent("KI", value: kiStand)
            LabeledContent("Ladezeit", value: chat.ladezeit.map(sekunden) ?? "noch keine")
            LabeledContent("Gerät", value: "\(Geraet.typ), iOS \(UIDevice.current.systemVersion)")
            LabeledContent("Temperatur", value: Geraet.waerme)
            LabeledContent("Freier Speicher", value: Geraet.speicherFrei.alsGroesse)
          }
          Section("Fehlerprotokoll") {
            Text(protokoll)
              .font(.caption2.monospaced())
              .textSelection(.enabled)
            Button("Protokoll leeren") { Protokoll.gemeinsam.leeren() }
          }
          if chat.lager.stand == .bereit {
            Section {
              Button("KI löschen", role: .destructive) { fragtLoeschen = true }
                .disabled(chat.beschaeftigt || chat.kiStand == .laedt)
            }
          }
        }
      }
      .navigationTitle("Testseite")
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .topBarLeading) { Button("Fertig") { schliessen() } }
        ToolbarItem(placement: .topBarTrailing) { AllesKopieren(bericht: bericht) }
      }
      .confirmationDialog(
        "KI löschen? Du musst sie dann neu laden.", isPresented: $fragtLoeschen,
        titleVisibility: .visible
      ) {
        Button("Löschen", role: .destructive) {
          schliessen()
          chat.kiDateiLoeschen()
        }
      }
    }
  }

  private var kiStand: String {
    switch chat.kiStand {
    case .aus: "aus"
    case .laedt: "lädt"
    case .bereit: "bereit"
    case .fehler: "Fehler, siehe Protokoll"
    }
  }

  private var protokoll: String {
    let laufzeit = Protokoll.gemeinsam.laufzeitText
    let app = Protokoll.gemeinsam.text
    return laufzeit.isEmpty ? app : "\(app)\nMeldungen der Laufzeit:\n\(laufzeit)"
  }

  private func bericht() -> String {
    let ram = Geraet.ram()
    var zeilen = [
      "\(AppInfo.name) \(AppInfo.fassung)",
      "\(Geraet.typ), iOS \(UIDevice.current.systemVersion), RAM \(Geraet.ramGesamt.alsGroesse), \(Geraet.waerme)",
      "KI: \(kiStand), Ladezeit \(chat.ladezeit.map(sekunden) ?? "keine")",
      "RAM jetzt \(ram.jetzt.alsGroesse), Höchstwert \(ram.spitze.alsGroesse), noch frei \(Geraet.ramFrei.alsGroesse)",
      "Grenze von iOS \((ram.jetzt + Geraet.ramFrei).alsGroesse), mehr RAM im Profil: \(Geraet.mehrRamImProfil ? "ja" : "nein")",
      "Freier Speicher \(Geraet.speicherFrei.alsGroesse)",
      "", "Messungen:",
    ]
    zeilen += chat.messungen.suffix(20).map { "\($0.art): \($0.werte.zeile)" }
    zeilen += ["", "Protokoll:", protokoll]
    return zeilen.joined(separator: "\n")
  }

  private func tempo(_ werte: Antwortmessung) -> String {
    werte.tokenProSekunde.map { "\($0.formatted(.number.precision(.fractionLength(1)))) Token/s" }
      ?? "zu kurz"
  }

  private func sekunden(_ wert: Double) -> String {
    "\(wert.formatted(.number.precision(.fractionLength(2)))) s"
  }
}

/// Stellt den Bericht erst beim Antippen zusammen.
private struct AllesKopieren: View {
  let bericht: () -> String
  @State private var kopiert = false

  var body: some View {
    Button(kopiert ? "Kopiert" : "Alles kopieren") {
      UIPasteboard.general.string = bericht()
      kopiert = true
    }
    .task(id: kopiert) {
      guard kopiert else { return }
      try? await Task.sleep(for: .seconds(1.5))
      kopiert = false
    }
  }
}
