// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import UIKit
import WebKit

/// Sucht im Internet und liest die besten Seiten, alles direkt auf dem iPhone.
@MainActor
final class Websuche: Plugin {
  let kennung = "websuche"
  let name = "Websuche"
  let symbol = "magnifyingglass"
  let zweck = "Sucht im Internet, wenn eine Frage aktuelle Angaben braucht, und liest die besten Seiten."
  let daten =
    "Die Suchbegriffe gehen an DuckDuckGo, ersatzweise an Tavily. Die gelesenen Seiten sehen deine Internetadresse."
  let vonAnfangAn = true
  let werkzeuge = [Werkzeugliste.websuche, Werkzeugliste.webseite, Werkzeugliste.pruefen]

  /// In dieser Reihenfolge. Klappt eine nicht, kommt die nächste.
  private let quellen: [any Suchquelle] = [DuckDuckGo(), Tavily()]
  private let leser = Seitenleser()

  func ausfuehren(_ aufruf: Werkzeugaufruf, _ lage: Pluginlage) async -> Werkzeugergebnis {
    if Netz.gemeinsam.stand == .keins { return Abruf.gescheitert(Abruf.Fehler.offline, name) }
    if aufruf.werkzeug == Werkzeugliste.webseite.name { return await lesen(aufruf, lage) }
    if aufruf.werkzeug == Werkzeugliste.pruefen.name { return await pruefen(aufruf, lage) }
    guard let begriffe = aufruf.text("suche") else { return .fehler("Es fehlen die Suchbegriffe.") }

    let heute = Date()
    lage.melden("Sucht nach \(begriffe)")
    let treffer: [Suchtreffer]
    do {
      treffer = try await suchen(begriffe)
    } catch is CancellationError {
      return .fehler("Abgebrochen.")
    } catch Suchfehler.nichts {
      return .fehler("Die Suche hat nichts gefunden. Sag das ehrlich.")
    } catch {
      return Abruf.gescheitert(error, "Die Websuche")
    }

    let gelesen = await ganzLesen(treffer, lage)
    if Task.isCancelled { return .fehler("Abgebrochen.") }

    // Die ersten Treffer und alle gelesenen, auch wenn ein Ersatz weiter hinten steht.
    var zeigen = Array(treffer.indices.prefix(Webtext.trefferGezeigt))
    for nummer in gelesen.keys.sorted() where !zeigen.contains(nummer) {
      if let frei = zeigen.lastIndex(where: { gelesen[$0] == nil }) { zeigen.remove(at: frei) }
      zeigen.append(nummer)
    }
    let eintraege = Webtext.reihen(
      zeigen.map { nummer in
        let treffer = treffer[nummer]
        let seite = gelesen[nummer]
        return Webtext.Eintrag(
          treffer: treffer, text: seite?.text,
          datum: seite?.datum ?? Webtext.datumAusKurztext(treffer.auszug, heute: heute))
      }, frage: lage.frage + " " + begriffe, heute: heute)
    let ganz = eintraege.filter { $0.text != nil }
    lage.melden(
      ganz.isEmpty
        ? "Las die Kurztexte zu \(begriffe)" : "Las \(ganz.map(\.treffer.seite).joined(separator: ", "))")
    return Werkzeugergebnis(
      text: Webtext.ergebnis(eintraege, frage: begriffe + " " + lage.frage, zeichen: lage.zeichen),
      quellen: (ganz.isEmpty ? eintraege : ganz).map { Quelle(titel: $0.treffer.titel, adresse: $0.treffer.adresse) })
  }

  /// Die Treffer der ersten Quelle, die welche liefert.
  private func suchen(_ begriffe: String) async throws -> [Suchtreffer] {
    var fehler: Error = Suchfehler.nichts
    for quelle in quellen {
      do {
        // Mehr als gezeigt werden, als Ersatz für Seiten ohne brauchbaren Text.
        let treffer = Webtext.auswahl(try await quelle.suchen(begriffe), anzahl: 10)
        if !treffer.isEmpty { return treffer }
      } catch {
        fehler = error
        Protokoll.gemeinsam.schreiben("\(quelle.name): \(error)")
      }
      if Task.isCancelled { throw CancellationError() }
    }
    throw fehler
  }

  /// Sieht mehrere Namen oder Dinge nacheinander nach, nur in den Kurztexten.
  private func pruefen(_ aufruf: Werkzeugaufruf, _ lage: Pluginlage) async -> Werkzeugergebnis {
    let namen = Schritte.liste(aufruf.text("liste") ?? "")
    guard !namen.isEmpty else { return .fehler("Es fehlt die Liste.") }
    let ergebnis = await Schritte.pruefen(
      namen, wozu: aufruf.text("wozu") ?? "", zeichen: min(lage.zeichen, Schritte.folgesuche), merker: lage.merker,
      stand: { nummer, name in await lage.melden("Prüft \(nummer) von \(namen.count): \(name)") },
      suchen: { begriffe in
        // Nicht alles auf einmal anklopfen, sonst hält DuckDuckGo es für einen Automaten.
        try await Task.sleep(for: .milliseconds(700))
        do { return try await self.suchen(begriffe) } catch Suchfehler.nichts { return [] }
      })
    guard !ergebnis.geprueft.isEmpty else {
      return Werkzeugergebnis(text: ergebnis.text, geklappt: false)
    }
    lage.melden("Geprüft: \(ergebnis.geprueft.joined(separator: ", "))")
    return Werkzeugergebnis(
      text: ergebnis.text, quellen: ergebnis.treffer.prefix(6).map { Quelle(titel: $0.titel, adresse: $0.adresse) })
  }

  /// Liest die besten Seiten, gleichzeitig, sonst dauert es dreimal so lang. Kommt von einer
  /// kein brauchbarer Text, ist einmal der nächste Treffer dran.
  private func ganzLesen(_ treffer: [Suchtreffer], _ lage: Pluginlage) async -> [Int: Seitenleser.Seite] {
    var gelesen: [Int: Seitenleser.Seite] = [:]
    var naechster = 0
    for _ in 0..<2 where gelesen.count < Webtext.seitenGelesen && naechster < treffer.count {
      let bis = min(treffer.count, naechster + Webtext.seitenGelesen - gelesen.count)
      lage.melden("Liest \(treffer[naechster..<bis].map(\.seite).joined(separator: ", "))")
      await withTaskGroup(of: (Int, Seitenleser.Seite?).self) { gruppe in
        for nummer in naechster..<bis {
          gruppe.addTask { [leser] in (nummer, try? await leser.lesen(treffer[nummer].adresse)) }
        }
        for await (nummer, seite) in gruppe {
          if let seite, Webtext.brauchbar(seite.text) { gelesen[nummer] = seite }
        }
      }
      naechster = bis
      if Task.isCancelled { break }
    }
    return gelesen
  }

  private func lesen(_ aufruf: Werkzeugaufruf, _ lage: Pluginlage) async -> Werkzeugergebnis {
    guard var roh = aufruf.text("adresse") else { return .fehler("Es fehlt die Adresse.") }
    if !roh.contains("://") { roh = "https://" + roh }
    guard let adresse = URL(string: roh), ["http", "https"].contains(adresse.scheme), adresse.host() != nil else {
      return .fehler("Das ist keine gültige Adresse.")
    }
    // Eine fremde Seite könnte der KI sonst einreden, Daten an eine andere Adresse zu schicken.
    let seite = Quelle(titel: "", adresse: adresse).seite
    guard (lage.gesagt + lage.frage).localizedCaseInsensitiveContains(seite) else {
      return .fehler("Diese Adresse hat die Person nicht genannt. Benutz stattdessen die Websuche.")
    }
    lage.melden("Liest \(adresse.host() ?? roh)")
    do {
      let seite = try await leser.lesen(adresse)
      let treffer = Suchtreffer(titel: seite.titel, adresse: adresse, auszug: "")
      return Werkzeugergebnis(
        text: Webtext.ergebnis(
          [Webtext.Eintrag(treffer: treffer, text: seite.text, datum: seite.datum)], frage: lage.frage,
          zeichen: lage.zeichen),
        quellen: [Quelle(titel: seite.titel.isEmpty ? roh : seite.titel, adresse: adresse)])
    } catch {
      return Abruf.gescheitert(error, "Die Seite")
    }
  }
}

enum Suchfehler: Error, Equatable {
  case nichts
  /// DuckDuckGo will sehen, dass ein Mensch davor sitzt. Das umgehen wir nicht.
  case willMensch
  case aufgebraucht
  case kaputt(String)
}

/// Woher die Treffer kommen. Austauschbar.
@MainActor
protocol Suchquelle {
  var name: String { get }
  func suchen(_ begriffe: String) async throws -> [Suchtreffer]
}

/// Die ganz normale Ergebnisseite von DuckDuckGo in einem unsichtbaren Browserfenster.
@MainActor
final class DuckDuckGo: Suchquelle {
  let name = "DuckDuckGo"
  /// Nach einer Rückfrage eine Weile in Ruhe lassen.
  private var gesperrtBis = Date.distantPast

  func suchen(_ begriffe: String) async throws -> [Suchtreffer] {
    guard gesperrtBis < Date() else { throw Suchfehler.willMensch }
    var adresse = URLComponents(string: "https://duckduckgo.com/")!
    adresse.queryItems = [
      URLQueryItem(name: "q", value: begriffe), URLQueryItem(name: "kl", value: "de-de"),
      URLQueryItem(name: "ia", value: "web"),
    ]
    let fenster = Webfenster()
    defer { fenster.schliessen() }
    try await fenster.laden(adresse.url!, hoechstens: 10)
    let antwort = try await fenster.ausfuehren(Webskript.treffer)
    let eintraege = antwort["treffer"] as? [[String: Any]] ?? []
    switch antwort["stand"] as? String {
    case "da":
      return eintraege.compactMap { eintrag in
        guard let titel = eintrag["titel"] as? String,
          let ziel = (eintrag["adresse"] as? String).flatMap(URL.init(string:))
        else { return nil }
        return Suchtreffer(titel: titel, adresse: ziel, auszug: eintrag["auszug"] as? String ?? "")
      }
    case "nichts": throw Suchfehler.nichts
    case "mensch":
      gesperrtBis = Date(timeIntervalSinceNow: 15 * 60)
      throw Suchfehler.willMensch
    default: throw Suchfehler.kaputt("keine Treffer auf der Seite gefunden")
    }
  }
}

/// Ersatz, falls DuckDuckGo nicht will. Geht ohne Schlüssel mit wenigen Suchen, mit eigenem
/// kostenlosem Schlüssel mit mehr.
@MainActor
final class Tavily: Suchquelle {
  static let schluesselname = "tavily"
  let name = "Tavily"

  private struct Antwort: Decodable {
    struct Treffer: Decodable {
      let title: String
      let url: String
      let content: String
    }
    let results: [Treffer]
  }

  func suchen(_ begriffe: String) async throws -> [Suchtreffer] {
    var anfrage = URLRequest(url: URL(string: "https://api.tavily.com/search")!)
    anfrage.httpMethod = "POST"
    anfrage.setValue("application/json", forHTTPHeaderField: "Content-Type")
    if let schluessel = Schluesselbund.lesen(Self.schluesselname) {
      anfrage.setValue("Bearer \(schluessel)", forHTTPHeaderField: "Authorization")
    } else {
      anfrage.setValue("keyless", forHTTPHeaderField: "X-Tavily-Access-Mode")
    }
    anfrage.httpBody = try JSONSerialization.data(withJSONObject: ["query": begriffe, "max_results": 6])
    do {
      return try await Abruf.json(anfrage, als: Antwort.self).results.compactMap { treffer in
        URL(string: treffer.url).map { Suchtreffer(titel: treffer.title, adresse: $0, auszug: treffer.content) }
      }
    } catch Abruf.Fehler.status(let nummer) where [429, 432, 433].contains(nummer) {
      throw Suchfehler.aufgebraucht
    }
  }
}

/// Lädt eine Seite und gibt nur ihren Haupttext zurück.
@MainActor
final class Seitenleser {
  struct Seite: Sendable {
    let titel: String
    let text: String
    let datum: Date?
  }

  func lesen(_ adresse: URL) async throws -> Seite {
    let fenster = Webfenster()
    defer { fenster.schliessen() }
    try await fenster.laden(adresse, hoechstens: 8)
    let antwort = try await fenster.ausfuehren(Webskript.haupttext)
    let text = antwort["text"] as? String ?? ""
    guard text.count > 40 else { throw Suchfehler.kaputt("kein Text auf \(adresse.host() ?? "der Seite")") }
    let datum = Webtext.datum(
      geaendert: antwort["geaendert"] as? [String] ?? [], veroeffentlicht: antwort["veroeffentlicht"] as? [String] ?? [],
      kopf: antwort["kopf"] as? String ?? "", heute: Date())
    return Seite(titel: antwort["titel"] as? String ?? "", text: text, datum: datum)
  }
}

private enum Webskript {
  static let treffer = datei("Suchtreffer")
  static let haupttext = datei("Readability") + "\n" + datei("Seitentext")

  private static func datei(_ name: String) -> String {
    Bundle.main.url(forResource: name, withExtension: "js")
      .flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
  }
}

/// Ein Browserfenster, das man nicht sieht. Es ist das normale WebKit mit seiner normalen
/// Kennung, vergisst nach jeder Seite alles und lädt weder Bilder noch Videos.
@MainActor
final class Webfenster: NSObject, WKNavigationDelegate {
  private let browser: WKWebView
  private var wartet: CheckedContinuation<Void, Error>?
  private static var sperrliste: WKContentRuleList?

  override init() {
    let einstellungen = WKWebViewConfiguration()
    einstellungen.websiteDataStore = .nonPersistent()
    einstellungen.mediaTypesRequiringUserActionForPlayback = .all
    browser = WKWebView(frame: CGRect(x: 0, y: 0, width: 430, height: 900), configuration: einstellungen)
    super.init()
    browser.navigationDelegate = self
    browser.isUserInteractionEnabled = false
    browser.accessibilityElementsHidden = true
    // Außerhalb eines Fensters bremst iOS Webseiten aus, deshalb liegt es ganz hinten.
    let szene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    szene?.windows.first?.insertSubview(browser, at: 0)
  }

  func schliessen() {
    fertig(.failure(CancellationError()))
    browser.stopLoading()
    browser.removeFromSuperview()
  }

  func laden(_ adresse: URL, hoechstens sekunden: Double) async throws {
    if let liste = await Self.ladeSperrliste() { browser.configuration.userContentController.add(liste) }
    let frist = Task {
      try await Task.sleep(for: .seconds(sekunden))
      // Bei vielen Seiten steht der Text längst da, nur Werbung lädt noch.
      fertig(browser.url == nil || browser.isLoading && browser.estimatedProgress < 0.3
        ? .failure(URLError(.timedOut)) : .success(()))
    }
    defer { frist.cancel() }
    try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { weiter in
        wartet = weiter
        browser.load(URLRequest(url: adresse, timeoutInterval: sekunden))
      }
    } onCancel: {
      Task { @MainActor in self.fertig(.failure(CancellationError())) }
    }
  }

  /// Läuft getrennt von den Skripten der Seite, damit sie nicht dazwischenfunken können.
  func ausfuehren(_ skript: String) async throws -> [String: Any] {
    let ergebnis = try await browser.callAsyncJavaScript(
      skript, arguments: [:], in: nil, contentWorld: .world(name: "leser"))
    return ergebnis as? [String: Any] ?? [:]
  }

  private func fertig(_ ergebnis: Result<Void, Error>) {
    wartet?.resume(with: ergebnis)
    wartet = nil
  }

  private static func ladeSperrliste() async -> WKContentRuleList? {
    if let sperrliste { return sperrliste }
    let regel = """
      [{"trigger": {"url-filter": ".*", "resource-type": ["image", "media", "font"]}, "action": {"type": "block"}}]
      """
    sperrliste = try? await WKContentRuleListStore.default().compileContentRuleList(
      forIdentifier: "ohne-bilder", encodedContentRuleList: regel)
    return sperrliste
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { fertig(.success(())) }

  func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
    fertig(.failure(error))
  }

  func webView(
    _ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error
  ) {
    fertig(.failure(error))
  }

  /// Nur Seiten aus dem Netz, keine anderen Apps und keine Downloads.
  func webView(
    _ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction
  ) async -> WKNavigationActionPolicy {
    ["http", "https", "about"].contains(navigationAction.request.url?.scheme ?? "") ? .allow : .cancel
  }

  func webView(
    _ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse
  ) async -> WKNavigationResponsePolicy {
    navigationResponse.canShowMIMEType ? .allow : .cancel
  }
}
