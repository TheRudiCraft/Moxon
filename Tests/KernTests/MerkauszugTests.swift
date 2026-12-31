// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import XCTest

@testable import Kern

final class MerkauszugTests: XCTestCase {
  func testNurDasFormat() {
    XCTAssertEqual(Merkauszug.lesen("NICHTS"), Merkauszug.Ergebnis())
    XCTAssertEqual(Merkauszug.lesen("Ich habe mir das gemerkt."), Merkauszug.Ergebnis())
    XCTAssertEqual(
      Merkauszug.lesen("MERKEN: Heißt Jana\n- merken: „Arbeitet als Pflegerin“\nVERGESSEN: 2, 3"),
      Merkauszug.Ergebnis(merken: ["Heißt Jana", "Arbeitet als Pflegerin"], vergessen: [2, 3]))
    XCTAssertEqual(Merkauszug.lesen("MERKEN: NICHTS"), Merkauszug.Ergebnis())
  }

  func testNurWennEsSichLohnt() {
    XCTAssertTrue(Merkauszug.lohntSich("Ich heiße Jana."))
    XCTAssertTrue(Merkauszug.lohntSich("Merk dir: Kein Fisch."))
    XCTAssertFalse(Merkauszug.lohntSich("Warum ist der Himmel blau?"))
    XCTAssertFalse(Merkauszug.lohntSich("Was sind 17 mal 24?"))
  }

  func testLoeschen() {
    XCTAssertTrue(Merkauszug.klingtNachLoeschen("Vergiss, dass ich Vegetarier bin."))
    XCTAssertFalse(Merkauszug.klingtNachLoeschen("Ich heiße Jana."))
    var liste = Notizliste()
    _ = liste.merken("Wohnt in Kiel")
    XCTAssertTrue(Merkauszug.loeschfrage("x", liste: liste.eintraege).contains("1. Wohnt in Kiel"))
  }
}
