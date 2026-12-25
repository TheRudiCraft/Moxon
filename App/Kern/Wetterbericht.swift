// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Macht aus den Zahlen von Open-Meteo einen Text für die KI.
enum Wetterbericht {
  struct Orte: Decodable {
    struct Ort: Decodable {
      let name: String
      let latitude: Double
      let longitude: Double
      var admin1: String?
      var country: String?
    }
    let results: [Ort]?
  }

  struct Daten: Decodable {
    struct Jetzt: Decodable {
      let time: String
      let temperature_2m: Double
      let apparent_temperature: Double
      let weather_code: Int
      let wind_speed_10m: Double
    }
    struct Stunden: Decodable {
      let time: [String]
      let temperature_2m: [Double?]
      let weather_code: [Int?]
      let precipitation_probability: [Double?]
      let wind_speed_10m: [Double?]
    }
    struct Tage: Decodable {
      let time: [String]
      let weather_code: [Int?]
      let temperature_2m_min: [Double?]
      let temperature_2m_max: [Double?]
      let precipitation_probability_max: [Double?]
      let precipitation_sum: [Double?]
      let wind_speed_10m_max: [Double?]
      let sunrise: [String]
      let sunset: [String]
    }
    let current: Jetzt
    let hourly: Stunden
    let daily: Tage
  }

  /// Der Dienst sucht nur nach dem reinen Ortsnamen.
  static func suchname(_ ort: String) -> String {
    ort.split(separator: ",").first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ort
  }

  static func angaben(_ ort: Orte.Ort, tage: Int) -> [String: String] {
    [
      "latitude": String(ort.latitude), "longitude": String(ort.longitude), "timezone": "auto",
      "forecast_days": String(tage),
      "current": "temperature_2m,apparent_temperature,weather_code,wind_speed_10m",
      "hourly": "temperature_2m,weather_code,precipitation_probability,wind_speed_10m",
      "daily":
        "weather_code,temperature_2m_min,temperature_2m_max,precipitation_probability_max,precipitation_sum,wind_speed_10m_max,sunrise,sunset",
    ]
  }

  static func text(_ daten: Daten, _ ort: Orte.Ort) -> String {
    let jetzt = daten.current
    var zeilen = [
      "Wetter für " + [ort.name, ort.admin1, ort.country].compactMap { $0 }.joined(separator: ", "),
      "Jetzt (\(uhr(jetzt.time)) Uhr dort): \(wort(jetzt.weather_code)), \(rund(jetzt.temperature_2m)) Grad, "
        + "gefühlt \(rund(jetzt.apparent_temperature)) Grad, Wind \(rund(jetzt.wind_speed_10m)) km/h",
    ]
    let tage = daten.daily
    for (nummer, tag) in tage.time.enumerated() {
      zeilen.append(
        "\(name(tag, nummer)): \(wort(tage.weather_code[nummer])), \(rund(tage.temperature_2m_min[nummer])) bis "
          + "\(rund(tage.temperature_2m_max[nummer])) Grad, Regenrisiko \(rund(tage.precipitation_probability_max[nummer])) Prozent, "
          + "\(menge(tage.precipitation_sum[nummer])) mm Niederschlag, Wind bis \(rund(tage.wind_speed_10m_max[nummer])) km/h, "
          + "Sonne \(uhr(tage.sunrise[nummer])) bis \(uhr(tage.sunset[nummer]))")
      // Einzelne Stunden nur für die ersten beiden Tage, mehr verwirrt eher.
      guard nummer < 2 else { continue }
      let stunden = daten.hourly
      let auswahl = stunden.time.indices.filter { stelle in
        stunden.time[stelle].hasPrefix(tag) && stunden.time[stelle] >= jetzt.time
          && ["08:00", "11:00", "14:00", "17:00", "20:00"].contains(uhr(stunden.time[stelle]))
      }
      for stelle in auswahl {
        zeilen.append(
          "  \(uhr(stunden.time[stelle])) Uhr: \(rund(stunden.temperature_2m[stelle])) Grad, \(wort(stunden.weather_code[stelle])), "
            + "Regenrisiko \(rund(stunden.precipitation_probability[stelle])) Prozent, Wind \(rund(stunden.wind_speed_10m[stelle])) km/h")
      }
    }
    return zeilen.joined(separator: "\n")
  }

  private static func uhr(_ zeit: String) -> String { String(zeit.split(separator: "T").last ?? "") }

  private static func rund(_ wert: Double?) -> String {
    guard let wert else { return "unbekannt" }
    // Sonst kommt bei minus 0,3 eine "-0" heraus.
    let ganz = Int(wert.rounded())
    return String(ganz)
  }

  private static func menge(_ wert: Double?) -> String {
    guard let wert else { return "unbekannt" }
    return String(format: "%.1f", wert).replacingOccurrences(of: ".", with: ",")
  }

  private static func name(_ tag: String, _ nummer: Int) -> String {
    let lesen = DateFormatter()
    lesen.locale = Locale(identifier: "en_US_POSIX")
    lesen.timeZone = TimeZone(identifier: "UTC")
    lesen.dateFormat = "yyyy-MM-dd"
    guard let datum = lesen.date(from: tag) else { return tag }
    let schreiben = DateFormatter()
    schreiben.locale = Locale(identifier: "de_DE")
    schreiben.timeZone = lesen.timeZone
    schreiben.dateFormat = "EEEE, d. MMMM"
    let vorsatz = nummer == 0 ? "Heute, " : nummer == 1 ? "Morgen, " : ""
    return vorsatz + schreiben.string(from: datum)
  }

  /// Wettercodes der WMO, so wie Open-Meteo sie benutzt.
  static func wort(_ code: Int?) -> String {
    switch code {
    case 0: "klar"
    case 1: "überwiegend klar"
    case 2: "teils bewölkt"
    case 3: "bedeckt"
    case 45, 48: "Nebel"
    case 51, 53, 55: "Nieselregen"
    case 56, 57: "gefrierender Nieselregen"
    case 61: "leichter Regen"
    case 63: "Regen"
    case 65: "starker Regen"
    case 66, 67: "gefrierender Regen"
    case 71: "leichter Schneefall"
    case 73: "Schneefall"
    case 75: "starker Schneefall"
    case 77: "Schneegriesel"
    case 80, 81: "Regenschauer"
    case 82: "heftige Regenschauer"
    case 85, 86: "Schneeschauer"
    case 95: "Gewitter"
    case 96, 99: "Gewitter mit Hagel"
    default: "unbekannt"
    }
  }
}
