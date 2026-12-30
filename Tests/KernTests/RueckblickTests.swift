// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import XCTest

@testable import Kern

final class RueckblickTests: XCTestCase {
  private func chat(_ titel: String, _ texte: [String], tage: Double = 1) -> Unterhaltung {
    var c = Unterhaltung()
    c.titel = titel
    c.nachrichten = texte.enumerated().map { Nachricht(rolle: $0.offset % 2 == 0 ? .ich : .ki, text: $0.element) }
    c.geaendert = Date().addingTimeInterval(-tage * 86_400)
    return c
  }

  func testFindetDenPassendenChatMitAntwort() {
    let chats = [
      chat("Urlaub", ["Wir wollen im Mai nach Italien.", "Schön, Florenz lohnt sich."], tage: 3),
      chat("Rezept", ["Wie macht man Lasagne?", "Schicht für Schicht."]),
    ]
    let text = Rueckblick.antwort("Was hatten wir zum Urlaub in Italien besprochen?", in: chats, zeichen: 4000)
    XCTAssertTrue(text.contains("Urlaub"))
    XCTAssertTrue(text.contains("Florenz"))
    XCTAssertFalse(text.contains("Lasagne"))
  }

  func testOhneTrefferDieTitelUndPrivatNie() {
    var geheim = chat("Geheim", ["Italien"])
    geheim.privat = true
    let text = Rueckblick.antwort("Italien", in: [geheim, chat("Rezept", ["Lasagne"])], zeichen: 4000)
    XCTAssertTrue(text.hasPrefix("Nichts gefunden."))
    XCTAssertTrue(text.contains("Rezept"))
    XCTAssertFalse(text.contains("Geheim"))
    XCTAssertEqual(Rueckblick.antwort("x", in: [], zeichen: 4000), "Es gibt noch keine früheren Chats.")
  }

  func testBleibtKurz() {
    let lang = String(repeating: "Italien und mehr. ", count: 500)
    let chats = (0..<6).map { chat("Chat \($0)", [lang, lang], tage: Double($0)) }
    XCTAssertLessThanOrEqual(Rueckblick.antwort("Italien", in: chats, zeichen: 2000).count, 2100)
  }
}
