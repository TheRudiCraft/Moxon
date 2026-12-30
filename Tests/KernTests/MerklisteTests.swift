// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import XCTest

@testable import Kern

final class MerklisteTests: XCTestCase {
  func testMerkenNummeriertUndVergisst() {
    var liste = Merkliste()
    guard case .gemerkt(let eins) = liste.merken("Heißt Leon") else { return XCTFail() }
    guard case .gemerkt(let zwei) = liste.merken("Mag Kaffee") else { return XCTFail() }
    XCTAssertEqual([eins.id, zwei.id], [1, 2])
    XCTAssertNotNil(liste.vergessen(1))
    XCTAssertNil(liste.vergessen(1))
    // Nummern werden nicht neu vergeben.
    guard case .gemerkt(let drei) = liste.merken("Hat eine Katze") else { return XCTFail() }
    XCTAssertEqual(drei.id, 3)
  }

  func testDoppeltesLeeresUndVolles() {
    var liste = Merkliste()
    _ = liste.merken("Mag Kaffee.")
    guard case .schonBekannt = liste.merken("  mag KAFFEE ") else { return XCTFail() }
    XCTAssertEqual(liste.merken(" \n "), .leer)
    for i in 0..<20 { _ = liste.merken("\(i) " + String(repeating: "x", count: 190)) }
    XCTAssertEqual(liste.merken(String(repeating: "y", count: 200)), .voll)
    XCTAssertLessThanOrEqual(liste.eintraege.reduce(0) { $0 + $1.text.count }, Merkliste.hoechstensZeichen)
  }

  func testEineZeileOhneSteuerzeichen() {
    XCTAssertEqual(Merkliste.gesaeubert("a\nb\u{0007}  c"), "a b c")
  }

  func testAbsatzNurMitBekanntenUndVorhandenen() {
    var liste = Merkliste()
    _ = liste.merken("A")
    _ = liste.merken("B")
    _ = liste.merken("C")
    XCTAssertNil(liste.absatz([]))
    XCTAssertTrue(liste.absatz([1, 2])!.hasSuffix("1. A\n2. B"))
    liste.vergessen(1)
    XCTAssertTrue(liste.absatz([1, 2])!.hasSuffix(":\n2. B"))
  }

  func testDateiHinUndZurueck() throws {
    let datei = URL.temporaryDirectory.appending(path: UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: datei) }
    var liste = Merkliste()
    _ = liste.merken("Wohnt in Kiel")
    try liste.sichern(datei)
    XCTAssertEqual(Merkliste.laden(datei), liste)
    XCTAssertEqual(Merkliste.laden(URL(filePath: "/gibtsnicht")), Merkliste())
  }
}
