// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI
import UIKit

/// Die Stufen in anderer Genauigkeit gegen die jetzige, auf der versteckten Testseite.
struct Temposeite: View {
  @Environment(Zentrale.self) private var zentrale
  @State private var einstellung = Tempotest.Einstellung()
  @State private var frage = Tempotest.zugfrage
  @State private var lauf = 1

  private struct Block: Identifiable {
    let aufgabe: Tempotest.Aufgabe
    let einstellung: Tempotest.Einstellung
    let laeufe: [Tempotest.Lauf]
    var id: String { einstellung.name(aufgabe) }
    var titel: String { einstellung.titel(aufgabe) }
  }

  private var bloecke: [Block] {
    Tempotest.Paar.allCases.flatMap { paar in
      Tempotest.Aufgabe.allCases.flatMap { aufgabe in
        Tempotest.Einstellung.alle(aufgabe, paar).map {
          Block(aufgabe: aufgabe, einstellung: $0, laeufe: zentrale.pruefstand.tempo(aufgabe, $0))
        }
      }
    }.filter { !$0.laeufe.isEmpty }
  }

  private var fehlt: [Tempotest.Variante] {
    einstellung.paar.varianten.filter { lager($0)?.stand != .bereit }
  }

  private func lager(_ variante: Tempotest.Variante) -> Modelllager? {
    let stufe = einstellung.paar.stufe
    return variante == .q4 ? zentrale.betrieb.lager[stufe] : zentrale.betrieb.vergleichslager[stufe]
  }

  var body: some View {
    let stand = zentrale.pruefstand
    Abschnittsseite(titel: "Q-Stufen vergleichen") {
      Text(
        "Vergleicht eine KI, wie sie jetzt ist (Q4), mit derselben in anderer Genauigkeit: das Flaggschiff mit 3 Bit (Q3), Schnell mit 5 Bit (Q5). Jeder Lauf dreimal, abwechselnd, gezeigt wird der mittlere Wert. Vor jedem Lauf wird gewartet, bis \(Geraetename.der) wieder normal warm ist. Lass die Seite offen und lade \(Geraetename.den) dabei nicht, das Laden macht es warm."
      )
      .foregroundStyle(Gestalt.Farbe.nebentext)
      .padding(.bottom, 18)
      Picker("Was vergleichen", selection: $einstellung.paar) {
        ForEach(Tempotest.Paar.allCases) { Text($0.name).tag($0) }
      }
      .pickerStyle(.segmented)
      .disabled(stand.laeuft != nil)
      .padding(.bottom, 18)
      Abschnitt(titel: "Dateien") {
        ForEach(einstellung.paar.varianten) { variante in
          if let lager = lager(variante) { Dateizeile(name: variante.name, lager: lager) }
        }
      }
      Abschnitt(
        titel: "Zuschalten",
        fuss: "Werkzeuge gilt für die Zug-Aufgabe, die 20 Fragen und die Deutsch-Aufgaben haben sie immer, der Kontext-Test nie. Beide Fassungen bekommen dieselben Treffer, die Zeit fürs Suchen zählt nicht mit. Mit Denken kommt das erste Wort erst nach den Gedanken."
      ) {
        Toggle("Werkzeuge", isOn: $einstellung.werkzeuge).disabled(stand.laeuft != nil)
        Toggle("Denken", isOn: $einstellung.denken).disabled(stand.laeuft != nil)
      }
      Abschnitt(
        titel: "Versuch",
        fuss: "Gleiche Top K, Top P und Temperature, nur wählt die Grafikeinheit das nächste Wort aus. Lohnt sich nur, wenn die Wortauswahl je Token spürbar Zeit kostet."
      ) {
        Toggle("Wortauswahl auf der Grafikeinheit", isOn: $einstellung.aufGrafik).disabled(stand.laeuft != nil)
      }
      Text("Zug-Aufgabe").font(Gestalt.Schrift.betont).padding(.bottom, 8)
      Text("Du kannst auch eine eigene Frage schreiben, zum Beispiel eine zum Suchen.")
        .font(Gestalt.Schrift.winzig).foregroundStyle(Gestalt.Farbe.nebentext).padding(.bottom, 8)
      TextField("Aufgabe", text: $frage, axis: .vertical)
        .lineLimit(3...8)
        .padding(Gestalt.Mass.innen)
        .flaeche()
        .padding(.bottom, 18)
      if let laeuft = stand.laeuft {
        Button("Abbrechen") { stand.abbrechen() }.buttonStyle(Hauptknopf()).padding(.bottom, 10)
        // Ohne bewegtes Zeichen, sonst rechnet die Grafikeinheit beim Messen für die Animation mit.
        Text(laeuft).font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.nebentext).monospacedDigit()
          .padding(.bottom, 18)
      } else {
        ForEach(Tempotest.Aufgabe.allCases) { aufgabe in
          Button("\(aufgabe.name) starten") { stand.tempoTesten(aufgabe, einstellung, frage: frage) }
            .buttonStyle(Hauptknopf())
            .disabled(!fehlt.isEmpty)
            .padding(.bottom, 10)
        }
        Text("Am wichtigsten sind die 20 Fragen und die Deutsch-Aufgaben. Der Kontext-Test dauert am längsten.")
          .font(Gestalt.Schrift.winzig).foregroundStyle(Gestalt.Farbe.nebentext).padding(.bottom, 18)
      }
      if let laufend = stand.zeigt { LaufendeAntwort(laufend: laufend).padding(.bottom, 18) }
      if stand.laeuft == nil {
        if !bloecke.isEmpty {
          Picker("Antworten von Lauf", selection: $lauf) {
            ForEach(1...Tempotest.laeufe, id: \.self) { Text("Antworten: Lauf \($0)").tag($0) }
          }
          .pickerStyle(.segmented)
          .padding(.bottom, 18)
        }
        if !bloecke.isEmpty {
          Button("Alles als Datei teilen") { Teilblatt.datei("Vergleich-Q-Stufen.txt", gesamtbericht) }
            .buttonStyle(Hauptknopf())
            .padding(.bottom, 18)
        }
        ForEach(bloecke) { block in ergebnis(block) }
      }
    }
    .toolbar {
      if !bloecke.isEmpty {
        ToolbarItem(placement: .topBarTrailing) {
          Kopierknopf(name: "Ergebnis kopieren") { gesamtbericht }
        }
      }
    }
  }

  private var gesamtbericht: String {
    (["\(AppInfo.name) \(AppInfo.fassung), \(Geraet.typ), \(Geraet.system)"]
      + bloecke.map { "# \($0.titel)\n" + Tempotest.bericht($0.laeufe, paar: $0.einstellung.paar) })
      .joined(separator: "\n\n")
  }

  @ViewBuilder
  private func ergebnis(_ block: Block) -> some View {
    Text(block.titel).font(Gestalt.Schrift.abschnitt).padding(.bottom, 8)
    ForEach(Tempotest.teile(block.laeufe), id: \.self) { teil in
      Text(teil).font(Gestalt.Schrift.betont).padding(.bottom, 6)
      Tabellenansicht(tabelle: Self.tabelle(block.laeufe, teil, block.einstellung.paar)).messeBreite().padding(.bottom, 12)
      ForEach(Array(block.laeufe.filter { $0.teil == teil && $0.fehler != nil }.enumerated()), id: \.offset) { _, l in
        Text("\(l.variante.name), Lauf \(l.nummer): \(l.fehler ?? "")").foregroundStyle(Gestalt.Farbe.warnung)
      }
      antworten(block.laeufe.filter { $0.teil == teil && $0.nummer == lauf }, block.einstellung.paar)
    }
    if let geraet = block.laeufe.last(where: { !$0.geraet.isEmpty })?.geraet {
      Text(geraet).font(.caption2.monospaced()).foregroundStyle(Gestalt.Farbe.nebentext).textSelection(.enabled)
        .padding(.bottom, 24)
    }
  }

  /// Die Antworten beider Fassungen nebeneinander, Frage für Frage.
  private func antworten(_ laeufe: [Tempotest.Lauf], _ paar: Tempotest.Paar) -> some View {
    let spalten = paar.varianten.map { variante in
      laeufe.first { $0.variante == variante }?.antworten ?? []
    }
    let anzahl = spalten.map(\.count).max() ?? 0
    return VStack(alignment: .leading, spacing: 14) {
      ForEach(0..<anzahl, id: \.self) { stelle in
        if let frage = spalten.compactMap({ $0.indices.contains(stelle) ? $0[stelle].frage : nil }).first {
          Text(frage).font(Gestalt.Schrift.winzig)
        }
        HStack(alignment: .top, spacing: 10) {
          ForEach(Array(paar.varianten.enumerated()), id: \.element) { nummer, variante in
            VStack(alignment: .leading, spacing: 4) {
              Text(variante.name).font(Gestalt.Schrift.betont)
              Text(spalten[nummer].indices.contains(stelle) ? spalten[nummer][stelle].text : "-")
                .font(Gestalt.Schrift.winzig).foregroundStyle(Gestalt.Farbe.nebentext).textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
          }
        }
      }
    }
    .padding(.bottom, 24)
  }

  private static func tabelle(_ laeufe: [Tempotest.Lauf], _ teil: String, _ paar: Tempotest.Paar)
    -> Textaufbau.Tabelle
  {
    Textaufbau.Tabelle(
      kopf: [[]] + paar.varianten.map { [Textaufbau.Lauf(text: $0.name)] },
      seiten: [.links] + paar.varianten.map { _ in .rechts },
      zeilen: Tempotest.zeilen(laeufe, teil: teil, paar: paar).map { zeile in
        ([zeile.name] + zeile.werte).map { [Textaufbau.Lauf(text: $0)] }
      })
  }
}
