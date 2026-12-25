// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Teilt den Download aller Dateien in Stücke und merkt sich, welche schon auf dem iPhone liegen.
/// Nach Pause, Funkloch oder Neustart müssen nur angefangene Stücke noch einmal geladen werden.
struct Stueckplan: Equatable, Sendable {
  struct Stueck: Equatable, Sendable {
    /// Nummer der Datei und die Stelle darin.
    let datei: Int
    let anfang: Int64
    let laenge: Int64
    let istGanzeDatei: Bool

    var bereich: String { "bytes=\(anfang)-\(anfang + laenge - 1)" }
  }

  static let stueckgroesse: Int64 = 16 * 1024 * 1024

  let stuecke: [Stueck]
  private(set) var erledigt: [Bool]

  init(dateien: [Int64], groesse: Int64 = Stueckplan.stueckgroesse, gespeichert: Data? = nil) {
    stuecke = dateien.enumerated().flatMap { nummer, bytes in
      stride(from: 0, to: bytes, by: Int64.Stride(groesse)).map { anfang in
        Stueck(
          datei: nummer, anfang: anfang, laenge: min(groesse, bytes - anfang),
          istGanzeDatei: bytes <= groesse)
      }
    }
    if let gespeichert, gespeichert.count == stuecke.count {
      erledigt = gespeichert.map { $0 == 1 }
    } else {
      erledigt = Array(repeating: false, count: stuecke.count)
    }
  }

  var daten: Data { Data(erledigt.map { $0 ? 1 : 0 }) }
  var fehlend: [Int] { erledigt.indices.filter { !erledigt[$0] } }
  var istVollstaendig: Bool { erledigt.allSatisfy { $0 } }
  var gesamt: Int64 { stuecke.reduce(0) { $0 + $1.laenge } }
  var fertigeBytes: Int64 { stuecke.indices.reduce(0) { $0 + (erledigt[$1] ? stuecke[$1].laenge : 0) } }

  mutating func abhaken(_ stueck: Int) { erledigt[stueck] = true }

  /// Für ganze Dateien: aus der Dateien-App geholt oder wegen falscher Prüfsumme verworfen.
  mutating func setzen(datei: Int, erledigt neu: Bool) {
    for nummer in stuecke.indices where stuecke[nummer].datei == datei { erledigt[nummer] = neu }
  }
}
