/// Rechnet aus, wie viel vom bisherigen Chat noch in den Gesprächsspeicher passt.
enum Gedaechtnis {
  /// Obergrenze für eine Antwort in Token, falls die KI kein Ende findet. Das sind mehrere
  /// Seiten Text. So viel Platz bleibt vor jeder Frage frei.
  static let laengsteAntwort = 4096

  /// Vorsichtige Schätzung: deutscher Text braucht etwa 1 Token je 3 bis 4 Zeichen.
  static func schaetzung(_ text: String) -> Int {
    text.utf8.count / 3 + 8
  }

  static func fragePasst(_ frage: String, anweisung: String, kontext: Int) -> Bool {
    schaetzung(frage) + schaetzung(anweisung) + laengsteAntwort <= kontext
  }

  /// Muss das Gespräch mit gekürztem Verlauf neu aufgesetzt werden?
  static func istVoll(belegt: Int, frage: String, kontext: Int) -> Bool {
    belegt + schaetzung(frage) + laengsteAntwort > kontext
  }

  /// Was vom Verlauf ins neu aufgesetzte Gespräch kommt: alles, wenn es passt. Sonst nur die
  /// neuesten Paare bis zu einem Viertel des Speichers, damit nicht gleich nach der nächsten Frage
  /// wieder gekürzt werden muss.
  static func behalten(
    _ verlauf: [Nachricht], frage: String, anweisung: String, kontext: Int
  ) -> [Nachricht] {
    let frei = max(0, kontext - laengsteAntwort - schaetzung(frage) - schaetzung(anweisung))
    let alles = letztePaare(verlauf, platz: .max)
    if alles.reduce(0, { $0 + schaetzung($1.text) }) <= frei { return alles }
    return letztePaare(verlauf, platz: min(frei, kontext / 4))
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
      let bedarf = schaetzung(frage.text) + schaetzung(antwort.text)
      guard belegt + bedarf <= platz else { break }
      belegt += bedarf
      ergebnis.insert(contentsOf: [frage, antwort], at: 0)
    }
    return ergebnis
  }
}
