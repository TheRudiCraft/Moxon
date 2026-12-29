// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

/// Wie die App das Gerät nennt, auf dem sie läuft, und wo man ihr dort etwas erlaubt.
enum Geraetename {
  #if targetEnvironment(macCatalyst)
    static let name = "Mac"
    static let der = "der Mac"
    static let den = "den Mac"
    static let derAmSatzanfang = "Der Mac"
    static let einstellungen = "Systemeinstellungen"
    static let system = "macOS"
    static let diktieren = "in den Systemeinstellungen unter Tastatur das Diktat ein"

    static func erlauben(_ was: String) -> String {
      "in den Systemeinstellungen unter Datenschutz & Sicherheit, \(was)"
    }
  #else
    static let name = "iPhone"
    static let der = "das iPhone"
    static let den = "das iPhone"
    static let derAmSatzanfang = "Das iPhone"
    static let einstellungen = "iOS-Einstellungen"
    static let system = "iOS"
    static let diktieren = "in den iOS-Einstellungen unter Allgemein, Tastatur die Diktierfunktion ein"

    static func erlauben(_ was: String) -> String {
      "in den iOS-Einstellungen unter Apps, \(AppInfo.name), \(was)"
    }
  #endif
}
