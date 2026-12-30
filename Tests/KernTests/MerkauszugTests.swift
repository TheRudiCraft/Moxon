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

  func testFrageNenntDieListe() {
    XCTAssertTrue(Merkauszug.frage("Hallo", liste: []).contains("nichts"))
  }
}
