import SwiftUI
import UIKit

/// Versteckte Seite mit Tests, Messwerten und Protokoll. Öffnet sich in den Einstellungen mit
/// langem Druck auf die Version. Nur hier geht es um Technik.
struct Testseite: View {
  @Environment(Zentrale.self) private var zentrale

  private var stufe: Modell.Stufe { zentrale.gespraech.chat.stufe }

  var body: some View {
    let stand = zentrale.pruefstand
    TimelineView(.periodic(from: .now, by: 1)) { _ in
      Abschnittsseite(titel: "Testseite") {
        Abschnitt(titel: "Tests", fuss: "Getestet wird die Stufe aus dem offenen Chat, gerade \(stufe.name).") {
          Weiter(titel: "Kontext-Test", wert: Kontexttest.vorschlag(stand.kontext[stufe] ?? [])?.name ?? "") {
            Kontexttestseite(stufe: stufe)
          }
          Weiter(
            titel: "20 Fragen",
            wert: stand.fragen.isEmpty ? "" : "\(stand.fragen.filter(\.richtig).count) von \(stand.fragen.count)"
          ) { Fragenseite(stufe: stufe) }
          Weiter(titel: "Darstellung") { Darstellungsseite() }
          Weiter(titel: "Alle Formelbefehle") { Formelliste() }
        }
        Abschnitt(titel: "Letzte Antwort") {
          if let letzte = zentrale.betrieb.messungen.last {
            Wertzeile("Tempo", tempo(letzte.werte))
            Wertzeile("Bis zum ersten Wort", sekunden(letzte.werte.bisErstesWort))
            Wertzeile("Länge", "\(letzte.werte.token) Token")
            Wertzeile("Neu gelesen", "\(letzte.werte.gelesen) Token")
            Wertzeile("Aus dem Speicher", "\(letzte.werte.wiederverwendet) Token")
            Wertzeile("Gespräch", "\(letzte.werte.gespraech) von \(stufe.modell?.kontext ?? 0) Token")
            Wertzeile("RAM dabei", letzte.werte.ramSpitze.alsGroesse)
            Wertzeile("Gemessen bei", letzte.art)
          } else {
            Text("Noch keine Messung").foregroundStyle(Gestalt.Farbe.nebentext)
          }
        }
        Abschnitt(titel: "RAM der App") {
          let ram = Geraet.ram()
          Wertzeile("Jetzt", ram.jetzt.alsGroesse)
          Wertzeile("Höchstwert seit Start", ram.spitze.alsGroesse)
          Wertzeile("Noch frei", Geraet.ramFrei.alsGroesse)
          Wertzeile("Grenze von iOS", (ram.jetzt + Geraet.ramFrei).alsGroesse)
          Wertzeile("Mehr RAM im Profil", Geraet.mehrRamImProfil ? "ja" : "nein")
        }
        Abschnitt(titel: "Zustand") {
          Wertzeile("KI", Self.kiStand(zentrale.betrieb))
          Wertzeile("Ladezeit", zentrale.betrieb.ladezeit.map(sekunden) ?? "noch keine")
          Wertzeile("Gerät", "\(Geraet.typ), iOS \(UIDevice.current.systemVersion)")
          Wertzeile("Temperatur", Geraet.waerme)
          Wertzeile("Freier Speicher", Geraet.speicherFrei.alsGroesse)
          Wertzeile("Apples Modell", Bildbeschreiber.zustand)
        }
        Abschnitt(titel: "Fehlerprotokoll") {
          Text(protokoll).font(.caption2.monospaced()).textSelection(.enabled).padding(.vertical, 8)
          Button("Protokoll leeren") { Protokoll.gemeinsam.leeren() }
        }
      }
    }
    .toolbar { ToolbarItem(placement: .topBarTrailing) { Kopierknopf(name: "Alles kopieren", text: bericht) } }
  }

  private static func kiStand(_ betrieb: KIBetrieb) -> String {
    let name = betrieb.geladen?.name ?? ""
    return switch betrieb.stand {
    case .aus: "aus"
    case .laedt: "lädt \(name)"
    case .bereit: "\(name) ist bereit"
    case .fehler(let fehler): fehler.localizedDescription
    }
  }

  private var protokoll: String {
    let laufzeit = Protokoll.gemeinsam.laufzeitText
    let app = Protokoll.gemeinsam.text
    return laufzeit.isEmpty ? app : "\(app)\nMeldungen der Laufzeit:\n\(laufzeit)"
  }

  private func bericht() -> String {
    let (ram, betrieb) = (Geraet.ram(), zentrale.betrieb)
    var zeilen = [
      "\(AppInfo.name) \(AppInfo.fassung)",
      "\(Geraet.typ), iOS \(UIDevice.current.systemVersion), RAM \(Geraet.ramGesamt.alsGroesse), \(Geraet.waerme)",
      "KI: \(Self.kiStand(betrieb)), Ladezeit \(betrieb.ladezeit.map(sekunden) ?? "keine")",
      "RAM jetzt \(ram.jetzt.alsGroesse), Höchstwert \(ram.spitze.alsGroesse), noch frei \(Geraet.ramFrei.alsGroesse)",
      "Grenze von iOS \((ram.jetzt + Geraet.ramFrei).alsGroesse), mehr RAM im Profil: \(Geraet.mehrRamImProfil ? "ja" : "nein")",
      "Freier Speicher \(Geraet.speicherFrei.alsGroesse), Apples Modell: \(Bildbeschreiber.zustand)",
      "", "Messungen:",
    ]
    zeilen += betrieb.messungen.suffix(20).map { "\($0.art): \($0.werte.zeile)" }
    for stufe in Modell.Stufe.allCases {
      if let ergebnisse = zentrale.pruefstand.kontext[stufe], !ergebnisse.isEmpty {
        zeilen += ["", stufe.name, Kontexttest.bericht(ergebnisse)]
      }
    }
    zeilen += ["", "Protokoll:", protokoll]
    return zeilen.joined(separator: "\n")
  }

  private func tempo(_ werte: Antwortmessung) -> String {
    werte.tokenProSekunde.map { "\($0.formatted(.number.precision(.fractionLength(1)))) Token/s" } ?? "zu kurz"
  }
}

private func sekunden(_ wert: Double) -> String {
  "\(wert.formatted(.number.precision(.fractionLength(wert < 10 ? 2 : 0)))) s"
}

/// Knopf zum Starten, der während des Tests zum Abbrechen dient.
private struct Teststart: View {
  let name: String
  let starten: () -> Void
  @Environment(Zentrale.self) private var zentrale

  var body: some View {
    let laeuft = zentrale.pruefstand.laeuft
    HStack(spacing: 14) {
      Button(laeuft == nil ? name : "Abbrechen") {
        if laeuft == nil { starten() } else { zentrale.pruefstand.abbrechen() }
      }
      .buttonStyle(Hauptknopf())
      if let laeuft {
        Moxonzeichen(regung: .denkt, groesse: 26)
        Text(laeuft).font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.nebentext).monospacedDigit()
      }
    }
    .padding(.bottom, 28)
  }
}

struct Kontexttestseite: View {
  let stufe: Modell.Stufe
  @Environment(Zentrale.self) private var zentrale

  var body: some View {
    let ergebnisse = zentrale.pruefstand.kontext[stufe] ?? []
    let offen = Kontexttest.groessen.filter { groesse in !ergebnisse.contains { $0.groesse == groesse } }
    Abschnittsseite(titel: "Kontext-Test \(stufe.name)") {
      Text(
        "Füllt den Chat wirklich mit 4K, 8K, 16K und 32K Text, versteckt am Anfang, in der Mitte und am Ende je eine Information und fragt danach. Dauert mehrere Minuten. Lass die App dabei offen."
      )
      .foregroundStyle(Gestalt.Farbe.nebentext)
      .padding(.bottom, 18)
      Teststart(name: ergebnisse.isEmpty ? "Test starten" : "Alles neu testen") {
        zentrale.pruefstand.kontextTesten(stufe)
      }
      if !ergebnisse.isEmpty, !offen.isEmpty, zentrale.pruefstand.laeuft == nil {
        Button("Nur den Rest testen (\(offen.map { "\($0 / 1024)K" }.joined(separator: ", ")))") {
          zentrale.pruefstand.kontextTesten(stufe, offen)
        }
        .foregroundStyle(Gestalt.Farbe.text)
        .padding(.bottom, 28)
      }
      if !ergebnisse.isEmpty {
        Tabellenansicht(tabelle: Self.tabelle(ergebnisse)).messeBreite().padding(.bottom, 20)
        Text(Self.fazit(ergebnisse)).font(Gestalt.Schrift.betont).padding(.bottom, 8)
        ForEach(ergebnisse.filter { $0.fehler != nil }) { ergebnis in
          Text("\(ergebnis.name): \(ergebnis.fehler ?? "")").foregroundStyle(Gestalt.Farbe.warnung)
        }
      }
    }
    .toolbar {
      if !ergebnisse.isEmpty {
        ToolbarItem(placement: .topBarTrailing) {
          Kopierknopf(name: "Ergebnis kopieren") {
            "\(AppInfo.name) \(AppInfo.fassung), \(Geraet.typ), Stufe \(stufe.name)\n" + Kontexttest.bericht(ergebnisse)
          }
        }
      }
    }
  }

  private static func fazit(_ ergebnisse: [Kontexttest.Ergebnis]) -> String {
    guard let beste = Kontexttest.vorschlag(ergebnisse) else {
      return "Noch keine Größe lief sauber mit genug RAM als Reserve."
    }
    return "Vorschlag: \(beste.name), dabei blieben \(beste.luft.alsGroesse) RAM frei."
  }

  private static func tabelle(_ ergebnisse: [Kontexttest.Ergebnis]) -> Textaufbau.Tabelle {
    func zeile(_ titel: String, _ wert: (Kontexttest.Ergebnis) -> String) -> [[Textaufbau.Lauf]] {
      [[Textaufbau.Lauf(text: titel)]] + ergebnisse.map { [Textaufbau.Lauf(text: $0.gelesen == 0 ? "" : wert($0))] }
    }
    return Textaufbau.Tabelle(
      kopf: [[]] + ergebnisse.map { [Textaufbau.Lauf(text: $0.name)] },
      seiten: [.links] + ergebnisse.map { _ in .rechts },
      zeilen: [
        zeile("Gelesen") { "\($0.gelesen)" }, zeile("Laden") { sekunden($0.ladezeit) },
        zeile("Erstes Wort") { sekunden($0.bisErstesWort) }, zeile("Ganze Antwort") { sekunden($0.antwortzeit) },
        zeile("Token pro s") { $0.tokenProSekunde?.formatted(.number.precision(.fractionLength(1))) ?? "" },
        zeile("RAM-Spitze") { $0.ramSpitze.alsGroesse }, zeile("Anfang") { gefunden($0, 0) },
        zeile("Mitte") { gefunden($0, 1) }, zeile("Ende") { gefunden($0, 2) }, zeile("iPhone") { $0.waerme },
      ])
  }

  private static func gefunden(_ ergebnis: Kontexttest.Ergebnis, _ stelle: Int) -> String {
    ergebnis.gefunden.indices.contains(stelle) ? (ergebnis.gefunden[stelle] ? "ja" : "nein") : ""
  }
}

struct Fragenseite: View {
  let stufe: Modell.Stufe
  @Environment(Zentrale.self) private var zentrale

  var body: some View {
    let ergebnisse = zentrale.pruefstand.fragen
    Abschnittsseite(titel: "20 Fragen") {
      Text("Zehn Fragen brauchen das Web, zehn nicht. Richtig ist, wenn \(AppInfo.name) das selbst merkt.")
        .foregroundStyle(Gestalt.Farbe.nebentext)
        .padding(.bottom, 18)
      Teststart(name: ergebnisse.isEmpty ? "Test starten" : "Neu testen") { zentrale.pruefstand.fragenStellen(stufe) }
      if !ergebnisse.isEmpty {
        Abschnitt(titel: "\(ergebnisse.filter(\.richtig).count) von \(ergebnisse.count) richtig entschieden") {
          ForEach(Array(ergebnisse.enumerated()), id: \.offset) { _, ergebnis in zeile(ergebnis) }
        }
      }
    }
    .toolbar {
      if !ergebnisse.isEmpty {
        ToolbarItem(placement: .topBarTrailing) {
          Kopierknopf(name: "Ergebnis kopieren") { Testfrage.bericht(ergebnisse) }
        }
      }
    }
  }

  private func zeile(_ ergebnis: Testfrage.Ergebnis) -> some View {
    let plugins = ergebnis.werkzeuge.map { zentrale.plugins.plugin(fuer: $0)?.name ?? $0 }
    return HStack(alignment: .firstTextBaseline, spacing: 10) {
      Image(systemName: ergebnis.richtig ? "checkmark" : "xmark")
        .foregroundStyle(ergebnis.richtig ? Gestalt.Farbe.nebentext : Gestalt.Farbe.warnung)
        .accessibilityLabel(ergebnis.richtig ? "Richtig" : "Falsch")
        .frame(width: 22, alignment: .leading)
      VStack(alignment: .leading, spacing: 4) {
        Text(ergebnis.frage)
        Text(
          "\(plugins.isEmpty ? "Nicht gesucht" : "Gesucht mit \(plugins.joined(separator: ", "))"), \(sekunden(ergebnis.sekunden))"
            + (ergebnis.suchzeit > 0 ? ", davon Suche \(sekunden(ergebnis.suchzeit))" : "")
            + (ergebnis.fehler.map { ", \($0)" } ?? "")
        )
        .font(Gestalt.Schrift.winzig).foregroundStyle(Gestalt.Farbe.nebentext)
        Text(ergebnis.antwort).font(Gestalt.Schrift.winzig).foregroundStyle(Gestalt.Farbe.nebentext).lineLimit(3)
      }
    }
    .padding(.vertical, 10)
  }
}
