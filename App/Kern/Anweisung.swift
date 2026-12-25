import Foundation

/// Die feste Anweisung an die KI. Der Text steht in App/Texte/Anweisung.txt.
enum Anweisung {
  static func ausfuellen(
    _ vorlage: String, appName: String, heute: Date, zeitzone: TimeZone = .current,
    werkzeuge: [Werkzeug] = [], eigene: String = ""
  ) -> String {
    let datum = DateFormatter()
    datum.locale = Locale(identifier: "de_DE")
    datum.timeZone = zeitzone
    datum.dateFormat = "EEEE, d. MMMM yyyy"
    // Der Teil zwischen den Marken gilt nur, wenn es überhaupt Werkzeuge gibt.
    let (mit, ohne) = werkzeuge.isEmpty ? ("OHNE_WERKZEUGE", "MIT_WERKZEUGEN") : ("MIT_WERKZEUGEN", "OHNE_WERKZEUGE")
    var text = vorlage
    while let anfang = text.range(of: "{\(ohne)}"), let ende = text.range(of: "{/\(ohne)}") {
      text.removeSubrange(anfang.lowerBound..<ende.upperBound)
    }
    text =
      text
      .replacingOccurrences(of: "{\(mit)}", with: "")
      .replacingOccurrences(of: "{/\(mit)}", with: "")
      .replacingOccurrences(of: "{APP_NAME}", with: appName)
      .replacingOccurrences(of: "{DATUM}", with: datum.string(from: heute))
    while text.contains("\n\n\n") { text = text.replacingOccurrences(of: "\n\n\n", with: "\n\n") }
    text = text.trimmingCharacters(in: .whitespacesAndNewlines)
    let wunsch = eigene.trimmingCharacters(in: .whitespacesAndNewlines)
    return wunsch.isEmpty ? text : text + "\n\nDas wünscht sich die Person, mit der du schreibst:\n" + wunsch
  }
}
