// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import XCTest

@testable import Kern

final class AnweisungMerkenTests: XCTestCase {
  func testGemerktesStehtHinten() {
    let ohne = Anweisung.ausfuellen("Hallo.", appName: "M", heute: Date())
    XCTAssertEqual(ohne, "Hallo.")
    let mit = Anweisung.ausfuellen("Hallo.", appName: "M", heute: Date(), eigene: "Kurz", gemerkt: "Liste")
    XCTAssertTrue(mit.hasPrefix("Hallo.\n\nListe\n\nDas wünscht sich"))
  }
}
