// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

/// Rechnet aus, wie viel vom bisherigen Chat noch in den Gesprächsspeicher passt.
enum Gedaechtnis {
  /// Obergrenze für eine Antwort ohne Nachdenken in Token, falls die KI kein Ende findet. Das sind mehrere
  /// Seiten Text.
  static let laengsteAntwort = 4096
  /// So viel Platz bleibt vor jeder Frage frei, für Gedanken und Antwort.
  static let reserve = 2560
  /// So viel Platz braucht ein Bild, in Token.
  static let jeBild = 300
  /// So viele Zeichen einer angehängten Datei liest die KI sofort mit, den Rest holt sie sich.
  static let dateiauszug = 6000

  /// Vorsichtige Schätzung: deutscher Text braucht etwa 1 Token je 3 bis 4 Zeichen.
  static func schaetzung(_ text: String) -> Int {
    text.utf8.count / 3 + 8
  }

  static func schaetzung(_ nachricht: Nachricht) -> Int {
    schaetzung(nachricht.fuerKI) + nachricht.bilder.filter { $0.auszug == nil }.count * jeBild
  }

  /// Was vor dem Gespräch steht: Anweisung und Beschreibung der Werkzeuge.
  static func schaetzung(vorspann auftrag: Auftrag) -> Int {
    schaetzung(auftrag.anweisung)
      + auftrag.werkzeuge.reduce(0) { summe, werkzeug in
        summe + 25 + schaetzung(werkzeug.erklaerung)
          + werkzeug.angaben.reduce(0) { $0 + 15 + schaetzung($1.erklaerung) }
      }
  }

  static func fragePasst(_ auftrag: Auftrag, kontext: Int) -> Bool {
    schaetzung(auftrag.frage) + schaetzung(vorspann: auftrag) + reserve <= kontext
  }

  /// Muss das Gespräch mit gekürztem Verlauf neu aufgesetzt werden?
  static func istVoll(belegt: Int, frage: Nachricht, kontext: Int) -> Bool {
    belegt + schaetzung(frage) + reserve > kontext
  }

  /// So viele Zeichen darf ein Werkzeug zurückgeben, damit danach noch Platz für die Antwort ist.
  static func platzFuerWerkzeug(belegt: Int, kontext: Int) -> Int {
    min(9000, max(1200, (kontext - belegt - reserve / 2) * 3))
  }

  /// Was vom Verlauf ins neu aufgesetzte Gespräch kommt: alles, wenn es passt. Sonst nur die
  /// neuesten Paare bis zu einem Viertel des Speichers, damit nicht gleich nach der nächsten Frage
  /// wieder gekürzt werden muss.
  static func behalten(_ auftrag: Auftrag, kontext: Int) -> [Nachricht] {
    let frei = max(0, kontext - reserve - schaetzung(auftrag.frage) - schaetzung(vorspann: auftrag))
    let alles = letztePaare(auftrag.verlauf, platz: .max)
    if alles.reduce(0, { $0 + schaetzung($1) }) <= frei { return alles }
    return letztePaare(auftrag.verlauf, platz: min(frei, kontext / 4))
  }

  /// Die letzten vollständigen Frage-Antwort-Paare, die in `platz` passen, älteste zuerst.
  /// Fragen ohne Antwort fallen weg, weil sich Frage und Antwort immer abwechseln müssen.
  static func letztePaare(_ verlauf: [Nachricht], platz: Int) -> [Nachricht] {
    var paare: [(Nachricht, Nachricht)] = []
    var frage: Nachricht?
    for nachricht in verlauf where nachricht.stand != .laeuft {
      switch nachricht.rolle {
      case .ich:
        frage = nachricht
      case .ki:
        if let offene = frage, !nachricht.text.isEmpty { paare.append((offene, nachricht)) }
        frage = nil
      }
    }

    var ergebnis: [Nachricht] = []
    var belegt = 0
    for (frage, antwort) in paare.reversed() {
      let bedarf = schaetzung(frage) + schaetzung(antwort)
      guard belegt + bedarf <= platz else { break }
      belegt += bedarf
      ergebnis.insert(contentsOf: [frage, antwort], at: 0)
    }
    return ergebnis
  }
}
