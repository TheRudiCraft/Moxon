// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

#if canImport(FoundationModels)
  import FoundationModels
#endif

/// Apples eingebautes Modell. Springt ein, wenn für den Bildteil der KI zu wenig Speicher frei ist:
/// Es beschreibt das Bild, die KI antwortet dann mit der Beschreibung.
enum Bildbeschreiber {
  /// Für die Testseite.
  static var zustand: String {
    #if canImport(FoundationModels)
      if #available(iOS 27, *) {
        switch SystemLanguageModel.default.availability {
        case .available: return "bereit, kann Bilder"
        case .unavailable(let grund): return "nicht verfügbar (\(grund))"
        }
      }
      if #available(iOS 26, *) {
        return "da, kann in dieser \(Geraetename.system)-Version aber keine Bilder"
      }
    #endif
    return "gibt es hier nicht"
  }

  static func beschreiben(_ bild: URL, frage: String) async -> String {
    #if canImport(FoundationModels)
      if #available(iOS 27, *), case .available = SystemLanguageModel.default.availability {
        do {
          let sitzung = LanguageModelSession(
            instructions: "Beschreibe Bilder genau und sachlich auf Deutsch. Lies vorhandenen Text wörtlich ab.")
          let antwort = try await sitzung.respond {
            "Beschreibe dieses Bild so, dass jemand damit diese Frage beantworten kann: \(frage)"
            Attachment(imageURL: bild)
          }
          Protokoll.gemeinsam.schreiben("Bild von Apples Modell beschrieben, \(antwort.content.count) Zeichen")
          return antwort.content
        } catch {
          Protokoll.gemeinsam.schreiben("Apples Modell konnte das Bild nicht beschreiben: \(error)")
        }
      }
    #endif
    return "Dieses Bild konnte gerade niemand ansehen, weil auf dem \(Geraetename.name) zu wenig Speicher frei ist. Sag das ehrlich."
  }
}
