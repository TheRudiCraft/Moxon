// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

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

  private func auftrag(_ frage: String, _ verlauf: [Nachricht] = [], anweisung: String = "y") -> Auftrag {
    Auftrag(chat: UUID(), verlauf: verlauf, frage: ich(frage), anweisung: anweisung)
  }

  func testKurzerVerlaufBleibtGanz() {
    let verlauf = (1...20).flatMap { [ich("Frage \($0)"), ki("Antwort \($0)")] }
    XCTAssertEqual(Gedaechtnis.behalten(auftrag("x", verlauf), kontext: Modell.klein.kontext), verlauf)
  }

  func testNachDemKuerzenIstNichtSofortWiederVoll() {
    let kontext = Modell.klein.kontext
    let anweisung = String(repeating: "x", count: 1100)
    let verlauf = (1...200).flatMap { _ in [ich("Wort"), ki(String(repeating: "Wort ", count: 60))] }
    let rest = Gedaechtnis.behalten(auftrag("Wort", verlauf, anweisung: anweisung), kontext: kontext)
    XCTAssertGreaterThan(rest.count, 10)
    XCTAssertLessThan(rest.count, verlauf.count)
    let belegt = rest.reduce(Gedaechtnis.schaetzung(anweisung)) { $0 + Gedaechtnis.schaetzung($1) }
    XCTAssertFalse(Gedaechtnis.istVoll(belegt: belegt, frage: ich("Wort"), kontext: kontext))
  }

  func testZuLangeFrage() {
    XCTAssertTrue(Gedaechtnis.fragePasst(auftrag("Hallo"), kontext: 6000))
    XCTAssertFalse(Gedaechtnis.fragePasst(auftrag(String(repeating: "Wort ", count: 2100)), kontext: 6000))
  }

  func testBilderUndDateienZaehlenMit() {
    var frage = ich("Was ist das?")
    let ohne = Gedaechtnis.schaetzung(frage)
    frage.anhaenge = [Anhang(art: .bild, name: "", ablage: "a.jpg")]
    XCTAssertEqual(Gedaechtnis.schaetzung(frage), ohne + Gedaechtnis.jeBild)
    frage.anhaenge[0].auszug = "Ein Hund"
    XCTAssertLessThan(Gedaechtnis.schaetzung(frage), ohne + Gedaechtnis.jeBild)
    XCTAssertTrue(frage.fuerKI.contains("Ein Hund"))
  }

  func testPlatzFuerWerkzeugWirdKleinerAberNieNull() {
    XCTAssertEqual(Gedaechtnis.platzFuerWerkzeug(belegt: 900, kontext: 8192), 9000)
    XCTAssertEqual(Gedaechtnis.platzFuerWerkzeug(belegt: 8000, kontext: 8192), 1200)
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
    XCTAssertFalse(fertig.contains("{"), fertig)
    XCTAssertFalse(fertig.contains("tools"))
    let mit = Anweisung.ausfuellen(
      vorlage, appName: "Testname", heute: Date(), werkzeuge: [Werkzeug(name: "a", erklaerung: "b")],
      eigene: " Nenn mich Leon. ")
    XCTAssertFalse(mit.contains("{"), mit)
    XCTAssertTrue(mit.contains("You have tools"))
    // Von ausgeschalteten Plugins darf nichts dastehen.
    XCTAssertFalse(mit.contains("websuche") || mit.contains("wetter"), mit)
    let suche = Anweisung.ausfuellen(vorlage, appName: "T", heute: Date(), werkzeuge: [Werkzeugliste.websuche])
    XCTAssertTrue(suche.contains("call to websuche") && !suche.contains("wetter"), suche)
    XCTAssertTrue(suche.contains("well-known facts, math,") && !suche.contains("rechner"), suche)
    let rechner = Anweisung.ausfuellen(vorlage, appName: "T", heute: Date(), werkzeuge: [Werkzeugliste.rechner])
    XCTAssertTrue(rechner.contains("call rechner") && !rechner.contains("math"), rechner)
    XCTAssertTrue(mit.hasSuffix("Nenn mich Leon."))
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

  /// Der Audioteil wird mit einem Byte abgeschaltet, alles andere in der Datei bleibt.
  func testAudioteilAbschalten() throws {
    func zahl(_ wert: UInt64, _ breite: Int) -> [UInt8] { (0..<breite).map { UInt8(truncatingIfNeeded: wert >> (8 * $0)) } }
    func text(_ s: String) -> [UInt8] { zahl(UInt64(s.utf8.count), 8) + Array(s.utf8) }
    var daten = Array("GGUF".utf8) + zahl(3, 4) + zahl(0, 8) + zahl(4, 8)
    daten += text("general.architecture") + zahl(8, 4) + text("clip")
    daten += text("tokenizer.liste") + zahl(9, 4) + zahl(8, 4) + zahl(2, 8) + text("a") + text("bcd")
    daten += text("clip.has_vision_encoder") + zahl(7, 4) + [1]
    daten += text("clip.has_audio_encoder") + zahl(7, 4) + [1]
    daten += [9, 9, 9]
    let datei = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: datei) }
    try Data(daten).write(to: datei)

    XCTAssertEqual(Bildteildatei.stelle(datei.path)?.wert, 1)
    XCTAssertTrue(Bildteildatei.ohneAudio(datei.path))
    XCTAssertFalse(Bildteildatei.ohneAudio(datei.path))
    var erwartet = daten
    erwartet[daten.count - 4] = 0
    XCTAssertEqual([UInt8](try Data(contentsOf: datei)), erwartet)

    try Data("keine GGUF".utf8).write(to: datei)
    XCTAssertFalse(Bildteildatei.ohneAudio(datei.path))
  }

  /// TensorFold bekommt nur die neue Frage, sein Denktext muss trotzdem sauber getrennt werden,
  /// auch wenn die Marken zerteilt ankommen.
  func testGedankenfilterTrenntZerteilteMarken() {
    var filter = Gedankenfilter()
    var ereignisse: [Ereignis] = []
    for stueck in ["<thi", "nk>\n\n</think>\n\n", "Hallo", " a <b> c <", "think>kurz</th", "ink>Ende <"] {
      ereignisse += filter.dazu(stueck)
    }
    ereignisse += filter.schluss()
    var (text, gedanken) = ("", "")
    for ereignis in ereignisse {
      if case .text(let neu) = ereignis { text += neu }
      if case .gedanke(let neu) = ereignis { gedanken += neu }
    }
    XCTAssertEqual(text, "Hallo a <b> c Ende <")
    XCTAssertEqual(gedanken, "kurz")
  }

  func testTensorFoldModelleSindNichtZurWahlFuerDieStufen() {
    XCTAssertEqual(Modell.Technik.allCases, [.llama, .mlx])
    let neu = Modell.versuche.filter { $0.tensorfold != nil }
    XCTAssertEqual(neu.count, 2)
    for modell in neu {
      // Gleiche Namen würden sich beim Laden überschreiben.
      XCTAssertEqual(Set(modell.dateien.map(\.name)).count, modell.dateien.count)
      XCTAssertTrue(modell.dateien.contains { $0.name == "tokenizer.json" })
      XCTAssertTrue(modell.dateien.allSatisfy { $0.sha256.count == 64 })
    }
  }

  /// Ein neues Versuchsmodell darf nicht heißen wie ein entferntes, sonst löscht die App seine Dateien.
  func testVersucheWerdenNichtWeggeraeumt() {
    let zwecke = Modell.versuche.compactMap(\.zweck)
    XCTAssertEqual(Set(zwecke).count, zwecke.count)
    XCTAssertEqual(Set(zwecke).intersection(Modell.entfernt), [])
  }

  /// Jede Datei braucht ihren eigenen Ordner und ihren eigenen Download-Namen.
  func testKeineZweiDownloadsUnterEinemNamen() {
    let stufen = Modell.Stufe.allCases.flatMap { stufe in Modell.Technik.allCases.map { stufe.modell($0) } }
    let alle = stufen + stufen.compactMap(\.bildteil) + [Modell.kleinQAT] + Modell.versuche
    // Die QAT-Fassung steht zweimal in der Liste, die App hat für sie nur ein Lager.
    let einmal = Dictionary((alle + alle.compactMap(\.hilfsmodell)).map { ($0.kennung, $0) }) { a, _ in a }.values
    XCTAssertEqual(einmal.filter { $0.zweck == "mtp" }.count, 4)
    let namen = Dictionary(grouping: einmal, by: \.lagerzusatz)
    XCTAssertEqual(namen.filter { $0.value.count > 1 }.mapValues { $0.map(\.name).sorted() }, [:])
    // So heißt der erste Download seit der ersten Fassung der App, ein laufender ginge sonst verloren.
    XCTAssertEqual(Modell.klein.lagerzusatz, "")
  }

  func testAngabenZumModell() {
    let alle = Modell.Stufe.allCases.flatMap { stufe in Modell.Technik.allCases.map { stufe.modell($0) } }
    for modell in alle + alle.compactMap(\.bildteil) {
    XCTAssertEqual(Set(modell.dateien.map(\.name)).count, modell.dateien.count)
    for datei in modell.dateien {
      XCTAssertEqual(modell.adresse(datei).host, "huggingface.co")
      XCTAssertEqual(modell.adresse(datei).lastPathComponent, datei.name)
      XCTAssertEqual(datei.sha256.count, 64)
    }
    }
    XCTAssertEqual(Set((alle + alle.compactMap(\.bildteil)).map(\.kennung)).count, 6)
    // Hängt an diesem Ordnernamen: das schon geladene Modell auf Leons iPhone.
    XCTAssertEqual(Modell.klein.kennung, "klein-238767527555")
  }
}

final class DenkenTests: XCTestCase {
  private let runde = [
    "Ich muss zuerst schauen, wie alt Ben ist, wenn Anna drei Jahre älter ist.",
    "Dann rechne ich beide Alter zusammen und vergleiche das mit der Summe.",
    "Moment, ich sollte das noch einmal ganz in Ruhe von vorne prüfen.",
  ].joined(separator: " ") + "\n"

  func testWiederholungWirdErkanntUndDieErsteRundeBleibt() {
    let anfang = "Die Frage ist klar.\n"
    XCTAssertNil(Schleife.davor(anfang + runde + runde))
    let stand = Schleife.davor(anfang + runde + runde + runde)
    XCTAssertEqual(stand?.trimmingCharacters(in: .whitespacesAndNewlines), (anfang + runde).trimmingCharacters(in: .whitespacesAndNewlines))
  }

  func testStotternWirdErkannt() {
    XCTAssertNotNil(Schleife.davor("Also " + String(repeating: "und so weiter ", count: 40)))
  }

  func testLangesDenkenIstKeineSchleife() {
    // Nachrechnen mit anderen Zahlen und immer gleichem Satzbau.
    let rechnen = (1...80).map { "Ich prüfe, ob \($0) mal \($0) kleiner als 7000 ist, und gehe dann weiter." }
    XCTAssertNil(Schleife.davor(rechnen.joined(separator: " ") + " "))
    XCTAssertNil(Schleife.davor("Hm, warte. Hm, warte. Hm, warte. "))
    XCTAssertNil(Schleife.davor(runde + "Jetzt ein neuer Ansatz mit einer Gleichung. " + runde + "Das passt. "))
  }

  func testWaechterErstZurueckDannAntworten() {
    var waechter = Denkwaechter()
    let gedanken = runde + runde + runde
    XCTAssertNil(waechter.pruefen(runde, jetzt: false, knapp: false))
    guard case .zurueck(let stand) = waechter.pruefen(gedanken, jetzt: false, knapp: false) else { return XCTFail() }
    XCTAssertTrue(waechter.anders)
    guard case .antworten(let schluss, .schleife) = waechter.pruefen(stand + "\n" + runde + runde, jetzt: false, knapp: false)
    else { return XCTFail() }
    XCTAssertTrue(schluss.hasSuffix(Denkwaechter.schlussSchleife))
    XCTAssertEqual(waechter.pruefen("x", jetzt: true, knapp: false), .antworten("x", .vonDir))
    XCTAssertEqual(waechter.pruefen("x", jetzt: false, knapp: true), .antworten("x" + Denkwaechter.schlussVoll, .kontextVoll))
  }
}

final class KerntestTests: XCTestCase {
  func testJedeEinstellungGleichOftUndAbwechselnd() {
    for alle in [false, true] {
      let einstellungen = Kerntest.einstellungen(alle: alle)
      XCTAssertEqual(einstellungen.count, alle ? 12 : 6)
      let folge = Kerntest.reihenfolge(alle: alle)
      XCTAssertEqual(folge.count, einstellungen.count * Kerntest.runden)
      for einstellung in einstellungen {
        XCTAssertEqual(folge.filter { $0.einstellung == einstellung }.count, Kerntest.runden)
      }
      let erste = (0..<Kerntest.runden).map { folge[$0 * einstellungen.count].einstellung }
      XCTAssertEqual(Set(erste).count, Kerntest.runden)
    }
  }

  func testGrosserTestWirdErkanntUndDateiEnthaeltAlles() {
    let folge = Kerntest.reihenfolge(alle: true)
    var laeufe = folge.map {
      Kerntest.Lauf(einstellung: $0.einstellung, runde: $0.runde, schreiben: 10, antwort: "Ein Motor", messung: "10 Token/s")
    }
    XCTAssertTrue(Kerntest.alleStufen(Array(laeufe.prefix(1))))
    XCTAssertEqual(Kerntest.zeilen(laeufe).count, 12)
    XCTAssertEqual(Kerntest.fazit(Array(laeufe.dropLast())), "Noch nicht alle Läufe fertig.")
    XCTAssertTrue(Kerntest.fazit(laeufe).contains("Kein klarer Sieger"))
    laeufe[0].antwort = "Erste Antwort"
    let pruefung = Kerntest.Pruefung(
      genauigkeit: .fuenf, name: "Rechnen", frage: Tempotest.zugfrage, antwort: "Um 10:17 Uhr")
    let datei = Kerntest.datei(kopf: "Kopf", laeufe, [pruefung])
    for stueck in ["Kopf", "[5 Bit]", "Um 10:17 Uhr", "Erste Antwort", "Zahlen merken", "2 Kerne, Voll, Runde 1"] {
      XCTAssertTrue(datei.contains(stueck), stueck)
    }
  }

  func testSiegerNurOhneUeberschneidung() {
    func laeufe(_ tempo: (Kerntest.Einstellung, Int) -> Double) -> [Kerntest.Lauf] {
      Kerntest.reihenfolge(alle: false).map {
        Kerntest.Lauf(einstellung: $0.einstellung, runde: $0.runde, schreiben: tempo($0.einstellung, $0.runde), lesen: 50)
      }
    }
    let klar = laeufe { einstellung, runde in einstellung.kerne == 4 && einstellung.genauigkeit == .acht ? 25 : 15 + Double(runde) }
    XCTAssertTrue(Kerntest.fazit(klar).contains("Klar vorn"))
    XCTAssertTrue(Kerntest.fazit(klar).contains("4 Kerne, 8 Bit"))
    let knapp = laeufe { einstellung, runde in Double(einstellung.kerne) / 10 + Double(runde) }
    XCTAssertTrue(Kerntest.fazit(knapp).contains("Kein klarer Sieger"))
    XCTAssertEqual(Kerntest.fazit(Array(klar.dropLast())), "Noch nicht alle Läufe fertig.")
    XCTAssertEqual(Kerntest.zeilen(klar).count, 6)
  }
}

final class MTPtestTests: XCTestCase {
  private func laeufe(_ anzahl: Int, heissAb: Int, _ tempo: (Bool, Int) -> Double) -> [MTPtest.Lauf] {
    (0..<anzahl).map { stelle in
      let mit = MTPtest.mit(stelle)
      return MTPtest.Lauf(
        mit: mit, zustand: stelle >= heissAb ? .heiss : .kuehl, schreiben: tempo(mit, stelle), geraten: mit ? 100 : 0,
        getroffen: mit ? 60 : 0)
    }
  }

  func testMitUndOhneWechselnAb() {
    XCTAssertEqual((0..<8).map(MTPtest.mit), [false, true, true, false, false, true, true, false])
  }

  func testLaeuftBisBeideOftGenugHeissWaren() {
    var bisher: [MTPtest.Lauf] = []
    while MTPtest.weiter(bisher, .erklaeren) { bisher = laeufe(bisher.count + 1, heissAb: 4) { _, _ in 20 } }
    XCTAssertEqual(bisher.count, 12)
    for aufgabe in MTPtest.Aufgabe.allCases {
      XCTAssertTrue(MTPtest.weiter(laeufe(aufgabe.hoechstens - 1, heissAb: 99) { _, _ in 20 }, aufgabe))
      XCTAssertFalse(MTPtest.weiter(laeufe(aufgabe.hoechstens, heissAb: 99) { _, _ in 20 }, aufgabe))
    }
    var kaputt = laeufe(2, heissAb: 0) { _, _ in 20 }
    kaputt[0].fehler = "nein"
    XCTAssertTrue(MTPtest.weiter(kaputt, .rechnen))
    kaputt[1].fehler = "nein"
    XCTAssertFalse(MTPtest.weiter(kaputt, .rechnen))
  }

  func testFazitZaehltNurHeiss() {
    // Kühl ist MTP hier langsamer, heiß schneller.
    let klar = laeufe(12, heissAb: 4) { mit, stelle in (mit == (stelle >= 4) ? 25 : 18) + Double(stelle % 2) * 0.1 }
    XCTAssertTrue(MTPtest.fazit(klar).contains("schneller"), MTPtest.fazit(klar))
    XCTAssertTrue(MTPtest.fazit(klar).contains("Das ist sicher"))
    let knapp = laeufe(12, heissAb: 4) { _, stelle in 20 + Double(stelle) }
    XCTAssertTrue(MTPtest.fazit(knapp).contains("überschneiden sich."))
    XCTAssertTrue(MTPtest.fazit(laeufe(8, heissAb: 4) { _, _ in 20 }).contains("zu wenige"))
    XCTAssertTrue(MTPtest.fazit(laeufe(4, heissAb: 99) { _, _ in 20 }).contains("Noch keine"))
    var warm = klar
    for stelle in warm.indices where warm[stelle].zustand == .heiss { warm[stelle].zustand = .warm }
    XCTAssertTrue(MTPtest.fazit(warm).hasPrefix("Leicht warm"), MTPtest.fazit(warm))
    XCTAssertEqual(MTPtest.zeilen(klar).map(\.name), ["kühl, ohne", "kühl, mit", "heiß, ohne", "heiß, mit"])
    XCTAssertEqual(MTPtest.zeilen(klar)[1].richtig, 0.6)
    XCTAssertNil(MTPtest.zeilen(klar)[0].richtig)
  }
}
