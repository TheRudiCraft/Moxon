// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Trennt `<think>…</think>` vom Antworttext, während die Antwort in Stücken ankommt. Für Antriebe,
/// die nur fertigen Text liefern (TensorFold).
struct Gedankenfilter {
  private static let auf = "<think>"
  private static let zu = "</think>"
  private var rest = ""
  private var denkt = false
  /// Wurde schon Antworttext geschrieben? Davor fallen Leerzeilen weg.
  private var geschrieben = false
  /// Wurde schon etwas gedacht? Davor fallen Leerzeilen weg, danach zählt jedes Leerzeichen.
  private var gedacht = false

  /// Was von `stueck` jetzt schon sicher ist. Ein angefangenes Zeichen wie `<thi` bleibt liegen.
  mutating func dazu(_ stueck: String) -> [Ereignis] {
    rest += stueck
    var fertig: [Ereignis] = []
    while true {
      let marke = denkt ? Self.zu : Self.auf
      if let treffer = rest.range(of: marke) {
        melden(String(rest[..<treffer.lowerBound]), &fertig)
        rest = String(rest[treffer.upperBound...])
        denkt.toggle()
        continue
      }
      // So viel vom Ende könnte der Anfang der Marke sein.
      var offen = min(marke.count - 1, rest.count)
      while offen > 0, !marke.hasPrefix(String(rest.suffix(offen))) { offen -= 1 }
      melden(String(rest.dropLast(offen)), &fertig)
      rest = String(rest.suffix(offen))
      return fertig
    }
  }

  /// Am Ende der Antwort: was noch zurückgehalten wurde.
  mutating func schluss() -> [Ereignis] {
    var fertig: [Ereignis] = []
    melden(rest, &fertig)
    rest = ""
    return fertig
  }

  private mutating func melden(_ text: String, _ fertig: inout [Ereignis]) {
    var text = text
    if !denkt, !geschrieben { text = String(text.drop { $0.isWhitespace }) }
    if denkt, !gedacht { text = String(text.drop { $0.isWhitespace }) }
    guard !text.isEmpty else { return }
    if denkt { gedacht = true } else { geschrieben = true }
    fertig.append(denkt ? .gedanke(text) : .text(text))
  }
}
