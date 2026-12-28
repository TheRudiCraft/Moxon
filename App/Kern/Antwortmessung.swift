// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Messwerte einer Antwort für die Testseite.
struct Antwortmessung: Equatable, Sendable {
  /// Wohin beim Schreiben die Zeit geht, in Sekunden über alle Token. Nur der Tempo-Vergleich
  /// misst das.
  struct Tokenzeiten: Equatable, Sendable {
    /// Das Modell rechnet, auf dem iPhone auf der Grafikeinheit.
    var rechnen = 0.0
    /// Aus den Wahrscheinlichkeiten das nächste Wort ziehen.
    var wahl = 0.0
    /// Das Wort zerlegen, prüfen und an die Anzeige geben.
    var uebergabe = 0.0
    var token = 0
    /// Bei so vielen Token hat schon die Grafikeinheit ausgewählt.
    var grafikwahl = 0

    mutating func dazu(_ andere: Tokenzeiten) {
      rechnen += andere.rechnen
      wahl += andere.wahl
      uebergabe += andere.uebergabe
      token += andere.token
      grafikwahl += andere.grafikwahl
    }
  }

  /// Von "Senden" bis zum ersten sichtbaren Text.
  var bisErstesWort: Double
  /// Reine Rechenzeit fürs Schreiben.
  var schreibdauer: Double
  /// Geschriebene Token.
  var token: Int
  /// Token, die vor der Antwort neu gelesen werden mussten.
  var gelesen: Int
  /// Token, die noch vom bisherigen Chat im Speicher lagen.
  var wiederverwendet: Int
  /// Token, die das Modell still für sich geschrieben hat. Sollte 0 sein.
  var gedacht = 0
  var denkende: Denkende?
  /// Höchster RAM-Verbrauch der App während der Antwort in Bytes.
  var ramSpitze: Int64 = 0
  /// Größe des Gesprächsspeichers bei llama.cpp in Bytes, 0 wenn unbekannt.
  var kv: Int64 = 0
  var zeiten: Tokenzeiten?
  /// Beim Schreiben aus Dateien nachgeladene Bytes, nur llama.cpp.
  var nachgeladen: Int64 = 0
  /// Nur mit MTP: so viele Wörter hat das Hilfsmodell geraten, so viele davon galten.
  var mtpGeraten = 0
  var mtpGetroffen = 0
  /// Wie warm das iPhone dabei war, leer wenn nicht gemessen.
  var waerme = ""
  /// Was llama.cpp beim Laden über die Grafikeinheit gemeldet hat.
  var geraet = ""

  /// Länge des ganzen Gesprächs nach der Antwort.
  var gespraech: Int { wiederverwendet + gelesen + token }

  var tokenProSekunde: Double? {
    guard token > 1, schreibdauer > 0 else { return nil }
    return Double(token) / schreibdauer
  }

  var zeile: String {
    let tempo = tokenProSekunde.map { String(format: "%.1f Token/s", $0) } ?? "zu kurz zum Messen"
    let text = String(
      format: "%@, erstes Wort nach %.2f s, %d Token geschrieben, %d gelesen, %d aus dem Speicher, RAM-Spitze %d MB",
      tempo, bisErstesWort, token, gelesen, wiederverwendet, Int(ramSpitze / 1_000_000))
    let ende = denkende.map { ", Denken beendet: \($0.text)" } ?? ""
    let lage = waerme.isEmpty ? "" : ", \(nachgeladen / 1_000_000) MB nachgeladen, \(waerme)"
    let mtp = mtpGeraten > 0 ? ", MTP \(mtpGetroffen) von \(mtpGeraten) richtig geraten" : ""
    return (gedacht > 0 ? text + ", \(gedacht) Token gedacht" + ende : text) + lage + mtp
  }
}
