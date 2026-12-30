// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI

struct Einstellungsseite: View {
  @Environment(Zentrale.self) private var zentrale
  @State private var loeschtChats = false
  @State private var loeschtKI: Modell.Stufe?
  @State private var testseite = false

  #if targetEnvironment(macCatalyst)
    private static let hinweisAntworten: String? =
      "RAM freigeben: Andere Apps haben mehr Platz. Die nächste Antwort braucht vorher ein paar Sekunden zum Laden, das beginnt schon beim Tippen."
  #else
    private static let hinweisAntworten: String? = nil
  #endif

  var body: some View {
    @Bindable var einstellungen = zentrale.einstellungen
    Abschnittsseite(titel: "Einstellungen") {
      Abschnitt(titel: "Aussehen") {
        Picker("Modus", selection: $einstellungen.aussehen) {
          ForEach(Einstellungen.Aussehen.allCases) { Text($0.name).tag($0) }
        }
        .pickerStyle(.segmented)
        .padding(.vertical, 12)
        Akzentauswahl(auswahl: $einstellungen.akzent)
        // Am Mac gibt es nichts, was vibriert.
        #if !targetEnvironment(macCatalyst)
          Schalterzeile(titel: "Haptisches Feedback", an: $einstellungen.haptik)
        #endif
      }
      Abschnitt(titel: "Antworten", fuss: Self.hinweisAntworten) {
        Weiter(
          titel: "Eigene Anweisungen",
          wert: einstellungen.anweisungen.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Keine" : "An"
        ) { Anweisungsseite() }
        #if targetEnvironment(macCatalyst)
          Schalterzeile(titel: "Im Hintergrund pausieren", an: $einstellungen.pausiert)
          Schalterzeile(titel: "Pausieren, wenn eine andere App vorne ist", an: $einstellungen.pausiertHinten)
          Schalterzeile(titel: "RAM nach jeder Antwort freigeben", an: $einstellungen.sparsam)
            // Wirkt gleich, nicht erst nach der nächsten Antwort.
            .onChange(of: einstellungen.sparsam) { _, an in
              if an { zentrale.betrieb.sparenNachAntwort { false } } else { zentrale.betrieb.vorladen() }
            }
        #endif
      }
      Abschnitt(titel: "Über dich") {
        Weiter(
          titel: "Gedächtnis",
          wert: zentrale.merkliste.liste.eintraege.isEmpty ? "Leer" : "\(zentrale.merkliste.liste.eintraege.count)"
        ) { Gedaechtnisseite() }
      }
      Abschnitt(titel: "Auf diesem \(Geraetename.name)") {
        ForEach(Modell.Stufe.allCases) { stufe in
          if let paket = zentrale.betrieb.paket(stufe) {
            KIZeile(name: "KI, \(stufe.name)", paket: paket) { loeschtKI = stufe }
          }
        }
        Button("Alle Chats löschen") { loeschtChats = true }
          .foregroundStyle(zentrale.chats.isEmpty ? Gestalt.Farbe.nebentext : Gestalt.Farbe.warnung)
          .disabled(zentrale.chats.isEmpty)
      }
      Abschnitt(titel: "Über \(AppInfo.name)") {
        Text(
          "Deine Chats bleiben auf dem \(Geraetename.name), es gibt keinen Server und kein Tracking. Ins Internet gehen nur Plugins, die du eingeschaltet hast. Die KI kann sich irren, prüf Wichtiges lieber nach."
        )
        .foregroundStyle(Gestalt.Farbe.nebentext)
        .padding(.vertical, 12)
        Weiter(titel: "Lizenzen") { Lizenzseite() }
        Wertzeile("Version", AppInfo.version)
          .contentShape(.rect)
          .onLongPressGesture(minimumDuration: 0.8) { testseite = true }
          .haptik(.impact(weight: .medium), wenn: testseite)
      }
    }
    .navigationDestination(isPresented: $testseite) { Testseite() }
    .confirmationDialog(
      zentrale.chats.count == 1
        ? "Den einen Chat löschen? Das lässt sich nicht rückgängig machen."
        : "Alle \(zentrale.chats.count) Chats löschen? Das lässt sich nicht rückgängig machen.",
      isPresented: $loeschtChats, titleVisibility: .visible
    ) {
      Button("Alle löschen", role: .destructive) { zentrale.alleLoeschen() }
    }
    // Mitten auf dem Bildschirm, damit man nicht aus Versehen Gigabytes wegwirft.
    .alert("KI löschen?", isPresented: Binding(get: { loeschtKI != nil }, set: { if !$0 { loeschtKI = nil } })) {
      Button("Löschen", role: .destructive) { loeschtKI.map(zentrale.kiLoeschen) }
      Button("Abbrechen", role: .cancel) {}
    } message: {
      Text("Du musst sie danach neu laden. Deine Chats bleiben.")
    }
  }
}

/// Eine KI mit allem, was dazugehört: ein Knopf zum Laden und Anhalten, einer zum Löschen.
private struct KIZeile: View {
  let name: String
  let paket: KIPaket
  let loeschen: () -> Void
  @State private var fragtMobil = false

  var body: some View {
    HStack(spacing: 14) {
      VStack(alignment: .leading, spacing: 2) {
        Text(name)
        Text(paket.fehler ?? stand)
          .font(Gestalt.Schrift.winzig).foregroundStyle(Gestalt.Farbe.nebentext).monospacedDigit()
      }
      Spacer(minLength: 0)
      switch paket.stand {
      case .fehlt: Button("Laden", action: laden)
      case .pausiert:
        Button("Löschen", action: loeschen).foregroundStyle(Gestalt.Farbe.warnung)
        Button("Weiter", action: laden)
      case .laedt: Button("Pause") { paket.pausieren() }
      case .bereit: Button("Löschen", action: loeschen).foregroundStyle(Gestalt.Farbe.warnung)
      case .prueft, .importiert: EmptyView()
      }
    }
    // Sonst löst ein Tipp auf die Zeile beide Knöpfe aus.
    .buttonStyle(.borderless)
    .padding(.vertical, 8)
    .confirmationDialog(
      "Du bist nicht im WLAN. Das Laden braucht viel Datenvolumen.", isPresented: $fragtMobil,
      titleVisibility: .visible
    ) {
      Button("Trotzdem laden") { paket.laden(mobilErlaubt: true) }
      Button("Auf WLAN warten") { paket.laden(mobilErlaubt: false) }
      Button("Abbrechen", role: .cancel) {}
    }
  }

  private func laden() {
    if Netz.gemeinsam.stand == .mobil { fragtMobil = true } else { paket.laden(mobilErlaubt: false) }
  }

  private var stand: String {
    let prozent = paket.anteil.formatted(.percent.precision(.fractionLength(0)))
    let groesse = paket.bytes.alsGroesse
    switch paket.stand {
    case .fehlt: return "Nicht geladen, \(groesse)"
    case .laedt:
      let wartet = Netz.gemeinsam.stand == .mobil && !paket.mobilErlaubt ? ", wartet auf WLAN" : ""
      return "Lädt, \(prozent) von \(groesse)\(wartet)"
    case .pausiert: return "Pausiert bei \(prozent) von \(groesse)"
    case .prueft: return "Wird geprüft"
    case .importiert: return "Wird übernommen"
    case .bereit: return "Geladen, \(groesse)"
    }
  }
}

/// Fünf Farbpaare als kantige Felder, links die Hauptfarbe, schräg darunter die zweite.
private struct Akzentauswahl: View {
  @Binding var auswahl: Gestalt.Akzent

  var body: some View {
    HStack(spacing: 0) {
      Text("Farben")
      Spacer(minLength: 8)
      ForEach(Gestalt.Akzent.allCases) { akzent in
        let gewaehlt = akzent == auswahl
        Button { auswahl = akzent } label: {
          Kante(schnitt: 7).fill(akzent.flaeche)
            .overlay { Schraeghaelfte().fill(akzent.zweit).clipShape(Kante(schnitt: 7)) }
            .frame(width: 26, height: 26)
            .padding(4)
            .overlay { if gewaehlt { Kante(schnitt: 9).strokeBorder(Gestalt.Farbe.text, lineWidth: 2) } }
            .frame(width: 40, height: Gestalt.Mass.tippflaeche)
            .contentShape(.rect)
        }
        .buttonStyle(Drueckbar())
        .accessibilityLabel(akzent.name)
        .accessibilityAddTraits(gewaehlt ? .isSelected : [])
      }
    }
    .haptik(.selection, wenn: auswahl)
  }
}

/// Die untere rechte Hälfte, schräg geteilt.
private struct Schraeghaelfte: Shape {
  func path(in r: CGRect) -> Path {
    var pfad = Path()
    pfad.addLines([CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY)])
    pfad.closeSubpath()
    return pfad
  }
}

/// Schalter von iOS in der Akzentfarbe.
struct Schalterzeile: View {
  let titel: String
  @Binding var an: Bool
  @Environment(\.akzent) private var akzent

  var body: some View {
    Toggle(titel, isOn: $an).tint(akzent.flaeche).padding(.vertical, 6)
  }
}

private struct Anweisungsseite: View {
  @Environment(Zentrale.self) private var zentrale
  @Environment(\.akzent) private var akzent
  @FocusState private var tippt: Bool

  var body: some View {
    @Bindable var einstellungen = zentrale.einstellungen
    Abschnittsseite(titel: "Eigene Anweisungen") {
      Text("Gilt für alle Chats. Schreib zum Beispiel, wie \(AppInfo.name) dich nennen soll oder was es über dich wissen soll.")
        .foregroundStyle(Gestalt.Farbe.nebentext)
        .padding(.bottom, 14)
      TextField("Anweisungen", text: $einstellungen.anweisungen, prompt: Text("Leer"), axis: .vertical)
        .lineLimit(8...20)
        .focused($tippt)
        .tint(akzent.text)
        .padding(Gestalt.Mass.innen)
        .flaeche()
        .onChange(of: einstellungen.anweisungen) { _, neu in
          // Sonst bleibt für das Gespräch selbst kein Platz mehr.
          if neu.count > 2000 { einstellungen.anweisungen = String(neu.prefix(2000)) }
        }
    }
    .scrollDismissesKeyboard(.interactively)
  }
}
