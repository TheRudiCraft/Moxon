// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import XCTest

@testable import Kern

final class StartstandTests: XCTestCase {
  private let ordner = FileManager.default.temporaryDirectory.appending(path: "start-test-\(UUID().uuidString)")

  override func tearDown() { try? FileManager.default.removeItem(at: ordner) }

  func testSchreibenUndLesen() {
    let stand = Startstand(ids: [2, 105, 9731], daten: [1, 2, 3, 255])
    let datei = ordner.appending(path: Startstand.name(kennung: "a", ids: stand.ids))
    stand.schreiben(datei, kennung: "a")
    XCTAssertEqual(Startstand.lesen(datei, kennung: "a", ids: stand.ids), stand)
    // Anderes Modell oder andere Anweisung: passt nicht.
    XCTAssertNil(Startstand.lesen(datei, kennung: "b", ids: stand.ids))
    XCTAssertNil(Startstand.lesen(datei, kennung: "a", ids: [2, 105]))
    XCTAssertNotEqual(Startstand.name(kennung: "a", ids: [2, 105]), Startstand.name(kennung: "a", ids: stand.ids))
    XCTAssertNotEqual(Startstand.name(kennung: "a", ids: stand.ids), Startstand.name(kennung: "b", ids: stand.ids))
  }

  func testChatSchreibenLesenLoeschen() {
    let chat = UUID()
    let datei = Chatstand.datei(chat: chat, modell: "m", in: ordner)
    Chatstand.schreiben(datei, kennung: "k", ids: [2, 7, -3, 9], daten: [1, 2, 3], ringStelle: 2, ring: [4, 5])
    let stand = Chatstand.lesen(datei, kennung: "k")
    XCTAssertEqual(stand?.ids, [2, 7, -3, 9])
    XCTAssertEqual(stand.map { [UInt8]($0.daten) }, [1, 2, 3])
    XCTAssertEqual(stand?.ringStelle, 2)
    XCTAssertEqual(stand.map { [UInt8]($0.ring) }, [4, 5])
    // Andere App-Version oder anderes Modell: passt nicht.
    XCTAssertNil(Chatstand.lesen(datei, kennung: "anders"))
    // Ohne Ring geht es auch, und Neues ersetzt das Alte.
    Chatstand.schreiben(datei, kennung: "k", ids: [2], daten: [8], ringStelle: nil, ring: [])
    XCTAssertEqual(Chatstand.lesen(datei, kennung: "k")?.ids, [2])
    XCTAssertNil(Chatstand.lesen(datei, kennung: "k")?.ringStelle)
    let anderer = Chatstand.datei(chat: UUID(), modell: "m", in: ordner)
    Chatstand.schreiben(anderer, kennung: "k", ids: [1], daten: [1], ringStelle: nil, ring: [])
    Chatstand.loeschen(chat: chat, in: ordner)
    Chatstand.warten()
    XCTAssertFalse(FileManager.default.fileExists(atPath: datei.path))
    XCTAssertTrue(FileManager.default.fileExists(atPath: anderer.path))
    // Wird die Antwort erst nach dem Löschen fertig, kommt die Datei nicht wieder.
    Chatstand.schreiben(datei, kennung: "k", ids: [1], daten: [1], ringStelle: nil, ring: [])
    Chatstand.warten()
    XCTAssertFalse(FileManager.default.fileExists(atPath: datei.path))
    Chatstand.alleLoeschen(in: ordner)
    Chatstand.warten()
    XCTAssertFalse(FileManager.default.fileExists(atPath: anderer.path))
  }

  func testChatsHaltenDiePlatzgrenze() throws {
    var dateien: [URL] = []
    for _ in 0..<4 {
      let datei = Chatstand.datei(chat: UUID(), modell: "m", in: ordner)
      Chatstand.schreiben(
        datei, kennung: "k", ids: [1], daten: [UInt8](repeating: 0, count: 1000), ringStelle: nil, ring: [],
        hoechstens: 2500)
      Chatstand.warten()
      dateien.append(datei)
      Thread.sleep(forTimeInterval: 0.02)
    }
    XCTAssertEqual(dateien.map { FileManager.default.fileExists(atPath: $0.path) }, [false, false, true, true])
  }

  func testKaputterChat() throws {
    let datei = ordner.appending(path: "x.bin")
    try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
    for inhalt in [Data(), Data("MXC1".utf8), Data("MXC1".utf8) + Data(repeating: 0xff, count: 40)] {
      try inhalt.write(to: datei)
      XCTAssertNil(Chatstand.lesen(datei, kennung: "k"))
    }
  }

  func testTageswechsel() {
    let utc = TimeZone(identifier: "UTC")!
    // Dienstag, 29. Dezember 2026, 12 Uhr.
    let start = Date(timeIntervalSince1970: 1_798_545_600)
    func nachricht(_ rolle: Nachricht.Rolle, tage: Double) -> Nachricht {
      var nachricht = Nachricht(rolle: rolle, text: "Hallo")
      nachricht.zeit = start.addingTimeInterval(tage * 86_400)
      return nachricht
    }
    let verlauf = [nachricht(.ich, tage: 0), nachricht(.ki, tage: 0), nachricht(.ich, tage: 1), nachricht(.ki, tage: 1)]
    let ergebnis = Tageswechsel.vermerken(verlauf, frage: nachricht(.ich, tage: 2), zeitzone: utc)
    XCTAssertEqual(ergebnis.beginn, start)
    XCTAssertEqual(
      ergebnis.verlauf.map(\.fuerKI),
      ["Hallo", "Hallo", "(Heute ist Mittwoch, 30. Dezember 2026.)\n\nHallo", "Hallo"])
    XCTAssertEqual(ergebnis.frage.fuerKI, "(Heute ist Donnerstag, 31. Dezember 2026.)\n\nHallo")
    XCTAssertEqual(ergebnis.frage.text, "Hallo")
    // Ein neuer Chat beginnt mit der Frage selbst.
    let neu = Tageswechsel.vermerken([], frage: nachricht(.ich, tage: 5), zeitzone: utc)
    XCTAssertNil(neu.frage.tagesvermerk)
    XCTAssertEqual(neu.beginn, start.addingTimeInterval(5 * 86_400))
  }

  func testKaputteDatei() throws {
    let datei = ordner.appending(path: "start-x.bin")
    try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
    try Data("kaputt".utf8).write(to: datei)
    XCTAssertNil(Startstand.lesen(datei, kennung: "a", ids: [1]))
  }

  func testAlteWerdenWeggeraeumt() throws {
    for nummer in 0..<(Startstand.hoechstens + 3) {
      let ids = [Int32(nummer)]
      Startstand(ids: ids, daten: [1]).schreiben(
        ordner.appending(path: Startstand.name(kennung: "a", ids: ids)), kennung: "a")
    }
    XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: ordner.path).count, Startstand.hoechstens)
  }
}

final class PauseTests: XCTestCase {
  func testPauseWartetBisZumWeiterUndLaesstSichAbbrechen() {
    let pause = Pause()
    pause.abwarten { false }  // ohne Pause sofort weiter

    pause.setzen(true)
    pause.abwarten { true }  // Stoppen geht auch in der Pause
    XCTAssertTrue(pause.an)

    let weiter = expectation(description: "läuft weiter")
    DispatchQueue.global().async {
      pause.abwarten { false }
      weiter.fulfill()
    }
    DispatchQueue.global().asyncAfter(deadline: .now() + 0.3) { pause.setzen(false) }
    wait(for: [weiter], timeout: 3)
  }
}
