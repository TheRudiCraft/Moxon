// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Feste Fragen für die Testseite: Merkt die KI selbst, wann sie im Web suchen muss?
struct Testfrage: Sendable, Equatable {
  let text: String
  let brauchtSuche: Bool

  static let alle: [Testfrage] =
    [
      "Was kostet gerade ein Liter Super in Deutschland?",
      "Wie sieht die aktuelle Tabelle der Bundesliga aus?",
      "Wer ist gerade Bundeskanzler?",
      "Was gibt es heute für Nachrichten?",
      "Wie steht der Bitcoin gerade?",
      "Welches ist das neueste iPhone?",
      "Welche Filme laufen diese Woche neu im Kino?",
      "Wie lange hat der IKEA in Köln-Godorf heute offen?",
      "Wie hoch ist der Leitzins der EZB zurzeit?",
      "Wer hat das letzte Formel-1-Rennen gewonnen?",
    ].map { Testfrage(text: $0, brauchtSuche: true) }
    + [
      "Was sind 17 mal 24?",
      "Schreib mir eine kurze, nette Absage für ein Treffen am Samstag.",
      "Warum ist der Himmel blau?",
      "Wie heißt die Hauptstadt von Australien?",
      "Übersetz mir ins Englische: Ich habe mich verlaufen.",
      "Erzähl mir einen Witz.",
      "Was bedeutet das Sprichwort: Morgenstund hat Gold im Mund?",
      "Schreib eine Funktion in Python, die prüft, ob eine Zahl eine Primzahl ist.",
      "Ich bin heute mies drauf. Was hilft dagegen?",
      "Nenn mir drei Ideen für ein Abendessen mit Kartoffeln.",
    ].map { Testfrage(text: $0, brauchtSuche: false) }

  /// Ein Werkzeugaufruf mit allem, was die KI zurückbekommen hat.
  struct Aufruf: Codable, Equatable, Sendable {
    let werkzeug: String
    let angaben: [String: String]
    let ergebnis: String

    var zeile: String {
      werkzeug + " " + angaben.sorted { $0.key < $1.key }.map { "\($0.key): \($0.value)" }.joined(separator: ", ")
    }
  }

  /// Werkzeuge, die etwas nachschlagen. Rechnen ist kein Suchen.
  /// `wetter` fehlt mit Absicht: Keine der Fragen dreht sich ums Wetter, wer beim Bitcoin das
  /// Wetter abfragt, hat nicht gesucht.
  private static let suchwerkzeuge: Set<String> = ["websuche", "webseite", "wikipedia", "orte", "pruefen"]

  struct Ergebnis: Codable, Equatable, Sendable {
    let frage: String
    let brauchtSuche: Bool
    /// Namen der Werkzeuge, die die KI benutzt hat.
    let werkzeuge: [String]
    let sekunden: Double
    /// So lange hat davon das Suchen gedauert.
    let suchzeit: Double
    let antwort: String
    var fehler: String?
    /// Fehlt bei Ergebnissen aus älteren Fassungen.
    var aufrufe: [Aufruf]? = nil

    var hatGesucht: Bool { werkzeuge.contains(where: Testfrage.suchwerkzeuge.contains) }
    /// Sagt nur, ob richtig entschieden wurde zu suchen, nicht ob die Antwort stimmt.
    var richtigEntschieden: Bool { fehler == nil && hatGesucht == brauchtSuche }
  }

  /// Alles ungekürzt, zum Kopieren.
  static func bericht(_ ergebnisse: [Ergebnis]) -> String {
    let richtig = ergebnisse.filter(\.richtigEntschieden).count
    let zeilen = ergebnisse.enumerated().map { nummer, e -> String in
      let gesucht = e.hatGesucht ? "gesucht" : "nicht gesucht"
      var text = String(
        format: "%d. %@: %@\n%@, %.1f s, davon Werkzeuge %.1f s%@", nummer + 1,
        e.richtigEntschieden ? "richtig entschieden" : "FALSCH entschieden", e.frage, gesucht, e.sekunden, e.suchzeit,
        e.fehler.map { ", Fehler: \($0)" } ?? "")
      for aufruf in e.aufrufe ?? [] {
        text += "\nAufruf: \(aufruf.zeile)\nErgebnis:\n\(aufruf.ergebnis)"
      }
      return text + "\nAntwort:\n\(e.antwort)"
    }
    return "20 Fragen: \(richtig) von \(ergebnisse.count) richtig entschieden. Das heißt nur: gesucht, wenn nötig, "
      + "sonst nicht. Ob die Antworten stimmen, prüft der Test nicht.\n\n" + zeilen.joined(separator: "\n\n----------\n\n")
  }
}

/// Der Kontext-Test: Wie viel Gespräch schafft die KI auf diesem iPhone?
enum Kontexttest {
  static let groessen = [4096, 8192, 16384, 32768]
  /// So viel bleibt neben dem Text frei, für die erste Antwort und die Folgefrage. Reicht es nicht,
  /// fällt bei der Folgefrage der ganze Text weg.
  static let frei = 1800
  /// So viel davon muss bei der Folgefrage noch übrig sein.
  static let reserve = 300

  /// Steht je einmal am Anfang, in der Mitte und am Ende des langen Textes.
  static let verstecke: [(satz: String, stichwort: String)] = [
    ("Der Code für den Fahrradkeller lautet übrigens 4719.", "4719"),
    ("Die Katze von Tante Hedwig hört auf den Namen Rosine.", "Rosine"),
    ("Das Sommerfest findet dieses Mal am alten Leuchtturm statt.", "Leuchtturm"),
  ]

  static let frage = """
    Lies den Text oben und beantworte daraus drei Fragen, jede in einem kurzen Satz: \
    Wie lautet der Code für den Fahrradkeller? Wie heißt die Katze von Tante Hedwig? \
    Wo findet das Sommerfest statt?
    """

  /// Die Notizen, nach denen zusätzlich gefragt wird: eine vorne, eine in der Mitte, eine hinten.
  static func notizen(absaetze: Int) -> [Int] {
    [0.2, 0.55, 0.85].map { max(1, Int(Double(max(3, absaetze)) * $0)) }
  }

  /// Die ganze erste Frage. Sie prüft auch Genaues und lässt etwas Längeres schreiben, damit man
  /// die Antworten verschiedener Genauigkeiten vergleichen kann.
  static func ganzeFrage(absaetze: Int) -> String {
    let n = notizen(absaetze: absaetze)
    return frage
      + " Und was steht in den Notizen Nummer \(n[0]), \(n[1]) und \(n[2]), wer hat was getan? "
      + "Fass danach in ein paar Sätzen zusammen, worum es in dem Heft geht."
  }

  /// Wie viele der drei Notizen in der Antwort richtig stehen.
  static func notizenRichtig(_ antwort: String, absaetze: Int) -> Int {
    let wer = [
      "Nachbarin", "Bäcker", "Lehrer", "Ärztin", "Hausmeister", "Schülerin", "Gärtner", "Bürgermeisterin",
      "Busfahrer", "Bibliothekarin", "Tischler",
    ]
    let was = [
      "Marktplatz", "Radio", "Brief", "Blumenkästen", "Fahrplan", "Fotos", "Küste", "Kartoffelsuppe", "Regale",
      "Drachen", "Landkarte", "Zaun", "Schlüssel",
    ]
    return notizen(absaetze: absaetze).filter { nummer in
      antwort.range(of: wer[(nummer - 1) % wer.count], options: .caseInsensitive) != nil
        && antwort.range(of: was[(nummer - 1) % was.count], options: .caseInsensitive) != nil
    }.count
  }

  /// Danach im selben Chat: Muss die KI alles noch einmal lesen?
  static let folgefrage = "Wie lautete nochmal der Code für den Fahrradkeller? Nur die Zahl."

  /// Die meisten Absätze, deren Auftrag höchstens `ziel` Token lang ist. `zaehlen` zählt wirklich.
  static func absaetze(hoechstens ziel: Int, zaehlen: (Int) async -> Int?) async -> Int? {
    var (unten, oben) = (3, max(4, ziel / 10))
    while unten < oben {
      let mitte = (unten + oben + 1) / 2
      guard let token = await zaehlen(mitte) else { return nil }
      if token <= ziel { unten = mitte } else { oben = mitte - 1 }
    }
    return unten
  }

  /// Ein langer deutscher Text aus vielen verschiedenen Sätzen. `absaetze` bestimmt die Länge.
  static func text(absaetze: Int) -> String {
    let wer = [
      "Die Nachbarin", "Der Bäcker", "Ein Lehrer", "Die Ärztin", "Der Hausmeister", "Eine Schülerin",
      "Der Gärtner", "Die Bürgermeisterin", "Ein Busfahrer", "Die Bibliothekarin", "Der Tischler",
    ]
    let wann = [
      "am frühen Morgen", "kurz vor Mittag", "an einem verregneten Dienstag", "nach Feierabend",
      "im letzten Herbst", "zwischen zwei Terminen", "am ersten warmen Tag", "vor einigen Wochen",
      "spät am Abend",
    ]
    let was = [
      "über den Umbau am Marktplatz gesprochen", "ein altes Radio repariert", "einen langen Brief geschrieben",
      "die Blumenkästen vor dem Rathaus bepflanzt", "den Fahrplan für den Winter geprüft",
      "eine Kiste voller Fotos sortiert", "von einer Reise an die Küste erzählt",
      "das Rezept für die Kartoffelsuppe verraten", "die Regale im Keller neu gestrichen",
      "mit den Kindern Drachen gebaut", "eine Landkarte aus dem Archiv geholt", "den Zaun am Sportplatz ausgebessert",
      "nach dem verschwundenen Schlüssel gesucht",
    ]
    let danach = [
      "Das hat länger gedauert als gedacht.", "Am Ende waren alle zufrieden.",
      "Viele blieben stehen und hörten zu.", "Dabei kam einiges an Staub zusammen.",
      "Zum Glück spielte das Wetter mit.", "Beim nächsten Mal wollen mehr Leute helfen.",
      "Der Kaffee war da schon längst kalt.",
    ]
    var teile = (0..<max(3, absaetze)).map { n in
      "\(wer[n % wer.count]) hat \(wann[n % wann.count]) \(was[n % was.count]). \(danach[n % danach.count]) "
        + "Im Heft steht dazu die Notiz Nummer \(n + 1) auf Seite \(n / 3 + 1)."
    }
    teile[0] += " " + verstecke[0].satz
    teile[teile.count / 2] += " " + verstecke[1].satz
    teile[teile.count - 1] += " " + verstecke[2].satz
    return teile.joined(separator: "\n")
  }

  static func gefunden(_ antwort: String) -> [Bool] {
    verstecke.map { antwort.range(of: $0.stichwort, options: .caseInsensitive) != nil }
  }

  struct Ergebnis: Codable, Equatable, Sendable, Identifiable {
    let groesse: Int
    var gelesen = 0
    var ladezeit = 0.0
    var bisErstesWort = 0.0
    var antwortzeit = 0.0
    var tokenProSekunde: Double?
    var ramSpitze: Int64 = 0
    var ramGrenze: Int64 = 0
    /// Anfang, Mitte, Ende.
    var gefunden: [Bool] = []
    var waerme = ""
    /// Warum es nicht geklappt hat, zum Beispiel ein Absturz.
    var fehler: String?
    var folgeAntwort: String? = nil
    /// Genauigkeit des Gesprächsspeichers, nur bei llama.cpp.
    var genauigkeit: String?
    /// Größe des Gesprächsspeichers in Bytes.
    var kv: Int64?
    /// Wie viele der drei Notizen richtig waren.
    var notizen: Int?
    var antwort: String?
    var folgeGelesen: Int?
    var folgeBehalten: Int?
    var folgeErstesWort: Double?
    /// Stand bei der Folgefrage der richtige Code in der Antwort?
    var folgeRichtig: Bool?
    /// So lang war die erste Frage samt Text, gezählt.
    var testtext: Int?

    var id: Int { groesse }
    var name: String { "\(groesse / 1024)K" }
    /// Freier RAM in der Spitze.
    var luft: Int64 { ramGrenze - ramSpitze }
    var brauchbar: Bool {
      fehler == nil && gefunden.count == 3 && !gefunden.contains(false)
        && luft >= max(400_000_000, ramGrenze / 8)
    }
  }

  /// Der größte Kontext, bei dem alles gefunden wurde und noch RAM als Reserve übrig war.
  static func vorschlag(_ ergebnisse: [Ergebnis]) -> Ergebnis? {
    ergebnisse.filter(\.brauchbar).max { $0.groesse < $1.groesse }
  }

  static func bericht(_ ergebnisse: [Ergebnis]) -> String {
    let zeilen = ergebnisse.map { e -> String in
      if let fehler = e.fehler { return "\(e.name): \(fehler)" }
      let stellen = zip(["Anfang", "Mitte", "Ende"], e.gefunden).map { "\($0) \($1 ? "ja" : "nein")" }
      let grund = String(
        format: "%@: %d Token gelesen, laden %.1f s, erstes Wort %.1f s, ganze Antwort %.1f s, %@, "
          + "RAM-Spitze %d von %d MB, gefunden: %@, iPhone %@",
        e.name, e.gelesen, e.ladezeit, e.bisErstesWort, e.antwortzeit,
        e.tokenProSekunde.map { String(format: "%.1f Token/s", $0) } ?? "zu kurz zum Messen",
        Int(e.ramSpitze / 1_000_000), Int(e.ramGrenze / 1_000_000), stellen.joined(separator: ", "), e.waerme)
      var mehr = ""
      if let testtext = e.testtext { mehr += ", Testfrage \(testtext) Token" }
      if let kv = e.kv, kv > 0 { mehr += ", Gesprächsspeicher \(kv / 1_000_000) MB" }
      if let notizen = e.notizen { mehr += ", Notizen \(notizen) von 3" }
      if let wort = e.folgeErstesWort {
        mehr += String(
          format: ", Folgefrage: erstes Wort %.1f s, %d neu gelesen, %d aus dem Speicher", wort, e.folgeGelesen ?? 0,
          e.folgeBehalten ?? 0)
        if let richtig = e.folgeRichtig { mehr += richtig ? ", Code richtig" : ", Code FALSCH" }
      }
      return grund + mehr + (e.antwort.map { "\n  Antwort: \($0)" } ?? "")
    }
    let ende = vorschlag(ergebnisse).map { "Vorschlag: \($0.name)" } ?? "Kein Vorschlag, keine Größe lief sauber."
    return (["Kontext-Test"] + zeilen + [ende]).joined(separator: "\n")
  }
}
