// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import Observation

/// Ein Plugin gibt der KI Werkzeuge, die sie von selbst benutzt.
///
/// Für ein neues Plugin: Werkzeuge in App/Kern/Werkzeugliste.swift beschreiben, hier einen Typ
/// anlegen und ihn in Pluginverwaltung.swift in die Liste setzen. Mehr ist nicht nötig, Seite,
/// Schalter, Anzeige im Chat und Quellen entstehen daraus von selbst.
@MainActor
protocol Plugin: AnyObject {
  /// Bleibt immer gleich, daran hängt der Schalter.
  var kennung: String { get }
  var name: String { get }
  /// Name eines SF Symbols.
  var symbol: String { get }
  /// Ein Satz: Was macht es?
  var zweck: String { get }
  /// Ein Satz: Welche Daten verlassen das iPhone?
  var daten: String { get }
  var vonAnfangAn: Bool { get }
  var werkzeuge: [Werkzeug] { get }

  /// Fragt nach Berechtigungen, die es braucht. Läuft erst, wenn man es einschaltet.
  /// Gibt zurück, warum es nicht geht, oder `nil`.
  func einschalten() async -> String?
  func ausfuehren(_ aufruf: Werkzeugaufruf, _ lage: Pluginlage) async -> Werkzeugergebnis
}

extension Plugin {
  func einschalten() async -> String? { nil }
}

/// Was ein Plugin über den Chat wissen darf und womit es sich meldet.
struct Pluginlage: @unchecked Sendable {
  /// Was gerade gefragt wurde.
  let frage: String
  /// Alles, was die Person in diesem Chat geschrieben hat.
  var gesagt = ""
  /// So viele Zeichen darf das Ergebnis höchstens haben.
  var zeichen: Int
  /// Angehängte Dateien und wo ihr ganzer Text liegt.
  let dateien: [(anhang: Anhang, volltext: URL)]
  /// Sagt im Chat, was gerade passiert, zum Beispiel "Liest zeit.de".
  let melden: @MainActor (String) -> Void
  /// Zeigt einen Vorschlag und wartet auf Ja oder Nein.
  let bestaetigen: @MainActor (Vorschlag) async -> Bool
  /// Was in dieser Antwort schon nachgesehen wurde.
  var merker: Suchmerker? = nil
  /// Nur in normalen Chats darf etwas gemerkt oder vergessen werden.
  var darfMerken = false
  /// Die anderen gespeicherten Chats, für „Frühere Chats“.
  var fruehere: [Unterhaltung] = []
}

extension Werkzeugergebnis {
  static func fehler(_ text: String) -> Werkzeugergebnis {
    Werkzeugergebnis(text: text, geklappt: false)
  }
}

/// Alle Plugins und welche davon an sind.
@MainActor
@Observable
final class Pluginverwaltung {
  let alle: [any Plugin]
  private(set) var an: Set<String>
  /// Warum sich ein Plugin nicht einschalten ließ.
  private(set) var hinweise: [String: String] = [:]

  init(merkliste: Merkspeicher) {
    alle = [
      Websuche(), Wikipedia(), Wetter(), Rechnen(), Orte(), Kalender(), Erinnerungen(), Dateien(), Merken(merkliste), Fruehere(),
    ]
    let ablage = UserDefaults.standard
    an = Set(
      alle.filter { ablage.object(forKey: "plugin." + $0.kennung) as? Bool ?? $0.vonAnfangAn }.map(\.kennung))
  }

  func istAn(_ plugin: any Plugin) -> Bool { an.contains(plugin.kennung) }

  func schalten(_ plugin: any Plugin, _ ja: Bool) async {
    hinweise[plugin.kennung] = nil
    if ja {
      an.insert(plugin.kennung)
      if let grund = await plugin.einschalten() {
        an.remove(plugin.kennung)
        hinweise[plugin.kennung] = grund
      }
    } else {
      an.remove(plugin.kennung)
    }
    UserDefaults.standard.set(istAn(plugin), forKey: "plugin." + plugin.kennung)
  }

  func plugin(_ kennung: String) -> (any Plugin)? { alle.first { $0.kennung == kennung } }

  func plugin(fuer werkzeug: String) -> (any Plugin)? {
    alle.first { $0.werkzeuge.contains { $0.name == werkzeug } }
  }

  /// Was die KI in diesem Chat aufrufen darf.
  /// Merken geht nur, wenn `merken` gesetzt ist, also in normalen Chats, nie in Tests.
  func werkzeuge(dateien: [Anhang], merken: Bool = false, fruehere: Bool = false) -> [Werkzeug] {
    // Nachlesen lohnt sich nur, wenn eine Datei nicht schon ganz im Chat steht.
    let nachlesen = dateien.contains { ($0.zeichen ?? 0) > ($0.auszug?.count ?? 0) }
    return alle.filter {
      istAn($0) && ($0.kennung != Dateien.kennung || nachlesen) && ($0.kennung != Merken.kennung || merken)
        && ($0.kennung != Fruehere.kennung || fruehere)
    }.flatMap(\.werkzeuge)
  }

  func ausfuehren(_ aufruf: Werkzeugaufruf, _ lage: Pluginlage) async -> Werkzeugergebnis {
    guard let plugin = plugin(fuer: aufruf.werkzeug), istAn(plugin) else {
      return .fehler("Dieses Werkzeug gibt es nicht. Antworte aus deinem Wissen.")
    }
    var lage = lage
    let suchend = [Werkzeugliste.websuche, Werkzeugliste.webseite, Werkzeugliste.wikipedia, Werkzeugliste.orte]
      .contains { $0.name == aufruf.werkzeug }
    let worte = aufruf.angaben.values.joined(separator: " ")
    if suchend, let merker = lage.merker {
      if merker.kennt(aufruf.werkzeug, worte) { return .fehler(Schritte.schonGemacht) }
      if merker.anzahl > 0 { lage.zeichen = min(lage.zeichen, Schritte.folgesuche) }
    }
    var ergebnis = await plugin.ausfuehren(aufruf, lage)
    if suchend, ergebnis.geklappt { lage.merker?.merken(aufruf.werkzeug, worte) }
    // Weiß ein Plugin etwas nicht, das im Web steht, wird gleich danach gesucht.
    if let suche = ergebnis.nachsuchen, let web = self.plugin(fuer: Werkzeugliste.websuche.name), istAn(web) {
      var rest = lage
      rest.zeichen = max(1200, lage.zeichen - ergebnis.text.count)
      let dazu = await web.ausfuehren(Werkzeugaufruf(Werkzeugliste.websuche.name, ["suche": suche]), rest)
      ergebnis.text += "\n\nDazu aus der Websuche:\n" + dazu.text
      ergebnis.quellen += dazu.quellen
    }
    ergebnis.text = Webtext.abschneiden(ergebnis.text, lage.zeichen + 400)
    Protokoll.gemeinsam.schreiben(
      "Plugin \(plugin.name): \(ergebnis.geklappt ? "ok" : "kein Ergebnis"), \(ergebnis.text.count) Zeichen")
    return ergebnis
  }
}

/// Holt Daten von offiziellen Schnittstellen.
enum Abruf {
  enum Fehler: LocalizedError, Equatable {
    case offline
    case status(Int)

    var errorDescription: String? {
      switch self {
      case .offline: "Gerade gibt es kein Internet."
      case .status(let nummer): "Der Dienst antwortet nicht richtig (\(nummer))."
      }
    }
  }

  static let vorstellung = "\(AppInfo.name)/\(AppInfo.version) URLSession"
  /// Wikimedia verlangt eine Stelle, an die man sich wenden kann. Alle anderen Dienste
  /// bekommen sie nicht zu sehen.
  static let vorstellungMitKontakt =
    "\(AppInfo.name)/\(AppInfo.version) (https://github.com/TheRudiCraft) URLSession"

  private static let sitzung: URLSession = {
    let einstellungen = URLSessionConfiguration.ephemeral
    einstellungen.timeoutIntervalForRequest = 12
    einstellungen.httpAdditionalHeaders = ["User-Agent": vorstellung]
    return URLSession(configuration: einstellungen)
  }()

  static func json<Antwort: Decodable>(
    _ adresse: String, _ angaben: [String: String], mitKontakt: Bool = false, als: Antwort.Type
  ) async throws -> Antwort {
    var teile = URLComponents(string: adresse)!
    teile.queryItems = angaben.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
    var anfrage = URLRequest(url: teile.url!)
    if mitKontakt { anfrage.setValue(vorstellungMitKontakt, forHTTPHeaderField: "User-Agent") }
    return try await json(anfrage, als: als)
  }

  static func json<Antwort: Decodable>(_ anfrage: URLRequest, als: Antwort.Type) async throws -> Antwort {
    if await Netz.gemeinsam.stand == .keins { throw Fehler.offline }
    let (daten, antwort) = try await sitzung.data(for: anfrage)
    let status = (antwort as? HTTPURLResponse)?.statusCode ?? 0
    guard (200..<300).contains(status) else { throw Fehler.status(status) }
    return try JSONDecoder().decode(als, from: daten)
  }

  /// Was die KI erfährt, wenn es nicht geklappt hat.
  static func gescheitert(_ fehler: Error, _ dienst: String) -> Werkzeugergebnis {
    Protokoll.gemeinsam.schreiben("\(dienst): \(fehler)")
    if fehler as? Abruf.Fehler == .offline || (fehler as? URLError)?.code == .notConnectedToInternet {
      return .fehler(
        "\(Geraetename.derAmSatzanfang) hat gerade kein Internet. Sag das ehrlich dazu und antworte aus deinem Wissen, falls das geht.")
    }
    return .fehler("\(dienst) antwortet gerade nicht. Sag das ehrlich und antworte aus deinem Wissen, falls das geht.")
  }
}
