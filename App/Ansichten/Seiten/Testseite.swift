// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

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
        Technikabschnitt()
        Abschnitt(titel: "Tests", fuss: "Stufe und Technik wählst du im jeweiligen Test.") {
          Weiter(titel: "Gesamttest (alles auf einmal)") { Gesamttestseite() }
          Weiter(titel: "Kerne-Test (MoE)") { Kerntestseite() }
          Weiter(titel: "Tempo-Vergleich (QAT)") { Temposeite() }
          Weiter(titel: "Vergleichstest") { Vergleichsseite() }
          Weiter(titel: "Kontext-Test") { Kontexttestseite(stufe: stufe) }
          Weiter(titel: "20 Fragen") { Fragenseite(stufe: stufe) }
          Weiter(titel: "Darstellung") { Darstellungsseite() }
          Weiter(titel: "Alle Formelbefehle") { Formelliste() }
        }
        Abschnitt(titel: "Letzte Antwort") {
          if let letzte = zentrale.betrieb.messungen.last {
            Wertzeile("Tempo", tempo(letzte.werte))
            Wertzeile("Bis zum ersten Wort", sekunden(letzte.werte.bisErstesWort))
            Wertzeile("Länge", "\(letzte.werte.token) Token")
            Wertzeile("Davon gedacht", "\(letzte.werte.gedacht) Token")
            Wertzeile("Denken beendet", letzte.werte.denkende?.text ?? "ohne Denken")
            Wertzeile("Neu gelesen", "\(letzte.werte.gelesen) Token")
            Wertzeile("Aus dem Speicher", "\(letzte.werte.wiederverwendet) Token")
            if letzte.werte.mtpGeraten > 0 {
              Wertzeile("MTP richtig geraten", "\(letzte.werte.mtpGetroffen) von \(letzte.werte.mtpGeraten)")
            }
            Wertzeile("Gespräch", "\(letzte.werte.gespraech) Token")
            if letzte.werte.kv > 0 { Wertzeile("Gesprächsspeicher", letzte.werte.kv.alsGroesse) }
            Wertzeile("RAM dabei", letzte.werte.ramSpitze.alsGroesse)
            if !letzte.werte.waerme.isEmpty {
              Wertzeile("Beim Schreiben nachgeladen", letzte.werte.nachgeladen.alsGroesse)
              Wertzeile("Wärme", letzte.werte.waerme)
            }
            if let akku = letzte.akku { Wertzeile("Akku", "\(akku) %") }
            if let verbrauch = akkuVerbrauch(zentrale.betrieb.messungen) {
              Wertzeile("Akku seit der ersten Antwort", verbrauch)
            }
            Wertzeile("Gemessen bei", letzte.art)
            // Was llama.cpp selbst meldet: ob wirklich die Grafikeinheit rechnet.
            if !letzte.werte.geraet.isEmpty {
              Text(letzte.werte.geraet).font(.caption2.monospaced()).textSelection(.enabled).padding(.vertical, 8)
            }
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
          if let akku = Geraet.akku { Wertzeile("Akku", "\(akku) %\(Geraet.laedt ? ", lädt" : "")") }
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

  /// Wie viel Akku seit der ersten Antwort seit dem Start weg ist. iOS meldet ihn nur grob,
  /// deshalb erst, wenn sich etwas getan hat. Am Ladegerät zählt es nicht.
  private func akkuVerbrauch(_ messungen: [KIBetrieb.Messung]) -> String? {
    guard let erste = messungen.first, let letzte = messungen.last, let von = erste.akku, let bis = letzte.akku,
      von > bis, !messungen.contains(where: \.laedt)
    else { return nil }
    let minuten = max(1, Int(letzte.zeit.timeIntervalSince(erste.zeit) / 60))
    return "\(von) auf \(bis) % in \(minuten) min"
  }

  private func bericht() -> String {
    let (ram, betrieb) = (Geraet.ram(), zentrale.betrieb)
    var zeilen = [
      "\(AppInfo.name) \(AppInfo.fassung)",
      "\(Geraet.typ), iOS \(UIDevice.current.systemVersion), RAM \(Geraet.ramGesamt.alsGroesse), \(Geraet.waerme)"
        + (Geraet.akku.map { ", Akku \($0) %" } ?? ""),
      "KI: \(Self.kiStand(betrieb)), Ladezeit \(betrieb.ladezeit.map(sekunden) ?? "keine")",
      "RAM jetzt \(ram.jetzt.alsGroesse), Höchstwert \(ram.spitze.alsGroesse), noch frei \(Geraet.ramFrei.alsGroesse)",
      "Grenze von iOS \((ram.jetzt + Geraet.ramFrei).alsGroesse), mehr RAM im Profil: \(Geraet.mehrRamImProfil ? "ja" : "nein")",
      "Freier Speicher \(Geraet.speicherFrei.alsGroesse), Apples Modell: \(Bildbeschreiber.zustand)",
      "", "Messungen:",
    ]
    zeilen += betrieb.messungen.suffix(20).map { messung in
      "\(messung.art): \(messung.werte.zeile)" + (messung.akku.map { ", Akku \($0) %" } ?? "")
    }
    if let geraet = betrieb.messungen.last?.werte.geraet, !geraet.isEmpty { zeilen += ["", "Grafikeinheit:", geraet] }
    for stufe in Modell.Stufe.allCases {
      for technik in Modell.Technik.allCases {
        for genauigkeit in Modell.Genauigkeit.allCases {
          let ergebnisse = zentrale.pruefstand.kontext(stufe, technik, genauigkeit)
          if !ergebnisse.isEmpty {
            zeilen += ["", "\(stufe.name), \(technik.name), \(genauigkeit.name)", Kontexttest.bericht(ergebnisse)]
          }
        }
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
/// Schnell oder Flaggschiff, MLX oder llama.cpp, für jeden Test frei wählbar.
private struct Stufenwahl: View {
  @Binding var stufe: Modell.Stufe

  var body: some View {
    Picker("Stufe", selection: $stufe) {
      ForEach(Modell.Stufe.allCases) { Text($0.name).tag($0) }
    }
    .pickerStyle(.segmented)
    .padding(.bottom, 8)
  }
}

private struct Technikwahl: View {
  let stufe: Modell.Stufe
  @Binding var technik: Modell.Technik
  @Environment(Zentrale.self) private var zentrale

  var body: some View {
    Picker("Technik", selection: $technik) {
      ForEach(Modell.Technik.allCases) { Text($0.name).tag($0) }
    }
    .pickerStyle(.segmented)
    .padding(.bottom, 12)
    if zentrale.betrieb.dateien(stufe, technik)?.stand != .bereit {
      Text("Für \(stufe.name) mit \(technik.name) fehlt noch die Datei. Lade sie auf der Testseite.")
        .foregroundStyle(Gestalt.Farbe.warnung)
        .padding(.bottom, 12)
    }
  }
}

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
  @State var stufe: Modell.Stufe
  @State private var technik = Modell.Technik.llama
  @State private var genauigkeit = Modell.Genauigkeit.voll
  @Environment(Zentrale.self) private var zentrale

  private struct Messreihe: Identifiable {
    let name: String
    let ergebnisse: [Kontexttest.Ergebnis]
    var id: String { name }
  }

  /// Nur was schon gemessen wurde, llama.cpp je Genauigkeit.
  private var alle: [Messreihe] {
    Modell.Technik.allCases.flatMap { technik in
      Modell.Genauigkeit.allCases.map { genauigkeit in
        Messreihe(
          name: technik == .mlx ? technik.name : "\(technik.name), \(genauigkeit.name)",
          ergebnisse: technik == .mlx && genauigkeit != .voll
            ? [] : zentrale.pruefstand.kontext(stufe, technik, genauigkeit))
      }
    }.filter { !$0.ergebnisse.isEmpty }
  }

  private var gewaehlt: Modell.Genauigkeit { technik == .mlx ? .voll : genauigkeit }

  var body: some View {
    let ergebnisse = zentrale.pruefstand.kontext(stufe, technik, gewaehlt)
    let offen = Kontexttest.groessen.filter { groesse in !ergebnisse.contains { $0.groesse == groesse } }
    Abschnittsseite(titel: "Kontext-Test") {
      Stufenwahl(stufe: $stufe)
      Technikwahl(stufe: stufe, technik: $technik)
      if technik == .llama {
        Picker("Gesprächsspeicher", selection: $genauigkeit) {
          ForEach(Modell.Genauigkeit.allCases) { Text($0.name).tag($0) }
        }
        .pickerStyle(.segmented)
        .padding(.bottom, 12)
      }
      Text(
        "Füllt den Chat wirklich mit 4K, 8K, 16K und 32K Text, versteckt am Anfang, in der Mitte und am Ende je eine Information und fragt danach, dazu drei Notizen und eine Folgefrage. Dauert mehrere Minuten. Lass die App dabei offen."
      )
      .foregroundStyle(Gestalt.Farbe.nebentext)
      .padding(.bottom, 18)
      Teststart(name: ergebnisse.isEmpty ? "Test starten" : "Alles neu testen") {
        zentrale.pruefstand.kontextTesten(stufe, technik, gewaehlt)
      }
      if !ergebnisse.isEmpty, !offen.isEmpty, zentrale.pruefstand.laeuft == nil {
        Button("Nur den Rest testen (\(offen.map { "\($0 / 1024)K" }.joined(separator: ", ")))") {
          zentrale.pruefstand.kontextTesten(stufe, technik, gewaehlt, offen)
        }
        .foregroundStyle(Gestalt.Farbe.text)
        .padding(.bottom, 28)
      }
      ForEach(alle) { eintrag in
        Text(eintrag.name).font(Gestalt.Schrift.betont).padding(.bottom, 8)
        Tabellenansicht(tabelle: Self.tabelle(eintrag.ergebnisse)).messeBreite().padding(.bottom, 20)
        Text(Self.fazit(eintrag.ergebnisse)).padding(.bottom, 8)
        ForEach(eintrag.ergebnisse.filter { $0.fehler != nil }) { ergebnis in
          Text("\(ergebnis.name): \(ergebnis.fehler ?? "")").foregroundStyle(Gestalt.Farbe.warnung)
        }
        ForEach(eintrag.ergebnisse.filter { $0.antwort != nil }) { ergebnis in
          Text("\(ergebnis.name): \(ergebnis.antwort ?? "")")
            .font(Gestalt.Schrift.winzig).foregroundStyle(Gestalt.Farbe.nebentext).textSelection(.enabled)
            .padding(.top, 8)
        }
        Color.clear.frame(height: 20)
      }
    }
    .toolbar {
      if !alle.isEmpty {
        ToolbarItem(placement: .topBarTrailing) {
          Kopierknopf(name: "Ergebnis kopieren") {
            (["\(AppInfo.name) \(AppInfo.fassung), \(Geraet.typ), Stufe \(stufe.name)"]
              + alle.map { "\($0.name)\n" + Kontexttest.bericht($0.ergebnisse) })
              .joined(separator: "\n\n")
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
        zeile("RAM-Spitze") { $0.ramSpitze.alsGroesse },
        zeile("Gesprächsspeicher") { ($0.kv ?? 0) > 0 ? ($0.kv ?? 0).alsGroesse : "" },
        zeile("Folgefrage, erstes Wort") { $0.folgeErstesWort.map(sekunden) ?? "" },
        zeile("Folgefrage, neu gelesen") { $0.folgeGelesen.map { "\($0)" } ?? "" },
        zeile("Folgefrage, aus dem Speicher") { $0.folgeBehalten.map { "\($0)" } ?? "" },
        zeile("Folgefrage richtig") { $0.folgeRichtig.map { $0 ? "ja" : "nein" } ?? "" },
        zeile("Notizen") { $0.notizen.map { "\($0) von 3" } ?? "" }, zeile("Anfang") { gefunden($0, 0) },
        zeile("Mitte") { gefunden($0, 1) }, zeile("Ende") { gefunden($0, 2) }, zeile("iPhone") { $0.waerme },
      ])
  }

  private static func gefunden(_ ergebnis: Kontexttest.Ergebnis, _ stelle: Int) -> String {
    ergebnis.gefunden.indices.contains(stelle) ? (ergebnis.gefunden[stelle] ? "ja" : "nein") : ""
  }
}

struct Fragenseite: View {
  @State var stufe: Modell.Stufe
  @State private var technik = Modell.Technik.llama
  @Environment(Zentrale.self) private var zentrale

  private var alle: [(technik: Modell.Technik, ergebnisse: [Testfrage.Ergebnis])] {
    Modell.Technik.allCases.map { ($0, zentrale.pruefstand.fragen(stufe, $0)) }.filter { !$0.1.isEmpty }
  }

  var body: some View {
    Abschnittsseite(titel: "20 Fragen") {
      Stufenwahl(stufe: $stufe)
      Technikwahl(stufe: stufe, technik: $technik)
      Text(
        "Zehn Fragen brauchen das Web, zehn nicht. Richtig entschieden ist, wenn \(AppInfo.name) das selbst merkt. Ob die Antwort stimmt, prüft der Test nicht, das siehst du unten an Suchergebnis und Antwort."
      )
      .foregroundStyle(Gestalt.Farbe.nebentext)
      .padding(.bottom, 18)
      Teststart(name: zentrale.pruefstand.fragen(stufe, technik).isEmpty ? "Test starten" : "Neu testen") {
        zentrale.pruefstand.fragenStellen(stufe, technik)
      }
      ForEach(alle, id: \.technik) { eintrag in
        Abschnitt(
          titel: "\(eintrag.technik.name): \(eintrag.ergebnisse.filter(\.richtigEntschieden).count) von \(eintrag.ergebnisse.count) richtig entschieden"
        ) {
          ForEach(Array(eintrag.ergebnisse.enumerated()), id: \.offset) { _, ergebnis in zeile(ergebnis) }
        }
      }
    }
    .toolbar {
      if !alle.isEmpty {
        ToolbarItem(placement: .topBarTrailing) {
          Kopierknopf(name: "Ergebnis kopieren") {
            alle.map { "\(stufe.name), \($0.technik.name)\n" + Testfrage.bericht($0.ergebnisse) }
              .joined(separator: "\n\n")
          }
        }
      }
    }
  }

  private func zeile(_ ergebnis: Testfrage.Ergebnis) -> some View {
    let plugins = ergebnis.werkzeuge.map { zentrale.plugins.plugin(fuer: $0)?.name ?? $0 }
    return HStack(alignment: .firstTextBaseline, spacing: 10) {
      Image(systemName: ergebnis.richtigEntschieden ? "checkmark" : "xmark")
        .foregroundStyle(ergebnis.richtigEntschieden ? Gestalt.Farbe.nebentext : Gestalt.Farbe.warnung)
        .accessibilityLabel(ergebnis.richtigEntschieden ? "Richtig entschieden" : "Falsch entschieden")
        .frame(width: 22, alignment: .leading)
      VStack(alignment: .leading, spacing: 4) {
        Text(ergebnis.frage)
        Text(
          "\(plugins.isEmpty ? "Nicht gesucht" : "Gesucht mit \(plugins.joined(separator: ", "))"), \(sekunden(ergebnis.sekunden))"
            + (ergebnis.suchzeit > 0 ? ", davon Suche \(sekunden(ergebnis.suchzeit))" : "")
            + (ergebnis.fehler.map { ", \($0)" } ?? "")
        )
        .font(Gestalt.Schrift.winzig).foregroundStyle(Gestalt.Farbe.nebentext)
        ForEach(Array((ergebnis.aufrufe ?? []).enumerated()), id: \.offset) { _, aufruf in
          DisclosureGroup(aufruf.zeile) {
            Text(aufruf.ergebnis).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
          }
          .font(Gestalt.Schrift.winzig)
          .tint(Gestalt.Farbe.nebentext)
        }
        Text(ergebnis.antwort).font(Gestalt.Schrift.winzig).foregroundStyle(Gestalt.Farbe.nebentext)
          .textSelection(.enabled)
      }
    }
    .padding(.vertical, 10)
  }
}

/// MLX oder llama.cpp je Stufe, dazu die GGUF-Dateien.
private struct Technikabschnitt: View {
  @Environment(Zentrale.self) private var zentrale

  private var stufen: [Modell.Stufe] { Modell.Stufe.allCases }
  /// Das Versuchsmodell, dessen Testchat offen ist. Das Gespräch darin hält die Zentrale.
  @State private var testlager: Modelllager?

  var body: some View {
    let betrieb = zentrale.betrieb
    Abschnitt(titel: "Technik", fuss: "Die Auswahl gilt auch im Chat. MLX bleibt, bis die Kontext-Tests gut waren.") {
      ForEach(stufen) { stufe in
        HStack {
          Text(stufe.name)
          Spacer()
          Picker(
            stufe.name,
            selection: Binding(
              get: { betrieb.technik(stufe) },
              set: { neu in Task { await betrieb.waehlen(neu, fuer: stufe) } })
          ) { ForEach(Modell.Technik.allCases) { Text($0.name).tag($0) } }
          .pickerStyle(.segmented)
          .frame(maxWidth: 210)
          .disabled(zentrale.pruefstand.laeuft != nil || zentrale.gespraech.antwortet)
        }
        .padding(.vertical, 6)
      }
    }
    Abschnitt(
      titel: "Rechnen",
      fuss: "Gilt für alle Chats, den normalen und den Testchat, und den Tempo-Vergleich. Bleibt auch "
        + "nach einem Neustart. Der Kontext-Test wählt seine Genauigkeit weiter selbst. Auto und Voll sind wie immer: Grafikeinheit mit 4 Kernen, bei MoE-Modellen der Prozessor mit allen Kernen. "
        + "Bei GPU müssen bei MoE auch die Experten in den RAM, große Modelle laden dann wohl nicht oder "
        + "die App stürzt ab."
    ) {
      HStack {
        Text("Prozessorkerne")
        Spacer()
        Picker("Prozessorkerne", selection: Bindable(betrieb).kerne) {
          Text("Auto").tag(0)
          ForEach(Array(2...min(max(ProcessInfo.processInfo.processorCount, 2), 8)), id: \.self) {
            Text("\($0)").tag($0)
          }
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: 240)
      }
      .padding(.vertical, 6)
      HStack {
        Text("Rechnet auf")
        Spacer()
        Picker("Rechnet auf", selection: Bindable(betrieb).rechenwerk) {
          ForEach(Modell.Rechenwerk.allCases, id: \.self) { Text($0.name).tag($0) }
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: 200)
      }
      .padding(.vertical, 6)
      HStack {
        Text("Gesprächsspeicher")
        Spacer()
        Picker("Gesprächsspeicher", selection: Bindable(betrieb).genauigkeit) {
          ForEach(Modell.Genauigkeit.allCases) { Text($0.name).tag($0) }
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: 220)
      }
      .padding(.vertical, 6)
      HStack {
        Text("Experimentell: Fotos lesen")
        Spacer()
        Picker("Fotos lesen", selection: Bindable(betrieb).fotosDetailliert) {
          Text("Schnell").tag(false)
          Text("Detailliert").tag(true)
        }
        .pickerStyle(.segmented)
        .frame(maxWidth: 200)
      }
      .padding(.vertical, 6)
      Text(
        "Detailliert sieht die KI kleine Schrift besser, jedes Foto dauert dafür länger. Gilt ab der nächsten "
          + "Antwort. Nur mit llama.cpp."
      )
      .font(Gestalt.Schrift.klein)
      .foregroundStyle(Gestalt.Farbe.nebentext)
      .padding(.bottom, 6)
      Toggle("Experimentell: Anweisung vorauslesen", isOn: Bindable(betrieb).vorauslesen)
        .padding(.vertical, 6)
      Text(
        "In einem neuen Chat liest die KI unsere Anweisung schon nach dem Laden, nicht erst beim Senden. "
          + "Nur mit llama.cpp."
      )
      .font(Gestalt.Schrift.klein)
      .foregroundStyle(Gestalt.Farbe.nebentext)
      .padding(.bottom, 6)
      Text("Dieses iPhone meldet \(ProcessInfo.processInfo.processorCount) Prozessorkerne.")
        .font(Gestalt.Schrift.klein)
        .foregroundStyle(Gestalt.Farbe.nebentext)
        .padding(.bottom, 6)
    }
    Abschnitt(titel: "GGUF-Dateien für llama.cpp") {
      ForEach(stufen) { stufe in
        if let lager = betrieb.dateien(stufe, .llama) { Dateizeile(name: stufe.name, lager: lager) }
        if let lager = betrieb.bildlager(stufe) { Dateizeile(name: "\(stufe.name), Bildteil", lager: lager) }
      }
      Dateizeile(name: "Schnell zum Vergleich (QAT)", lager: betrieb.vergleichslager)
    }
    Abschnitt(
      titel: "MTP-Test",
      fuss: "Googles kleines Hilfsmodell rät die nächsten Wörter, Gemma prüft sie auf einmal. Die Antworten "
        + "sind so gut wie ohne, nur das Tempo ändert sich. Zum Vergleich denselben Testchat einmal mit und einmal "
        + "ohne. Wie oft richtig geraten wurde, steht oben bei \"Letzte Antwort\"."
    ) {
      Toggle("Normale Chats: MTP beim Denken", isOn: Bindable(betrieb).mtpBeimDenken)
        .padding(.vertical, 6)
      Text(
        "Schnell und Flaggschiff lassen das Hilfsmodell mitraten, solange sie denken. Dafür unten bei beiden "
          + "das Hilfsmodell laden, je rund 100 MB. Bei \"Gemessen bei\" steht dann \"MTP beim Denken\"."
      )
      .font(Gestalt.Schrift.klein)
      .foregroundStyle(Gestalt.Farbe.nebentext)
      .padding(.bottom, 6)
      Toggle("Testchat: mit Hilfsmodell (MTP)", isOn: Bindable(betrieb).mtp)
        .padding(.vertical, 6)
      ForEach(betrieb.mtpPaare, id: \.hilfe.modell.kennung) { paar in
        Dateizeile(name: paar.modell.modell.name, lager: paar.modell)
        Dateizeile(name: paar.hilfe.modell.name, lager: paar.hilfe)
        if paar.modell.stand == .bereit, !betrieb.mtp || paar.hilfe.stand == .bereit {
          Button("Testchat \(betrieb.mtp ? "mit" : "ohne") MTP öffnen") { testlager = paar.modell }
            .buttonStyle(Hauptknopf())
            .disabled(zentrale.pruefstand.laeuft != nil || zentrale.gespraech.antwortet)
            .padding(.bottom, 8)
        }
      }
    }
    Abschnitt(
      titel: "Versuchsmodelle",
      fuss: "Zum Ausprobieren in einem eigenen Chat, der wie der normale aussieht. Ohne Suche, Plugins und "
        + "Bilder, nichts wird gespeichert. Deine normalen Chats bleiben, wie sie sind."
    ) {
      Toggle("Freien RAM im Chat anzeigen", isOn: Bindable(betrieb).ramAnzeige)
        .padding(.vertical, 6)
      Toggle("TensorFold, Qwen: Experten in 2 Bit (schneller, ungenauer)", isOn: Bindable(betrieb).experten2Bit)
        .padding(.vertical, 6)
      Text(
        "Qwen braucht rund 50 GB freien Speicher, mit 2 Bit rund 60 GB. Nach dem Umschalten die App neu starten. "
          + "Die App offen lassen, solange eine TensorFold-Antwort läuft."
      )
      .font(Gestalt.Schrift.klein)
      .foregroundStyle(Gestalt.Farbe.nebentext)
      .padding(.bottom, 6)
      ForEach(betrieb.versuchslager.filter { l in !betrieb.mtpPaare.contains { $0.modell === l } }, id: \.modell.zweck) { lager in
        Dateizeile(name: lager.modell.name, lager: lager)
        if lager.stand == .bereit {
          Button("Testchat öffnen") { testlager = lager }
            .buttonStyle(Hauptknopf())
            .disabled(zentrale.pruefstand.laeuft != nil || zentrale.gespraech.antwortet)
            .padding(.bottom, 8)
        }
      }
    }
    .fullScreenCover(
      isPresented: Binding(get: { testlager != nil }, set: { if !$0 { testlager = nil } })
    ) {
      if let testlager {
        // Unter dem Namen des Versuchsmodells antwortet nie ein anderes.
        let mtp = betrieb.mtpPaare.contains { $0.modell === testlager } ? (betrieb.mtp ? ", MTP" : ", ohne MTP") : ""
        Blatt { Testchat(name: testlager.modell.name + mtp, gespraech: betrieb.versuch === testlager ? zentrale.testchat : nil) }
      }
    }
    .onChange(of: testlager?.modell.kennung) { testchatUmschalten() }
  }

  /// Macht die KI passend zu dem, was gerade offen ist. Hängt nur an `testlager`: Das Schließen
  /// meldet iOS erst nach der Bewegung, da kann der Testchat schon wieder offen sein.
  private func testchatUmschalten() {
    zentrale.testchatSchliessen()
    let lager = testlager
    Task {
      await zentrale.betrieb.versuchen(lager)
      // Inzwischen etwas anderes offen? Dann kümmert sich das nächste Umschalten.
      guard testlager === lager else { return }
      if lager == nil {
        zentrale.betrieb.vorladen(zentrale.gespraech.chat.stufe)
      } else if zentrale.testchat == nil {
        zentrale.testchatBeginnen()
      }
    }
  }
}

/// Eine Datei mit ihrem Stand, zum Laden und Löschen.
struct Dateizeile: View {
  let name: String
  let lager: Modelllager
  @Environment(Zentrale.self) private var zentrale
  @State private var fragtMobil = false
  @State private var fragtLoeschen = false

  var body: some View {
    HStack {
      VStack(alignment: .leading, spacing: 2) {
        Text("\(name), \(lager.modell.bytes.alsGroesse)")
        Text(lager.fehler ?? stand)
          .font(Gestalt.Schrift.winzig).foregroundStyle(Gestalt.Farbe.nebentext).monospacedDigit()
      }
      Spacer()
      switch lager.stand {
      case .fehlt, .pausiert:
        if lager.stand == .pausiert {
          Button("Löschen") { fragtLoeschen = true }.foregroundStyle(Gestalt.Farbe.warnung).padding(.trailing, 14)
        }
        Button(lager.stand == .fehlt ? "Laden" : "Weiter") {
          if Netz.gemeinsam.stand == .mobil { fragtMobil = true } else { lager.laden(mobilErlaubt: false) }
        }
      case .laedt: Button("Pause") { lager.pausieren() }
      case .bereit: Button("Löschen") { fragtLoeschen = true }.foregroundStyle(Gestalt.Farbe.warnung)
      case .prueft, .importiert: EmptyView()
      }
    }
    .buttonStyle(.borderless)
    .padding(.vertical, 8)
    .confirmationDialog(
      "Du bist nicht im WLAN. Das Laden braucht viel Datenvolumen.", isPresented: $fragtMobil,
      titleVisibility: .visible
    ) {
      Button("Trotzdem laden") { lager.laden(mobilErlaubt: true) }
      Button("Auf WLAN warten") { lager.laden(mobilErlaubt: false) }
    }
    .alert("GGUF-Datei löschen?", isPresented: $fragtLoeschen) {
      Button("Löschen", role: .destructive) { loeschen() }
      Button("Abbrechen", role: .cancel) {}
    } message: {
      Text("Du musst sie danach neu laden.")
    }
  }

  private var stand: String {
    let prozent = lager.anteil.formatted(.percent.precision(.fractionLength(0)))
    return switch lager.stand {
    case .fehlt: "Nicht geladen"
    case .laedt: "Lädt, \(prozent)"
    case .pausiert: "Pausiert bei \(prozent)"
    case .prueft: "Wird geprüft"
    case .importiert: "Wird übernommen"
    case .bereit: "Geladen"
    }
  }

  private func loeschen() {
    let betrieb = zentrale.betrieb
    zentrale.gespraech.stoppen()
    Task {
      if betrieb.versuch === lager { await betrieb.versuchen(nil) }
      if betrieb.geladen == lager.modell.stufe { await betrieb.entladen() }
      lager.loeschen()
    }
  }
}

struct Vergleichsseite: View {
  @Environment(Zentrale.self) private var zentrale
  @State private var stufe = Modell.Stufe.klein
  /// `nil` heißt beide nacheinander.
  @State private var auswahl: Modell.Technik?
  @State private var frage = "Erklär mir in ein paar Absätzen, warum der Himmel blau ist."

  private var ergebnisse: [Pruefstand.Vergleich] {
    Modell.Technik.allCases.compactMap { zentrale.pruefstand.vergleich(stufe, $0) }
  }

  var body: some View {
    Abschnittsseite(titel: "Vergleichstest") {
      Stufenwahl(stufe: $stufe)
      Picker("Technik", selection: $auswahl) {
        Text("Beide").tag(Modell.Technik?.none)
        ForEach(Modell.Technik.allCases) { Text($0.name).tag(Modell.Technik?.some($0)) }
      }
      .pickerStyle(.segmented)
      .padding(.bottom, 12)
      TextField("Frage", text: $frage, axis: .vertical)
        .lineLimit(2...6)
        .padding(Gestalt.Mass.innen)
        .flaeche()
        .padding(.bottom, 12)
      Text("Jedes Mal frisch geladen, mit gleicher Temperature, Top P und Top K.")
        .foregroundStyle(Gestalt.Farbe.nebentext)
        .padding(.bottom, 18)
      Teststart(name: "Vergleichen") {
        zentrale.pruefstand.vergleichen(stufe, auswahl.map { [$0] } ?? Modell.Technik.allCases, frage: frage)
      }
      // Beide stehen immer da, damit man sieht, was noch fehlt.
      ForEach(Modell.Technik.allCases) { technik in
        Abschnitt(titel: "\(technik.name), \(stufe.name)") {
          if let ergebnis = zentrale.pruefstand.vergleich(stufe, technik) {
            if let fehler = ergebnis.fehler { Text(fehler).foregroundStyle(Gestalt.Farbe.warnung) }
            ForEach(Self.werte(ergebnis), id: \.0) { Wertzeile($0.0, $0.1) }
            if let waerme = ergebnis.waerme { Wertzeile("iPhone danach", waerme) }
            Text(ergebnis.antwort).font(Gestalt.Schrift.winzig).foregroundStyle(Gestalt.Farbe.nebentext)
              .textSelection(.enabled).padding(.vertical, 8)
          } else {
            Text("Noch kein Ergebnis").foregroundStyle(Gestalt.Farbe.nebentext)
          }
        }
      }
    }
    .toolbar {
      if !ergebnisse.isEmpty {
        ToolbarItem(placement: .topBarTrailing) {
          Kopierknopf(name: "Ergebnis kopieren") { bericht(ergebnisse) }
        }
      }
    }
  }

  private static func werte(_ e: Pruefstand.Vergleich) -> [(String, String)] {
    [
      ("Ladezeit", e.ladezeit.map(sekunden) ?? "-"), ("Bis zum ersten Wort", e.erstesWort.map(sekunden) ?? "-"),
      ("Token pro s", e.tokenProSekunde?.formatted(.number.precision(.fractionLength(1))) ?? "-"),
      ("Länge", "\(e.token) Token"), ("RAM der App, Spitze", e.ramSpitze.alsGroesse),
      ("Grafikspeicher, Spitze", e.grafik.alsGroesse), ("Freier Speicher weniger", e.verbraucht.alsGroesse),
    ]
  }

  private func bericht(_ ergebnisse: [Pruefstand.Vergleich]) -> String {
    var zeilen = ["\(AppInfo.name) \(AppInfo.fassung), \(Geraet.typ), Stufe \(stufe.name)"]
    for ergebnis in ergebnisse {
      zeilen += ["", ergebnis.technik.name, "Frage: \(ergebnis.frage ?? "")"] + Self.werte(ergebnis).map { "\($0.0): \($0.1)" }
      if let fehler = ergebnis.fehler { zeilen.append("Fehler: \(fehler)") }
      zeilen.append("Antwort: \(ergebnis.antwort)")
    }
    return zeilen.joined(separator: "\n")
  }
}
