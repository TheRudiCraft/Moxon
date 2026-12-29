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
