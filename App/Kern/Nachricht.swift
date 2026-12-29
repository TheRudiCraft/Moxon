// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

struct Nachricht: Identifiable, Equatable, Sendable, Codable {
  enum Rolle: String, Sendable, Codable { case ich, ki }

  enum Stand: Equatable, Sendable, Codable {
    case fertig
    case laeuft
    /// Per Stopp-Knopf oder weil die App in den Hintergrund ging.
    case gestoppt
    /// Die Antwort war länger als erlaubt.
    case abgeschnitten
    case fehler(String)
  }

  var id = UUID()
  let rolle: Rolle
  var text: String
  var stand: Stand = .fertig
  var zeit = Date()
  /// Was die KI vor der Antwort überlegt hat. Geht nie wieder an die KI zurück.
  var gedanken = ""
  /// So viele Sekunden hat sie überlegt.
  var denkdauer: Double?
  var anhaenge: [Anhang] = []
  /// Was die Plugins für diese Antwort getan haben.
  var schritte: [Schritt] = []
  var quellen: [Quelle] = []

  /// An welchem Tag die Frage kam, wenn nicht an dem, an dem der Chat begann. Wird nie gespeichert,
  /// siehe `Tageswechsel`.
  var tagesvermerk: String?

  /// Was die KI von dieser Nachricht zu lesen bekommt. Bilder kommen extra dazu.
  var fuerKI: String {
    let dateien = anhaenge.compactMap(\.textFuerKI)
    return (dateien + [tagesvermerk ?? "", text]).filter { !$0.isEmpty }.joined(separator: "\n\n")
  }

  var bilder: [Anhang] { anhaenge.filter { $0.art == .bild } }
}

/// Bild oder Datei an einer Nachricht. Der Inhalt liegt in einer eigenen Datei auf dem iPhone.
struct Anhang: Identifiable, Equatable, Sendable, Codable {
  enum Art: String, Sendable, Codable { case bild, datei }

  var id = UUID()
  let art: Art
  /// So hieß die Datei, zum Beispiel "Rechnung.pdf".
  var name: String
  /// Dateiname im Ordner für Anhänge.
  var ablage: String
  /// Dateien: der Anfang des Textes. Bilder: die Beschreibung, falls die KI das Bild nicht selbst
  /// ansehen konnte.
  var auszug: String?
  /// Dateien: wie viele Zeichen der ganze Text hat.
  var zeichen: Int?

  var textFuerKI: String? {
    guard let auszug, !auszug.isEmpty else { return nil }
    switch art {
    case .bild:
      return "[Bild. Beschreibung: \(auszug)]"
    case .datei:
      let rest = (zeichen ?? 0) > auszug.count
      return "[Datei \"\(name)\"\(rest ? ", nur der Anfang" : "")]\n\(auszug)\n[Ende der Datei]"
    }
  }
}

/// Woher eine Angabe stammt. Steht als Link unter der Antwort.
struct Quelle: Equatable, Hashable, Sendable, Codable {
  let titel: String
  let adresse: URL
  /// Zum Beispiel "CC BY-SA 4.0", wenn die Quelle das verlangt.
  var lizenz: String?

  /// Zum Beispiel "zeit.de".
  var seite: String {
    let host = adresse.host() ?? adresse.absoluteString
    return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
  }
}

/// Ein Arbeitsschritt eines Plugins, etwa eine Suche.
struct Schritt: Identifiable, Equatable, Sendable, Codable {
  enum Stand: String, Sendable, Codable { case laeuft, fertig, fehler }

  var id = UUID()
  /// Kennung des Plugins.
  let plugin: String
  var text: String
  var stand = Stand.laeuft
  var dauer: Double?
}

// Neue Felder kommen mit der Zeit dazu. Damit alte Chats lesbar bleiben, darf außer dem Kern
// alles fehlen.
extension Nachricht {
  init(from decoder: Decoder) throws {
    let werte = try decoder.container(keyedBy: CodingKeys.self)
    id = try werte.decode(UUID.self, forKey: .id)
    rolle = try werte.decode(Rolle.self, forKey: .rolle)
    text = try werte.decode(String.self, forKey: .text)
    stand = (try? werte.decode(Stand.self, forKey: .stand)) ?? .fertig
    zeit = (try? werte.decode(Date.self, forKey: .zeit)) ?? .distantPast
    gedanken = (try? werte.decode(String.self, forKey: .gedanken)) ?? ""
    denkdauer = try? werte.decode(Double.self, forKey: .denkdauer)
    anhaenge = (try? werte.decode([Anhang].self, forKey: .anhaenge)) ?? []
    schritte = (try? werte.decode([Schritt].self, forKey: .schritte)) ?? []
    quellen = (try? werte.decode([Quelle].self, forKey: .quellen)) ?? []
  }
}
