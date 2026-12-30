// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import XCTest

@testable import Kern

final class AnweisungMerkenTests: XCTestCase {
  func testGemerktesNurMitWerkzeug() {
    let vorlage = "Hallo.{MIT_MERKEN} Call merken.{/MIT_MERKEN}"
    let ohne = Anweisung.ausfuellen(vorlage, appName: "M", heute: Date(), gemerkt: "Liste")
    XCTAssertEqual(ohne, "Hallo.")
    let mit = Anweisung.ausfuellen(
      vorlage, appName: "M", heute: Date(), werkzeuge: [Werkzeugliste.merken], eigene: "Kurz", gemerkt: "Liste")
    XCTAssertTrue(mit.hasPrefix("Hallo. Call merken.\n\nListe\n\nDas wünscht sich"))
  }
}
