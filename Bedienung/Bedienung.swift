// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import XCTest

/// Tippt, wischt und hält gedrückt wie ein Mensch. Läuft im Simulator mit der Attrappe statt der
/// KI, siehe .github/workflows/selbsttest.yml. Den Rest prüft App/Diagnose/Selbsttest.swift.
final class Bedienung: XCTestCase {
  private let app = XCUIApplication()

  private func starten(_ zusatz: [String] = []) {
    continueAfterFailure = true
    app.launchArguments = ["-bedienung", "ja", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"] + zusatz
    app.launch()
    XCTAssertTrue(app.buttons["Menü"].waitForExistence(timeout: 20))
  }

  /// Der Ordner kommt über TEST_RUNNER_BILDER herein.
  private func foto(_ name: String) {
    guard let ordner = ProcessInfo.processInfo.environment["BILDER"] else { return }
    Thread.sleep(forTimeInterval: 0.6)
    try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(ordner)/b-\(name).png"))
  }

  private func wischen(von: Double, nach: Double, hoehe: Double = 0.45) {
    app.coordinate(withNormalizedOffset: CGVector(dx: von, dy: hoehe))
      .press(forDuration: 0.02, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: nach, dy: hoehe)))
  }

  private var eingabe: XCUIElement { app.textViews["Nachricht"].firstMatch.exists ? app.textViews["Nachricht"].firstMatch : app.textFields["Nachricht"].firstMatch }

  private func senden(_ text: String) {
    eingabe.tap()
    eingabe.typeText(text)
    app.buttons["Senden"].tap()
    XCTAssertTrue(app.buttons["Neu antworten"].waitForExistence(timeout: 40), "Antwort wird fertig")
  }

  func testSeitenleiste() {
    starten()
    let suche = app.textFields.matching(NSPredicate(format: "placeholderValue BEGINSWITH 'Alle Chats'")).firstMatch
    wischen(von: 0.3, nach: 0.95)
    XCTAssertTrue(app.buttons["Pfannkuchen ohne Ei"].waitForExistence(timeout: 3))
    XCTAssertTrue(app.buttons["Pfannkuchen ohne Ei"].isHittable, "Wischen öffnet die Seitenleiste")
    wischen(von: 0.7, nach: 0.1)
    Thread.sleep(forTimeInterval: 0.6)
    XCTAssertFalse(suche.isHittable, "Wischen schließt sie wieder")

    app.buttons["Menü"].tap()
    Thread.sleep(forTimeInterval: 0.6)
    app.buttons["Pfannkuchen ohne Ei"].press(forDuration: 1.2)
    XCTAssertTrue(app.buttons["Umbenennen"].waitForExistence(timeout: 3))
    foto("chatmenue")
    app.buttons["Umbenennen"].tap()
    XCTAssertTrue(app.alerts["Chat umbenennen"].waitForExistence(timeout: 3))
    foto("umbenennen")
    app.alerts.buttons["Abbrechen"].tap()
    app.buttons["Ordner Schule, 2 Chats"].tap()
    XCTAssertTrue(app.buttons["Referat über Vulkane"].waitForExistence(timeout: 3), "Ordner klappt auf")
    foto("ordner")

    suche.tap()
    suche.typeText("vulkane idee")
    foto("suche")
    app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Referat über Vulkane'")).firstMatch.tap()
    XCTAssertTrue(app.staticTexts["Mit einer Idee"].waitForExistence(timeout: 3), "Treffer öffnet den Chat")
    foto("alter-chat")
  }

  func testSchreiben() {
    starten()
    eingabe.tap()
    eingabe.typeText("Erklär mir den Satz des Pythagoras.\nAber so, dass ich ihn wirklich verstehe, bitte Schritt für Schritt.")
    foto("tastatur")
    app.buttons["Senden"].tap()
    XCTAssertTrue(app.buttons["Antwort anhalten"].waitForExistence(timeout: 5), "Senden wird zu Stopp")
    XCTAssertTrue(app.buttons["Neu antworten"].waitForExistence(timeout: 40))
    foto("antwort")
    app.staticTexts["Soll ich dir zeigen, warum das stimmt?"].press(forDuration: 1.2)
    XCTAssertTrue(app.buttons["Als Markdown kopieren"].waitForExistence(timeout: 3), "Langes Drücken auf die Antwort")
    foto("antwortmenue")
    app.buttons["Text auswählen"].tap()
    XCTAssertTrue(app.navigationBars["Text auswählen"].waitForExistence(timeout: 3))
    foto("textauswahl")
    app.buttons["Schließen"].tap()

    let frage = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Erklär mir'")).firstMatch
    XCTAssertTrue(frage.isHittable, "Die Frage steht nach der Antwort noch oben")
    frage.press(forDuration: 1.2)
    XCTAssertTrue(app.buttons["Bearbeiten"].waitForExistence(timeout: 3))
    app.buttons["Bearbeiten"].tap()
    XCTAssertTrue(app.staticTexts["Nachricht bearbeiten"].waitForExistence(timeout: 3))
    foto("bearbeiten")
    app.buttons["Bearbeiten abbrechen"].tap()

    senden("Verlauf")
    foto("lange-antwort")
    XCTAssertTrue(app.buttons["Nach unten"].exists, "Pfeil nach unten bei langer Antwort")
    app.buttons["Nach unten"].tap()
    Thread.sleep(forTimeInterval: 0.6)
    XCTAssertTrue(app.buttons["Neu antworten"].isHittable, "Pfeil führt ans Ende")
    foto("ganz-unten")
    app.buttons["Kopieren"].firstMatch.tap()
  }

  func testGedanken() {
    starten()
    app.switches["Denken"].firstMatch.tap()
    senden("Lohnt sich morgen eine Radtour?")
    let zeile = app.buttons.matching(NSPredicate(format: "label CONTAINS 'nachgedacht'")).firstMatch
    XCTAssertTrue(zeile.exists)
    zeile.tap()
    foto("gedanken")
    XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Die Person fragt'")).firstMatch.exists)
  }

  func testMenues() {
    starten()
    app.buttons.matching(NSPredicate(format: "label CONTAINS 'Stufe Schnell'")).firstMatch.tap()
    XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Flaggschiff'")).firstMatch.waitForExistence(timeout: 3))
    foto("stufen")
    app.buttons.matching(NSPredicate(format: "label CONTAINS 'Flaggschiff'")).firstMatch.tap()
    XCTAssertTrue(app.staticTexts["Flaggschiff muss einmal geladen werden"].waitForExistence(timeout: 3))
    foto("flaggschiff")
    app.buttons["Anhängen"].tap()
    XCTAssertTrue(app.buttons["Fotos"].waitForExistence(timeout: 3))
    foto("plus")
    app.buttons["Fotos"].tap()
    Thread.sleep(forTimeInterval: 2)
    foto("fotos")
  }

  func testEinstellungen() {
    starten()
    app.buttons["Menü"].tap()
    app.buttons["Einstellungen"].tap()
    XCTAssertTrue(app.buttons["Petrol"].waitForExistence(timeout: 5))
    app.buttons["Petrol"].tap()
    foto("akzent-petrol")
    let version = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Version'")).firstMatch
    app.swipeUp()
    version.press(forDuration: 1.4)
    XCTAssertTrue(app.navigationBars["Testseite"].waitForExistence(timeout: 3), "Langes Drücken öffnet die Testseite")
    app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Darstellung'")).firstMatch.tap()
    XCTAssertTrue(app.navigationBars["Darstellung"].waitForExistence(timeout: 3))
    app.navigationBars["Darstellung"].buttons.firstMatch.tap()
    XCTAssertTrue(app.navigationBars["Testseite"].waitForExistence(timeout: 3))
    app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Alle Formelbefehle'")).firstMatch.tap()
    for _ in 0..<12 { app.swipeUp(velocity: .fast) }
    foto("formelliste-geblaettert")
  }

  /// Der Testchat muss aufgehen, auch beim zweiten Mal. Er blieb auf dem iPhone beim Ladekreis hängen.
  private func testchat(_ zusatz: [String] = []) {
    starten(zusatz)
    app.buttons["Menü"].tap()
    app.buttons["Einstellungen"].tap()
    XCTAssertTrue(app.buttons["Petrol"].waitForExistence(timeout: 5))
    app.swipeUp()
    app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Version'")).firstMatch.press(forDuration: 1.4)
    XCTAssertTrue(app.navigationBars["Testseite"].waitForExistence(timeout: 3))
    let oeffnen = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Testchat'")).firstMatch
    for _ in 0..<15 where !(oeffnen.exists && oeffnen.isHittable) { app.swipeUp() }
    let leer = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Schreib etwas zum Testen'")).firstMatch
    for mal in 1...3 {
      oeffnen.tap()
      XCTAssertTrue(leer.waitForExistence(timeout: 15), "Testchat geht auf, Versuch \(mal)")
      foto("testchat-\(mal)")
      guard leer.exists else { return }
      // Der Chat dahinter hat dieselben Knöpfe, deshalb nur die antippbaren.
      if mal == 2 {
        let felder = app.textViews.matching(identifier: "Nachricht").allElementsBoundByIndex
          + app.textFields.matching(identifier: "Nachricht").allElementsBoundByIndex
        guard let feld = felder.last(where: \.isHittable) else { return XCTFail("Kein Eingabefeld im Testchat") }
        feld.tap()
        feld.typeText("Hallo")
        let knopf = app.buttons.matching(identifier: "Senden").allElementsBoundByIndex.last(where: \.isHittable)
        knopf?.tap()
        XCTAssertTrue(app.buttons["Neu antworten"].waitForExistence(timeout: 40), "Testchat antwortet")
        foto("testchat-antwort")
      }
      app.buttons["Schließen"].firstMatch.tap()
      XCTAssertTrue(oeffnen.waitForExistence(timeout: 5))
      Thread.sleep(forTimeInterval: 1)
    }
  }

  func testTestchat() { testchat() }

  func testTestchatMitVorauslesen() { testchat(["-experiment.vorauslesen", "YES"]) }

  /// Das normale Modell lädt noch oder liest noch voraus: Der Testchat muss trotzdem aufgehen.
  func testTestchatWaehrendDesLadens() { testchat(["-test.traege", "laden"]) }

  func testTestchatWaehrendDesVorauslesens() { testchat(["-experiment.vorauslesen", "YES", "-test.traege", "lesen"]) }

  /// Der Gesamttest läuft durch und gibt seine Datei zum Teilen heraus.
  func testGesamttest() {
    starten()
    app.buttons["Menü"].tap()
    app.buttons["Einstellungen"].tap()
    XCTAssertTrue(app.buttons["Petrol"].waitForExistence(timeout: 5))
    app.swipeUp()
    app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Version'")).firstMatch.press(forDuration: 1.4)
    XCTAssertTrue(app.navigationBars["Testseite"].waitForExistence(timeout: 3))
    let weiter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Gesamttest'")).firstMatch
    for _ in 0..<15 where !(weiter.exists && weiter.isHittable) { app.swipeUp() }
    weiter.tap()
    let start = app.buttons["Test starten"]
    XCTAssertTrue(start.waitForExistence(timeout: 5))
    foto("gesamttest-vorher")
    for _ in 0..<5 where !start.isHittable { app.swipeUp() }
    start.tap()
    XCTAssertTrue(app.buttons["Abbrechen"].waitForExistence(timeout: 5))
    let zuletzt = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Zuletzt'")).firstMatch
    XCTAssertTrue(zuletzt.waitForExistence(timeout: 60), "Der jüngste Lauf steht da")
    sleep(20)
    foto("gesamttest-laeuft")
    XCTAssertTrue(start.waitForExistence(timeout: 300), "Der Test wird fertig")
    let teilen = app.buttons["Alles als Datei teilen"]
    for _ in 0..<8 where !(teilen.exists && teilen.isHittable) { app.swipeUp() }
    foto("gesamttest-fertig")
    teilen.tap()
    XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 10), "Das Teilen-Blatt geht auf")
  }

  /// Der Kerne-Test läuft durch und gibt seine Datei zum Teilen heraus.
  func testKerneTest() {
    starten()
    app.buttons["Menü"].tap()
    app.buttons["Einstellungen"].tap()
    XCTAssertTrue(app.buttons["Petrol"].waitForExistence(timeout: 5))
    app.swipeUp()
    app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Version'")).firstMatch.press(forDuration: 1.4)
    XCTAssertTrue(app.navigationBars["Testseite"].waitForExistence(timeout: 3))
    let weiter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Kerne-Test'")).firstMatch
    for _ in 0..<15 where !(weiter.exists && weiter.isHittable) { app.swipeUp() }
    weiter.tap()
    let start = app.buttons["Test starten"]
    XCTAssertTrue(start.waitForExistence(timeout: 5))
    start.tap()
    XCTAssertTrue(app.buttons["Abbrechen"].waitForExistence(timeout: 5))
    XCTAssertTrue(start.waitForExistence(timeout: 420), "Der Test wird fertig")
    let teilen = app.buttons["Alles als Datei teilen"]
    for _ in 0..<5 where !(teilen.exists && teilen.isHittable) { app.swipeUp() }
    foto("kerntest-fertig")
    teilen.tap()
    XCTAssertTrue(app.otherElements["ActivityListView"].waitForExistence(timeout: 10), "Das Teilen-Blatt geht auf")
    foto("kerntest-teilen")
  }

  /// Sehr große Schrift, wie sie Menschen mit schlechten Augen einstellen.
  func testGrosseSchrift() {
    starten(["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
    foto("gross-start")
    senden("Erklär mir den Satz des Pythagoras")
    foto("gross-antwort")
    app.buttons["Menü"].tap()
    foto("gross-leiste")
  }

  /// Die Prüfung von Apple: Kontrast, Beschriftung für VoiceOver, Größe der Tippflächen.
  func testBarrierefreiheit() throws {
    starten()
    func pruefen(_ seite: String) throws {
      try app.performAccessibilityAudit { fund in
        print("AUDIT \(seite): \(fund.auditType.rawValue) \(fund.compactDescription) | \(fund.element?.label ?? "") \(fund.element?.frame ?? .zero)")
        return true
      }
    }
    try pruefen("Start")
    senden("Erklär mir den Satz des Pythagoras")
    try pruefen("Antwort")
    app.buttons["Menü"].tap()
    try pruefen("Seitenleiste")
    app.buttons["Plugins"].tap()
    Thread.sleep(forTimeInterval: 1)
    try pruefen("Plugins")
  }
}
