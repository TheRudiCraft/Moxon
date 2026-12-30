// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import Observation
import UIKit

/// Lädt die KI, gibt sie wieder frei und sorgt dafür, dass immer nur eine Sache rechnet.
@MainActor
@Observable
final class KIBetrieb {
  enum Stand: Equatable {
    case aus
    case laedt
    case bereit
    case fehler(Fehler)
  }

  enum Fehler: LocalizedError, Equatable {
    /// Beim letzten Mal wurde die App beim Laden beendet.
    case unterbrochen
    case zuWenigRam
    case nichtGeladen
    case kaputt

    var errorDescription: String? {
      switch self {
      case .unterbrochen: "Beim letzten Start ist die KI abgestürzt."
      case .zuWenigRam: "Dafür gibt \(Geraetename.system) der App gerade zu wenig Speicher."
      case .nichtGeladen: "Die KI ist noch nicht geladen."
      case .kaputt: "Die KI konnte nicht starten."
      }
    }
  }

  struct Messvorgabe {
    let kontext: Int
    let genauigkeit: Modell.Genauigkeit
    /// Nur der Kerne-Test legt sie fest.
    var kerne: Int? = nil
  }

  struct Messung: Identifiable {
    let id = UUID()
    let zeit = Date()
    let art: String
    let werte: Antwortmessung
  }

  /// Die Dateien von Schnell und Flaggschiff.
  let lager: [Modell.Stufe: Modelllager]
  /// Die Bildteile für llama.cpp, eigene Dateien.
  private let bildablagen: [Modell.Stufe: Modelllager]
  /// Die QAT-Fassung von Schnell, nur für den Vergleich auf der Testseite.
  let vergleichslager: Modelllager
  /// Steht nur während eines Vergleichs: Schnell rechnet dann mit der QAT-Fassung.
  @ObservationIgnored var vergleicht = false
  /// Die Versuchsmodelle für den Testchat.
  let versuchslager: [Modelllager]
  /// Steht hier ein Versuchsmodell, rechnet Schnell damit. Wird nicht gespeichert: Beendet iOS die
  /// App deswegen, rechnet sie nach dem Neustart wieder wie immer.
  private(set) var versuch: Modelllager?
  /// MTP-Test: die vier Gemma-Dateien, je mit dem Lager für Googles Hilfsmodell.
  let mtpPaare: [(modell: Modelllager, hilfe: Modelllager)]
  /// Von der Testseite: Im Testchat dieser vier rechnet das Hilfsmodell mit.
  var mtp: Bool = UserDefaults.standard.object(forKey: "test.mtp") as? Bool ?? true {
    didSet { UserDefaults.standard.set(mtp, forKey: "test.mtp") }
  }
  /// Von der Testseite: In den normalen Chats rät das Hilfsmodell mit, solange die KI denkt.
  var mtpBeimDenken: Bool = UserDefaults.standard.object(forKey: "denken.mtp") as? Bool ?? true {
    didSet { UserDefaults.standard.set(mtpBeimDenken, forKey: "denken.mtp") }
  }
  /// Von der Testseite, experimentell: Fotos feiner lesen. Kleine Schrift wird lesbarer, es dauert länger.
  var fotosDetailliert: Bool = UserDefaults.standard.bool(forKey: "bilder.detail") {
    didSet { UserDefaults.standard.set(fotosDetailliert, forKey: "bilder.detail") }
  }
  /// Token je Bild, wenn detailliert. Ohne Vorgabe nimmt llama.cpp bei Gemma 4 nur 280.
  var bildtoken: Int? { fotosDetailliert ? 560 : nil }
  /// Nur der Gesamttest legt für jeden Lauf fest, ob das Hilfsmodell mitrechnet und wie genau der
  /// Gesprächsspeicher ist.
  @ObservationIgnored var mtpVorgabe: Bool?
  @ObservationIgnored var genauigkeitVorgabe: Modell.Genauigkeit?
  /// Was zuletzt verlangt wurde. Umschalten dauert, in der Zeit kann schon der nächste Wunsch kommen.
  @ObservationIgnored private var versuchVerlangt: Modelllager?
  // Von der Testseite. Gilt für alle Chats und bleibt auch nach einem Neustart.
  /// Prozessorkerne, 0 heißt Auto: dann entscheidet das Modell.
  var kerne: Int = UserDefaults.standard.integer(forKey: "rechnen.kerne") {
    didSet { UserDefaults.standard.set(kerne, forKey: "rechnen.kerne") }
  }
  var rechenwerk: Modell.Rechenwerk =
    UserDefaults.standard.string(forKey: "rechnen.werk").flatMap(Modell.Rechenwerk.init) ?? .auto
  {
    didSet { UserDefaults.standard.set(rechenwerk.rawValue, forKey: "rechnen.werk") }
  }
  /// Genauigkeit des Gesprächsspeichers.
  var genauigkeit: Modell.Genauigkeit =
    UserDefaults.standard.string(forKey: "rechnen.speicher").flatMap(Modell.Genauigkeit.init) ?? .voll
  {
    didSet { UserDefaults.standard.set(genauigkeit.rawValue, forKey: "rechnen.speicher") }
  }
  /// Nur TensorFold mit Qwen: die Experten beim Laden auf 2 Bit verkleinern.
  var experten2Bit: Bool = UserDefaults.standard.bool(forKey: "rechnen.2bit") {
    didSet { UserDefaults.standard.set(experten2Bit, forKey: "rechnen.2bit") }
  }
  /// Versuch auf der Testseite: In einem leeren Chat liest die KI die Anweisung schon vor dem Senden.
  var vorauslesen: Bool = UserDefaults.standard.bool(forKey: "experiment.vorauslesen") {
    didSet { UserDefaults.standard.set(vorauslesen, forKey: "experiment.vorauslesen") }
  }
  /// Von der Testseite: der freie RAM steht über dem Eingabefeld.
  var ramAnzeige: Bool = UserDefaults.standard.bool(forKey: "test.ramAnzeige") {
    didSet { UserDefaults.standard.set(ramAnzeige, forKey: "test.ramAnzeige") }
  }
  /// Im Testchat zuletzt gewählt: die Stufe, und ob Denken an war. `nil`: wie das Modell beginnt.
  var versuchDenkstufe: Denkstufe? = UserDefaults.standard.string(forKey: "test.denkstufe").flatMap(Denkstufe.init) {
    didSet { UserDefaults.standard.set(versuchDenkstufe?.rawValue, forKey: "test.denkstufe") }
  }
  var versuchDenken: Bool? = UserDefaults.standard.object(forKey: "test.denken") as? Bool {
    didSet { UserDefaults.standard.set(versuchDenken, forKey: "test.denken") }
  }

  private var rechenart: String {
    "\(kerne) \(rechenwerk.rawValue) \((genauigkeitVorgabe ?? genauigkeit).rawValue) \(experten2Bit) \(hilfsdatei?.path ?? "")"
      + " \(mtpBeimDenken) \(messvorgabe == nil && !vergleicht) \(mtpPaare.filter { $0.hilfe.stand == .bereit }.count)"
  }

  /// Das Hilfsmodell, mit dem der Testchat gerade rechnen soll.
  private var hilfsdatei: URL? {
    guard mtpVorgabe ?? mtp, let versuch, let paar = mtpPaare.first(where: { $0.modell === versuch }), paar.hilfe.stand == .bereit
    else { return nil }
    return paar.hilfe.ordner.appending(path: paar.hilfe.modell.dateien[0].name)
  }

  /// Das Hilfsmodell für die normalen Chats. In Tests und beim Tempo-Vergleich rechnet es nicht mit.
  private func denkhilfe(_ modell: Modell) -> URL? {
    let normal = Array(lager.values)
    guard mtpBeimDenken, !vergleicht, messvorgabe == nil, mtpVorgabe == nil,
      let paar = mtpPaare.first(where: { paar in
        paar.modell.modell.kennung == modell.kennung && normal.contains { $0 === paar.modell }
      }), paar.hilfe.stand == .bereit
    else { return nil }
    return paar.hilfe.ordner.appending(path: paar.hilfe.modell.dateien[0].name)
  }

  private func eingestellt(_ modell: Modell) -> Modell {
    var modell = modell
    (modell.kerne, modell.rechenwerk, modell.genauigkeit) = (
      kerne == 0 ? nil : kerne, rechenwerk, genauigkeitVorgabe ?? genauigkeit)
    modell.experten2Bit = experten2Bit
    if modell.kennung == versuch?.modell.kennung {
      modell.hilfsdatei = hilfsdatei
    } else if let datei = denkhilfe(modell) {
      (modell.hilfsdatei, modell.hilfeNurBeimDenken) = (datei, true)
    }
    return modell
  }

  /// Womit gerechnet wurde, steht bei jedem Messwert.
  func messart(_ stufe: Modell.Stufe) -> String {
    let name = versuch != nil && stufe == .klein ? "Testchat" : "Chat"
    let gerade = ziel(stufe).map { eingestellt($0.modell) }
    if let familie = gerade?.tensorfold {
      return "\(name), TensorFold" + (familie == .qwen ? ", Experten \(experten2Bit ? 2 : 4) Bit" : "")
    }
    guard let modell = gerade else { return name }
    let anzahl = modell.rechnetMitKernen(von: ProcessInfo.processInfo.processorCount) ?? 4
    // Bei Auto steht dabei, was daraus wurde.
    let werk = rechenwerk == .auto && modell.rechnetAuf == .cpu ? "Auto (CPU)" : rechenwerk.name
    let paar = stufe == .klein && mtpPaare.contains { $0.modell === versuch }
    return "\(name), \(anzahl) Kerne, \(werk), Speicher \(genauigkeit.name)"
      + (paar ? (modell.hilfsdatei == nil ? ", ohne MTP" : ", mit MTP") : "")
      + (modell.hilfeNurBeimDenken ? ", MTP beim Denken" : "")
      + (fotosDetailliert ? ", Fotos detailliert" : "")
  }
  /// Welche Datei gerade im RAM liegt.
  @ObservationIgnored private var geladeneDatei = ""
  @ObservationIgnored private var geladeneArt = ""
  /// Für Tests: so groß und so genau soll der Gesprächsspeicher beim nächsten Laden sein.
  @ObservationIgnored var messvorgabe: Messvorgabe?
  var alleLager: [Modelllager] {
    Array(lager.values) + bildablagen.values + [vergleichslager] + versuchslager.filter { $0 !== vergleichslager }
      + mtpPaare.map(\.hilfe).enumerated().filter { stelle, hilfe in
        !mtpPaare.prefix(stelle).contains { $0.hilfe === hilfe }
      }.map(\.element)
  }
  /// Was für diese Stufe wirklich geladen wird.
  private func ziel(_ stufe: Modell.Stufe) -> Modelllager? {
    if vergleicht && stufe == .klein { return vergleichslager }
    if stufe == .klein, let versuch { return versuch }
    return lager[stufe]
  }
  func bildlager(_ stufe: Modell.Stufe) -> Modelllager? { bildablagen[stufe] }
  /// Womit ein Chat dieser Stufe gerade rechnet: im Testchat das Versuchsmodell.
  func aktiv(_ stufe: Modell.Stufe) -> Modelllager? { stufe == .klein ? versuch ?? lager[stufe] : lager[stufe] }
  private(set) var stand = Stand.aus
  /// Welche Stufe im RAM liegt oder gerade geladen wird.
  private(set) var geladen: Modell.Stufe?
  /// Rechnet gerade etwas?
  private(set) var belegt = false
  /// Was gerade rechnet. `nil` auch dann, wenn nur geladen oder freigegeben wird.
  private(set) var laeuft: String?
  /// Solange auf ein anderes Modell umgeschaltet wird, lädt das alte nicht noch einmal.
  @ObservationIgnored private var schaltetUm = 0
  private(set) var messungen: [Messung] = []
  private(set) var ladezeit: Double?
  /// Ladestand und Zeit beim Start der App, für den Verbrauch auf der Testseite.
  @ObservationIgnored private var akkuBeimStart: Int?
  @ObservationIgnored private let gestartet = Date()
  /// Hing das iPhone seitdem am Ladegerät, sagt der Ladestand nichts über den Verbrauch.
  @ObservationIgnored private var seitStartGeladen = false

  @ObservationIgnored private var ki: any Antrieb
  @ObservationIgnored private var antriebTechnik = Modell.Technik.llama
  @ObservationIgnored private let protokoll = Protokoll.gemeinsam
  @ObservationIgnored private var ladeaufgabe: Task<Void, Never>?
  /// Bricht ab, was gerade rechnet.
  @ObservationIgnored private var abbrechen: (() -> Void)?
  @ObservationIgnored private(set) var imVordergrund = false
  /// Nach dem Verlassen der App wird gerade der RAM freigegeben.
  @ObservationIgnored private var raeumtAuf = false
  /// Nur am Mac: Das Fenster ist klein gemacht oder ausgeblendet.
  @ObservationIgnored private var fensterWeg = false
  /// Nur am Mac: Eine andere App ist vorne.
  @ObservationIgnored private var hinten = false
  /// Nur am Mac, auf Wunsch: Nach jeder Antwort verlässt das Modell den RAM.
  private var sparsam: Bool { UserDefaults.standard.bool(forKey: Mac.sparsam) }
  /// Die Stufe des offenen Chats, wird im Voraus geladen.
  @ObservationIgnored private var gewuenscht = Modell.Stufe.klein

  private static let ladeMerker = "KI laden"

  init() {
    // Modelle, die es nicht mehr gibt, sollen keinen Platz belegen, auch nicht halb geladen.
    for name in (try? FileManager.default.contentsOfDirectory(atPath: Ordner.modelle.path)) ?? []
    where Modell.entfernt.contains(where: { name.hasPrefix("klein-\($0)-") })
      || Modell.entfernteOrdner.contains(where: { name == $0 || name == $0 + ".teil" })
    {
      try? FileManager.default.removeItem(at: Ordner.modelle.appending(path: name))
    }
    // Ein Lager je Datei: Zwei für denselben Ordner würden sich beim Download in die Quere kommen.
    let qat = Modelllager(.kleinQAT)
    vergleichslager = qat
    versuchslager = Modell.versuche.map { $0.kennung == qat.modell.kennung ? qat : Modelllager($0) }
    lager = Dictionary(uniqueKeysWithValues: Modell.Stufe.allCases.map { ($0, Modelllager($0.modell)) })
    bildablagen = Dictionary(
      uniqueKeysWithValues: Modell.Stufe.allCases.compactMap { stufe in
        stufe.modell.bildteil.map { (stufe, Modelllager($0)) }
      })
    var paare: [(modell: Modelllager, hilfe: Modelllager)] = []
    // Als eigene Konstante: ein Block darf hier noch nicht auf `self` zugreifen.
    let versuche = versuchslager
    let gemma = [lager[.klein], lager[.mittel], qat]
      + ["e4bqat", "e4bqatg"].map { zweck in versuche.first { $0.modell.zweck == zweck } }
    for lager in gemma.compactMap({ $0 }) {
      guard let hilfe = lager.modell.hilfsmodell else { continue }
      // Beide E4B-QAT-Dateien teilen sich ein Hilfsmodell, je Datei darf es nur ein Lager geben.
      let schonDa = paare.first { $0.hilfe.modell.kennung == hilfe.kennung }?.hilfe
      paare.append((lager, schonDa ?? Modelllager(hilfe)))
    }
    mtpPaare = paare
    ki = KI.antrieb(fuer: .kleinLlama)
    if let abbruch = protokoll.letzterAbbruch {
      protokoll.schreiben("Beim letzten Mal wurde die App mittendrin beendet: \(abbruch)")
      // Nicht von selbst neu versuchen, sonst stürzt die App womöglich in Endlosschleife ab.
      if abbruch.hasPrefix(Self.ladeMerker) { stand = .fehler(.unterbrochen) }
    }
    // Damit man später im Protokoll sieht, ob eine Antwort an der Hitze gescheitert ist.
    NotificationCenter.default.addObserver(
      forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: nil
    ) { _ in Protokoll.gemeinsam.schreiben("Temperatur: \(Geraet.waerme)") }
    akkuBeimStart = Geraet.akku
    seitStartGeladen = Geraet.laedt
    NotificationCenter.default.addObserver(
      forName: UIDevice.batteryStateDidChangeNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated {
        if Geraet.laedt { self?.seitStartGeladen = true }
      }
    }
    // Ohne Warteschlange, damit es noch vor dem Einfrieren der App auf dem Hauptfaden läuft.
    NotificationCenter.default.addObserver(
      forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: nil
    ) { [weak self] _ in
      MainActor.assumeIsolated { self?.wirdVerlassen() }
    }
    Mac.vorDemSchlafen { [weak self] in
      // Wer das Pausieren eingestellt hat, will auch nach dem Zuklappen weitermachen.
      let ablage = UserDefaults.standard
      guard let self, belegt, !ablage.bool(forKey: Mac.pausieren), !ablage.bool(forKey: Mac.pausierenHinten) else { return }
      anhalten()
    }
    Mac.beimWechseln { [weak self] hinten in
      guard let self else { return }
      self.hinten = hinten
      pauseSetzen()
      if UserDefaults.standard.bool(forKey: Mac.pausierenHinten) {
        protokoll.schreiben(hinten ? "Andere App vorne, die KI wartet" : "Wieder vorne")
      }
    }
  }

  /// Ob die KI gerade warten soll. Am iPhone nie, dort gibt es die Schalter nicht.
  private func pauseSetzen() {
    let ablage = UserDefaults.standard
    Pause.gemeinsam.setzen(
      fensterWeg && ablage.bool(forKey: Mac.pausieren)
        || (fensterWeg || hinten) && ablage.bool(forKey: Mac.pausierenHinten))
  }

  // MARK: Laden

  /// Lädt im Hintergrund, was der offene Chat gleich braucht. Wer RAM sparen will, lädt erst, wenn
  /// wirklich eine Frage kommt: beim Tippen (`ausdruecklich`) oder Senden.
  func vorladen(_ stufe: Modell.Stufe? = nil, ausdruecklich: Bool = false) {
    if let stufe { gewuenscht = stufe }
    guard ausdruecklich || !sparsam, imVordergrund, !raeumtAuf, !belegt, schaltetUm == 0 else { return }
    guard ziel(gewuenscht)?.stand == .bereit else { return }
    if case .fehler = stand, geladen == nil || geladen == gewuenscht { return }
    guard stand != .laedt, stand != .bereit || !passt(gewuenscht) else { return }
    belegt = true
    Task {
      await laden(gewuenscht)
      belegt = false
      vorladen()
    }
  }

  /// Für den Testchat: Schnell rechnet mit einem Versuchsmodell, `nil` wieder mit dem normalen.
  func versuchen(_ neu: Modelllager?) async {
    versuchVerlangt = neu
    guard neu !== versuch else { return }
    // Was noch für das alte Modell lädt, vorausliest oder einen Titel sucht, braucht niemand mehr. Ohne Abbruch
    // wartet das Umschalten darauf, auf dem Prozessor minutenlang. Eine Antwort läuft zu Ende.
    schaltetUm += 1
    if belegt { protokoll.schreiben("Umschalten, es läuft noch: \(laeuft ?? "Laden")") }
    if laeuft == nil || laeuft == "Vorauslesen" || laeuft == "Titel finden" {
      ladeaufgabe?.cancel()
      abbrechen?()
    }
    let beginn = ContinuousClock.now
    await entladen(alles: true)
    schaltetUm -= 1
    protokoll.schreiben("Umgeschaltet nach \(Int(beginn.duration(to: .now) / .seconds(1))) s")
    // Der letzte Wunsch gilt. Sonst schaltet ein spätes Schließen den schon neu geöffneten Testchat um.
    versuch = versuchVerlangt
    stand = .aus
    vorladen(versuch == nil ? nil : .klein)
  }

  /// Nach einem Fehler, auf Wunsch.
  func nochmal() {
    guard case .fehler = stand else { return }
    stand = .aus
    vorladen()
  }

  private func laden(_ stufe: Modell.Stufe) async {
    await ladeaufgabe?.value
    if stand == .bereit, passt(stufe) { return }
    let aufgabe = Task { await wirklichLaden(stufe) }
    ladeaufgabe = aufgabe
    await aufgabe.value
    ladeaufgabe = nil
  }

  private func passt(_ stufe: Modell.Stufe) -> Bool {
    geladen == stufe && antriebTechnik == ziel(stufe)?.modell.technik && geladeneDatei == ziel(stufe)?.modell.kennung
      && geladeneArt == rechenart
  }

  private func wirklichLaden(_ stufe: Modell.Stufe) async {
    guard let lager = ziel(stufe), lager.stand == .bereit else {
      stand = .fehler(.nichtGeladen)
      return
    }
    var modell = eingestellt(lager.modell)
    if let messvorgabe {
      (modell.kontext, modell.genauigkeit) = (messvorgabe.kontext, messvorgabe.genauigkeit)
      // Ohne Zufall, damit sich Antworten verschiedener Genauigkeit vergleichen lassen.
      (modell.temperatur, modell.waechst) = (0, false)
      if let kerne = messvorgabe.kerne { modell.kerne = kerne }
    }
    // Immer nur ein Modell im RAM.
    if geladen != nil, geladen != stufe || geladeneDatei != modell.kennung || geladeneArt != rechenart {
      await ki.entladen()
    }
    if modell.technik != antriebTechnik {
      await ki.entladen()
      ki = KI.antrieb(fuer: modell)
      antriebTechnik = modell.technik
    }
    geladen = stufe
    geladeneDatei = modell.kennung
    geladeneArt = rechenart
    let grenze = Geraet.ramGrenze
    if Geraet.ramFrei > 0, grenze < modell.ramBedarf {
      protokoll.schreiben(
        "\(stufe.name) nicht geladen: \(Geraetename.system) erlaubt \(grenze.alsGroesse), nötig sind etwa \(modell.ramBedarf.alsGroesse)")
      stand = .fehler(.zuWenigRam)
      return
    }
    stand = .laedt
    UIApplication.shared.isIdleTimerDisabled = true
    protokoll.beginnt("\(Self.ladeMerker) \(stufe.name)")
    let beginn = ContinuousClock.now
    do {
      try await ki.laden(modell, ordner: lager.ordner)
      let dauer = beginn.duration(to: .now) / .seconds(1)
      protokoll.schreiben(
        "\(stufe.name) geladen in \(dauer.formatted(.number.precision(.fractionLength(1)))) s, "
          + "RAM \(Geraet.ram().jetzt.alsGroesse) von \(Geraet.ramGrenze.alsGroesse)")
      ladezeit = dauer
      stand = .bereit
    } catch where Task.isCancelled {
      protokoll.schreiben("Laden der KI abgebrochen")
      stand = .aus
    } catch {
      protokoll.schreiben("Fehler beim Laden der KI: \(error)")
      stand = .fehler(.kaputt)
    }
    protokoll.beendet()
    UIApplication.shared.isIdleTimerDisabled = false
  }

  /// Gibt den RAM frei, etwa vor dem Löschen der Dateien oder für den Kontext-Test. Mit `alles`
  /// ist auch der berechnete Chat weg.
  func entladen(alles: Bool = false) async {
    while belegt { try? await Task.sleep(for: .milliseconds(50)) }
    // Solange freigegeben wird, darf nichts neu laden.
    belegt = true
    defer { belegt = false }
    await ki.entladen()
    if alles { await ki.verwerfen() }
    stand = .aus
    geladen = nil
  }

  /// Die nächste Frage wird geschrieben. Wer RAM spart, hat gerade kein Modell geladen.
  func tippt(_ stufe: Modell.Stufe) {
    if sparsam { vorladen(stufe, ausdruecklich: true) }
  }

  /// Nach einer Antwort, auch im Testchat: wartet nur noch auf den Titel und gibt dann den RAM frei.
  /// Wer schon an der nächsten Frage schreibt, behält das Modell.
  func sparenNachAntwort(_ schreibtSchon: @escaping @MainActor () -> Bool) {
    guard sparsam else { return }
    Task {
      // Kurz warten: Der Titel für einen neuen Chat meldet sich erst gleich an.
      var ruhig = 0
      while ruhig < 3 {
        try? await Task.sleep(for: .milliseconds(100))
        ruhig = belegt ? 0 : ruhig + 1
      }
      guard sparsam, !raeumtAuf, schaltetUm == 0, stand == .bereit, !belegt, !schreibtSchon() else { return }
      belegt = true
      stand = .aus
      geladen = nil
      await ki.sparen()
      // Der Testchat hat keine Datei. Sein Stand fliegt trotzdem raus und wird neu gelesen.
      if versuch != nil { await ki.verwerfen() }
      belegt = false
      protokoll.schreiben("Antwort fertig, RAM freigegeben, noch \(Geraet.ram().jetzt.alsGroesse) belegt")
      // Wurde währenddessen losgetippt, gleich wieder laden.
      if schreibtSchon() { vorladen(ausdruecklich: true) }
    }
  }

  // MARK: Rechnen

  /// Wartet, bis die KI frei und geladen ist, und lässt dann `arbeit` rechnen.
  /// `beginnt` wird gerufen, sobald es wirklich losgeht.
  func dran<Ergebnis: Sendable>(
    _ was: String, _ stufe: Modell.Stufe, beginnt: () -> Void = {},
    _ arbeit: @escaping @Sendable (any Antrieb) async throws -> Ergebnis
  ) async throws -> Ergebnis {
    while belegt { try await Task.sleep(for: .milliseconds(40)) }
    try Task.checkCancellation()
    belegt = true
    laeuft = was
    defer {
      laeuft = nil
      belegt = false
      vorladen()
    }
    if case .fehler = stand { stand = .aus }
    while true {
      while !imVordergrund || raeumtAuf { try await Task.sleep(for: .milliseconds(100)) }
      await laden(stufe)
      try Task.checkCancellation()
      if stand == .bereit, passt(stufe) { break }
      if case .fehler(let fehler) = stand { throw fehler }
    }

    beginnt()
    UIApplication.shared.isIdleTimerDisabled = true
    protokoll.beginnt(was)
    let ki = ki
    #if targetEnvironment(macCatalyst)
      // Sonst bremst macOS die App, sobald ihr Fenster nicht zu sehen ist.
      let wach = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: was)
      defer { ProcessInfo.processInfo.endActivity(wach) }
    #endif
    let lauf = Task.detached(priority: .userInitiated) { try await arbeit(ki) }
    abbrechen = { lauf.cancel() }
    defer {
      abbrechen = nil
      protokoll.beendet()
      UIApplication.shared.isIdleTimerDisabled = false
    }
    return try await withTaskCancellationHandler {
      try await lauf.value
    } onCancel: {
      lauf.cancel()
    }
  }

  /// Nur wenn die KI gerade frei und das passende Modell schon geladen ist. Dafür wird nichts
  /// geladen und auf nichts gewartet. `vorbereiten` gilt einmal nach einem Download, auch ohne den
  /// Schalter zum Vorauslesen.
  @discardableResult
  func imVoraus(_ auftrag: Auftrag, _ stufe: Modell.Stufe, vorbereiten: Bool = false) async -> Bool {
    guard vorauslesen || vorbereiten, imVordergrund, !raeumtAuf, !belegt, schaltetUm == 0, stand == .bereit,
      geladen == stufe, passt(stufe)
    else { return false }
    return (try? await dran("Vorauslesen", stufe) { await $0.vorauslesen(auftrag) }) != nil
  }

  /// Ist nach einem Download der Start dieser Stufe noch nicht vorbereitet?
  func vorbereitungOffen(_ stufe: Modell.Stufe) -> Bool {
    guard versuch == nil, let modell = ziel(stufe)?.modell else { return false }
    return UserDefaults.standard.bool(forKey: Modelllager.merkerVorbereiten(modell))
  }

  func vorbereitet(_ stufe: Modell.Stufe) {
    guard let modell = ziel(stufe)?.modell else { return }
    UserDefaults.standard.removeObject(forKey: Modelllager.merkerVorbereiten(modell))
  }

  /// Hält eine Antwort am nächsten vollständigen Wort an. `false`, wenn noch kein Text da ist.
  func sanftAnhalten() async -> Bool { await ki.stoppen() }

  /// Nur das Nachdenken beenden, die Antwort kommt danach.
  func jetztAntworten() { ki.jetztAntworten() }

  /// Wie viel Akku seit dem Start der App weg ist, auch die Zeit in anderen Apps.
  var akkuVerbrauch: String? {
    guard let von = akkuBeimStart, let bis = Geraet.akku else { return nil }
    if seitStartGeladen || Geraet.laedt || bis > von { return "unbekannt, wurde geladen" }
    return "\(von - bis) % in \(max(1, Int(Date().timeIntervalSince(gestartet) / 60))) min"
  }

  func merken(_ messung: Antwortmessung, art: String, ende: Antwortende) {
    messungen.append(Messung(art: art, werte: messung))
    protokoll.schreiben("\(art): \(messung.zeile), \(ende)")
  }

  // MARK: Vordergrund und Hintergrund

  func appIstDa() {
    imVordergrund = true
    fensterWeg = false
    pauseSetzen()
    alleLager.forEach { $0.appIstZurueck() }
    vorladen()
  }

  func appWirdInaktiv() { alleLager.forEach { $0.appWirdVerlassen() } }

  /// Im Hintergrund darf die App nicht auf der Grafikeinheit rechnen, sonst beendet iOS sie.
  /// Deshalb hält sie hier alles an und wartet kurz darauf. Danach gibt sie den RAM der KI frei.
  func wirdVerlassen() {
    #if targetEnvironment(macCatalyst)
      // Am Mac darf im Hintergrund gerechnet werden. Was läuft, wird fertig, erst dann geht der RAM frei.
      // Auf Wunsch wartet die KI stattdessen, bis das Fenster wieder da ist.
      fensterWeg = true
      pauseSetzen()
      freigebenWennFertig()
      return
    #else
    imVordergrund = false
    guard stand == .bereit || stand == .laedt, !raeumtAuf else { return }
    raeumtAuf = true
    var kennung = UIBackgroundTaskIdentifier.invalid
    let beenden = {
      UIApplication.shared.endBackgroundTask(kennung)
      kennung = .invalid
    }
    kennung = UIApplication.shared.beginBackgroundTask(expirationHandler: beenden)
    ladeaufgabe?.cancel()
    anhalten()
    Task {
      await ladeaufgabe?.value
      // Die laufende Antwort sichert noch ihren Text.
      while belegt, abbrechen != nil { try? await Task.sleep(for: .milliseconds(20)) }
      if !imVordergrund, stand == .bereit {
        stand = .aus
        await ki.entladen()
        protokoll.schreiben("App im Hintergrund, RAM freigegeben, noch \(Geraet.ram().jetzt.alsGroesse) belegt")
      }
      raeumtAuf = false
      vorladen()
      if kennung != .invalid { beenden() }
    }
    #endif
  }

  /// Hält an, was gerade rechnet, und wartet kurz darauf.
  private func anhalten() {
    // Erst sanft anhalten, dann bleibt der berechnete Verlauf erhalten. Dauert das zu lange, hart.
    let (ki, angehalten, gesagt) = (ki, Merkzettel(), DispatchSemaphore(value: 0))
    Task.detached {
      angehalten.ja = await ki.stoppen()
      gesagt.signal()
    }
    _ = gesagt.wait(timeout: .now() + 1)
    if !angehalten.ja { abbrechen?() }
    if ki.rechnet.wait(timeout: .now() + 2) == .timedOut {
      abbrechen?()
      if ki.rechnet.wait(timeout: .now() + 2) == .timedOut {
        protokoll.schreiben("Die KI hat beim Verlassen der App nicht rechtzeitig angehalten")
      }
    }
  }

  #if targetEnvironment(macCatalyst)
    /// Wartet, bis seit ein paar Sekunden nichts mehr rechnet, und gibt dann den RAM frei.
    private func freigebenWennFertig() {
      Task {
        var ruhig = 0
        while fensterWeg, ruhig < 2 {
          try? await Task.sleep(for: .seconds(2))
          ruhig = belegt || stand == .laedt ? 0 : ruhig + 1
        }
        guard fensterWeg, !raeumtAuf, stand == .bereit else { return }
        raeumtAuf = true
        stand = .aus
        if sparsam { await ki.sparen() } else { await ki.entladen() }
        protokoll.schreiben("Fenster weg, RAM freigegeben, noch \(Geraet.ram().jetzt.alsGroesse) belegt")
        raeumtAuf = false
        if !fensterWeg { vorladen() }
      }
    }
  #endif
}

private final class Merkzettel: @unchecked Sendable {
  private let sperre = NSLock()
  private var wert = false
  var ja: Bool {
    get { sperre.withLock { wert } }
    set { sperre.withLock { wert = newValue } }
  }
}
