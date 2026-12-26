// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import CoreLocation
import Foundation
import MapKit

/// Findet Orte über Apple Karten.
@MainActor
final class Orte: NSObject, Plugin, CLLocationManagerDelegate {
  let kennung = "orte"
  let name = "Orte"
  let symbol = "mappin.and.ellipse"
  let zweck = "Findet Läden, Lokale und Adressen, auch in deiner Nähe."
  let daten = "Der Suchbegriff und dein ungefährer Standort gehen an Apple."
  let vonAnfangAn = false
  let werkzeuge = [Werkzeugliste.orte]

  private lazy var ortung: CLLocationManager = {
    let ortung = CLLocationManager()
    ortung.delegate = self
    ortung.desiredAccuracy = kCLLocationAccuracyHundredMeters
    return ortung
  }()
  private var wartetAufErlaubnis: CheckedContinuation<Void, Never>?
  private var wartetAufStandort: CheckedContinuation<CLLocation?, Never>?

  func einschalten() async -> String? {
    if ortung.authorizationStatus == .notDetermined {
      await withCheckedContinuation { weiter in
        wartetAufErlaubnis = weiter
        ortung.requestWhenInUseAuthorization()
      }
    }
    // Ohne Standort geht es auch, dann nur mit Angabe einer Stadt.
    return nil
  }

  func ausfuehren(_ aufruf: Werkzeugaufruf, _ lage: Pluginlage) async -> Werkzeugergebnis {
    guard let suche = aufruf.text("suche") else { return .fehler("Es fehlt, wonach gesucht wird.") }
    if Netz.gemeinsam.stand == .keins { return Abruf.gescheitert(Abruf.Fehler.offline, name) }
    let bei = aufruf.text("bei")
    lage.melden(bei.map { "Sucht \(suche) in \($0)" } ?? "Sucht \(suche) in der Nähe")

    let anfrage = MKLocalSearch.Request()
    anfrage.naturalLanguageQuery = suche
    var mitte: CLLocation?
    if let bei {
      mitte = await ort(bei)
      if mitte == nil { anfrage.naturalLanguageQuery = "\(suche) \(bei)" }
    } else {
      mitte = await standort()
      if mitte == nil {
        return .fehler("Der Standort ist nicht bekannt. Frag, in welcher Stadt gesucht werden soll.")
      }
    }
    if let mitte {
      anfrage.region = MKCoordinateRegion(
        center: mitte.coordinate, latitudinalMeters: 8000, longitudinalMeters: 8000)
    }
    do {
      let treffer = try await MKLocalSearch(request: anfrage).start().mapItems
        .map { ziel in (ziel, mitte.flatMap { von in ziel.placemark.location?.distance(from: von) }) }
        .sorted { ($0.1 ?? 0) < ($1.1 ?? 0) }.prefix(6)
      guard !treffer.isEmpty else { return .fehler("Apple Karten hat nichts gefunden.") }
      lage.melden("\(treffer.count) Orte gefunden")
      let zeilen = treffer.map { ziel, weg -> String in
        var teile = [ziel.name ?? "Ohne Namen", Self.anschrift(ziel.placemark)]
        if let weg {
          teile.append(
            weg < 950 ? "\(Int((weg / 50).rounded()) * 50) m entfernt" : String(format: "%.1f km entfernt", weg / 1000))
        }
        if let telefon = ziel.phoneNumber { teile.append("Telefon \(telefon)") }
        return "- " + teile.filter { !$0.isEmpty }.joined(separator: ", ")
      }
      var ergebnis = Werkzeugergebnis(
        text: Webtext.entschaerft(
          "Von Apple Karten, Entfernung als Luftlinie. Öffnungszeiten stehen hier nicht.\n"
            + zeilen.joined(separator: "\n")),
        quellen: treffer.compactMap { ziel, _ in Self.link(ziel).map { Quelle(titel: ziel.name ?? "Ort", adresse: $0) } })
      // Apple Karten kennt keine Öffnungszeiten. Ist danach gefragt, wird für den Treffer im Web
      // nachgesehen, der zur Frage passt, nicht einfach für den nächsten.
      if Webtext.fragtOeffnungszeiten(lage.frage) {
        let ziele = treffer.map(\.0)
        let ziel = ziele[
          Webtext.passendster(
            "\(suche) \(bei ?? "")", ziele.map { "\($0.name ?? "") \(Self.anschrift($0.placemark))" })]
        ergebnis.nachsuchen = [ziel.name ?? suche, ziel.placemark.thoroughfare, ziel.placemark.locality, "Öffnungszeiten"]
          .compactMap { $0 }.joined(separator: " ")
      }
      return ergebnis
    } catch {
      return Abruf.gescheitert(error, "Apple Karten")
    }
  }

  private static func anschrift(_ ort: MKPlacemark) -> String {
    let strasse = [ort.thoroughfare, ort.subThoroughfare].compactMap { $0 }.joined(separator: " ")
    let stadt = [ort.postalCode, ort.locality].compactMap { $0 }.joined(separator: " ")
    return [strasse, stadt].filter { !$0.isEmpty }.joined(separator: ", ")
  }

  private static func link(_ ziel: MKMapItem) -> URL? {
    var teile = URLComponents(string: "https://maps.apple.com/")!
    let stelle = ziel.placemark.coordinate
    teile.queryItems = [
      URLQueryItem(name: "q", value: ziel.name), URLQueryItem(name: "ll", value: "\(stelle.latitude),\(stelle.longitude)"),
    ]
    return teile.url
  }

  private func ort(_ name: String) async -> CLLocation? {
    let anfrage = MKLocalSearch.Request()
    anfrage.naturalLanguageQuery = name
    anfrage.resultTypes = .address
    return try? await MKLocalSearch(request: anfrage).start().mapItems.first?.placemark.location
  }

  private func standort() async -> CLLocation? {
    guard [.authorizedWhenInUse, .authorizedAlways].contains(ortung.authorizationStatus) else { return nil }
    if let bekannt = ortung.location, bekannt.timestamp.timeIntervalSinceNow > -300 { return bekannt }
    let frist = Task {
      try await Task.sleep(for: .seconds(8))
      gefunden(ortung.location)
    }
    defer { frist.cancel() }
    return await withCheckedContinuation { weiter in
      wartetAufStandort = weiter
      ortung.requestLocation()
    }
  }

  private func gefunden(_ stelle: CLLocation?) {
    wartetAufStandort?.resume(returning: stelle)
    wartetAufStandort = nil
  }

  nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    MainActor.assumeIsolated {
      guard ortung.authorizationStatus != .notDetermined else { return }
      wartetAufErlaubnis?.resume()
      wartetAufErlaubnis = nil
    }
  }

  nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    MainActor.assumeIsolated { gefunden(locations.last) }
  }

  nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
    MainActor.assumeIsolated { gefunden(nil) }
  }
}
