#if targetEnvironment(simulator)
  import Dispatch
  import Foundation

  /// MLX läuft nicht im Simulator. Damit sich dort trotzdem Oberfläche, Download und Hintergrund
  /// testen lassen, antwortet hier diese Attrappe. In der App fürs iPhone ist sie nicht enthalten.
  actor Attrappe: Antrieb {
    nonisolated let rechnet = DispatchGroup()
    private var geladen = false
    private var stopp = false

    func laden(_ modell: Modell, ordner: URL) async throws {
      try await Task.sleep(for: .seconds(1))
      geladen = true
    }

    func entladen() async { geladen = false }

    func antworten(
      auf frage: String, chat: UUID, verlauf: [Nachricht], anweisung: String,
      stueck: @escaping @Sendable (String) -> Void
    ) async throws -> Antwortergebnis {
      guard geladen else { throw Antriebsfehler.nichtGeladen }
      rechnet.enter()
      defer { rechnet.leave() }
      stopp = false
      let woerter = ("Das ist eine Attrappe für den Simulator. Im Chat stehen schon "
        + "\(verlauf.count) Nachrichten. " + String(repeating: "Und noch ein Satz zum Scrollen. ", count: 40))
        .split(separator: " ")
      var geschrieben = 0
      for wort in woerter where !stopp && !Task.isCancelled {
        stueck(wort + " ")
        geschrieben += 1
        try? await Task.sleep(for: .milliseconds(20))
      }
      if Task.isCancelled { return Antwortergebnis(ende: .gestoppt, messung: nil) }
      return Antwortergebnis(
        ende: stopp ? .gestoppt : .fertig,
        messung: Antwortmessung(
          bisErstesWort: 0.1, schreibdauer: Double(geschrieben) * 0.02, token: geschrieben,
          gelesen: 10, wiederverwendet: verlauf.count * 10, ramSpitze: Geraet.ram().jetzt))
    }

    func stoppen() async -> Bool {
      stopp = true
      return true
    }
  }
#endif
