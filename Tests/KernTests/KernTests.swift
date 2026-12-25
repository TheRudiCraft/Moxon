import XCTest

@testable import Kern

final class StueckplanTests: XCTestCase {
  func testStueckeDeckenAlleDateienLueckenlosAb() {
    let dateien = Modell.klein.dateien
    let plan = Stueckplan(dateien: dateien.map(\.bytes))
    for nummer in dateien.indices {
      var naechstes: Int64 = 0
      for stueck in plan.stuecke where stueck.datei == nummer {
        XCTAssertEqual(stueck.anfang, naechstes)
        XCTAssertGreaterThan(stueck.laenge, 0)
        naechstes += stueck.laenge
      }
      XCTAssertEqual(naechstes, dateien[nummer].bytes)
    }
    XCTAssertEqual(plan.gesamt, Modell.klein.bytes)
  }

  func testBereiche() {
    let plan = Stueckplan(dateien: [40, 250, 200], groesse: 100)
    XCTAssertEqual(plan.stuecke.map(\.datei), [0, 1, 1, 1, 2, 2])
    XCTAssertEqual(plan.stuecke.map(\.istGanzeDatei), [true, false, false, false, false, false])
    XCTAssertEqual(plan.stuecke[1].bereich, "bytes=0-99")
    XCTAssertEqual(plan.stuecke[3].bereich, "bytes=200-249")
    XCTAssertEqual(plan.stuecke[5].bereich, "bytes=100-199")
  }

  func testFortsetzenMitGespeichertemStand() {
    var plan = Stueckplan(dateien: [40, 250], groesse: 100)
    plan.abhaken(3)
    let wieder = Stueckplan(dateien: [40, 250], groesse: 100, gespeichert: plan.daten)
    XCTAssertEqual(wieder, plan)
    XCTAssertEqual(wieder.fehlend, [0, 1, 2])
    XCTAssertEqual(wieder.fertigeBytes, 50)
    XCTAssertFalse(wieder.istVollstaendig)
  }

  func testUnpassenderGespeicherterStandWirdVerworfen() {
    let plan = Stueckplan(dateien: [250], groesse: 100, gespeichert: Data([1, 1]))
    XCTAssertEqual(plan.fehlend, [0, 1, 2])
  }

  func testGanzeDateienAbhakenUndVerwerfen() {
    var plan = Stueckplan(dateien: [40, 250], groesse: 100)
    plan.setzen(datei: 1, erledigt: true)
    XCTAssertEqual(plan.fehlend, [0])
    plan.setzen(datei: 0, erledigt: true)
    XCTAssertTrue(plan.istVollstaendig)
    XCTAssertEqual(plan.fertigeBytes, 290)
    plan.setzen(datei: 1, erledigt: false)
    XCTAssertEqual(plan.fehlend, [1, 2, 3])
  }
}

final class GedaechtnisTests: XCTestCase {
  private func ich(_ text: String) -> Nachricht { Nachricht(rolle: .ich, text: text) }
  private func ki(_ text: String, _ stand: Nachricht.Stand = .fertig) -> Nachricht {
    Nachricht(rolle: .ki, text: text, stand: stand)
  }

  func testBehaeltDieNeuestenPaareInReihenfolge() {
    let verlauf = [ich("alt"), ki("alt"), ich("mittel"), ki("mittel"), ich("neu"), ki("neu")]
    let bedarfZweierPaare = 2 * 9 + 2 * 10
    let rest = Gedaechtnis.letztePaare(verlauf, platz: bedarfZweierPaare)
    XCTAssertEqual(rest.map(\.text), ["mittel", "mittel", "neu", "neu"])
    XCTAssertEqual(rest.map(\.rolle), [.ich, .ki, .ich, .ki])
  }

  func testFrageOhneAntwortFaelltWeg() {
    let verlauf = [ich("a"), ki("", .gestoppt), ich("b"), ich("c"), ki("C"), ich("d"), ki("", .laeuft)]
    XCTAssertEqual(Gedaechtnis.letztePaare(verlauf, platz: 1000).map(\.text), ["c", "C"])
  }

  func testAngefangeneAntwortNachStoppBleibtErhalten() {
    let verlauf = [ich("a"), ki("halb", .gestoppt)]
    XCTAssertEqual(Gedaechtnis.letztePaare(verlauf, platz: 1000).map(\.text), ["a", "halb"])
  }

  func testKeinPlatz() {
    XCTAssertTrue(Gedaechtnis.letztePaare([ich("a"), ki("b")], platz: 5).isEmpty)
  }

  func testKurzerVerlaufBleibtGanz() {
    let verlauf = (1...20).flatMap { [ich("Frage \($0)"), ki("Antwort \($0)")] }
    XCTAssertEqual(
      Gedaechtnis.behalten(verlauf, frage: "x", anweisung: "y", kontext: Modell.klein.kontext), verlauf)
  }

  func testNachDemKuerzenIstNichtSofortWiederVoll() {
    let kontext = Modell.klein.kontext
    let anweisung = String(repeating: "x", count: 1100)
    let verlauf = (1...200).flatMap { _ in [ich("Wort"), ki(String(repeating: "Wort ", count: 60))] }
    let rest = Gedaechtnis.behalten(verlauf, frage: "Wort", anweisung: anweisung, kontext: kontext)
    XCTAssertGreaterThan(rest.count, 10)
    XCTAssertLessThan(rest.count, verlauf.count)
    let belegt = (rest.map(\.text) + [anweisung]).reduce(0) { $0 + Gedaechtnis.schaetzung($1) }
    XCTAssertFalse(Gedaechtnis.istVoll(belegt: belegt, frage: "Wort", kontext: kontext))
  }

  func testZuLangeFrage() {
    XCTAssertTrue(Gedaechtnis.fragePasst("Hallo", anweisung: "x", kontext: 6000))
    XCTAssertFalse(
      Gedaechtnis.fragePasst(String(repeating: "Wort ", count: 2000), anweisung: "x", kontext: 6000))
  }
}

final class SonstigeTests: XCTestCase {
  func testAnweisungHatKeinePlatzhalterMehr() throws {
    let pfad = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../App/Texte/Anweisung.txt")
    let vorlage = try String(contentsOf: pfad, encoding: .utf8)
    let fertig = Anweisung.ausfuellen(
      vorlage, appName: "Testname", heute: Date(timeIntervalSince1970: 1_798_185_600),
      zeitzone: TimeZone(identifier: "Europe/Berlin")!)
    XCTAssertFalse(fertig.contains("{"))
    XCTAssertTrue(fertig.hasPrefix("Du bist Testname,"))
    XCTAssertTrue(fertig.contains("Freitag, 25. Dezember 2026"), fertig)
  }

  func testTempo() {
    var messung = Antwortmessung(
      bisErstesWort: 0.3, schreibdauer: 2, token: 80, gelesen: 20, wiederverwendet: 100)
    XCTAssertEqual(messung.tokenProSekunde, 40)
    XCTAssertEqual(messung.gespraech, 200)
    messung.token = 1
    XCTAssertNil(messung.tokenProSekunde)
  }

  func testAngabenZumModell() {
    let modell = Modell.klein
    XCTAssertEqual(Set(modell.dateien.map(\.name)).count, modell.dateien.count)
    for datei in modell.dateien {
      XCTAssertEqual(modell.adresse(datei).host, "huggingface.co")
      XCTAssertEqual(modell.adresse(datei).lastPathComponent, datei.name)
      XCTAssertEqual(datei.sha256.count, 64)
    }
  }
}
