// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

/// Lädt die Dateien eines Modells in Stücken und setzt sie im Teilordner zusammen.
///
/// Auf dem iPhone läuft das über eine Hintergrund-Sitzung: iOS lädt weiter, wenn die App zu ist.
/// Alles Veränderliche wird nur auf `schlange` angefasst, dort kommen auch die Meldungen der
/// Sitzung an.
final class Stuecklader: NSObject, @unchecked Sendable {
  enum Ereignis: Sendable {
    /// Bytes, die schon da sind.
    case fortschritt(Int64)
    case vollstaendig
    /// Der Lader hat aufgegeben und steht still.
    case fehler(Grund)
  }

  enum Grund: Equatable, Sendable {
    case keinPlatz
    /// Mehrere Versuche für ein Stück sind gescheitert, mit technischem Grund fürs Protokoll.
    case abgebrochen(String)
  }

  /// Im Vordergrund laufen nur wenige Stücke gleichzeitig, damit eine Pause wenig kostet.
  private static let gleichzeitig = 4
  /// So viele bekommt iOS beim Verlassen höchstens auf einmal, 8 GB. Mehr Aufgaben bei sehr großen
  /// Modellen (TensorFold, fast 3000 Stücke) sind nicht erprobt.
  private static let imHintergrund = 512
  private static let versucheJeStueck = 6

  /// Eine Adresse je Datei, in derselben Reihenfolge wie im Teilordner.
  private let adressen: [URL]
  private let kennung: String
  private let teilordner: Teilordner
  private let wartezeit: Double
  private let melden: @Sendable (Ereignis) -> Void
  private let schlange = OperationQueue()
  private var sitzung: URLSession!

  private var plan: Stueckplan
  private var aktiv = false
  private var mobilfunk = false
  private var alleAufEinmal = false
  /// Zählt die Abgleiche, nur der jüngste gilt. Solange einer läuft, entstehen keine neuen Aufgaben.
  private var abgleich = 0
  private var gleichtAb = false
  /// Stück und Nummer der Aufgabe, die es gerade lädt.
  private var laufend: [Int: Int] = [:]
  private var teilbytes: [Int: Int64] = [:]
  private var versuche: [Int: Int] = [:]
  private var gruende: [Int: String] = [:]
  private var letzteMeldung = Date.distantPast
  private var hintergrundFertig: (@Sendable () -> Void)?

  init(
    adressen: [URL], kennung: String, teilordner: Teilordner, einstellungen: URLSessionConfiguration,
    wartezeit: Double = 2, melden: @escaping @Sendable (Ereignis) -> Void
  ) {
    self.adressen = adressen
    self.kennung = kennung
    self.teilordner = teilordner
    self.wartezeit = wartezeit
    self.melden = melden
    plan = teilordner.plan()
    super.init()
    schlange.maxConcurrentOperationCount = 1
    schlange.qualityOfService = .userInitiated
    sitzung = URLSession(configuration: einstellungen, delegate: self, delegateQueue: schlange)
  }

  // MARK: Von außen

  /// Bytes, die beim Start schon da waren.
  var vorhandeneBytes: Int64 { teilordner.plan().fertigeBytes }

  func starten(mobilfunk: Bool) {
    schlange.addOperation { [self] in
      aktiv = true
      self.mobilfunk = mobilfunk
      versuche = [:]
      abgleichen()
    }
  }

  func pausieren() {
    schlange.addOperation { [self] in anhalten() }
  }

  /// Vor dem Verlassen der App bekommt iOS alle restlichen Stücke auf einmal, denn im Hintergrund
  /// kann die App keine neuen nachschieben.
  func verlassen() {
    schlange.addOperation { [self] in
      alleAufEinmal = true
      if aktiv { nachschieben() }
    }
  }

  func zurueck() {
    schlange.addOperation { [self] in
      alleAufEinmal = false
      if aktiv { abgleichen() }
    }
  }

  /// Hakt ganze Dateien ab, die schon fertig im Teilordner liegen, oder verwirft sie.
  func setzen(dateien: [Int], erledigt: Bool) {
    schlange.addOperation { [self] in
      anhalten()
      for datei in dateien { plan.setzen(datei: datei, erledigt: erledigt) }
      do {
        try teilordner.anlegen()
        try teilordner.merken(plan)
      } catch {
        aufgeben(wegen: error)
      }
      meldeFortschritt(sofort: true)
    }
  }

  /// Wirft alles Geladene weg.
  func verwerfen() {
    schlange.addOperation { [self] in
      anhalten()
      teilordner.loeschen()
      plan = teilordner.plan()
    }
  }

  func hintergrundEreignisse(fertig: @escaping @Sendable () -> Void) {
    schlange.addOperation { [self] in hintergrundFertig = fertig }
  }

  // MARK: Auf der Schlange

  /// Bringt Merkzettel und laufende Aufgaben zusammen, auch die aus einem früheren Start der App.
  private func abgleichen() {
    if fertigGemeldet() { return }
    do {
      try teilordner.anlegen()
    } catch {
      aufgeben(wegen: error)
      return
    }
    abgleich += 1
    gleichtAb = true
    let nummer = abgleich
    sitzung.getAllTasks { [self] aufgaben in
      schlange.addOperation { [self] in
        guard nummer == abgleich else { return }
        gleichtAb = false
        guard aktiv else { return }
        laufend = [:]
        for aufgabe in aufgaben {
          if let stueck = stueck(von: aufgabe), aufgabe.taskDescription == zettel(stueck),
            laufend[stueck] == nil, !plan.erledigt[stueck]
          {
            laufend[stueck] = aufgabe.taskIdentifier
          } else {
            aufgabe.cancel()
          }
        }
        if fertigGemeldet() { return }
        nachschieben()
        meldeFortschritt(sofort: true)
      }
    }
  }

  private func nachschieben() {
    guard !gleichtAb else { return }
    let grenze = alleAufEinmal ? Self.imHintergrund : Self.gleichzeitig
    for stueck in plan.fehlend {
      guard laufend.count < grenze else { return }
      if laufend[stueck] == nil { beauftragen(stueck) }
    }
  }

  private func beauftragen(_ stueck: Int) {
    let teil = plan.stuecke[stueck]
    var anfrage = URLRequest(url: adressen[teil.datei])
    if !teil.istGanzeDatei { anfrage.setValue(teil.bereich, forHTTPHeaderField: "Range") }
    anfrage.setValue("identity", forHTTPHeaderField: "Accept-Encoding")
    anfrage.cachePolicy = .reloadIgnoringLocalCacheData
    anfrage.allowsCellularAccess = mobilfunk
    #if canImport(Darwin)
      anfrage.allowsExpensiveNetworkAccess = mobilfunk
    #endif
    let aufgabe = sitzung.downloadTask(with: anfrage)
    aufgabe.taskDescription = zettel(stueck)
    #if canImport(Darwin)
      aufgabe.countOfBytesClientExpectsToReceive = teil.laenge
      if let versuch = versuche[stueck] {
        aufgabe.earliestBeginDate = Date(timeIntervalSinceNow: wartezeit * Double(versuch))
      }
    #endif
    laufend[stueck] = aufgabe.taskIdentifier
    aufgabe.resume()
  }

  /// Steht an jeder Aufgabe: welches Stück, welche Fassung, Mobilfunk erlaubt oder nicht.
  private func zettel(_ stueck: Int) -> String {
    "\(stueck)|\(kennung)|\(mobilfunk ? "mobil" : "wlan")"
  }

  private func stueck(von aufgabe: URLSessionTask) -> Int? {
    let teile = (aufgabe.taskDescription ?? "").split(separator: "|")
    guard teile.count == 3, teile[1] == kennung, let stueck = Int(teile[0]),
      plan.erledigt.indices.contains(stueck)
    else { return nil }
    return stueck
  }

  private func fertigGemeldet() -> Bool {
    guard aktiv, plan.istVollstaendig else { return false }
    aktiv = false
    melden(.fortschritt(plan.gesamt))
    melden(.vollstaendig)
    return true
  }

  private func anhalten() {
    aktiv = false
    laufend = [:]
    teilbytes = [:]
    sitzung.getAllTasks { $0.forEach { $0.cancel() } }
    meldeFortschritt(sofort: true)
  }

  private func aufgeben(wegen fehler: Error) {
    let nummer = (fehler as NSError).code
    let grundlage = ((fehler as NSError).userInfo[NSUnderlyingErrorKey] as? NSError)?.code
    let keinPlatz =
      nummer == CocoaError.fileWriteOutOfSpace.rawValue || nummer == Int(ENOSPC)
      || grundlage == Int(ENOSPC)
    anhalten()
    melden(.fehler(keinPlatz ? .keinPlatz : .abgebrochen("\(fehler)")))
  }

  private func meldeFortschritt(sofort: Bool = false) {
    guard sofort || Date().timeIntervalSince(letzteMeldung) > 0.25 else { return }
    letzteMeldung = Date()
    melden(.fortschritt(plan.fertigeBytes + teilbytes.values.reduce(0, +)))
  }
}

extension Stuecklader: URLSessionDownloadDelegate {
  func urlSession(
    _ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64,
    totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64
  ) {
    guard let stueck = stueck(von: downloadTask), laufend[stueck] == downloadTask.taskIdentifier
    else { return }
    teilbytes[stueck] = min(totalBytesWritten, plan.stuecke[stueck].laenge)
    meldeFortschritt()
  }

  func urlSession(
    _ session: URLSession, downloadTask: URLSessionDownloadTask,
    didFinishDownloadingTo location: URL
  ) {
    // Auch Stücke annehmen, die fertig wurden, während die App zu war.
    guard let stueck = stueck(von: downloadTask), !plan.erledigt[stueck] else { return }
    let status = (downloadTask.response as? HTTPURLResponse)?.statusCode ?? 0
    let laenge = Teilordner.groesse(location) ?? 0
    let teil = plan.stuecke[stueck]
    guard status == (teil.istGanzeDatei ? 200 : 206), laenge == teil.laenge else {
      gruende[stueck] = "Antwort \(status), \(laenge) statt \(teil.laenge) Bytes"
      return
    }
    do {
      try teilordner.anlegen()
      try teilordner.einsetzen(location, als: teil)
      plan.abhaken(stueck)
      try teilordner.merken(plan)
    } catch {
      aufgeben(wegen: error)
    }
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    guard let stueck = stueck(von: task), laufend[stueck] == task.taskIdentifier else { return }
    laufend[stueck] = nil
    teilbytes[stueck] = nil
    guard aktiv else { return }

    if plan.erledigt[stueck] {
      if !fertigGemeldet() {
        nachschieben()
        meldeFortschritt()
      }
      return
    }

    let grund = error.map { "\($0)" } ?? gruende[stueck] ?? "ohne Grund beendet"
    let versuch = (versuche[stueck] ?? 0) + 1
    versuche[stueck] = versuch
    guard versuch < Self.versucheJeStueck else {
      anhalten()
      melden(.fehler(.abgebrochen("Stück \(stueck): \(grund)")))
      return
    }
    nachschieben()
  }

  func urlSessionDidFinishEvents(forBackgroundURLSession session: URLSession) {
    let fertig = hintergrundFertig
    hintergrundFertig = nil
    if let fertig { DispatchQueue.main.async(execute: fertig) }
  }
}
