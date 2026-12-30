// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import XCTest

@testable import Kern

final class VerdichtungTests: XCTestCase {
  /// Ab drei Vierteln des Speichers wird zusammengefasst, nicht vorher.
  func testSchwelleIstDreiViertel() {
    XCTAssertFalse(Verdichtung.braucht(belegt: 24_575, kontext: 32_768))
    XCTAssertTrue(Verdichtung.braucht(belegt: 24_576, kontext: 32_768))
  }

  /// Schnell fängt mit 32K an, das Flaggschiff mit 16K, beide dürfen vor der Antwort bis 32K.
  func testStandardJeModell() {
    XCTAssertEqual(Modell.kleinLlama.kontext, 32_768)
    XCTAssertEqual(Modell.mittelLlama.kontext, 16_384)
    XCTAssertEqual(Modell.mittelLlama.kontextBeiBedarf, 32_768)
  }

  /// Nach dem Nachwachsen wird auch ein kurzer Chat zusammengefasst.
  func testNachgewachsenFasstImmerZusammen() {
    XCTAssertTrue(Verdichtung.braucht(belegt: 100, kontext: 16_384, gewachsen: true))
    XCTAssertFalse(Verdichtung.braucht(belegt: 12_287, kontext: 16_384))
    XCTAssertTrue(Verdichtung.braucht(belegt: 12_288, kontext: 16_384))
  }

  /// Nach der Zusammenfassung zählen nur die Nachrichten danach.
  func testNurDasNachDerZusammenfassungZaehlt() {
    let eins = Nachricht(rolle: .ich, text: "eins")
    let zwei = Nachricht(rolle: .ki, text: "zwei")
    let drei = Nachricht(rolle: .ich, text: "drei")
    let stand = Verdichtung.stand([eins, zwei, drei], zusammenfassung: "Stand", bis: zwei.id)
    XCTAssertEqual(stand.text, "Stand")
    XCTAssertEqual(stand.offen, [drei])
  }

  /// Kommt die Stelle nicht mehr vor, etwa nach dem Bearbeiten, gilt keine Zusammenfassung.
  func testOhneGueltigeStelleGiltAlles() {
    let verlauf = [Nachricht(rolle: .ich, text: "eins")]
    let stand = Verdichtung.stand(verlauf, zusammenfassung: "Stand", bis: UUID())
    XCTAssertNil(stand.text)
    XCTAssertEqual(stand.offen, verlauf)
  }

  func testAnweisungTraegtDieZusammenfassung() {
    XCTAssertEqual(Verdichtung.anweisung("Grund", zusammenfassung: nil), "Grund")
    XCTAssertTrue(Verdichtung.anweisung("Grund", zusammenfassung: "Stand").contains("Stand"))
  }
}
