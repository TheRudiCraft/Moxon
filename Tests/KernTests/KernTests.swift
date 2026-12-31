// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import XCTest

@testable import Kern

final class StueckplanTests: XCTestCase {
  func testStueckeDeckenAlleDateienLueckenlosAb() {
    // Das Versuchsmodell mit den vielen Dateien.
    let modell = Modell.versuche.first { $0.tensorfold != nil }!
    let dateien = modell.dateien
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
    XCTAssertEqual(plan.gesamt, modell.bytes)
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
    XCTAssertEqual(Gedaechtnis.behalten(auftrag("x", verlauf), kontext: 8192), verlauf)
  }

  func testNachDemKuerzenIstNichtSofortWiederVoll() {
    let kontext = 8192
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
    // Beim Notfall bekommt jedes Modell genau einen der beiden Sätze.
    let flaggschiff = Anweisung.ausfuellen(vorlage, appName: "T", heute: Date(), notrufWoertlich: false)
    XCTAssertTrue(fertig.contains("„Ruf sofort den Notruf 112 an.“"), fertig)
    XCTAssertFalse(fertig.contains("sag gleich am Anfang"), fertig)
    XCTAssertTrue(flaggschiff.contains("sag gleich am Anfang") && !flaggschiff.contains("„Ruf sofort"), flaggschiff)
    XCTAssertFalse(flaggschiff.contains("{"), flaggschiff)
    XCTAssertTrue(Modell.Stufe.klein.modell.notrufWoertlich)
    XCTAssertFalse(Modell.Stufe.mittel.modell.notrufWoertlich)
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

  /// Kommen die Gedanken Token für Token, darf kein einzelnes Leerzeichen verloren gehen.
  func testGedankenBehaltenEinzelneLeerzeichen() {
    var filter = Gedankenfilter()
    var gedanken = ""
    for stueck in ["<think>", "\n", "für", " ", "270", " ", "km", "</think>", "Gut."] {
      for case .gedanke(let text) in filter.dazu(stueck) { gedanken += text }
    }
    XCTAssertEqual(gedanken, "für 270 km")
  }

  func testTensorFoldDateien() {
    let neu = Modell.versuche.filter { $0.tensorfold != nil }
    XCTAssertEqual(neu.count, 1)
    for modell in neu {
      // Gleiche Namen würden sich beim Laden überschreiben.
      XCTAssertEqual(Set(modell.dateien.map(\.name)).count, modell.dateien.count)
      XCTAssertTrue(modell.dateien.contains { $0.name == "tokenizer.json" })
      XCTAssertTrue(modell.dateien.allSatisfy { $0.sha256.count == 64 })
    }
  }

  /// Bolt teilt sich das Hilfsmodell mit dem Gemma, aus dem es stammt, und ist wie dieses eingestellt.
  func testBolt() {
    for (zweck, original) in [("bolt_e2b", Modell.kleinLlama), ("bolt_e4b", Modell.mittelLlama)] {
      let bolt = Modell.versuche.first { $0.zweck == zweck }!
      XCTAssertEqual(bolt.hilfsmodell?.kennung, original.hilfsmodell?.kennung)
      XCTAssertEqual(bolt.kontext, original.kontext)
      XCTAssertEqual(bolt.notrufWoertlich, original.notrufWoertlich)
      XCTAssertNil(bolt.chatml)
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
    let stufen = Modell.Stufe.allCases.map(\.modell)
    let alle = stufen + stufen.compactMap(\.bildteil) + Modell.versuche
    // Q4 und Q3 teilen sich ein Hilfsmodell, die App hat dafür nur ein Lager.
    let einmal = Dictionary((alle + alle.compactMap(\.hilfsmodell)).map { ($0.kennung, $0) }) { a, _ in a }.values
    XCTAssertEqual(einmal.filter { $0.zweck == "mtp" }.count, 2)
    let namen = Dictionary(grouping: einmal, by: \.lagerzusatz)
    XCTAssertEqual(namen.filter { $0.value.count > 1 }.mapValues { $0.map(\.name).sorted() }, [:])
    // Unter diesem Namen laufen die Downloads auf Leons iPhone, ein laufender ginge sonst verloren.
    XCTAssertEqual(stufen.map(\.lagerzusatz), [".llama", ".llama.mittel"])
  }

  func testAngabenZumModell() {
    let alle = Modell.Stufe.allCases.map(\.modell)
    for modell in alle + alle.compactMap(\.bildteil) {
    XCTAssertEqual(Set(modell.dateien.map(\.name)).count, modell.dateien.count)
    for datei in modell.dateien {
      XCTAssertEqual(modell.adresse(datei).host, "huggingface.co")
      XCTAssertEqual(modell.adresse(datei).lastPathComponent, datei.name)
      XCTAssertEqual(datei.sha256.count, 64)
    }
    }
    XCTAssertEqual(Set((alle + alle.compactMap(\.bildteil)).map(\.kennung)).count, 4)
    // Hängt an diesem Ordnernamen: das schon geladene Modell auf Leons iPhone.
    XCTAssertEqual(alle.map(\.kennung), ["klein-0314792d7f1f", "mittel-bfc15c382204"])
    // Beim Aufräumen der alten Ordner darf kein benutzter dabei sein.
    let benutzt = (alle + alle.compactMap(\.bildteil) + Modell.versuche).map(\.kennung)
    XCTAssertEqual(Set(benutzt).intersection(Modell.entfernteOrdner), [])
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
    for stueck in ["Kopf", "[5 Bit, FALSCH]", "Um 10:17 Uhr", "Erste Antwort", "Zahlen merken", "2 Kerne, Voll, Runde 1"] {
      XCTAssertTrue(datei.contains(stueck), stueck)
    }
  }

  func testZusammenfassTest() {
    // Das Gespräch selbst enthält jeden Fakt, sonst könnte ihn niemand finden.
    for kandidat in Zusammenfasstest.Kandidat.allCases {
      guard let zweck = kandidat.zweck else { continue }
      XCTAssertTrue(Modell.versuche.contains { $0.zweck == zweck }, zweck)
    }
    let alles = Zusammenfasstest.gespraechstext(Zusammenfasstest.verlauf)
    XCTAssertEqual(Zusammenfasstest.fehlend(alles), [])
    // Eine leere oder falsche Zusammenfassung findet nichts.
    XCTAssertEqual(Zusammenfasstest.fehlend("Es ging um eine Feier.").count, Zusammenfasstest.fakten.count)
    XCTAssertEqual(Zusammenfasstest.alteStaende("Termin 21. März, 24 Gäste, Budget 600 €, Zitronenkuchen."), [])
    XCTAssertEqual(
      Zusammenfasstest.alteStaende("Termin 14. März, 18 Gäste, 450 €, Schokotorte."),
      ["14. März", "18 Gäste", "450 €", "Schokotorte"])
    // Ein abgebrochener Lauf steht mit seinem Text in der Datei.
    let abgebrochen = Zusammenfasstest.Ergebnis(
      kandidat: .lfm3, name: "Probe", zusammenfassung: "immer im Kreis", fehler: "nicht fertig")
    XCTAssertTrue(Zusammenfasstest.datei(kopf: "Kopf", [abgebrochen]).contains("Probe, abgebrochen =====\nimmer im Kreis"))
    // Die Stücke für Apple sind klein genug und zusammen das ganze Gespräch.
    let stuecke = Zusammenfasstest.stuecke(hoechstens: 4500)
    XCTAssertGreaterThan(stuecke.count, 2)
    XCTAssertEqual(stuecke.joined(separator: "\n\n"), alles)
    XCTAssertTrue(stuecke.allSatisfy { $0.count < 5500 })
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

final class GesamttestTests: XCTestCase {
  func testWissensfragen() {
    let modelle = [Gesamttest.Modellangabe(kennung: "a", name: "A", denkweisen: [false, true], hatMTP: true)]
    var auswahl = Gesamttest.Auswahl()
    let ohne = Gesamttest.plan(modelle, auswahl, genauigkeit: .voll).count
    auswahl.wissen = true
    let mit = Gesamttest.plan(modelle, auswahl, genauigkeit: .voll)
    XCTAssertEqual(mit.count, ohne + Gesamttest.wissen.count)
    XCTAssertTrue(mit.suffix(Gesamttest.wissen.count).allSatisfy { !$0.denken && $0.mtp == false })
    XCTAssertEqual(Gesamttest.richtig("Seerosen", "Am 47. Tag."), true)
    XCTAssertEqual(Gesamttest.richtig("Seerosen", "Am 24. Tag."), false)
    XCTAssertEqual(Set((Gesamttest.aufgaben + Gesamttest.wissen).map(\.name)).count, 15)
  }

  func testAkkuVerbrauch() {
    let schritt = Gesamttest.Schritt(
      modell: "a", name: "A", aufgabe: "Rechnen", denken: false, mtp: nil, genauigkeit: .acht, runde: 1)
    func lauf(_ von: Int?, _ bis: Int?, laedt: Bool = false) -> Gesamttest.Lauf {
      var lauf = Gesamttest.Lauf(schritt: schritt)
      (lauf.akkuStart, lauf.akkuEnde, lauf.laedt) = (von, bis, laedt)
      return lauf
    }
    XCTAssertNil(Gesamttest.akku([lauf(nil, nil)]))
    XCTAssertEqual(
      Gesamttest.akku([lauf(80, 80), lauf(75, 70)]), "Akku: zu Beginn 80 %, jetzt 70 %, verbraucht 10 %.")
    XCTAssertEqual(
      Gesamttest.akku([lauf(80, 80, laedt: true)]), "Akku: Verbrauch unbekannt, zwischendurch geladen.")
    XCTAssertEqual(Gesamttest.akku([lauf(50, 50), lauf(65, 65)]), "Akku: Verbrauch unbekannt, zwischendurch geladen.")
  }

  private let zwei = [
    Gesamttest.Modellangabe(kennung: "a", name: "Gemma 4 E2B", denkweisen: [false, true], hatMTP: true),
    Gesamttest.Modellangabe(kennung: "b", name: "Bienenelfe", denkweisen: [false, true], hatMTP: false),
  ]

  func testPlanDecktAllesAbUndWechseltDieModelleAb() {
    let plan = Gesamttest.plan(zwei, .init(), genauigkeit: .vier)
    // Je Aufgabe und Denken: das Modell mit MTP zweimal, das andere einmal.
    XCTAssertEqual(plan.count, Gesamttest.aufgaben.count * 2 * 3)
    XCTAssertEqual(plan.prefix(3).map(\.modell), ["a", "a", "b"])
    XCTAssertEqual(plan.filter { $0.modell == "a" }.prefix(4).map(\.mtp), [false, true, true, false])
    XCTAssertEqual(Set(plan.map(\.genauigkeit)), [.vier])
    var auswahl = Gesamttest.Auswahl(denken: false, mtp: false, stufen: Modell.Genauigkeit.allCases, runden: 2)
    let klein = Gesamttest.plan(zwei, auswahl, genauigkeit: .vier)
    XCTAssertEqual(klein.count, Gesamttest.aufgaben.count * 2 * 4 * 2)
    XCTAssertFalse(klein.contains { $0.denken || $0.mtp == true })
    XCTAssertEqual(klein.last?.modell, klein.first?.modell)
    XCTAssertEqual(klein.last?.runde, 2)
    // Ein Modell, das immer denkt, läuft auch ohne den Schalter.
    auswahl.stufen = nil
    let immer = Gesamttest.Modellangabe(kennung: "c", name: "C", denkweisen: [true], hatMTP: false)
    XCTAssertEqual(Gesamttest.plan([immer], auswahl, genauigkeit: .voll).count, Gesamttest.aufgaben.count * 2)
    // Ohne wählbare Speicherstufen läuft ein Modell auch mit dem Schalter nur einmal je Aufgabe.
    let fest = Gesamttest.Modellangabe(kennung: "t", name: "T", denkweisen: [false], hatMTP: false, hatStufen: false)
    auswahl.stufen = Modell.Genauigkeit.allCases
    XCTAssertEqual(Gesamttest.plan([fest], auswahl, genauigkeit: .vier).count, Gesamttest.aufgaben.count * 2)
    XCTAssertEqual(Gesamttest.kurzname("Gemma 4 E2B QAT"), "E2B QAT")
    XCTAssertEqual(Gesamttest.kurzname("Bienenelfe Mini 12B (MoE, 0,65B aktiv)"), "Bienenelfe Mini 12B")
  }

  func testNeuestesStehtOben() {
    let plan = Gesamttest.plan(zwei, .init(), genauigkeit: .vier)
    let laeufe = plan.prefix(3).map { Gesamttest.Lauf(schritt: $0, tempo: 20, ende: "fertig", antwort: "nichts") }
    XCTAssertEqual(
      Gesamttest.zeilen(laeufe, neuesteZuerst: true).map(\.titel),
      ["Bienenelfe, ohne Denken", "E2B, ohne Denken, mit MTP", "E2B, ohne Denken, ohne MTP"])
    XCTAssertEqual(Gesamttest.zeilen(laeufe).map(\.titel).first, "Bienenelfe, ohne Denken")
    XCTAssertEqual(
      Gesamttest.zuletzt(laeufe[1]), "Zuletzt: E2B, Rechnen, ohne Denken, mit MTP, 4 Bit: 20,0 Token/s, falsch")
  }

  func testSpeicherstufenEinzelnWaehlbar() {
    var auswahl = Gesamttest.Auswahl(denken: false, mtp: false, stufen: [.vier, .voll])
    let plan = Gesamttest.plan(zwei, auswahl, genauigkeit: .acht)
    XCTAssertEqual(plan.count, Gesamttest.aufgaben.count * 2 * 2)
    XCTAssertEqual(plan.prefix(4).map(\.genauigkeit), [.voll, .voll, .vier, .vier])
    auswahl.stufen = []
    XCTAssertTrue(Gesamttest.plan(zwei, auswahl, genauigkeit: .acht).isEmpty)
  }

  /// Ein Stand aus Build 106 kannte noch den Schalter für alle Stufen.
  func testAelterStandBleibtLesbar() throws {
    let alt = #"{"denken":true,"mtp":true,"alleStufen":false,"runden":2}"#
    let auswahl = try JSONDecoder().decode(Gesamttest.Auswahl.self, from: Data(alt.utf8))
    XCTAssertNil(auswahl.stufen)
    XCTAssertEqual(auswahl.runden, 2)
  }

  func testWaermeInDerTabelle() {
    let plan = Gesamttest.plan(zwei, .init(), genauigkeit: .vier)
    func zeile(_ start: String, _ ende: String) -> Gesamttest.Zeile {
      Gesamttest.zeilen([Gesamttest.Lauf(schritt: plan[0], tempo: 20, waermeStart: start, waermeEnde: ende)])[0]
    }
    XCTAssertEqual(zeile("normal", "normal").waerme, "kühl")
    XCTAssertEqual(zeile("normal", "leicht warm").waerme, "warm")
    XCTAssertFalse(zeile("normal", "leicht warm").bremst)
    XCTAssertEqual(zeile("leicht warm", "heiß, iOS bremst").waerme, "heiß")
    XCTAssertTrue(zeile("leicht warm", "heiß, iOS bremst").bremst)
    XCTAssertEqual(zeile("heiß, macOS bremst", "leicht warm").waerme, "heiß")
    XCTAssertEqual(zeile("heiß, macOS bremst", "zu heiß").waerme, "zu heiß")
    XCTAssertEqual(zeile("", "").waerme, "-")
  }

  func testPruefbareAufgaben() {
    XCTAssertEqual(Gesamttest.richtig("Knobelei", "Der Ball kostet 0,05 €."), true)
    XCTAssertEqual(Gesamttest.richtig("Knobelei", "Also 5 Cent."), true)
    XCTAssertEqual(Gesamttest.richtig("Knobelei", "Der Ball kostet 10 Cent, der Schläger 1,05 € und 105 Cent."), false)
    XCTAssertEqual(Gesamttest.richtig("Rechnen", "10:17 Uhr, $205{,}71$ km"), true)
    XCTAssertNil(Gesamttest.richtig("Deutsch", "Sehr geehrte Damen und Herren"))
  }

  func testAuswertungUndDatei() {
    var stand = Gesamttest.Stand()
    stand.plan = Gesamttest.plan(zwei, .init(), genauigkeit: .vier)
    while !stand.fertig {
      stand.beginnen()
      let schritt = stand.plan[stand.laeufe.count]
      // Nur der erste Lauf ist kühl und viel schneller, er zählt nicht.
      let kuehl = stand.laeufe.isEmpty
      stand.eintragen(Gesamttest.Lauf(
        schritt: schritt, tempo: kuehl ? 99 : schritt.mtp == true ? 24 : 20, waermeStart: kuehl ? "normal" : "leicht warm",
        ende: "fertig", antwort: "Um 10:17 Uhr, 205,71 km", gedanken: "Ich überlege"))
    }
    let zeilen = Gesamttest.zeilen(stand.laeufe)
    XCTAssertEqual(zeilen.map(\.titel).filter { $0.hasPrefix("E2B") }.count, 4)
    let ohne = zeilen.first { $0.titel == "E2B, ohne Denken, ohne MTP" }
    XCTAssertEqual(ohne?.tempo, 20)
    XCTAssertEqual(ohne?.richtig, 1)
    XCTAssertEqual(ohne?.geprueft, 3)
    XCTAssertTrue(Gesamttest.mtpVergleich(stand.laeufe).contains("E2B, Rechnen, Denken: mit 24,0, ohne 20,0 Token/s (+20 %)"))
    let datei = Gesamttest.datei(kopf: "Kopf", stand)
    for stueck in ["Kopf", "MTP je Aufgabe", "Ich überlege", "205,71", "FALSCH", "selbst ansehen", "Bienenelfe"] {
      XCTAssertTrue(datei.contains(stueck), stueck)
    }
  }

  func testEinAbsturzWirdNachDemZweitenMalUebersprungen() {
    var stand = Gesamttest.Stand()
    stand.plan = Gesamttest.plan(zwei, .init(), genauigkeit: .vier)
    stand.beginnen()
    stand.aufraeumen()
    XCTAssertEqual(stand.laeufe.count, 0)
    stand.beginnen()
    stand.aufraeumen()
    XCTAssertEqual(stand.laeufe.count, 1)
    XCTAssertNotNil(stand.laeufe[0].fehler)
    XCTAssertNil(stand.laeufe[0].richtig)
  }
}
