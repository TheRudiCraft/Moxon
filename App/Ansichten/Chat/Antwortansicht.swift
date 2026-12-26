// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI

/// Eine fertige Antwort über die volle Breite.
struct Antwortansicht: View {
  let nachricht: Nachricht
  let gespraech: Gespraech
  let letzte: Bool

  @Environment(Zentrale.self) private var zentrale
  @State private var waehltAus = false

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Vorarbeit(gedanken: nachricht.gedanken, dauer: nachricht.denkdauer, schritte: nachricht.schritte)
      if !nachricht.text.isEmpty {
        Antworttext(nachricht.text)
          .contentShape(.rect)
          .contextMenu {
            Group {
              Button("Kopieren", systemImage: "square.on.square") {
                UIPasteboard.general.string = Reintext.kopieren(nachricht.text)
              }
              Button("Als Markdown kopieren", systemImage: "number") { UIPasteboard.general.string = nachricht.text }
              Button("Text auswählen", systemImage: "character.cursor.ibeam") { waehltAus = true }
            }
            .tint(Gestalt.Farbe.text)
          } preview: {
            // Eine lange Antwort würde iOS sonst winzig klein zeigen.
            Antworttext(nachricht.text)
              .padding(Gestalt.Mass.innen)
              .frame(width: 350)
              .frame(maxHeight: 260, alignment: .top)
              .clipped()
              .background(Gestalt.Farbe.hintergrund)
              .environment(zentrale)
          }
      }
      hinweis
      if !nachricht.quellen.isEmpty { Quellenliste(quellen: nachricht.quellen).padding(.top, 18) }
      aktionen.erscheinen(wenn: { gespraech.istFrisch(nachricht.id) })
    }
    .accessibilityElement(children: .contain)
    .accessibilityLabel(AppInfo.name)
    .sheet(isPresented: $waehltAus) { Blatt { Textauswahl(text: Reintext.kopieren(nachricht.text)) } }
  }

  @ViewBuilder
  private var hinweis: some View {
    switch nachricht.stand {
    case .fertig, .laeuft: EmptyView()
    case .gestoppt: hinweis("Angehalten")
    case .abgeschnitten:
      hinweis("Hier war Schluss, der Platz ist voll.")
      if letzte { weiterknopf }
    case .fehler(let grund):
      HStack(alignment: .top, spacing: 10) {
        Image(systemName: "exclamationmark.triangle").foregroundStyle(Gestalt.Farbe.warnung)
        Text(grund).font(Gestalt.Schrift.text).foregroundStyle(Gestalt.Farbe.text)
      }
      .accessibilityElement(children: .combine)
      // Was schon dastand, bleibt und lässt sich fortsetzen.
      if letzte, !nachricht.text.isEmpty { weiterknopf }
    }
  }

  private var weiterknopf: some View {
    Button("Weiterschreiben") { gespraech.weiterschreiben() }
      .font(Gestalt.Schrift.betont)
      .foregroundStyle(Gestalt.Farbe.text)
      .padding(.horizontal, Gestalt.Mass.innen)
      .frame(minHeight: Gestalt.Mass.tippflaeche)
      .flaeche()
      .buttonStyle(Drueckbar())
      .disabled(gespraech.antwortet)
      .padding(.top, 8)
  }

  private func hinweis(_ text: String) -> some View {
    Text(text).font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.nebentext)
      .padding(.top, nachricht.text.isEmpty ? 0 : 12)
  }

  private var aktionen: some View {
    HStack(spacing: 0) {
      if !nachricht.text.isEmpty {
        Kopierknopf { Reintext.kopieren(nachricht.text) }
      }
      if letzte {
        Symbolknopf(symbol: "arrow.clockwise", name: "Neu antworten") { gespraech.neuErzeugen(nachricht.id) }
          .disabled(gespraech.antwortet)
      }
      if !nachricht.text.isEmpty {
        let liest = zentrale.vorleser.liest == nachricht.id
        Symbolknopf(
          symbol: liest ? "stop.fill" : "speaker.wave.2", name: liest ? "Vorlesen beenden" : "Vorlesen"
        ) { zentrale.vorleser.umschalten(nachricht) }
        Symbolknopf(symbol: "square.and.arrow.up", name: "Teilen") {
          Teilblatt.zeigen([Reintext.kopieren(nachricht.text)])
        }
      }
    }
    .frame(height: Gestalt.Mass.tippflaeche)
    // Die Symbole sollen links bündig mit dem Text stehen, nicht ihre Tippflächen.
    .padding(.leading, -13)
    .padding(.top, 6)
  }
}

/// Die Antwort, während sie entsteht. Unten steht das Zeichen und bewegt sich, je nachdem, was
/// gerade passiert.
struct LaufendeAntwort: View {
  let laufend: Laufend
  @Environment(Zentrale.self) private var zentrale

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Vorarbeit(
        gedanken: laufend.gedanken, bloecke: laufend.gedankenbloecke, dauer: laufend.denkdauer,
        // Was gerade läuft, steht schon unten neben dem Zeichen.
        schritte: laufend.schritte.filter { $0.stand != .laeuft }, laeuft: true)
      if !laufend.bloecke.isEmpty { Antworttext(bloecke: laufend.bloecke) }
      if let vorschlag = laufend.vorschlag {
        Vorschlagskarte(vorschlag: vorschlag).padding(.top, laufend.bloecke.isEmpty ? 4 : 16)
      }
      HStack(spacing: 10) {
        Moxonzeichen(regung: laufend.phase.regung, groesse: 30)
        Text(laufend.phase.text)
          .font(Gestalt.Schrift.klein)
          .foregroundStyle(Gestalt.Farbe.nebentext)
          .lineLimit(1)
          .contentTransition(.opacity)
          .animation(Gestalt.Bewegung.schnell, value: laufend.phase)
      }
      .frame(height: Gestalt.Mass.tippflaeche)
      .padding(.leading, -3)
      .padding(.top, laufend.bloecke.isEmpty ? 0 : 6)
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(.updatesFrequently)
      if laufend.phase == .denkt {
        Button("Jetzt antworten") { zentrale.betrieb.jetztAntworten() }
          .font(Gestalt.Schrift.betont)
          .foregroundStyle(Gestalt.Farbe.text)
          .padding(.horizontal, Gestalt.Mass.innen)
          .frame(minHeight: Gestalt.Mass.tippflaeche)
          .flaeche()
          .buttonStyle(Drueckbar())
      }
    }
  }
}

/// Was vor der Antwort passiert ist: Nachdenken, Suchen, Nachschlagen. Läuft live mit und klappt
/// danach zu einer Zeile zusammen.
struct Vorarbeit: View {
  let gedanken: String
  var bloecke: [Textaufbau.Block]?
  let dauer: Double?
  let schritte: [Schritt]
  var laeuft = false

  @Environment(Zentrale.self) private var zentrale
  @Environment(\.akzent) private var akzent
  @State private var offen = false

  var body: some View {
    if !gedanken.isEmpty || !schritte.isEmpty {
      VStack(alignment: .leading, spacing: 0) {
        if laeuft, dauer == nil || gedanken.isEmpty {
          if !schritte.isEmpty { liste.padding(.bottom, 8) }
          if !gedanken.isEmpty { mitlesen }
        } else {
          Button {
            withAnimation(Gestalt.Bewegung.ruhig) { offen.toggle() }
          } label: {
            HStack(spacing: 6) {
              Text(zeile)
              Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                .rotationEffect(.degrees(offen ? 90 : 0))
            }
            .font(Gestalt.Schrift.klein)
            .foregroundStyle(Gestalt.Farbe.nebentext)
            .frame(minHeight: 36)
            .contentShape(.rect)
          }
          .buttonStyle(Drueckbar())
          .accessibilityValue(offen ? "aufgeklappt" : "zugeklappt")
          if offen {
            VStack(alignment: .leading, spacing: 14) {
              if !schritte.isEmpty { liste }
              if !gedanken.isEmpty {
                Antworttext(bloecke: bloecke ?? Textaufbau.bloecke(gedanken)).gedankenschrift()
              }
            }
            .padding(.leading, 14)
            .overlay(alignment: .leading) { akzent.zweit.frame(width: 2) }
            .padding(.bottom, 14)
            .transition(.opacity)
          }
        }
      }
      .padding(.bottom, 4)
    }
  }

  private var zeile: String {
    if let dauer, !gedanken.isEmpty {
      let sekunden = max(1, Int(dauer.rounded()))
      let zeit =
        sekunden == 1 ? "1 Sekunde" : sekunden < 90 ? "\(sekunden) Sekunden" : "\(Int((dauer / 60).rounded())) Minuten"
      return "\(zeit) nachgedacht" + (schritte.isEmpty ? "" : ", \(schrittzahl)")
    }
    return schritte.isEmpty ? "Gedanken" : schrittzahl
  }

  private var schrittzahl: String {
    let namen = schritte.reduce(into: [String]()) { liste, schritt in
      let name = zentrale.plugins.plugin(schritt.plugin)?.name ?? "Plugin"
      if !liste.contains(name) { liste.append(name) }
    }
    return namen.joined(separator: " und ") + " benutzt"
  }

  private var liste: some View {
    VStack(alignment: .leading, spacing: 8) {
      ForEach(schritte.filter { !$0.text.isEmpty }) { schritt in
        HStack(alignment: .firstTextBaseline, spacing: 10) {
          Image(
            systemName: schritt.stand == .fehler
              ? "exclamationmark.circle" : zentrale.plugins.plugin(schritt.plugin)?.symbol ?? "circle"
          )
          .frame(width: 20)
          .foregroundStyle(schritt.stand == .fehler ? Gestalt.Farbe.warnung : akzent.zweittext)
          Text(schritt.text).lineLimit(2)
        }
        .font(Gestalt.Schrift.klein)
        .foregroundStyle(Gestalt.Farbe.nebentext)
        .accessibilityElement(children: .combine)
      }
    }
  }

  /// Ein kleines Fenster, in dem die Gedanken durchlaufen. So rutscht der Chat nicht weg.
  private var mitlesen: some View {
    ScrollView {
      Antworttext(bloecke: bloecke ?? []).gedankenschrift()
        .padding(.vertical, 10)
    }
    .defaultScrollAnchor(.bottom)
    .scrollIndicators(.hidden)
    .frame(maxHeight: 170)
    .fixedSize(horizontal: false, vertical: true)
    .mask {
      LinearGradient(
        stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.12)], startPoint: .top,
        endPoint: .bottom)
    }
    .padding(.leading, 14)
    .overlay(alignment: .leading) { akzent.zweit.frame(width: 2) }
    .padding(.bottom, 6)
    .accessibilityLabel("Gedanken")
  }
}

/// Quellen unter der Antwort, zum Antippen.
struct Quellenliste: View {
  let quellen: [Quelle]
  @Environment(\.openURL) private var oeffnen
  @Environment(\.akzent) private var akzent

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      Gestalt.Farbe.linie.frame(height: 1)
      ForEach(quellen, id: \.self) { quelle in
        Button { oeffnen(quelle.adresse) } label: {
          HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(quelle.titel).foregroundStyle(Gestalt.Farbe.text).lineLimit(1)
            Spacer(minLength: 0)
            Text([quelle.seite, quelle.lizenz].compactMap { $0 }.joined(separator: ", "))
              .foregroundStyle(akzent.zweittext).lineLimit(1)
              .layoutPriority(1)
          }
          .font(Gestalt.Schrift.klein)
          .frame(minHeight: Gestalt.Mass.tippflaeche)
          .contentShape(.rect)
        }
        .buttonStyle(Drueckbar())
        .accessibilityLabel("Quelle: \(quelle.titel), \(quelle.seite)")
        .accessibilityAddTraits(.isLink)
        Gestalt.Farbe.linie.frame(height: 1)
      }
    }
  }
}

/// Fragt nach, bevor ein Termin oder eine Erinnerung angelegt wird.
struct Vorschlagskarte: View {
  let vorschlag: Vorschlag
  @Environment(\.akzent) private var akzent

  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .top, spacing: 12) {
        Image(systemName: vorschlag.symbol).font(.title3).foregroundStyle(akzent.zweittext)
        VStack(alignment: .leading, spacing: 3) {
          Text(vorschlag.titel).font(Gestalt.Schrift.betont).foregroundStyle(Gestalt.Farbe.text)
          ForEach(vorschlag.zeilen, id: \.self) {
            Text($0).font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.nebentext)
          }
        }
      }
      .accessibilityElement(children: .combine)
      HStack(spacing: 6) {
        Button(vorschlag.ja) { vorschlag.antworten(true) }.buttonStyle(Hauptknopf())
        Button { vorschlag.antworten(false) } label: {
          Text("Nein").font(Gestalt.Schrift.betont).foregroundStyle(Gestalt.Farbe.text)
            .padding(.horizontal, 18).frame(minHeight: 46).contentShape(.rect)
        }
        .buttonStyle(Drueckbar())
      }
    }
    .padding(Gestalt.Mass.innen)
    .frame(maxWidth: .infinity, alignment: .leading)
    .flaeche()
    .haptik(.impact(weight: .medium), wenn: vorschlag.id)
  }
}

/// Text zum Markieren einzelner Stellen. Das kann nur das Textfeld von UIKit.
struct Textauswahl: View {
  let text: String

  var body: some View {
    Feld(text: text)
      .padding(.horizontal, Gestalt.Mass.rand - 5)
      .ignoresSafeArea(edges: .bottom)
      .seite("Text auswählen")
  }

  private struct Feld: UIViewRepresentable {
    let text: String

    func makeUIView(context: Context) -> UITextView {
      let feld = UITextView()
      feld.isEditable = false
      feld.backgroundColor = .clear
      feld.adjustsFontForContentSizeCategory = true
      feld.showsVerticalScrollIndicator = false
      let absatz = NSMutableParagraphStyle()
      absatz.lineSpacing = 5
      absatz.baseWritingDirection = .natural
      feld.attributedText = NSAttributedString(
        string: text,
        attributes: [
          .font: UIFont.preferredFont(forTextStyle: .body), .foregroundColor: UIColor(Gestalt.Farbe.text),
          .paragraphStyle: absatz,
        ])
      return feld
    }

    func updateUIView(_ feld: UITextView, context: Context) {}
  }
}
