import Foundation
import Observation
import SwiftUI
import UIKit

/// Der laufende Chat und der Zustand der KI dahinter.
@MainActor
@Observable
final class Chat {
  enum KIStand: Equatable {
    case aus
    case laedt
    case bereit
    case fehler(String)
  }

  struct Messung: Identifiable {
    let id = UUID()
    let zeit = Date()
    let art: String
    let werte: Antwortmessung
  }

  let lager = Modelllager()
  private(set) var nachrichten: [Nachricht] = []
  private(set) var kiStand = KIStand.aus
  /// Läuft gerade eine Antwort oder ein Testlauf?
  private(set) var beschaeftigt = false
  private(set) var messungen: [Messung] = []
  private(set) var ladezeit: Double?
  var eingabe = ""
  var hinweis: String?

  @ObservationIgnored private lazy var ki = KI.antrieb(fuer: lager.modell)
  @ObservationIgnored private let protokoll = Protokoll.gemeinsam
  @ObservationIgnored private var chatID = UUID()
  @ObservationIgnored private var aufgabe: Task<Void, Never>?
  @ObservationIgnored private var ladeaufgabe: Task<Void, Never>?
  @ObservationIgnored private var imVordergrund = false
  /// Nach dem Verlassen der App wird gerade der RAM freigegeben.
  @ObservationIgnored private var raeumtAuf = false

  private static let ladeMerker = "KI laden"
  private static let testfrage =
    "Erkläre mir in etwa 150 Wörtern, wie ein Regenbogen entsteht."

  init() {
    protokoll.laufzeitMitschreiben()
    protokoll.schreiben(
      "Start, Fassung \(AppInfo.fassung), \(Geraet.typ), iOS \(UIDevice.current.systemVersion), "
        + "iOS erlaubt \(Geraet.ramGrenze.alsGroesse) RAM, Freigabe im Profil: \(Geraet.mehrRamImProfil ? "ja" : "nein")")
    if let abbruch = protokoll.letzterAbbruch {
      protokoll.schreiben("Beim letzten Mal wurde die App mittendrin beendet: \(abbruch)")
      if abbruch == Self.ladeMerker {
        // Nicht von selbst neu versuchen, sonst stürzt die App womöglich in Endlosschleife ab.
        kiStand = .fehler("Beim letzten Mal wurde der Start der KI unterbrochen.")
      }
    }
    NotificationCenter.default.addObserver(
      forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main
    ) { _ in
      Protokoll.gemeinsam.schreiben(
        "Speicherwarnung von iOS, belegt \(Geraet.ram().jetzt.alsGroesse), frei \(Geraet.ramFrei.alsGroesse)")
    }
    // Ohne Warteschlange, damit es noch vor dem Einfrieren der App auf dem Hauptfaden läuft.
    NotificationCenter.default.addObserver(
      forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.wirdVerlassen() }
    }
  }

  // MARK: KI laden

  func ladenFallsNoetig() {
    if imVordergrund, !raeumtAuf, lager.stand == .bereit, kiStand == .aus { laden() }
  }

  func laden() {
    guard lager.stand == .bereit, kiStand != .laedt, kiStand != .bereit else { return }
    kiStand = .laedt
    ladeaufgabe = Task {
      UIApplication.shared.isIdleTimerDisabled = true
      protokoll.beginnt(Self.ladeMerker)
      let beginn = ContinuousClock.now
      do {
        try await ki.laden(lager.modell, ordner: lager.ordner)
        let dauer = beginn.duration(to: .now) / .seconds(1)
        protokoll.schreiben(
          "KI geladen in \(dauer.formatted(.number.precision(.fractionLength(1)))) s, "
            + "RAM \(Geraet.ram().jetzt.alsGroesse) von \(Geraet.ramGrenze.alsGroesse)")
        ladezeit = dauer
        kiStand = .bereit
      } catch where Task.isCancelled {
        protokoll.schreiben("Laden der KI abgebrochen, App im Hintergrund")
        kiStand = .aus
      } catch {
        protokoll.schreiben("Fehler beim Laden der KI: \(error)")
        kiStand = .fehler("Die KI konnte nicht starten.")
      }
      protokoll.beendet()
      UIApplication.shared.isIdleTimerDisabled = false
      ladenFallsNoetig()
    }
  }

  // MARK: Chatten

  var kannSenden: Bool {
    kiStand == .bereit && !beschaeftigt
      && !eingabe.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
  }

  func senden() {
    guard kannSenden else { return }
    let frage = eingabe.trimmingCharacters(in: .whitespacesAndNewlines)
    let anweisung = Self.anweisung()
    guard Gedaechtnis.fragePasst(frage, anweisung: anweisung, kontext: lager.modell.kontext) else {
      hinweis = "Die Nachricht ist zu lang. Teil sie am besten auf."
      return
    }

    let verlauf = nachrichten
    let antwort = Nachricht(rolle: .ki, text: "", stand: .laeuft)
    nachrichten += [Nachricht(rolle: .ich, text: frage), antwort]
    eingabe = ""
    hinweis = nil
    let chatID = chatID
    beginnen("Antwort schreiben") { [self] in
      let puffer = Textpuffer()
      // Nicht jedes Wort einzeln anzeigen, 20-mal pro Sekunde sieht genauso flüssig aus.
      let anzeige = Task {
        while !Task.isCancelled {
          aendern(antwort.id) { $0.text = puffer.text }
          try? await Task.sleep(for: .milliseconds(50))
        }
      }
      let stand = await fragen(
        frage, chat: chatID, verlauf: verlauf, anweisung: anweisung, art: "Chat",
        stueck: puffer.anhaengen)
      anzeige.cancel()
      let text = puffer.text.trimmingCharacters(in: .whitespacesAndNewlines)
      aendern(antwort.id) {
        $0.text = text
        $0.stand =
          stand == .fertig && text.isEmpty ? .fehler("Da kam keine Antwort. Versuch es noch einmal.") : stand
      }
    }
  }

  func stoppen() {
    guard beschaeftigt, let aufgabe else { return }
    Task {
      // Die Antwort endet am nächsten vollständigen Wort. Klappt das nicht gleich, wird sie
      // hart abgebrochen.
      if await ki.stoppen() { try? await Task.sleep(for: .seconds(2)) }
      aufgabe.cancel()
    }
  }

  func neuerChat() {
    aufgabe?.cancel()
    nachrichten = []
    hinweis = nil
    chatID = UUID()
  }

  /// Fester Text zum Vergleichen, landet nicht im Chat.
  func testlauf() {
    guard kiStand == .bereit, !beschaeftigt else { return }
    beginnen("Testlauf") { [self] in
      _ = await fragen(
        Self.testfrage, chat: UUID(), verlauf: [], anweisung: Self.anweisung(), art: "Testlauf",
        stueck: { _ in })
    }
  }

  private func beginnen(_ was: String, _ arbeit: @escaping @MainActor () async -> Void) {
    beschaeftigt = true
    aufgabe = Task {
      UIApplication.shared.isIdleTimerDisabled = true
      protokoll.beginnt(was)
      await arbeit()
      protokoll.beendet()
      UIApplication.shared.isIdleTimerDisabled = false
      beschaeftigt = false
    }
  }

  private func fragen(
    _ frage: String, chat: UUID, verlauf: [Nachricht], anweisung: String, art: String,
    stueck: @escaping @Sendable (String) -> Void
  ) async -> Nachricht.Stand {
    do {
      let ergebnis = try await ki.antworten(
        auf: frage, chat: chat, verlauf: verlauf, anweisung: anweisung, stueck: stueck)
      if let messung = ergebnis.messung, messung.token > 0 {
        messungen.append(Messung(art: art, werte: messung))
        protokoll.schreiben("\(art): \(messung.zeile), \(ergebnis.ende)")
      }
      switch ergebnis.ende {
      case .fertig: return .fertig
      case .gestoppt: return .gestoppt
      case .abgeschnitten: return .abgeschnitten
      }
    } catch {
      protokoll.schreiben("Fehler bei der Antwort (\(art)): \(error)")
      return .fehler("Da ist etwas schiefgegangen. Versuch es noch einmal.")
    }
  }

  private func aendern(_ id: UUID, _ aenderung: (inout Nachricht) -> Void) {
    // Bei einem neuen Chat ist die Nachricht schon weg.
    guard let stelle = nachrichten.lastIndex(where: { $0.id == id }) else { return }
    aenderung(&nachrichten[stelle])
  }

  private static func anweisung() -> String {
    let datei = Bundle.main.url(forResource: "Anweisung", withExtension: "txt")
    let vorlage = datei.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    return Anweisung.ausfuellen(vorlage, appName: AppInfo.name, heute: Date())
  }

  // MARK: Vordergrund und Hintergrund

  func szene(_ phase: ScenePhase) {
    switch phase {
    case .active:
      imVordergrund = true
      lager.appIstZurueck()
      ladenFallsNoetig()
    case .inactive:
      lager.appWirdVerlassen()
    case .background:
      break  // siehe wirdVerlassen
    @unknown default:
      break
    }
  }

  /// Im Hintergrund darf die App nicht auf der Grafikeinheit rechnen, sonst beendet iOS sie.
  /// Deshalb hält sie hier alles an und wartet kurz darauf. Danach gibt sie den RAM der KI frei.
  func wirdVerlassen() {
    imVordergrund = false
    guard kiStand == .bereit || kiStand == .laedt, !raeumtAuf else { return }
    raeumtAuf = true
    var kennung = UIBackgroundTaskIdentifier.invalid
    let beenden = {
      UIApplication.shared.endBackgroundTask(kennung)
      kennung = .invalid
    }
    kennung = UIApplication.shared.beginBackgroundTask(expirationHandler: beenden)
    if beschaeftigt { protokoll.schreiben("App im Hintergrund, Antwort gestoppt") }
    ladeaufgabe?.cancel()
    // Erst sanft anhalten, dann bleibt der berechnete Verlauf erhalten. Dauert das zu lange, hart.
    let (ki, laufende, gesagt) = (ki, aufgabe, DispatchSemaphore(value: 0))
    Task.detached {
      if await !ki.stoppen() { laufende?.cancel() }
      gesagt.signal()
    }
    _ = gesagt.wait(timeout: .now() + 1)
    if ki.rechnet.wait(timeout: .now() + 2) == .timedOut {
      laufende?.cancel()
      if ki.rechnet.wait(timeout: .now() + 2) == .timedOut {
        protokoll.schreiben("Die KI hat beim Verlassen der App nicht rechtzeitig angehalten")
      }
    }
    Task {
      await aufgabe?.value
      await ladeaufgabe?.value
      if !imVordergrund, kiStand == .bereit {
        kiStand = .aus
        await ki.entladen()
        protokoll.schreiben("App im Hintergrund, RAM freigegeben, noch \(Geraet.ram().jetzt.alsGroesse) belegt")
      }
      raeumtAuf = false
      ladenFallsNoetig()
      if kennung != .invalid { beenden() }
    }
  }

  // MARK: Testseite

  func kiDateiLoeschen() {
    guard !beschaeftigt, kiStand != .laedt else { return }
    Task {
      await ki.entladen()
      kiStand = .aus
      ladezeit = nil
      neuerChat()
      lager.loeschen()
    }
  }
}

/// Sammelt den Text aus der KI, bis die Oberfläche ihn abholt.
private final class Textpuffer: @unchecked Sendable {
  private let sperre = NSLock()
  private var inhalt = ""

  var text: String { sperre.withLock { inhalt } }

  @Sendable func anhaengen(_ stueck: String) {
    sperre.withLock { inhalt += stueck }
  }
}
