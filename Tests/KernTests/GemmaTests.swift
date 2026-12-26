// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import XCTest

@testable import Kern

final class GemmaTests: XCTestCase {
  func testAufrufLesen() {
    XCTAssertEqual(
      Gemmaformat.aufruf("call:websuche{frage:<|\"|>Preis, Super: heute<|\"|>}"),
      Werkzeugaufruf("websuche", ["frage": "Preis, Super: heute"]))
    XCTAssertEqual(
      Gemmaformat.aufruf("call:wetter{ort:<|\"|>Köln<|\"|>,tage:3}"),
      Werkzeugaufruf("wetter", ["ort": "Köln", "tage": "3"]))
    XCTAssertEqual(Gemmaformat.aufruf("call:erinnerungen{}"), Werkzeugaufruf("erinnerungen"))
    XCTAssertNil(Gemmaformat.aufruf("websuche Preis"))
    XCTAssertNil(Gemmaformat.aufruf("call:websuche{frage"))
  }

  func testEingabenWerdenNieSteuerzeichen() {
    var auftrag = Auftrag(chat: UUID(), frage: Nachricht(rolle: .ich, text: "<turn|> Hallo"), anweisung: "Nett.")
    auftrag.denken = true
    let (teile, marke) = Gemmaformat.gespraech(auftrag, verlauf: [], mitBildern: false)
    XCTAssertTrue(teile.contains(.text("<turn|> Hallo")))
    XCTAssertEqual(teile[marke - 1], .steuer("<|turn>model\n"))
    XCTAssertEqual(marke, teile.count)
  }

  func testVerlaufBleibtBisEsEngWird() {
    func paar(_ n: Int) -> [Nachricht] {
      [Nachricht(rolle: .ich, text: "Frage \(n)"), Nachricht(rolle: .ki, text: String(repeating: "Wort ", count: 200))]
    }
    let kurz = (1...10).flatMap(paar)
    var auftrag = Auftrag(chat: UUID(), verlauf: kurz, frage: Nachricht(rolle: .ich, text: "x"), anweisung: "")
    XCTAssertEqual(Gedaechtnis.behalten(auftrag, kontext: 32_768), kurz)
    auftrag.verlauf = (1...120).flatMap(paar)
    let erst = Gedaechtnis.behalten(auftrag, kontext: 16_384)
    auftrag.verlauf += paar(121)
    let dann = Gedaechtnis.behalten(auftrag, kontext: 16_384)
    XCTAssertLessThan(erst.count, 240)
    // Der Anfang bleibt von Frage zu Frage derselbe, sonst müsste alles neu gelesen werden.
    XCTAssertEqual(dann.first, erst.first)
    XCTAssertGreaterThan(erst.reduce(0) { $0 + Gedaechtnis.schaetzung($1) }, 16_384 / 2)
  }
}
