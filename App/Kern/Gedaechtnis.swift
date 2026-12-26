// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

/// Rechnet aus, wie viel vom bisherigen Chat noch in den Gesprächsspeicher passt.
enum Gedaechtnis {
  /// Nur ein Notanker für MLX, falls die KI kein Ende findet. llama.cpp kennt keine feste Grenze,
  /// dort darf die Antwort den ganzen freien Platz nutzen.
  static let laengsteAntwort = 16384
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
    // Bei großem Speicher darf eine Suche mehr mitbringen. Jedes Zeichen kostet Lesezeit,
    // 14.000 Zeichen sind rund 4.500 Token.
    min(kontext >= 32_768 ? 14_000 : 9_000, max(1200, (kontext - belegt - reserve / 2) * 3))
  }

  /// Was vom Verlauf ins neu aufgesetzte Gespräch kommt: alles, solange es passt. Erst wenn es
  /// wirklich eng wird, fallen die ältesten Paare weg, gleich ein Viertel des Platzes auf einmal.
  /// So bleibt der Anfang danach lange derselbe, und die KI muss nicht bei jeder Frage alles neu
  /// lesen.
  static func behalten(
    _ auftrag: Auftrag, kontext: Int, zaehlen: (Nachricht) -> Int = { schaetzung($0) }
  ) -> [Nachricht] {
    let platz = max(0, kontext - auftrag.reserve - schaetzung(vorspann: auftrag))
    let frei = max(0, platz - zaehlen(auftrag.frage))
    var paare = paare(auftrag.verlauf)
    let groessen = paare.map { zaehlen($0.0) + zaehlen($0.1) }
    let gesamt = groessen.reduce(0, +)
    if gesamt > frei {
      let block = max(1, platz / 4)
      let zuviel = (gesamt - frei + block - 1) / block * block
      var weg = 0
      var anzahl = 0
      while anzahl < paare.count, weg < zuviel {
        weg += groessen[anzahl]
        anzahl += 1
      }
      paare.removeFirst(anzahl)
    }
    return paare.flatMap { [$0.0, $0.1] }
  }

  /// Die letzten vollständigen Frage-Antwort-Paare, die in `platz` passen, älteste zuerst.
  static func letztePaare(_ verlauf: [Nachricht], platz: Int) -> [Nachricht] {
    var ergebnis: [Nachricht] = []
    var belegt = 0
    for (frage, antwort) in paare(verlauf).reversed() {
      let bedarf = schaetzung(frage) + schaetzung(antwort)
      guard belegt + bedarf <= platz else { break }
      belegt += bedarf
      ergebnis.insert(contentsOf: [frage, antwort], at: 0)
    }
    return ergebnis
  }

  /// Vollständige Frage-Antwort-Paare, älteste zuerst. Fragen ohne Antwort fallen weg, weil sich
  /// Frage und Antwort immer abwechseln müssen.
  private static func paare(_ verlauf: [Nachricht]) -> [(Nachricht, Nachricht)] {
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
    return paare
  }
}
