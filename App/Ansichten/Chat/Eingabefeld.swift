// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Das Feld unten: Plus, Text, Denken, Mikrofon und Senden.
struct Eingabefeld: View {
  let gespraech: Gespraech

  @Environment(Zentrale.self) private var zentrale
  @Environment(\.akzent) private var akzent
  @FocusState private var tippt: Bool
  @State private var diktat = Diktat()
  @State private var fotos: [PhotosPickerItem] = []
  @State private var waehltFotos = false
  @State private var fotografiert = false
  @State private var waehltDateien = false
  @State private var gesendet = 0

  var body: some View {
    @Bindable var gespraech = gespraech
    VStack(alignment: .leading, spacing: 10) {
      if let hinweis = gespraech.hinweis {
        Hinweiszeile(text: hinweis) { gespraech.hinweis = nil }
      }
      if let lager = gespraech.lager, lager.stand != .bereit {
        Ladehinweis(paket: zentrale.betrieb.paket(zu: lager))
      } else if case .fehler(let fehler) = zentrale.betrieb.stand, !gespraech.antwortet {
        Startfehler(fehler: fehler)
      }
      if gespraech.versuch == nil,
        gespraech.anhaenge.contains(where: { $0.art == .bild }),
        zentrale.betrieb.lager[gespraech.chat.stufe]?.stand == .bereit,
        zentrale.betrieb.bildlager(gespraech.chat.stufe)?.stand != .bereit,
        let paket = zentrale.betrieb.paket(gespraech.chat.stufe)
      {
        Bildhinweis(paket: paket)
      }
      // Am Mac meldet iOS keinen freien RAM, dort gibt es nichts zu zeigen.
      if zentrale.betrieb.ramAnzeige, Geraet.ramFrei > 0 {
        TimelineView(.periodic(from: .now, by: 0.25)) { _ in
          Text("Freier RAM: \(Geraet.ramFrei.alsGroesse)")
            .font(Gestalt.Schrift.klein)
            .foregroundStyle(Gestalt.Farbe.nebentext)
            .monospacedDigit()
        }
      }
      feld
    }
    .onChange(of: gespraech.vorausAnlass, initial: true) { gespraech.vorauslesen() }
    // Sonst quetscht iOS bei offener Tastatur den Text zusammen.
    .fixedSize(horizontal: false, vertical: true)
    .padding(.horizontal, 12)
    .padding(.bottom, 8)
    .padding(.top, 6)
    .animation(Gestalt.Bewegung.ruhig, value: gespraech.hinweis)
    .animation(Gestalt.Bewegung.ruhig, value: gespraech.anhaenge)
    .animation(Gestalt.Bewegung.ruhig, value: gespraech.bearbeitet)
    .haptik(.impact(weight: .medium, intensity: 0.7), wenn: gesendet)
    .photosPicker(
      isPresented: $waehltFotos, selection: $fotos, maxSelectionCount: 5, matching: .images,
      preferredItemEncoding: .compatible
    )
    .onChange(of: fotos) { _, neue in
      for foto in neue {
        gespraech.anhaengen { archiv in
          // Als Datei holen, nicht als Daten im RAM.
          guard let kopie = try await foto.loadTransferable(type: Fotodatei.self) else { throw Dateileser.Fehler.bild }
          defer { try? FileManager.default.removeItem(at: kopie.ort) }
          return try Dateileser.bild(kopie.ort, archiv: archiv)
        }
      }
      if !neue.isEmpty { fotos = [] }
    }
    .fileImporter(
      isPresented: $waehltDateien, allowedContentTypes: Dateileser.arten, allowsMultipleSelection: true
    ) { ergebnis in
      for datei in (try? ergebnis.get()) ?? [] {
        gespraech.anhaengen { try await Dateileser.anhang(aus: datei, archiv: $0) }
      }
    }
    .fullScreenCover(isPresented: $fotografiert) {
      Kamera { daten in gespraech.anhaengen { try Dateileser.bild(daten, archiv: $0) } }
        .ignoresSafeArea()
    }
    .onChange(of: gespraech.bearbeitet) { _, neu in if neu != nil { tippt = true } }
    .onChange(of: gespraech.eingabe.isEmpty && gespraech.anhaenge.isEmpty) { _, leer in
      if !leer { zentrale.betrieb.tippt(gespraech.chat.stufe) }
    }
    .onDisappear { diktat.stoppen() }
  }

  private var feld: some View {
    @Bindable var gespraech = gespraech
    return VStack(alignment: .leading, spacing: 0) {
      if gespraech.bearbeitet != nil {
        HStack {
          Text("Nachricht bearbeiten").font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.nebentext)
          Spacer()
          Symbolknopf(symbol: "xmark", name: "Bearbeiten abbrechen") {
            gespraech.bearbeitenAbbrechen()
            tippt = false
          }
        }
        .padding(.leading, 18)
        .padding(.trailing, 4)
      }
      if !gespraech.anhaenge.isEmpty || gespraech.laedtAnhang > 0 {
        HStack(spacing: 8) {
          Anhangreihe(anhaenge: gespraech.anhaenge, entfernen: gespraech.anhangEntfernen)
          if gespraech.laedtAnhang > 0 {
            ProgressView().frame(width: 64, height: 64).accessibilityLabel("Wird vorbereitet")
          }
        }
        .padding(.top, 12)
        .padding(.horizontal, 16)
      }
      TextField(
        "Nachricht", text: $gespraech.eingabe,
        prompt: Text(diktat.hoertZu ? "Ich höre zu" : "Nachricht").foregroundStyle(Gestalt.Farbe.nebentext),
        axis: .vertical
      )
      .font(Gestalt.Schrift.text)
      .foregroundStyle(Gestalt.Farbe.text)
      .tint(akzent.text)
      .lineLimit(1...8)
      .focused($tippt)
      .padding(.horizontal, 18)
      .padding(.top, 15)
      .padding(.bottom, 6)
      .contentShape(.rect)
      .onTapGesture { tippt = true }
      #if targetEnvironment(macCatalyst)
        // Wie am Mac üblich: Enter sendet, mit Umschalt oder Wahltaste gibt es eine neue Zeile.
        .onChange(of: tippt) {
          Mac.enterSendet(tippt ? { if gespraech.kannSenden { senden() } } : nil)
        }
        .onAppear { tippt = true }
      #endif

      HStack(spacing: 0) {
        plus
        // Bei manchen Versuchsmodellen gibt es am Denken nichts zu schalten.
        if gespraech.versuch?.chatml?.stufen.isEmpty == false {
          Denkstufenwahl(stufe: gespraech.denkstufe) {
            gespraech.denkstufeWaehlen($0)
          }
        } else if gespraech.versuch?.chatml?.schaltbar != false {
          Denkschalter(an: gespraech.chat.denken) { gespraech.denkenUmschalten() }
        }
        Spacer(minLength: 4)
        Symbolknopf(
          symbol: diktat.hoertZu ? "waveform" : "mic", name: diktat.hoertZu ? "Diktat beenden" : "Diktieren",
          farbe: diktat.hoertZu ? akzent.text : Gestalt.Farbe.text, aktion: diktieren
        )
        .scaleEffect(diktat.hoertZu ? 1 + diktat.pegel * 0.35 : 1)
        .animation(.linear(duration: 0.1), value: diktat.pegel)
        .haptik(.impact(weight: .light), wenn: diktat.hoertZu)
        .padding(.trailing, 2)
        if gespraech.antwortet {
          Akzentknopf(symbol: "stop.fill", name: "Antwort anhalten") { gespraech.stoppen() }
        } else {
          Akzentknopf(symbol: "arrow.up", name: "Senden", aktiv: gespraech.kannSenden, aktion: senden)
        }
      }
      .dynamicTypeSize(...DynamicTypeSize.accessibility1)
      .padding(.leading, 6)
      .padding([.trailing, .bottom], 6)
    }
    .glas(in: Kante([.obenLinks, .untenRechts], schnitt: 14))
  }

  private var plus: some View {
    Menu {
      Button("Fotos", systemImage: "photo") { waehltFotos = true }
      if UIImagePickerController.isSourceTypeAvailable(.camera) {
        Button("Kamera", systemImage: "camera") { fotografiert = true }
      }
      Button("Dateien", systemImage: "doc") { waehltDateien = true }
    } label: {
      Image(systemName: "plus")
        .font(.system(.body).weight(.semibold))
        .foregroundStyle(Gestalt.Farbe.text)
        .frame(width: Gestalt.Mass.tippflaeche, height: Gestalt.Mass.tippflaeche)
        .contentShape(.rect)
    }
    .tint(Gestalt.Farbe.text)
    .accessibilityLabel("Anhängen")
  }

  private func senden() {
    diktat.stoppen()
    // Am Mac tippt man gleich weiter, am iPhone soll die Tastatur Platz machen.
    #if !targetEnvironment(macCatalyst)
      tippt = false
    #endif
    gesendet += 1
    gespraech.senden()
  }

  private func diktieren() {
    if diktat.hoertZu {
      diktat.stoppen()
      return
    }
    zentrale.vorleser.stoppen()
    let davor = gespraech.eingabe.trimmingCharacters(in: .whitespaces)
    Task {
      do {
        try await diktat.starten { gespraech.eingabe = davor.isEmpty ? $0 : "\(davor) \($0)" }
      } catch {
        gespraech.hinweis = error.localizedDescription
      }
    }
  }
}

/// Aus, niedrig, mittel oder hoch, für Modelle, die das können.
private struct Denkstufenwahl: View {
  let stufe: Denkstufe?
  let waehlen: (Denkstufe?) -> Void

  var body: some View {
    Menu {
      Picker("Denken", selection: Binding(get: { stufe }, set: { waehlen($0) })) {
        Text("Aus").tag(Denkstufe?.none)
        ForEach(Denkstufe.allCases, id: \.self) { Text($0.name).tag(Denkstufe?.some($0)) }
      }
    } label: {
      Denkzeichen(an: stufe != nil, text: stufe.map { "Denken: \($0.name)" } ?? "Denken")
    }
    .tint(Gestalt.Farbe.text)
    .haptik(.selection, wenn: stufe)
    .accessibilityLabel("Denken")
    .accessibilityValue(stufe?.name ?? "aus")
  }
}

/// So sehen Schalter und Wahl aus.
private struct Denkzeichen: View {
  let an: Bool
  var text = "Denken"
  @Environment(\.akzent) private var akzent

  var body: some View {
    HStack(spacing: 6) {
      Image(systemName: "lightbulb").symbolVariant(an ? .fill : .none)
        .symbolEffect(.bounce, value: an)
      Text(text)
    }
    .font(Gestalt.Schrift.abschnitt)
    .foregroundStyle(an ? Gestalt.Farbe.aufAkzent : Gestalt.Farbe.nebentext)
    .padding(.horizontal, 11)
    .frame(height: 34)
    .background(an ? akzent.zweit : .clear, in: Kante(schnitt: 8))
    .frame(minHeight: Gestalt.Mass.tippflaeche)
    .contentShape(.rect)
  }
}

/// Schaltet das Nachdenken an und aus.
private struct Denkschalter: View {
  let an: Bool
  let umschalten: () -> Void

  var body: some View {
    Button(action: umschalten) {
      Denkzeichen(an: an)
    }
    .buttonStyle(Drueckbar())
    .animation(Gestalt.Bewegung.schnell, value: an)
    .haptik(.selection, wenn: an)
    .accessibilityLabel("Denken")
    .accessibilityValue(an ? "an" : "aus")
    .accessibilityHint("Denkt vor der Antwort gründlich nach. Das dauert länger.")
    .accessibilityAddTraits(.isToggle)
  }
}

/// Meldung über dem Eingabefeld, zum Wegtippen.
private struct Hinweiszeile: View {
  let text: String
  let weg: () -> Void

  var body: some View {
    HStack(spacing: 8) {
      Text(text).font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.text)
        .frame(maxWidth: .infinity, alignment: .leading)
      Symbolknopf(symbol: "xmark", name: "Hinweis schließen", aktion: weg)
    }
    .padding(.leading, Gestalt.Mass.innen)
    .padding(.vertical, 2)
    .flaeche()
    .transition(.opacity)
  }
}

/// Die KI ließ sich nicht starten.
private struct Startfehler: View {
  let fehler: KIBetrieb.Fehler
  @Environment(Zentrale.self) private var zentrale

  var body: some View {
    HStack(spacing: 12) {
      Text(fehler.errorDescription ?? "").font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.text)
        .frame(maxWidth: .infinity, alignment: .leading)
      Button("Nochmal") { zentrale.betrieb.nochmal() }.buttonStyle(Hauptknopf())
    }
    .padding(Gestalt.Mass.innen)
    .flaeche()
  }
}

/// Zum Ansehen von Bildern fehlt noch ein Teil. Ohne ihn beschreibt Apples Modell das Bild.
private struct Bildhinweis: View {
  let paket: KIPaket

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text(
        "Damit \(AppInfo.name) Bilder selbst ansehen kann, fehlt noch etwas (\((paket.bytes - paket.geladen).alsGroesse))."
      )
      .font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.text)
      if let fehler = paket.fehler {
        Text(fehler).font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.warnung)
      }
      switch paket.stand {
      case .laedt:
        Text("Lädt, \(paket.anteil.formatted(.percent.precision(.fractionLength(0))))")
          .font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.nebentext).monospacedDigit()
      case .fehlt, .pausiert:
        Button(Netz.gemeinsam.stand == .mobil ? "Im WLAN laden" : "Weiter") {
          paket.laden(mobilErlaubt: false)
        }
        .buttonStyle(Hauptknopf())
      case .prueft, .importiert:
        Text("Wird geprüft").font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.nebentext)
      case .bereit: EmptyView()
      }
    }
    .padding(Gestalt.Mass.innen)
    .frame(maxWidth: .infinity, alignment: .leading)
    .flaeche(Kante([.obenLinks, .untenRechts], schnitt: 14))
  }
}

/// Lädt die KI beim ersten Mal, direkt im Chat. Man kann dabei schon schreiben.
private struct Ladehinweis: View {
  let paket: KIPaket
  @Environment(\.akzent) private var akzent
  @State private var fragtMobil = false
  @State private var waehltDateien = false

  var body: some View {
    let netz = Netz.gemeinsam.stand
    VStack(alignment: .leading, spacing: 12) {
      Text(ueberschrift).font(Gestalt.Schrift.betont).foregroundStyle(Gestalt.Farbe.text)
      if paket.stand == .laedt || paket.stand == .pausiert || paket.stand == .importiert {
        GeometryReader { raum in
          ZStack(alignment: .leading) {
            Gestalt.Farbe.linie
            akzent.flaeche.frame(width: raum.size.width * paket.anteil)
          }
        }
        .frame(height: 6)
        .animation(.linear(duration: 0.4), value: paket.anteil)
        .accessibilityElement()
        .accessibilityLabel("Fortschritt")
        .accessibilityValue(paket.anteil.formatted(.percent.precision(.fractionLength(0))))
      }
      Text(text(netz)).font(Gestalt.Schrift.klein).foregroundStyle(Gestalt.Farbe.nebentext)
        .monospacedDigit()
      if paket.stand == .fehlt || paket.stand == .pausiert || paket.stand == .laedt {
        HStack(spacing: 6) {
          if paket.stand == .laedt {
            Button("Pause") { paket.pausieren() }.buttonStyle(Hauptknopf())
          } else {
            Button(paket.stand == .fehlt ? "Laden" : "Weiter") {
              if netz == .mobil { fragtMobil = true } else { paket.laden(mobilErlaubt: false) }
            }
            .buttonStyle(Hauptknopf())
            .disabled(netz == .keins)
          }
          if paket.stand != .laedt {
            Button { waehltDateien = true } label: {
              Text("Aus Dateien").font(Gestalt.Schrift.betont).foregroundStyle(Gestalt.Farbe.text)
                .padding(.horizontal, 14).frame(minHeight: 46).contentShape(.rect)
            }
            .buttonStyle(Drueckbar())
          }
        }
      }
    }
    .padding(Gestalt.Mass.innen)
    .frame(maxWidth: .infinity, alignment: .leading)
    .flaeche(Kante([.obenLinks, .untenRechts], schnitt: 14))
    .confirmationDialog(
      "Du bist nicht im WLAN. Das Laden braucht viel Datenvolumen.", isPresented: $fragtMobil,
      titleVisibility: .visible
    ) {
      Button("Trotzdem laden") { paket.laden(mobilErlaubt: true) }
      Button("Auf WLAN warten") { paket.laden(mobilErlaubt: false) }
      Button("Abbrechen", role: .cancel) {}
    }
    .fileImporter(isPresented: $waehltDateien, allowedContentTypes: [.item], allowsMultipleSelection: true) {
      if let auswahl = try? $0.get() { paket.importieren(auswahl) }
    }
  }

  private var ueberschrift: String {
    switch paket.stand {
    case .fehlt:
      paket.haupt.modell.stufe == .klein
        ? "\(AppInfo.name) braucht einmal seine KI" : "\(paket.haupt.modell.stufe.name) muss einmal geladen werden"
    case .laedt: "Die KI wird geladen"
    case .pausiert: "Pausiert"
    case .prueft: "Fast fertig"
    case .importiert: "Dateien werden übernommen"
    case .bereit: ""
    }
  }

  private func text(_ netz: Netz.Stand) -> String {
    if let fehler = paket.fehler { return fehler }
    let prozent = paket.anteil.formatted(.percent.precision(.fractionLength(0)))
    switch paket.stand {
    case .fehlt:
      return netz == .keins
        ? "Dafür brauchst du kurz Internet."
        : "\(paket.bytes.alsGroesse), einmalig. Danach läuft alles auf deinem \(Geraetename.name), auch ohne "
          + "Internet. Am besten im WLAN."
    case .laedt:
      if netz == .keins { return "\(prozent), wartet auf Internet" }
      if netz == .mobil, !paket.mobilErlaubt { return "\(prozent), wartet auf WLAN" }
      return "\(prozent)\(restzeit). Du kannst die App dabei verlassen."
    case .pausiert: return "\(prozent) geladen. Es geht da weiter, wo es aufgehört hat."
    case .prueft: return "Prüft, ob alles richtig angekommen ist."
    case .importiert: return prozent
    case .bereit: return ""
    }
  }

  private var restzeit: String {
    guard paket.tempo > 100_000 else { return "" }
    let minuten = Double(paket.bytes - paket.geladen) / paket.tempo / 60
    if minuten < 1.5 { return ", noch etwa eine Minute" }
    return minuten < 90 ? ", noch etwa \(Int(minuten.rounded())) Minuten" : ", das dauert noch eine Weile"
  }
}

/// Die Kamera von iOS.
private struct Kamera: UIViewControllerRepresentable {
  let fertig: (Data) -> Void
  @Environment(\.dismiss) private var schliessen

  func makeCoordinator() -> Helfer { Helfer(self) }

  func makeUIViewController(context: Context) -> UIImagePickerController {
    let kamera = UIImagePickerController()
    kamera.sourceType = .camera
    kamera.delegate = context.coordinator
    return kamera
  }

  func updateUIViewController(_ kamera: UIImagePickerController, context: Context) {}

  final class Helfer: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
    let kamera: Kamera
    init(_ kamera: Kamera) { self.kamera = kamera }

    func imagePickerController(
      _ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
    ) {
      if let bild = info[.originalImage] as? UIImage, let daten = bild.jpegData(compressionQuality: 0.92) {
        kamera.fertig(daten)
      }
      kamera.schliessen()
    }

    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { kamera.schliessen() }
  }
}

/// Ein ausgewähltes Foto als Datei. iOS gibt die Datei nur kurz frei, deshalb eine Kopie.
private struct Fotodatei: Transferable {
  let ort: URL

  static var transferRepresentation: some TransferRepresentation {
    FileRepresentation(importedContentType: .image) { geschickt in
      let kopie = FileManager.default.temporaryDirectory.appendingPathComponent("foto-" + UUID().uuidString)
      try FileManager.default.copyItem(at: geschickt.file, to: kopie)
      return Fotodatei(ort: kopie)
    }
  }
}
