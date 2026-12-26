// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Etwas, das die KI selbst aufrufen kann, zum Beispiel die Websuche.
struct Werkzeug: Sendable, Equatable {
  struct Angabe: Sendable, Equatable {
    enum Art: String, Sendable { case text = "string", zahl = "integer" }

    let name: String
    var art = Art.text
    let erklaerung: String
    var pflicht = true
  }

  let name: String
  /// Liest die KI, um zu entscheiden, ob sie das Werkzeug braucht.
  let erklaerung: String
  var angaben: [Angabe] = []

  /// In der Form, die Sprachmodelle für Function Calling erwarten.
  var schema: [String: any Sendable] {
    var felder: [String: any Sendable] = [:]
    for angabe in angaben {
      felder[angabe.name] =
        ["type": angabe.art.rawValue, "description": angabe.erklaerung] as [String: any Sendable]
    }
    return [
      "type": "function",
      "function": [
        "name": name, "description": erklaerung,
        "parameters": [
          "type": "object", "properties": felder,
          "required": angaben.filter(\.pflicht).map(\.name),
        ] as [String: any Sendable],
      ] as [String: any Sendable],
    ]
  }
}

/// Ein Aufruf durch die KI. Kleine Modelle nehmen es mit den Angaben nicht so genau, deshalb
/// sind hier alle Werte Text und werden großzügig gelesen.
struct Werkzeugaufruf: Sendable, Equatable {
  let werkzeug: String
  let angaben: [String: String]

  init(_ werkzeug: String, _ angaben: [String: String] = [:]) {
    self.werkzeug = werkzeug
    self.angaben = angaben
  }

  /// `nil`, wenn die Angabe fehlt oder leer ist.
  func text(_ name: String) -> String? {
    let wert = angaben[name]?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    return wert.isEmpty || wert.lowercased() == "null" || wert.lowercased() == "none" ? nil : wert
  }

  func zahl(_ name: String) -> Int? {
    text(name).flatMap { Double($0.replacingOccurrences(of: ",", with: ".")) }
      .flatMap { $0.isFinite ? Int($0) : nil }
  }

  /// Versteht "2026-12-31 18:30", "2026-12-31T18:30", "2026-12-31" und "31.12.2026 18:30".
  func zeitpunkt(_ name: String, zeitzone: TimeZone = .current) -> (zeit: Date, mitUhrzeit: Bool)? {
    guard let roh = text(name) else { return nil }
    let format = DateFormatter()
    format.locale = Locale(identifier: "en_US_POSIX")
    format.timeZone = zeitzone
    format.isLenient = false
    for (muster, mitUhrzeit) in [
      ("yyyy-MM-dd'T'HH:mm:ss", true), ("yyyy-MM-dd'T'HH:mm", true), ("yyyy-MM-dd HH:mm:ss", true),
      ("yyyy-MM-dd HH:mm", true), ("dd.MM.yyyy HH:mm", true), ("yyyy-MM-dd", false), ("dd.MM.yyyy", false),
    ] {
      format.dateFormat = muster
      if let zeit = format.date(from: roh) { return (zeit, mitUhrzeit) }
    }
    return nil
  }
}

/// Was ein Werkzeug zurückgibt.
struct Werkzeugergebnis: Sendable, Equatable {
  /// Für die KI.
  var text: String
  /// Für den Menschen, als Links unter der Antwort.
  var quellen: [Quelle] = []
  var geklappt = true
  /// Danach soll noch im Web gesucht werden, mit diesen Begriffen.
  var nachsuchen: String? = nil
}
