import Foundation

/// Die feste Anweisung an die KI. Der Text steht in App/Texte/Anweisung.txt.
enum Anweisung {
  static func ausfuellen(_ vorlage: String, appName: String, heute: Date, zeitzone: TimeZone = .current)
    -> String
  {
    let datum = DateFormatter()
    datum.locale = Locale(identifier: "de_DE")
    datum.timeZone = zeitzone
    datum.dateFormat = "EEEE, d. MMMM yyyy"
    return
      vorlage
      .replacingOccurrences(of: "{APP_NAME}", with: appName)
      .replacingOccurrences(of: "{DATUM}", with: datum.string(from: heute))
      .trimmingCharacters(in: .whitespacesAndNewlines)
  }
}
