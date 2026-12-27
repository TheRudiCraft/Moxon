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

  /// Ein neues Versuchsmodell darf nicht heißen wie ein entferntes, sonst löscht die App seine Dateien.
  func testVersucheWerdenNichtWeggeraeumt() {
    let zwecke = Modell.versuche.compactMap(\.zweck)
    XCTAssertEqual(Set(zwecke).count, zwecke.count)
    XCTAssertEqual(Set(zwecke).intersection(Modell.entfernt), [])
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
    let folge = Kerntest.reihenfolge()
    XCTAssertEqual(folge.count, Kerntest.einstellungen.count * Kerntest.runden)
    for einstellung in Kerntest.einstellungen {
      XCTAssertEqual(folge.filter { $0.einstellung == einstellung }.count, Kerntest.runden)
    }
    let erste = (0..<Kerntest.runden).map { folge[$0 * Kerntest.einstellungen.count].einstellung }
    XCTAssertEqual(Set(erste).count, Kerntest.runden)
  }

  func testSiegerNurOhneUeberschneidung() {
    func laeufe(_ tempo: (Kerntest.Einstellung, Int) -> Double) -> [Kerntest.Lauf] {
      Kerntest.reihenfolge().map {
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

final class HarmonieTests: XCTestCase {
  private let art = Modell.versuche.first { $0.zweck == "gptoss" }!.chatml!

  func testGespraechWieDieVorlage() {
    var auftrag = Auftrag(chat: UUID(), frage: Nachricht(rolle: .ich, text: "Und jetzt?"), anweisung: "Sei nett.")
    auftrag.denken = true
    auftrag.denkstufe = .mittel
    let verlauf = [Nachricht(rolle: .ich, text: "Hallo"), Nachricht(rolle: .ki, text: "Hi.")]
    let heute = Calendar(identifier: .gregorian).date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 12))!
    let gebaut = Chatml.gespraech(auftrag, verlauf: verlauf, art: art, anfang: "<BOS>", heute: heute)
    let roh = gebaut.teile.map {
      switch $0 {
      case .steuer(let t), .text(let t), .bild(let t): t
      }
    }.joined()
    XCTAssertEqual(
      roh,
      "<|start|>system<|message|>You are a helpful assistant.\nKnowledge cutoff: 2024-06\nCurrent date: 2026-12-07\n\n"
        + "Reasoning: medium\n\n# Valid channels: analysis, commentary, final. Channel must be included for every message.<|end|>"
        + "<|start|>developer<|message|># Instructions\n\nSei nett.\n\n<|end|>"
        + "<|start|>user<|message|>Hallo<|end|><|start|>assistant<|channel|>final<|message|>Hi.<|end|>"
        + "<|start|>user<|message|>Und jetzt?<|end|><|start|>assistant")
    XCTAssertEqual(gebaut.marke, gebaut.teile.count)
  }

  func testDenkenLaesstSichNichtAbschalten() {
    XCTAssertTrue(art.denktImmer)
    XCTAssertFalse(art.schaltbar)
  }

  /// Zeichen und Text gemischt, zurück kommen Gedanken und Antwort.
  private func lesen(_ folge: [String], mittendrin: Bool = false, denkt: Bool = false) -> (String, String, Bool) {
    var kanaele = Harmonie(mittendrin: mittendrin, denkt: denkt)
    var (gedanken, antwort, denkt, schluss) = ("", "", denkt, false)
    for stueck in folge {
      if let zeichen = Harmonie.Zeichen(rawValue: stueck) {
        switch kanaele.steuer(zeichen) {
        case .inhalt(let neu): denkt = neu
        case .schluss: schluss = true
        case .weiter: break
        }
      } else if kanaele.inhalt(Array(stueck.utf8)) {
        if denkt { gedanken += stueck } else { antwort += stueck }
      }
    }
    return (gedanken, antwort, schluss)
  }

  func testKanaeleTrennen() {
    let (gedanken, antwort, schluss) = lesen([
      "<|channel|>", "analysis", "<|message|>", "Kurz ", "überlegen.", "<|end|>", "<|start|>", "assistant",
      "<|channel|>", "final", "<|message|>", "Ja.",
    ])
    XCTAssertEqual(gedanken, "Kurz überlegen.")
    XCTAssertEqual(antwort, "Ja.")
    XCTAssertFalse(schluss)
  }

  func testEndeNachDerAntwortIstSchluss() {
    XCTAssertTrue(lesen(["<|channel|>", "final", "<|message|>", "Ja.", "<|end|>"]).2)
    XCTAssertEqual(lesen(["Weiter gedacht.", "<|end|>"], mittendrin: true, denkt: true).0, "Weiter gedacht.")
    XCTAssertEqual(lesen(["Gleich."], mittendrin: true).1, "Gleich.")
  }
}
