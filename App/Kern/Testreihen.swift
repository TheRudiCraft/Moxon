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

    var hatGesucht: Bool { !werkzeuge.isEmpty }
    var richtig: Bool { fehler == nil && hatGesucht == brauchtSuche }
  }

  static func bericht(_ ergebnisse: [Ergebnis]) -> String {
    let richtig = ergebnisse.filter(\.richtig).count
    let zeilen = ergebnisse.enumerated().map { nummer, e in
      let gesucht = e.hatGesucht ? "gesucht (\(e.werkzeuge.joined(separator: ", ")))" : "nicht gesucht"
      return String(
        format: "%d. %@ %@\n   %@, %.1f s, davon Suche %.1f s%@\n   %@", nummer + 1, e.richtig ? "ok" : "FALSCH",
        e.frage, gesucht, e.sekunden, e.suchzeit, e.fehler.map { ", Fehler: \($0)" } ?? "",
        String(e.antwort.replacingOccurrences(of: "\n", with: " ").prefix(200)))
    }
    return "20 Fragen: \(richtig) von \(ergebnisse.count) richtig entschieden\n\n" + zeilen.joined(separator: "\n")
  }
}

/// Der Kontext-Test: Wie viel Gespräch schafft die KI auf diesem iPhone?
enum Kontexttest {
  static let groessen = [4096, 8192, 16384, 32768]
  /// Bleibt frei für die Frage und die Antwort.
  static let frei = 700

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
      return String(
        format: "%@: %d Token gelesen, laden %.1f s, erstes Wort %.1f s, ganze Antwort %.1f s, %@, "
          + "RAM-Spitze %d von %d MB, gefunden: %@, iPhone %@",
        e.name, e.gelesen, e.ladezeit, e.bisErstesWort, e.antwortzeit,
        e.tokenProSekunde.map { String(format: "%.1f Token/s", $0) } ?? "zu kurz zum Messen",
        Int(e.ramSpitze / 1_000_000), Int(e.ramGrenze / 1_000_000), stellen.joined(separator: ", "), e.waerme)
    }
    let ende = vorschlag(ergebnisse).map { "Vorschlag: \($0.name)" } ?? "Kein Vorschlag, keine Größe lief sauber."
    return (["Kontext-Test"] + zeilen + [ende]).joined(separator: "\n")
  }
}
