// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

#if targetEnvironment(simulator)
  import SwiftUI
  import UIKit

  /// Bedient die App auf dem Build-Server von selbst und lässt von jeder Seite Bilder machen, hell
  /// und dunkel. Start mit `-selbsttest bilder` oder `-selbsttest download`, siehe
  /// .github/workflows/selbsttest.yml. In der App fürs iPhone ist das nicht enthalten.
  ///
  /// Statt der KI antwortet die Attrappe, denn MLX läuft nicht im Simulator. Den echten KI-Teil
  /// prüft der Ordner Pruefung, Tippen und Wischen prüft der Ordner Bedienung.
  @MainActor
  enum Selbsttest {
    private static var fehler = 0
    private static var zentrale: Zentrale!

    /// Für Bedienung/: Jeder Test fängt mit einer frischen App an.
    static func vorbereiten() {
      guard UserDefaults.standard.string(forKey: "bedienung") != nil else { return }
      UserDefaults.standard.removePersistentDomain(forName: Bundle.main.bundleIdentifier ?? "")
      try? FileManager.default.removeItem(at: URL.applicationSupportDirectory.appending(path: "Chats"))
    }

    static func startenFallsGewuenscht(_ zentrale: Zentrale) {
      let ablage = UserDefaults.standard
      if ablage.string(forKey: "bedienung") != nil {
        // Für Bedienung/: Die KI ist da, und es gibt schon ein paar Chats.
        zentrale.betrieb.lager[.klein]?.vortaeuschen(.bereit)
        zentrale.betrieb.versuchslager.first?.vortaeuschen(.bereit)
        // Ein MoE-Modell für den Kerne-Test.
        zentrale.betrieb.versuchslager.first { $0.modell.expertenAufSpeicher }?.vortaeuschen(.bereit)
        zentrale.betrieb.mtpPaare.forEach { $0.hilfe.vortaeuschen(.bereit) }
        if zentrale.chats.isEmpty { beispiele(zentrale) }
      }
      guard let teil = ablage.string(forKey: "selbsttest") else { return }
      setvbuf(stdout, nil, _IOLBF, 0)
      self.zentrale = zentrale
      Task {
        await warten(20) { UIApplication.shared.applicationState == .active }
        switch teil {
        case "download": await download()
        case "ruhe": await ruhe()
        case "suche": await suche()
        default: await bilder()
        }
        print(Protokoll.gemeinsam.text)
        print(Protokoll.gemeinsam.laufzeitText)
        print(fehler == 0 ? "SELBSTTEST BESTANDEN" : "SELBSTTEST MIT \(fehler) FEHLERN")
        exit(fehler == 0 ? 0 : 1)
      }
    }

    // MARK: Seiten und Chat

    private static func bilder() async {
      let klein = zentrale.betrieb.lager[.klein]!
      await foto("01-erster-start")
      klein.vortaeuschen(.laedt, geladen: klein.modell.bytes * 37 / 100)
      await foto("02-ki-laedt")
      klein.vortaeuschen(.bereit)
      zentrale.betrieb.vorladen()
      pruefen("KI startet im Hintergrund", await warten(10) { zentrale.betrieb.stand == .bereit })
      await foto("03-leerer-chat")

      zentrale.gespraech.denkenUmschalten()
      senden("Wie wird das Wetter morgen in Köln, und lohnt sich eine Radtour?")
      await warten(5) { (zentrale.gespraech.laufend?.gedanken.count ?? 0) > 120 }
      await foto("04-denkt", nurDunkel: true)
      await warten(15) { zentrale.gespraech.laufend?.phase == .schreibt }
      await foto("05-schreibt", nurDunkel: true)
      var antwort = await fertig()
      pruefen("Gedanken und Dauer bleiben an der Antwort", !antwort.gedanken.isEmpty && (antwort.denkdauer ?? 0) > 1)
      pruefen("Wetter kommt von Open-Meteo", antwort.quellen.first?.seite == "open-meteo.com")
      pruefen("Chat hat einen Namen", await warten(5) { zentrale.gespraech.chat.titel == "Wetter und Radtour in Köln" })
      await foto("06-antwort")
      zentrale.gespraech.denkenUmschalten()

      antwort = await fragen("Erklär mir den Satz des Pythagoras")
      await foto("07-formeln")
      antwort = await fragen("Wie hoch ist der Kölner Dom?")
      pruefen("Wikipedia antwortet mit Quelle und Lizenz", antwort.quellen.first?.lizenz == "CC BY-SA 4.0")
      senden("Wie steht es in der Bundesliga?")
      await warten(5) { (zentrale.gespraech.laufend?.phase.regung ?? .ruhe) == .sucht }
      await foto("08a-sucht", nurDunkel: true, wartezeit: 0.4)
      antwort = await fertig()
      pruefen("Websuche liefert Quellen: \(antwort.quellen.map(\.seite))", !antwort.quellen.isEmpty)
      await foto("08-quellen")

      await termin()
      await verlauf()
      await anhaenge()

      beispiele(zentrale)
      zentrale.leisteOffen = true
      await foto("10-seitenleiste")
      zentrale.leisteOffen = false
      pruefen("Suche findet Text in alten Chats", Chatsuche.suchen("hypotenuse", in: zentrale.chats).count == 1)

      zentrale.neuerChat(privat: true)
      await foto("11-privater-chat")
      let anzahl = zentrale.chats.count
      await fragen("Verlauf")
      zentrale.neuerChat()
      zentrale.ausgeschrieben()
      pruefen(
        "privater Chat wird nirgends gespeichert",
        zentrale.chats.count == anzahl && zentrale.archiv.laden().count == anzahl)
      pruefen("Chats liegen auf dem Speicher", anzahl > 3)

      for seite in Seite.allCases {
        zentrale.seite = seite
        await foto("12-\(seite.rawValue)")
        zentrale.seite = nil
        try? await Task.sleep(for: .seconds(0.8))
      }
      await blatt("13-testseite") { Testseite() }
      await blatt("14-lizenzen", nurDunkel: true) { Lizenzseite() }

      zentrale.pruefstand.kontextTesten(.klein, .llama, .voll, [4096, 8192])
      pruefen("Kontext-Test läuft durch", await warten(90) { zentrale.pruefstand.laeuft == nil })
      await blatt("15-kontext-test") { Kontexttestseite(stufe: .klein) }
      zentrale.pruefstand.fragenStellen(.klein, .llama, [Testfrage.alle[1], Testfrage.alle[12]])
      pruefen("Fragen laufen durch", await warten(90) { zentrale.pruefstand.laeuft == nil })
      await blatt("16-fragen") { Fragenseite(stufe: .klein) }
      // Der Tempo-Vergleich mit der Attrappe: nur ob er durchläuft und wie die Seite aussieht.
      zentrale.betrieb.dateien(.klein, .llama)?.vortaeuschen(.bereit)
      zentrale.betrieb.vergleichslager.vortaeuschen(.bereit)
      await blatt("17-tempo-vorher") { Temposeite() }
      zentrale.pruefstand.tempoTesten(.zug, frage: Tempotest.zugfrage)
      pruefen("Tempo-Vergleich läuft durch", await warten(300) { zentrale.pruefstand.laeuft == nil })
      pruefen("Tempo-Vergleich hat zwölf Läufe", zentrale.pruefstand.tempo(.zug).count == 12)
      // Noch einmal mit Werkzeugen und Denken. Die Frage löst bei der Attrappe beides aus.
      let zugeschaltet = Tempotest.Einstellung(werkzeuge: true, denken: true)
      zentrale.pruefstand.tempoTesten(.zug, zugeschaltet, frage: "Lohnt sich morgen eine Radtour?")
      // Zwei Läufe reichen als Nachweis, alle zwölf dauern für das Zeitlimit zu lange.
      await warten(90) { zentrale.pruefstand.tempo(.zug, zugeschaltet).count >= 2 }
      let mit = zentrale.pruefstand.tempo(.zug, zugeschaltet)
      pruefen("Tempo-Vergleich benutzt das Werkzeug", mit.count >= 2 && mit.allSatisfy { $0[.aufrufe] == 1 })
      zentrale.pruefstand.abbrechen()
      pruefen("Tempo-Vergleich lässt sich abbrechen", await warten(30) { zentrale.pruefstand.laeuft == nil })
      await blatt("18-tempo") { Temposeite() }
      // Die Tabelle und die Antworten liegen weiter unten.
      await blatt("18b-tempo-tabelle", gerollt: 900) { Temposeite() }
      await blatt("18c-tempo-antworten", gerollt: 1700) { Temposeite() }

      await darstellung()
      await formelliste()
    }

    private static func termin() async {
      let kalender = zentrale.plugins.plugin("kalender")!
      await zentrale.plugins.schalten(kalender, true)
      guard zentrale.plugins.istAn(kalender) else {
        pruefen("Kalender lässt sich einschalten", false)
        return
      }
      senden("Trag mir den Zahnarzt ein")
      pruefen("fragt vor dem Eintragen", await warten(10) { zentrale.gespraech.laufend?.vorschlag != nil })
      await foto("09-termin")
      zentrale.gespraech.laufend?.vorschlag?.antworten(true)
      let antwort = await fertig()
      pruefen("Termin eingetragen", antwort.schritte.first?.text == "Termin eingetragen")
    }

    private static func verlauf() async {
      let vorher = zentrale.gespraech.chat.nachrichten.count
      senden("Verlauf mit Stopp")
      await warten(10) { (zentrale.gespraech.laufend?.puffer.text.count ?? 0) > 150 }
      zentrale.gespraech.stoppen()
      var antwort = await fertig()
      pruefen("Verlauf kommt bei der KI an", antwort.text.contains("schon \(vorher) Nachrichten"))
      pruefen("Stopp wirkt, Text bleibt stehen", antwort.stand == .gestoppt && antwort.text.count > 100)

      senden("Verlauf mit Verlassen der App")
      await warten(10) { (zentrale.gespraech.laufend?.puffer.text.count ?? 0) > 60 }
      zentrale.betrieb.wirdVerlassen()
      antwort = await fertig()
      pruefen(
        "im Hintergrund: Antwort angehalten, RAM freigegeben",
        await warten(10) { zentrale.betrieb.stand == .aus } && antwort.stand == .gestoppt)
      zentrale.betrieb.appIstDa()
      pruefen("zurück: KI startet wieder", await warten(10) { zentrale.betrieb.stand == .bereit })

      let frage = zentrale.gespraech.chat.nachrichten.last { $0.rolle == .ich }!
      let anzahl = zentrale.gespraech.chat.nachrichten.count
      zentrale.gespraech.bearbeiten(frage)
      zentrale.gespraech.eingabe = "Verlauf, geändert"
      zentrale.gespraech.senden()
      antwort = await fertig()
      pruefen("Bearbeiten ersetzt ab der Stelle", zentrale.gespraech.chat.nachrichten.count == anzahl)
      zentrale.gespraech.neuErzeugen(antwort.id)
      await fertig()
      pruefen(
        "neu antworten ersetzt nur die Antwort",
        zentrale.gespraech.chat.nachrichten.count == anzahl
          && zentrale.gespraech.chat.nachrichten.suffix(2).first?.text == "Verlauf, geändert")

      zentrale.gespraech.eingabe = String(repeating: "Das ist ein ziemlich langer Text. ", count: 4000)
      zentrale.gespraech.senden()
      pruefen("zu lange Nachricht wird abgefangen", zentrale.gespraech.hinweis != nil && !zentrale.gespraech.antwortet)
      zentrale.gespraech.eingabe = ""
      zentrale.gespraech.hinweis = nil
    }

    /// Ein Foto und ein PDF, beide hier selbst gemalt.
    private static func anhaenge() async {
      zentrale.neuerChat()
      let gespraech = zentrale.gespraech!
      let blatt = CGRect(x: 0, y: 0, width: 595, height: 842)
      let foto = UIGraphicsImageRenderer(size: CGSize(width: 2400, height: 1800)).jpegData(withCompressionQuality: 0.8) {
        bild in
        for (nummer, akzent) in Gestalt.Akzent.allCases.enumerated() {
          UIColor(akzent.flaeche).setFill()
          bild.fill(CGRect(x: nummer * 480, y: 0, width: 480, height: 1800))
        }
      }
      let pdf = URL.temporaryDirectory.appending(path: "Mietvertrag.pdf")
      try? UIGraphicsPDFRenderer(bounds: blatt).writePDF(to: pdf) { seiten in
        for nummer in 1...12 {
          seiten.beginPage()
          let text = nummer == 9 ? "Die Kaution beträgt 1.250 Euro." : "Hier steht Absatz \(nummer) über das Treppenhaus. "
          (String(repeating: text + "\n", count: nummer == 9 ? 1 : 30) as NSString).draw(
            in: blatt.insetBy(dx: 40, dy: 40), withAttributes: [.font: UIFont.systemFont(ofSize: 14)])
        }
      }
      gespraech.anhaengen { try Dateileser.bild(foto, archiv: $0) }
      await warten(10) { gespraech.anhaenge.count == 1 }
      gespraech.anhaengen { try await Dateileser.anhang(aus: pdf, archiv: $0) }
      pruefen("Foto und PDF lassen sich anhängen", await warten(10) { gespraech.anhaenge.count == 2 })
      guard gespraech.anhaenge.count == 2 else {
        print(gespraech.hinweis ?? "kein Hinweis")
        return
      }
      gespraech.eingabe = "Wie hoch ist die Kaution?"
      await self.foto("09b-anhaenge", nurDunkel: true)
      let dateien = zentrale.plugins.plugin("dateien")!
      let lage = Pluginlage(
        frage: "Wie hoch ist die Kaution?", zeichen: 1500,
        dateien: [(gespraech.anhaenge[1], zentrale.archiv.volltext(gespraech.anhaenge[1]))], melden: { _ in },
        bestaetigen: { _ in false })
      let stelle = await dateien.ausfuehren(Werkzeugaufruf("datei_lesen", ["name": "Mietvertrag.pdf", "suche": "Kaution"]), lage)
      pruefen("findet die Stelle auf Seite 9 im PDF", stelle.text.contains("1.250 Euro"))
      gespraech.senden()
      await fertig()
      await self.foto("09c-anhaenge-im-chat")
    }

    // MARK: Darstellung

    private static func darstellung() async {
      let text = (Bundle.main.url(forResource: "Darstellung", withExtension: "md")).flatMap {
        try? String(contentsOf: $0, encoding: .utf8)
      }
      let bloecke = Textaufbau.bloecke(text ?? "")
      pruefen("Darstellungsseite hat Inhalt", bloecke.count > 20)
      await lang("20-darstellung", hoechstens: 9) {
        Antworttext(bloecke: bloecke).padding(.horizontal, Gestalt.Mass.rand)
      }
      await blatt("19-darstellungsseite", nurDunkel: true) { Darstellungsseite() }
    }

    /// Die ganze Befehlsliste als Bilder, vier Spalten nebeneinander.
    private static func formelliste() async {
      let alle = Formelliste.alle
      let nicht = alle.filter { Formel.zeichenbar($0.formel) == nil }.map(\.name)
      print("FORMELN \(alle.count - nicht.count) von \(alle.count) zeichenbar, nicht: \(nicht.joined(separator: " "))")
      await blatt("21-formelliste") { Formelliste() }
    }

    /// Rollt eine lange Ansicht Bildschirm für Bildschirm durch.
    private static func lang(_ name: String, hoechstens: Int, @ViewBuilder _ inhalt: () -> some View) async {
      let rolle = Rolle()
      let ansicht = UIHostingController(
        rootView: Rollansicht(rolle: rolle, inhalt: AnyView(inhalt())).modifier(Umgebung(zentrale: zentrale)))
      ansicht.modalPresentationStyle = .fullScreen
      zeigen(ansicht)
      try? await Task.sleep(for: .seconds(1.5))
      var stelle: CGFloat = 0
      for nummer in 1...hoechstens {
        rolle.stelle = stelle
        await foto("\(name)-\(nummer)", wartezeit: 0.7)
        stelle += 780
        if stelle > rolle.hoehe { break }
      }
      await schliessen()
    }

    @Observable final class Rolle {
      var stelle: CGFloat = 0
      var hoehe: CGFloat = 0
    }

    private struct Rollansicht: View {
      let rolle: Rolle
      let inhalt: AnyView
      @State private var ort = ScrollPosition()

      var body: some View {
        ScrollView { inhalt.padding(.vertical, 8) }
          .scrollPosition($ort)
          .background(Gestalt.Farbe.hintergrund)
          .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.height } action: { rolle.hoehe = $1 }
          .onChange(of: rolle.stelle) { ort.scrollTo(y: rolle.stelle) }
      }
    }

    private struct Umgebung: ViewModifier {
      let zentrale: Zentrale
      func body(content: Content) -> some View {
        content.environment(zentrale).environment(\.akzent, zentrale.einstellungen.akzent)
          .tint(zentrale.einstellungen.akzent.text)
      }
    }

    // MARK: Ruhe

    /// Wenn nichts passiert, darf die App weder rechnen noch etwas bewegen, das kostet Akku.
    private static func ruhe() async {
      zentrale.betrieb.lager[.klein]?.vortaeuschen(.bereit)
      zentrale.betrieb.vorladen()
      await warten(10) { zentrale.betrieb.stand == .bereit }
      for (name, groesse) in [("normal", UIContentSizeCategory.large), ("groß", .accessibilityLarge)] {
        for fenster in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).flatMap(\.windows) {
          fenster.traitOverrides.preferredContentSizeCategory = groesse
        }
        zentrale.neuerChat()
        await messen("leerer Chat, \(name)")
        await fragen("Hallo")
        await messen("kurze Antwort, \(name)")
        await fragen("Erklär mir den Satz des Pythagoras")
        await messen("Formeln, \(name)")
        zentrale.neuerChat()
        await fragen("Verlauf")
        await messen("langer Text, \(name)")
        zentrale.leisteOffen = true
        await messen("Seitenleiste, \(name)")
        zentrale.leisteOffen = false
      }
    }

    private static func messen(_ was: String) async {
      try? await Task.sleep(for: .seconds(2))
      let vorher = rechenzeit()
      try? await Task.sleep(for: .seconds(2))
      let anteil = (rechenzeit() - vorher) / 2
      let bewegt = bewegungen()
      pruefen("ruhig: \(was), Prozessor \(Int(anteil * 100)) %", anteil < 0.08 && bewegt.isEmpty)
      if !bewegt.isEmpty { print("  bewegt sich: \(bewegt.joined(separator: ", "))") }
      if anteil >= 0.08 || !bewegt.isEmpty {
        print("PROBE \(was.replacingOccurrences(of: " ", with: "-"))")
        try? await Task.sleep(for: .seconds(3))
      }
    }

    private static func rechenzeit() -> Double {
      var werte = rusage()
      getrusage(RUSAGE_SELF, &werte)
      return Double(werte.ru_utime.tv_sec + werte.ru_stime.tv_sec)
        + Double(werte.ru_utime.tv_usec + werte.ru_stime.tv_usec) / 1_000_000
    }

    /// Alle Ebenen, an denen gerade eine Bewegung hängt.
    private static func bewegungen() -> [String] {
      func suchen(_ ebene: CALayer) -> [String] {
        let besitzer = ebene.delegate.map { String(describing: type(of: $0)) } ?? String(describing: type(of: ebene))
        var namen: [String] = []
        for name in ebene.animationKeys() ?? [] { namen.append("\(name) an \(besitzer) \(ebene.frame.integral)") }
        for unter in ebene.sublayers ?? [] { namen += suchen(unter) }
        return namen
      }
      return UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        .flatMap { suchen($0.layer) }
    }

    // MARK: Download

    /// Lädt die echten Dateien, mit Pause, Prüfsummen und Import.
    private static func download() async {
      let lager = zentrale.betrieb.lager[.klein]!
      let falsch = URL.temporaryDirectory.appending(path: "falsch.bin")
      try? Data("keine KI".utf8).write(to: falsch)
      lager.importieren([falsch])
      await warten(5) { lager.stand != .importiert }
      pruefen("falsche Datei wird abgelehnt", lager.stand == .fehlt && lager.fehler != nil)

      lager.laden(mobilErlaubt: false)
      pruefen("Download läuft an", await warten(60) { lager.geladen > 200_000_000 })
      lager.pausieren()
      try? await Task.sleep(for: .seconds(2))
      let stand = lager.geladen
      try? await Task.sleep(for: .seconds(2))
      pruefen("Pause hält an bei \(stand.alsGroesse)", stand > 0 && lager.geladen == stand)
      lager.laden(mobilErlaubt: false)
      try? await Task.sleep(for: .seconds(1))
      pruefen("Weiter macht dort weiter", lager.geladen >= stand)
      pruefen("alles da, Prüfsummen stimmen", await warten(400) { lager.stand == .bereit })
      guard lager.stand == .bereit else { return }
      pruefen("KI startet danach von selbst", await warten(10) { zentrale.betrieb.stand == .bereit })

      // Dieselben Dateien noch einmal, diesmal über den Import und mit falschem Namen.
      let kopie = URL.temporaryDirectory.appending(path: "import")
      try? FileManager.default.copyItem(at: lager.ordner, to: kopie)
      try? FileManager.default.moveItem(
        at: kopie.appending(path: "config.json"), to: kopie.appending(path: "config-2.json"))
      zentrale.kiLoeschen(.klein)
      pruefen("gelöscht", await warten(5) { lager.stand == .fehlt })
      lager.importieren([kopie])
      pruefen("Import aus einem Ordner", await warten(120) { lager.stand == .bereit })
    }

    // MARK: Hilfen

    private static func senden(_ frage: String) {
      zentrale.gespraech.eingabe = frage
      zentrale.gespraech.senden()
      pruefen("sendet: \(frage)", zentrale.gespraech.antwortet)
    }

    @discardableResult
    private static func fertig() async -> Nachricht {
      let gespraech = zentrale.gespraech!
      if !(await warten(60, bis: { !gespraech.antwortet })) { pruefen("Antwort wird fertig", false) }
      try? await Task.sleep(for: .milliseconds(300))
      return gespraech.chat.nachrichten.last!
    }

    @discardableResult
    private static func fragen(_ frage: String) async -> Nachricht {
      senden(frage)
      let antwort = await fertig()
      pruefen("Antwort kommt an", antwort.stand == .fertig)
      return antwort
    }

    /// Ein paar ältere Chats und Ordner, damit die Seitenleiste nicht leer ist.
    static func beispiele(_ zentrale: Zentrale) {
      let schule = zentrale.ordnerAnlegen("Schule")
      zentrale.ordnerAnlegen("Kamera-App")
      for (titel, tage, angeheftet, ordner) in [
        ("Trainingsplan Halbmarathon", 3.0, true, false), ("Referat über Vulkane", 2, false, true),
        ("Vokabeln für Freitag", 4, false, true), ("Brief an die Hausverwaltung", 0, false, false),
        ("Pfannkuchen ohne Ei", 1, false, false), ("Sternbilder im Dezember", 1, false, false),
        ("Geschenk für Mama", 5, false, false), ("Fahrrad quietscht beim Bremsen", 12, false, false),
      ] {
        var chat = Unterhaltung()
        chat.titel = titel
        chat.titelVonHand = true
        chat.geaendert = Date(timeIntervalSinceNow: -tage * 86400 - 60)
        chat.angeheftet = angeheftet
        chat.ordner = ordner ? schule?.id : nil
        chat.nachrichten = [
          Nachricht(rolle: .ich, text: "Hilf mir mal: \(titel)"),
          Nachricht(rolle: .ki, text: "Klar. Womit **fangen** wir an?\n\n- Mit einer Idee\n- Mit einem Plan"),
        ]
        zentrale.sichern(chat)
      }
    }

    // MARK: Suche

    /// Sucht wirklich im Web und gibt alles aus, was die KI zu lesen bekäme. Nur auf Wunsch, weil
    /// es von fremden Seiten abhängt.
    private static func suche() async {
      pruefen("Suche beginnt", true)
      let heute = Date()
      let duck = DuckDuckGo()
      for suche in [
        "Benzinpreis Super Deutschland", "Bitcoin Kurs Euro", "Bundesliga Tabelle", "neuestes iPhone",
        "Leitzins EZB", "Kinostarts Deutschland diese Woche", "Nachrichten Deutschland",
      ] {
        do {
          let treffer = Webtext.auswahl(try await duck.suchen(suche), anzahl: 6)
          print("TREFFER \(suche)")
          for eintrag in treffer {
            let datum = Webtext.datumstext(Webtext.datumAusKurztext(eintrag.auszug, heute: heute))
            print("  \(eintrag.seite) | \(datum) | \(eintrag.titel.prefix(80)) | \(eintrag.auszug.prefix(200))")
          }
        } catch {
          print("TREFFER \(suche): \(error)")
        }
        try? await Task.sleep(for: .seconds(2))
      }

      let orte = zentrale.plugins.plugin("orte")!
      await zentrale.plugins.schalten(orte, true)
      for (frage, aufruf) in [
        ("Wie steht der Bitcoin gerade?", Werkzeugaufruf("websuche", ["suche": "Bitcoin Kurs Euro"])),
        ("Was kostet gerade ein Liter Super in Deutschland?", Werkzeugaufruf("websuche", ["suche": "Super Benzinpreis"])),
        ("Wie lange hat der IKEA in Köln-Godorf heute offen?", Werkzeugaufruf("orte", ["suche": "IKEA Godorf", "bei": "Köln"])),
      ] {
        let lage = Pluginlage(
          frage: frage, zeichen: 14_000, dateien: [], melden: { print("  meldet: \($0)") }, bestaetigen: { _ in false })
        let beginn = ContinuousClock.now
        let ergebnis = await zentrale.plugins.ausfuehren(aufruf, lage)
        print("ERGEBNIS \(frage) nach \(beginn.duration(to: .now)), \(ergebnis.text.count) Zeichen")
        print(ergebnis.text)
        pruefen("Ergebnis für: \(frage)", ergebnis.geklappt)
      }
    }

    private static func pruefen(_ was: String, _ stimmt: Bool) {
      if !stimmt { fehler += 1 }
      print(stimmt ? "ok      \(was)" : "FEHLER  \(was)")
    }

    @discardableResult
    private static func warten(_ sekunden: Double, bis: () -> Bool) async -> Bool {
      let ende = Date(timeIntervalSinceNow: sekunden)
      while !bis() {
        if Date() > ende { return false }
        try? await Task.sleep(for: .milliseconds(50))
      }
      return true
    }

    /// Legt eine Seite über den Chat, fotografiert sie und schließt sie wieder.
    private static func blatt(
      _ name: String, nurDunkel: Bool = false, gerollt: CGFloat = 0, @ViewBuilder _ inhalt: () -> some View
    ) async {
      let ansicht = UIHostingController(rootView: Blatt { inhalt() }.modifier(Umgebung(zentrale: zentrale)))
      zeigen(ansicht)
      if gerollt > 0 {
        try? await Task.sleep(for: .seconds(1))
        if let flaeche = rollflaeche(ansicht.view) {
          let ende = max(0, flaeche.contentSize.height - flaeche.bounds.height)
          flaeche.setContentOffset(CGPoint(x: 0, y: min(gerollt, ende)), animated: false)
        }
      }
      await foto(name, nurDunkel: nurDunkel, wartezeit: 1.2)
      await schliessen()
    }

    private static func rollflaeche(_ ansicht: UIView) -> UIScrollView? {
      if let flaeche = ansicht as? UIScrollView { return flaeche }
      return ansicht.subviews.lazy.compactMap(rollflaeche).first
    }

    private static var wurzel: UIViewController? {
      UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first?.rootViewController
    }

    private static func zeigen(_ ansicht: UIViewController) { wurzel?.present(ansicht, animated: false) }

    private static func schliessen() async {
      await withCheckedContinuation { weiter in
        guard let wurzel, wurzel.presentedViewController != nil else { return weiter.resume() }
        wurzel.dismiss(animated: false) { weiter.resume() }
      }
    }

    /// Der Build-Server macht bei jeder Zeile ein Bildschirmfoto und legt danach eine Datei ab.
    private static func foto(_ name: String, nurDunkel: Bool = false, wartezeit: Double = 0.9) async {
      // Neue Ansichten erst da sein lassen, dann umschalten.
      try? await Task.sleep(for: .milliseconds(250))
      for (kuerzel, stil) in [("d", UIUserInterfaceStyle.dark), ("h", .light)] where stil == .dark || !nurDunkel {
        for szene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
          szene.windows.forEach { $0.overrideUserInterfaceStyle = stil }
        }
        try? await Task.sleep(for: .seconds(wartezeit))
        let beleg = URL.temporaryDirectory.appending(path: "foto-fertig")
        try? FileManager.default.removeItem(at: beleg)
        print("BILD \(name)-\(kuerzel) \(beleg.path)")
        await warten(8) { FileManager.default.fileExists(atPath: beleg.path) }
      }
    }
  }
#endif
