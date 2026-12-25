#if targetEnvironment(simulator)
  import Foundation

  /// Bedient die App auf dem Build-Server von selbst: laden, importieren, chatten, stoppen,
  /// Hintergrund, neuer Chat. Start mit `-selbsttest ja`, siehe .github/workflows/selbsttest.yml.
  /// In der App fürs iPhone ist das nicht enthalten.
  ///
  /// Statt der KI antwortet die Attrappe, denn MLX läuft nicht im Simulator. Den echten KI-Teil
  /// prüft der Ordner Pruefung.
  @MainActor
  enum Selbsttest {
    private static var fehler = 0

    static func startenFallsGewuenscht(_ chat: Chat) {
      guard UserDefaults.standard.string(forKey: "selbsttest") != nil else { return }
      setvbuf(stdout, nil, _IOLBF, 0)
      Task {
        await laden(chat)
        if chat.lager.stand == .bereit { await chatten(chat) }
        print(Protokoll.gemeinsam.text)
        print(Protokoll.gemeinsam.laufzeitText)
        print(fehler == 0 ? "SELBSTTEST BESTANDEN" : "SELBSTTEST MIT \(fehler) FEHLERN")
        exit(fehler == 0 ? 0 : 1)
      }
    }

    private static func laden(_ chat: Chat) async {
      let lager = chat.lager
      await bild("1-start")

      let falsch = URL.temporaryDirectory.appending(path: "falsch.bin")
      try? Data("keine KI".utf8).write(to: falsch)
      lager.importieren([falsch])
      await warten(5) { lager.stand != .importiert }
      pruefen("falsche Datei wird abgelehnt", lager.stand == .fehlt && lager.fehler != nil)

      lager.laden(mobilErlaubt: false)
      pruefen("Download läuft an", await warten(60) { lager.geladen > 200_000_000 })
      await bild("2-download")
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

      // Dieselben Dateien noch einmal, diesmal über den Import und mit falschem Namen.
      let kopie = URL.temporaryDirectory.appending(path: "import")
      try? FileManager.default.copyItem(at: lager.ordner, to: kopie)
      try? FileManager.default.moveItem(
        at: kopie.appending(path: "config.json"), to: kopie.appending(path: "config-2.json"))
      lager.loeschen()
      try? await Task.sleep(for: .seconds(1))
      pruefen("gelöscht", lager.stand == .fehlt)
      lager.importieren([kopie])
      pruefen("Import aus einem Ordner", await warten(120) { lager.stand == .bereit })
    }

    private static func chatten(_ chat: Chat) async {
      pruefen("KI startet", await warten(20) { chat.kiStand == .bereit })
      guard chat.kiStand == .bereit else { return }
      await bild("3-leerer-chat")

      await fragen(chat, "Hey, das ist eine etwas längere Frage, damit man den Umbruch in der Blase sieht.")
      let antwort = await fragen(chat, "Und noch eine.")
      pruefen("Verlauf kommt bei der KI an", antwort.contains("schon 2 Nachrichten"))

      senden(chat, "Jetzt mit Stopp.")
      await warten(10) { (chat.nachrichten.last?.text.count ?? 0) > 150 }
      await bild("4-antwort-laeuft")
      chat.stoppen()
      pruefen(
        "Stopp wirkt, Text bleibt stehen",
        await warten(5) { !chat.beschaeftigt } && chat.nachrichten.last?.stand == .gestoppt
          && (chat.nachrichten.last?.text.count ?? 0) > 100)

      senden(chat, "Jetzt mit Verlassen der App.")
      await warten(10) { (chat.nachrichten.last?.text.count ?? 0) > 20 }
      chat.wirdVerlassen()
      pruefen(
        "im Hintergrund: Antwort gestoppt, RAM freigegeben",
        await warten(10) { chat.kiStand == .aus } && chat.nachrichten.last?.stand == .gestoppt)
      chat.szene(.active)
      pruefen("zurück: KI startet wieder", await warten(20) { chat.kiStand == .bereit })
      pruefen("Verlauf noch da", chat.nachrichten.count == 8)
      await bild("5-verlauf")

      senden(chat, "Und mittendrin ein neuer Chat.")
      await warten(10) { (chat.nachrichten.last?.text.count ?? 0) > 20 }
      chat.neuerChat()
      await warten(10) { !chat.beschaeftigt }
      pruefen("neuer Chat ist leer", chat.nachrichten.isEmpty)

      chat.eingabe = String(repeating: "Das ist ein ziemlich langer Text. ", count: 1500)
      chat.senden()
      pruefen("zu lange Nachricht wird abgefangen", chat.hinweis != nil && !chat.beschaeftigt)
      chat.eingabe = ""

      chat.testlauf()
      await warten(60) { !chat.beschaeftigt }
      pruefen("Testlauf liefert Messwerte", chat.messungen.last?.werte.tokenProSekunde != nil)
    }

    private static func senden(_ chat: Chat, _ frage: String) {
      chat.eingabe = frage
      chat.senden()
    }

    @discardableResult
    private static func fragen(_ chat: Chat, _ frage: String) async -> String {
      senden(chat, frage)
      let fertig = await warten(60) { !chat.beschaeftigt }
      let antwort = chat.nachrichten.last
      print("> \(frage.prefix(80))\n\(antwort?.text ?? "nichts")")
      pruefen("Antwort kommt an", fertig && antwort?.rolle == .ki && antwort?.stand == .fertig)
      return antwort?.text ?? ""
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
        try? await Task.sleep(for: .milliseconds(100))
      }
      return true
    }

    /// Der Build-Server macht bei dieser Zeile ein Bildschirmfoto.
    private static func bild(_ name: String) async {
      print("BILD \(name)")
      try? await Task.sleep(for: .seconds(2))
    }
  }
#endif
