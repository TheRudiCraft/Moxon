// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import XCTest

@testable import Kern

#if canImport(FoundationNetworking)
  import FoundationNetworking
#endif

final class LadestandTests: XCTestCase {
  /// KI, Bildteil und Hilfsmodell sehen in der App wie eine Sache aus.
  func testMehrereDateienSindEinStand() {
    XCTAssertEqual(Ladestand.gesamt([.bereit, .bereit, .bereit]), .bereit)
    XCTAssertEqual(Ladestand.gesamt([.fehlt, .fehlt, .fehlt]), .fehlt)
    XCTAssertEqual(Ladestand.gesamt([.bereit, .laedt, .bereit]), .laedt)
    XCTAssertEqual(Ladestand.gesamt([.pausiert, .laedt, .fehlt]), .laedt)
    XCTAssertEqual(Ladestand.gesamt([.prueft, .bereit, .fehlt]), .prueft)
    // Die KI ist da, der Bildteil fehlt: Es geht mit "Weiter" weiter.
    XCTAssertEqual(Ladestand.gesamt([.bereit, .fehlt, .bereit]), .pausiert)
    XCTAssertEqual(Ladestand.gesamt([.pausiert, .fehlt, .fehlt]), .pausiert)
  }
}

/// Lässt den echten Lader gegen einen kleinen Server laufen (Tests/testserver.py).
final class LaderTests: XCTestCase {
  private var ordner: URL!
  /// Eine kleine Datei am Stück und eine große in elf Stücken.
  private let inhalte = [4_000, 1_050_000].map { Data((0..<$0).map { _ in UInt8.random(in: 0...255) }) }
  private var gesamt: Int64 { Int64(inhalte.reduce(0) { $0 + $1.count }) }
  private var server: Process?

  override func setUpWithError() throws {
    ordner = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
    for (nummer, inhalt) in inhalte.enumerated() {
      try inhalt.write(to: ordner.appendingPathComponent("original\(nummer)"))
    }
  }

  override func tearDown() {
    server?.terminate()
    try? FileManager.default.removeItem(at: ordner)
  }

  /// `umleitung` nur dort abschalten, wo Aufgaben mittendrin abgebrochen werden: Die Netzwerk-
  /// bibliothek von Swift auf Linux stürzt ab, wenn man sie während einer Umleitung abbricht.
  private func adressen(_ art: String, umleitung: Bool = true) throws -> [URL] {
    let skript = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../testserver.py").standardized
    let prozess = Process()
    prozess.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    prozess.arguments = [
      "python3", skript.path, ordner.path, art,
    ]
    let ausgabe = Pipe()
    prozess.standardOutput = ausgabe
    try prozess.run()
    server?.terminate()
    server = prozess
    let port = String(decoding: ausgabe.fileHandleForReading.availableData, as: UTF8.self)
    return inhalte.indices.map {
      URL(string: "http://127.0.0.1:\(port.trimmingCharacters(in: .newlines))/\(umleitung ? "datei" : "cdn")/original\($0)")!
    }
  }

  private var teilordner: Teilordner {
    Teilordner(
      ordner: ordner.appendingPathComponent("teil"),
      dateien: inhalte.enumerated().map { .init(name: "datei\($0)", bytes: Int64($1.count), sha256: "") },
      stueckgroesse: 100_000)
  }

  private func geladen() throws -> [Data] {
    try inhalte.indices.map { try Data(contentsOf: teilordner.pfad($0)) }
  }

  private func lader(_ adressen: [URL], _ melden: @escaping @Sendable (Stuecklader.Ereignis) -> Void)
    -> Stuecklader
  {
    Stuecklader(
      adressen: adressen, kennung: "test", teilordner: teilordner, einstellungen: .default,
      wartezeit: 0, melden: melden)
  }

  private func ladeVollstaendig(_ art: String) throws {
    let fertig = expectation(description: "vollständig")
    let lader = lader(try adressen(art)) {
      if case .vollstaendig = $0 { fertig.fulfill() }
      if case .fehler(let grund) = $0 { XCTFail("\(grund)") }
    }
    lader.starten(mobilfunk: false)
    wait(for: [fertig], timeout: 20)
    XCTAssertEqual(try geladen(), inhalte)
  }

  func testLaedtUeberUmleitungInStuecken() throws { try ladeVollstaendig("gut") }

  func testUebersteht503UndAbgerisseneVerbindungen() throws { try ladeVollstaendig("wacklig") }

  func testGibtNachMehrerenVersuchenAuf() throws {
    for art in ["kaputt", "ganz"] {
      let fehler = expectation(description: art)
      let lader = lader(try adressen(art)) {
        if case .fehler(.abgebrochen) = $0 { fehler.fulfill() }
        if case .vollstaendig = $0 { XCTFail("darf nicht fertig werden") }
      }
      lader.starten(mobilfunk: false)
      wait(for: [fehler], timeout: 20)
    }
  }

  func testPauseUndNeustartDerAppLadenNurDenRest() throws {
    let ziel = try adressen("langsam", umleitung: false)
    let halb = expectation(description: "halb")
    halb.assertForOverFulfill = false
    let erster = lader(ziel) {
      if case .fortschritt(let bytes) = $0, bytes >= 300_000 { halb.fulfill() }
      if case .fehler(let grund) = $0 { XCTFail("\(grund)") }
    }
    erster.starten(mobilfunk: false)
    wait(for: [halb], timeout: 20)
    erster.pausieren()
    Thread.sleep(forTimeInterval: 0.4)
    let vorher = teilordner.plan().fertigeBytes
    XCTAssertGreaterThan(vorher, 0)
    XCTAssertLessThan(vorher, gesamt)
    Thread.sleep(forTimeInterval: 0.4)
    XCTAssertEqual(teilordner.plan().fertigeBytes, vorher, "in der Pause darf nichts weiterlaufen")

    // Neuer Lader auf derselben Teildatei, wie nach einem Neustart der App.
    let fertig = expectation(description: "Rest geladen")
    let zweiter = lader(ziel) {
      if case .fortschritt(let bytes) = $0 { XCTAssertGreaterThanOrEqual(bytes, vorher) }
      if case .vollstaendig = $0 { fertig.fulfill() }
    }
    XCTAssertEqual(zweiter.vorhandeneBytes, vorher)
    zweiter.starten(mobilfunk: false)
    wait(for: [fertig], timeout: 20)
    XCTAssertEqual(try geladen(), inhalte)
  }

  func testPauseUndSofortWeiter() throws {
    let fertig = expectation(description: "vollständig")
    let lader = lader(try adressen("gut", umleitung: false)) {
      if case .vollstaendig = $0 { fertig.fulfill() }
      if case .fehler(let grund) = $0 { XCTFail("\(grund)") }
    }
    lader.starten(mobilfunk: false)
    for _ in 0..<5 {
      Thread.sleep(forTimeInterval: 0.03)
      lader.pausieren()
      lader.starten(mobilfunk: true)
      lader.verlassen()
      lader.zurueck()
    }
    wait(for: [fertig], timeout: 20)
    XCTAssertEqual(try geladen(), inhalte)
  }

  func testVerwerfenFaengtVonVorneAn() throws {
    try ladeVollstaendig("gut")
    let lader = lader(try adressen("gut")) { _ in }
    lader.verwerfen()
    Thread.sleep(forTimeInterval: 0.3)
    XCTAssertEqual(lader.vorhandeneBytes, 0)
    XCTAssertFalse(FileManager.default.fileExists(atPath: teilordner.ordner.path))
  }

  func testLaedtNurWasNachDemImportFehlt() throws {
    // Die große Datei kommt aus der Dateien-App, die kleine aus dem Netz.
    try teilordner.anlegen()
    try inhalte[1].write(to: teilordner.pfad(1))
    let fertig = expectation(description: "vollständig")
    let lader = lader(try adressen("gut")) {
      if case .vollstaendig = $0 { fertig.fulfill() }
    }
    lader.setzen(dateien: [1], erledigt: true)
    Thread.sleep(forTimeInterval: 0.2)
    XCTAssertEqual(lader.vorhandeneBytes, Int64(inhalte[1].count))
    lader.starten(mobilfunk: false)
    wait(for: [fertig], timeout: 20)
    XCTAssertEqual(try geladen(), inhalte)
  }

  func testAbschliessenBenenntDenOrdnerUm() throws {
    try ladeVollstaendig("gut")
    let ziel = ordner.appendingPathComponent("fertig")
    try teilordner.abschliessen(als: ziel)
    XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: ziel.path).sorted(), ["datei0", "datei1"])
    XCTAssertEqual(teilordner.plan().fertigeBytes, 0)
  }
}
