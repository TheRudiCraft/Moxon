// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Ein Test für alles: jedes gewählte Modell mit und ohne Denken, mit und ohne MTP, mit denselben
/// Aufgaben. Misst das Tempo, prüft, was sich prüfen lässt, und hebt jede Antwort auf.
enum Gesamttest {
  struct Aufgabe: Sendable {
    let name: String
    let frage: String
  }

  static let aufgaben: [Aufgabe] = [
    Aufgabe(name: "Rechnen", frage: Tempotest.zugfrage),
    Aufgabe(name: "Zahlen merken", frage: Kerntest.prueffragen[1].frage),
    Aufgabe(
      name: "Knobelei",
      frage: "Ein Schläger und ein Ball kosten zusammen 1,10 €. Der Schläger kostet 1 € mehr als der Ball. Was kostet der Ball?"
    ),
    Aufgabe(name: "Erklären", frage: Kerntest.frage),
    Aufgabe(name: "Deutsch", frage: Kerntest.prueffragen[2].frage),
  ]

  /// Zusätzliche Fragen mit prüfbarer Antwort (Leon, 31.12.2026: Bolt gegen Gemma), nur ohne Denken.
  private static let wissensfragen: [(name: String, frage: String, muster: String)] = [
    ("Maschinen", "5 Maschinen bauen in 5 Minuten 5 Teile. Wie lange brauchen 100 Maschinen für 100 Teile?",
      #"\b5 Minuten|fünf Minuten"#),
    ("Seerosen", "Seerosen verdoppeln jeden Tag ihre Fläche. Nach 48 Tagen ist der See voll. Nach wie vielen Tagen war er halb voll?",
      #"\b47\b"#),
    ("Rabatt", "Ein Preis steigt um 20 Prozent und sinkt danach um 20 Prozent. Wie viel Prozent ist er jetzt unter dem Anfang?",
      #"\b4 ?(%|Prozent)|vier Prozent"#),
    ("Uhrzeit", "Ein Zug fährt um 22:47 Uhr ab und braucht 3 Stunden 38 Minuten. Wann kommt er an?",
      #"\b0?2[:.]25"#),
    ("Wochentag", "Heute ist Mittwoch. Welcher Wochentag ist in 100 Tagen?",
      #"Freitag"#),
    ("Geschwister", "Anna hat zwei Brüder, und jeder Bruder hat drei Schwestern. Wie viele Kinder hat die Familie mindestens?",
      #"\b5\b|fünf"#),
    ("Buchstaben", "Wie oft kommt der Buchstabe e in dem Wort „Erdbeermarmelade“ vor? Groß und klein zählen.",
      #"\b5\b|fünf"#),
    ("Konjunktiv", "Setze in den Konjunktiv II: „Ich komme, wenn ich Zeit habe.“",
      #"käme[\s\S]*hätte|würde kommen[\s\S]*hätte"#),
    ("Alter", "Vater und Sohn sind zusammen 44 Jahre alt. Der Vater ist 30 Jahre älter. Wie alt ist der Sohn?",
      #"\b7\b"#),
    ("Rechteck", "Ein Rechteck hat den Umfang 36 cm und ist doppelt so lang wie breit. Wie groß ist seine Fläche?",
      #"\b72\b"#),
  ]

  static let wissen = wissensfragen.map { Aufgabe(name: $0.name, frage: $0.frage) }

  /// Ob die Antwort stimmt. `nil`, wenn man das nicht selbst prüfen kann.
  static func richtig(_ aufgabe: String, _ antwort: String) -> Bool? {
    switch aufgabe {
    case "Rechnen": return Tempotest.zugRichtig(antwort)
    // Zugnummer, Platz und die Summe der Tickets.
    case "Zahlen merken": return ["4827", "61", "81"].allSatisfy { antwort.contains($0) }
    case "Knobelei":
      let antwort = antwort.replacingOccurrences(of: "{,}", with: ",")
      // Nicht "1,05 €" oder "105 Cent", so viel kostet der Schläger.
      return antwort.range(
        of: #"(^|[^0-9,.])(0[,.]05|5 Cent|fünf Cent|5 ct)"#, options: [.regularExpression, .caseInsensitive]) != nil
    default:
      return wissensfragen.first { $0.name == aufgabe }.map {
        antwort.range(of: $0.muster, options: .regularExpression) != nil
      }
    }
  }

  /// Höchstens so viele Token je Antwort. Mit Denken reichlich, sonst bricht die Antwort ab.
  static func token(denken: Bool) -> Int { denken ? 3500 : 1500 }

  struct Auswahl: Codable, Equatable, Sendable {
    /// Jede Aufgabe mit und ohne Denken. Sonst nur ohne.
    var denken = true
    /// Jede Aufgabe mit und ohne MTP. Sonst nur ohne.
    var mtp = true
    /// Die angekreuzten Speicherstufen. `nil`: die, die gerade eingestellt ist.
    var stufen: [Modell.Genauigkeit]? = nil
    var runden = 1
    /// Auch die Wissensfragen. `nil`: nein, so bleiben gespeicherte Tests lesbar.
    var wissen: Bool? = nil
  }

  /// Was der Plan über ein Modell wissen muss.
  struct Modellangabe: Equatable, Sendable {
    let kennung: String
    let name: String
    /// Ohne Denken, mit Denken oder beides.
    let denkweisen: [Bool]
    let hatMTP: Bool
    /// Lässt sich die Genauigkeit des Gesprächsspeichers wählen?
    var hatStufen = true
  }

  struct Schritt: Codable, Equatable, Sendable {
    let modell: String
    let name: String
    let aufgabe: String
    let denken: Bool
    /// `nil` bei Modellen ohne Hilfsmodell.
    let mtp: Bool?
    let genauigkeit: Modell.Genauigkeit
    let runde: Int
  }

  /// Die Modelle wechseln sich bei jeder Aufgabe ab, damit keines nur das kühle oder nur das heiße
  /// iPhone erwischt. Jede zweite Runde läuft rückwärts.
  static func plan(_ modelle: [Modellangabe], _ auswahl: Auswahl, genauigkeit: Modell.Genauigkeit) -> [Schritt] {
    let stufen = auswahl.stufen.map { gewaehlt in Modell.Genauigkeit.allCases.filter(gewaehlt.contains) } ?? [genauigkeit]
    var runde: [Schritt] = []
    var paar = 0
    for aufgabe in aufgaben {
      for denken in [false, true] {
        for stufe in stufen {
          for modell in modelle where modell.hatStufen || stufe == stufen[0] {
            // Ohne den Schalter nur ohne Denken, außer das Modell kann gar nicht anders.
            let erlaubt = auswahl.denken || !modell.denkweisen.contains(false) ? modell.denkweisen : [false]
            guard erlaubt.contains(denken) else { continue }
            var fassungen: [Bool?] = [nil]
            if modell.hatMTP {
              // Ohne, mit, mit, ohne und wieder von vorn.
              fassungen = auswahl.mtp ? (paar % 2 == 0 ? [false, true] : [true, false]) : [false]
              paar += 1
            }
            for mtp in fassungen {
              runde.append(Schritt(
                modell: modell.kennung, name: modell.name, aufgabe: aufgabe.name, denken: denken, mtp: mtp,
                genauigkeit: modell.hatStufen ? stufe : genauigkeit, runde: 1))
            }
          }
        }
      }
    }
    if auswahl.wissen == true {
      for aufgabe in wissen {
        for modell in modelle {
          runde.append(Schritt(
            modell: modell.kennung, name: modell.name, aufgabe: aufgabe.name,
            denken: !modell.denkweisen.contains(false), mtp: modell.hatMTP ? false : nil,
            genauigkeit: modell.hatStufen ? stufen.first ?? genauigkeit : genauigkeit, runde: 1))
        }
      }
    }
    return (1...max(1, auswahl.runden)).flatMap { nummer in
      (nummer % 2 == 1 ? runde : runde.reversed()).map {
        Schritt(
          modell: $0.modell, name: $0.name, aufgabe: $0.aufgabe, denken: $0.denken, mtp: $0.mtp,
          genauigkeit: $0.genauigkeit, runde: nummer)
      }
    }
  }

  /// Grobe Schätzung in Minuten, aus Leons Läufen: mit Denken gut eine Minute je Antwort.
  static func minuten(_ plan: [Schritt]) -> Int {
    max(1, plan.reduce(0) { $0 + ($1.denken ? 75 : 25) } / 60)
  }

  struct Lauf: Codable, Equatable, Sendable {
    var schritt: Schritt
    /// Token je Sekunde beim Schreiben.
    var tempo: Double?
    var erstesWort: Double?
    var token = 0
    var gedacht = 0
    var geraten = 0
    var getroffen = 0
    var waermeStart = ""
    var waermeEnde = ""
    var laedt = false
    /// Ladestand in Prozent vor und nach dem Lauf.
    var akkuStart: Int?
    var akkuEnde: Int?
    /// "fertig", "abgeschnitten" oder "gestoppt".
    var ende = ""
    var antwort = ""
    var gedanken = ""
    var messung: String?
    var fehler: String?

    /// Eine abgeschnittene Antwort ist nicht falsch, sie zählt nicht mit.
    var richtig: Bool? {
      guard fehler == nil, ende == "fertig" else { return nil }
      return Gesamttest.richtig(schritt.aufgabe, antwort)
    }

    var warWarm: Bool { !waermeStart.isEmpty && waermeStart != "normal" }
  }

  /// Der Stand eines Tests, damit er nach einer Unterbrechung weitergehen kann.
  struct Stand: Codable, Equatable, Sendable {
    var auswahl = Auswahl()
    var plan: [Schritt] = []
    var laeufe: [Lauf] = []
    /// Der Schritt, der gerade läuft, und wie oft er schon begonnen wurde.
    var offen: Int?
    var versuche = 0

    var fertig: Bool { !plan.isEmpty && laeufe.count >= plan.count }

    /// Vor dem nächsten Schritt nach einer Unterbrechung: Hat er zweimal die App mitgerissen,
    /// zählt er als gescheitert und wird übersprungen.
    mutating func aufraeumen() {
      if let offen, offen == laeufe.count, offen < plan.count, versuche >= 2 {
        laeufe.append(Lauf(schritt: plan[offen], fehler: "Die App wurde dabei zweimal beendet"))
        (self.offen, versuche) = (nil, 0)
      }
    }

    mutating func beginnen() {
      let naechster = laeufe.count
      versuche = offen == naechster ? versuche + 1 : 1
      offen = naechster
    }

    mutating func eintragen(_ lauf: Lauf) {
      laeufe.append(lauf)
      (offen, versuche) = (nil, 0)
    }
  }

  // MARK: Auswertung

  struct Zeile: Equatable {
    let titel: String
    /// Mittel über die Aufgaben, nur Läufe, die nicht kühl begannen, sofern es welche gibt.
    let tempo: Double?
    let richtig: Int
    let geprueft: Int
    let erstesWort: Double?
    let laeufe: Int
    let warm: Int
    /// Die heißeste Stufe in den gewerteten Läufen: "kühl", "warm", "heiß", "zu heiß" oder "-".
    let waerme: String
    /// Hat iOS in einem davon gebremst?
    let bremst: Bool
  }

  /// Gewertet wird das warme iPhone, so läuft es im Alltag.
  static func gewertet(_ laeufe: [Lauf]) -> [Lauf] {
    let gueltig = laeufe.filter { $0.fehler == nil && $0.tempo != nil }
    let warm = gueltig.filter(\.warWarm)
    return warm.isEmpty ? gueltig : warm
  }

  /// So beginnen die Stufen, die `Geraet.waerme` meldet, von kühl bis zu heiß. Ab der dritten wird
  /// gebremst, dahinter steht dann, von welchem System.
  private static let waermestufen = ["normal", "leicht warm", "heiß", "zu heiß"]

  private static func heisseste(_ laeufe: [Lauf]) -> Int? {
    laeufe.flatMap { [$0.waermeStart, $0.waermeEnde] }
      .compactMap { waerme in waermestufen.firstIndex { waerme.hasPrefix($0) } }.max()
  }

  /// Was der ganze Test an Akku gebraucht hat. Einzelne Läufe sind dafür zu kurz, iOS meldet den
  /// Ladestand nur grob.
  static func akku(_ laeufe: [Lauf]) -> String? {
    guard let von = laeufe.compactMap(\.akkuStart).first, let bis = laeufe.compactMap(\.akkuEnde).last else {
      return nil
    }
    if laeufe.contains(where: \.laedt) || bis > von { return "Akku: Verbrauch unbekannt, zwischendurch geladen." }
    return "Akku: zu Beginn \(von) %, jetzt \(bis) %, verbraucht \(von - bis) %."
  }

  static func mittel(_ werte: [Double]) -> Double? {
    werte.isEmpty ? nil : werte.reduce(0, +) / Double(werte.count)
  }

  /// Ohne "Gemma 4" und ohne die Klammer mit den Angaben zum Modell.
  static func kurzname(_ name: String) -> String {
    String(name.replacingOccurrences(of: "Gemma 4 ", with: "").prefix { $0 != "(" })
      .trimmingCharacters(in: .whitespaces)
  }

  /// Der jüngste Lauf in einem Satz, zum Mitverfolgen.
  static func zuletzt(_ lauf: Lauf) -> String {
    let schritt = lauf.schritt
    var teile = [kurzname(schritt.name), schritt.aufgabe, schritt.denken ? "Denken" : "ohne Denken"]
    if let mtp = schritt.mtp { teile.append(mtp ? "mit MTP" : "ohne MTP") }
    teile.append(schritt.genauigkeit.name)
    let wert = lauf.fehler ?? lauf.tempo.map { "\(zahl($0)) Token/s" } ?? "-"
    let urteil = lauf.richtig.map { $0 ? ", richtig" : ", falsch" } ?? ""
    return "Zuletzt: \(teile.joined(separator: ", ")): \(wert)\(urteil)"
  }

  /// Je Modell, Denken, MTP und Speicherstufe eine Zeile, nach dem Namen geordnet. Mit
  /// `neuesteZuerst` steht oben, was zuletzt gemessen wurde.
  static func zeilen(_ laeufe: [Lauf], neuesteZuerst: Bool = false) -> [Zeile] {
    let stufen = Set(laeufe.map(\.schritt.genauigkeit)).count > 1
    func titel(_ schritt: Schritt) -> String {
      var teile = [kurzname(schritt.name), schritt.denken ? "Denken" : "ohne Denken"]
      if let mtp = schritt.mtp { teile.append(mtp ? "mit MTP" : "ohne MTP") }
      if stufen { teile.append(schritt.genauigkeit.name) }
      return teile.joined(separator: ", ")
    }
    var gruppen: [String: [Lauf]] = [:]
    var juengster: [String: Int] = [:]
    for (stelle, lauf) in laeufe.enumerated() {
      let name = titel(lauf.schritt)
      gruppen[name, default: []].append(lauf)
      juengster[name] = stelle
    }
    let reihenfolge = neuesteZuerst
      ? juengster.sorted { $0.value > $1.value }.map(\.key) : gruppen.keys.sorted()
    return reihenfolge.map { name in
      let alle = gruppen[name] ?? []
      let zaehlen = gewertet(alle)
      let urteile = alle.compactMap(\.richtig)
      let stufe = heisseste(zaehlen)
      return Zeile(
        titel: name, tempo: mittel(zaehlen.compactMap(\.tempo)), richtig: urteile.filter { $0 }.count,
        geprueft: urteile.count, erstesWort: mittel(zaehlen.compactMap(\.erstesWort)), laeufe: alle.count,
        warm: alle.filter(\.warWarm).count, waerme: stufe.map { ["kühl", "warm", "heiß", "zu heiß"][$0] } ?? "-",
        bremst: (stufe ?? 0) >= 2)
    }
  }

  /// Ob MTP sich lohnt, je Modell, Aufgabe und Denken. Verglichen wird Gleiches mit Gleichem.
  static func mtpVergleich(_ laeufe: [Lauf]) -> [String] {
    var reihenfolge: [String] = []
    var gruppen: [String: [Lauf]] = [:]
    for lauf in laeufe where lauf.schritt.mtp != nil && lauf.fehler == nil {
      let name = "\(kurzname(lauf.schritt.name)), \(lauf.schritt.aufgabe), \(lauf.schritt.denken ? "Denken" : "ohne Denken")"
      if gruppen[name] == nil { reihenfolge.append(name) }
      gruppen[name, default: []].append(lauf)
    }
    return reihenfolge.sorted().compactMap { name in
      let alle = gruppen[name] ?? []
      let mit = mittel(alle.filter { $0.schritt.mtp == true }.compactMap(\.tempo))
      let ohne = mittel(alle.filter { $0.schritt.mtp == false }.compactMap(\.tempo))
      guard let mit, let ohne, ohne > 0 else { return nil }
      let unterschied = Int(((mit / ohne - 1) * 100).rounded())
      return "\(name): mit \(zahl(mit)), ohne \(zahl(ohne)) Token/s (\(unterschied > 0 ? "+" : "")\(unterschied) %)"
    }
  }

  static func zahl(_ wert: Double) -> String {
    String(format: "%.1f", wert).replacingOccurrences(of: ".", with: ",")
  }

  static func bericht(_ laeufe: [Lauf]) -> String {
    var bericht = [
      "Zusammenfassung (Token/s im Mittel, richtig, Sekunden bis zum ersten Wort, Läufe, davon warm, heißeste Stufe, wurde gebremst):"
    ]
    bericht += zeilen(laeufe).map {
      "\($0.titel): \($0.tempo.map(zahl) ?? "-"), \($0.richtig) von \($0.geprueft), "
        + "\($0.erstesWort.map(zahl) ?? "-"), \($0.laeufe), \($0.warm), \($0.waerme), \($0.bremst ? "ja" : "nein")"
    }
    if let akku = akku(laeufe) { bericht += ["", akku] }
    let vergleich = mtpVergleich(laeufe)
    if !vergleich.isEmpty { bericht += ["", "MTP je Aufgabe:"] + vergleich }
    let fehler = laeufe.filter { $0.fehler != nil }
    if !fehler.isEmpty {
      bericht += ["", "Gescheitert:"] + fehler.map { "\($0.schritt.name), \($0.schritt.aufgabe): \($0.fehler ?? "")" }
    }
    return bericht.joined(separator: "\n")
  }

  /// Alles zum Weitergeben: die Zusammenfassung und jeder Lauf mit Gedanken und Antwort.
  static func datei(kopf: String, _ stand: Stand) -> String {
    var teile = [kopf, "\(stand.laeufe.count) von \(stand.plan.count) Läufen", "", bericht(stand.laeufe), ""]
    let gefragt = aufgaben + wissen.filter { aufgabe in stand.plan.contains { $0.aufgabe == aufgabe.name } }
    teile += ["===== Aufgaben ====="] + gefragt.map { "\($0.name): \($0.frage)" }
    for (stelle, lauf) in stand.laeufe.enumerated() {
      let schritt = lauf.schritt
      let urteil = lauf.richtig.map { $0 ? "richtig" : "FALSCH" } ?? "selbst ansehen"
      teile += [
        "",
        "===== \(stelle + 1). \(schritt.name), \(schritt.aufgabe), \(schritt.denken ? "Denken" : "ohne Denken")"
          + (schritt.mtp.map { $0 ? ", mit MTP" : ", ohne MTP" } ?? "")
          + ", \(schritt.genauigkeit.name), Runde \(schritt.runde): \(urteil) =====",
        "\(lauf.tempo.map(zahl) ?? "-") Token/s, erstes Wort \(lauf.erstesWort.map(zahl) ?? "-") s, "
          + "\(lauf.token) Token, davon gedacht \(lauf.gedacht), MTP \(lauf.getroffen) von \(lauf.geraten), "
          + "Gerät vorher \(lauf.waermeStart), nachher \(lauf.waermeEnde)\(lauf.laedt ? ", lädt" : "")"
          + (lauf.akkuEnde.map { ", Akku \($0) %" } ?? "") + ", \(lauf.ende)",
        lauf.messung ?? "",
      ]
      if let fehler = lauf.fehler { teile.append("FEHLER: \(fehler)") }
      if !lauf.gedanken.isEmpty { teile += ["--- Gedanken ---", lauf.gedanken] }
      teile += ["--- Antwort ---", lauf.antwort]
    }
    return teile.joined(separator: "\n")
  }
}
