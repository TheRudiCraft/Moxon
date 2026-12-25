// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Wo die App ihre Dateien ablegt.
enum Ordner {
  /// Je Modell ein Ordner. Kommt nicht ins iCloud-Backup, man kann alles jederzeit neu laden.
  static let modelle: URL = {
    var ordner = anlegen(URL.applicationSupportDirectory.appending(path: "Modelle"))
    var werte = URLResourceValues()
    werte.isExcludedFromBackup = true
    try? ordner.setResourceValues(werte)
    return ordner
  }()

  /// Chats mit Bildern und Dateien. Kommen ins Backup.
  static let chats = anlegen(URL.applicationSupportDirectory.appending(path: "Chats"))

  static let protokoll = anlegen(URL.applicationSupportDirectory.appending(path: "Protokoll"))

  private static func anlegen(_ ordner: URL) -> URL {
    try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
    return ordner
  }
}
