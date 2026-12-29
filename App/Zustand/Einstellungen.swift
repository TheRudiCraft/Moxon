// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import Observation
import Security
import SwiftUI

/// Was man in den Einstellungen auswählt. Bleibt auf dem iPhone.
@MainActor
@Observable
final class Einstellungen {
  enum Aussehen: String, CaseIterable, Identifiable {
    case system, hell, dunkel

    var id: String { rawValue }
    var name: String {
      switch self {
      case .system: "Wie \(Geraetename.system)"
      case .hell: "Hell"
      case .dunkel: "Dunkel"
      }
    }
    var schema: ColorScheme? {
      switch self {
      case .system: nil
      case .hell: .light
      case .dunkel: .dark
      }
    }
  }

  var akzent: Gestalt.Akzent { didSet { ablage.set(akzent.rawValue, forKey: "akzent") } }
  var aussehen: Aussehen { didSet { ablage.set(aussehen.rawValue, forKey: "aussehen") } }
  var haptik: Bool { didSet { ablage.set(haptik, forKey: "haptik") } }
  /// Nur am Mac: bei kleinem oder geschlossenem Fenster warten statt fertig schreiben.
  var pausiert: Bool { didSet { ablage.set(pausiert, forKey: Mac.pausieren) } }
  /// Nur am Mac: auch warten, wenn bloß eine andere App vorne ist.
  var pausiertHinten: Bool { didSet { ablage.set(pausiertHinten, forKey: Mac.pausierenHinten) } }
  /// Nur am Mac: nach jeder Antwort das Modell aus dem RAM nehmen.
  var sparsam: Bool { didSet { ablage.set(sparsam, forKey: Mac.sparsam) } }
  /// Eigene Anweisungen an die KI. Standardmäßig leer.
  var anweisungen: String { didSet { ablage.set(anweisungen, forKey: "anweisungen") } }
  /// Damit beginnt ein neuer Chat.
  var stufe: Modell.Stufe { didSet { ablage.set(stufe.rawValue, forKey: "stufe") } }
  var denken: Bool { didSet { ablage.set(denken, forKey: "denken") } }

  @ObservationIgnored private let ablage = UserDefaults.standard

  init() {
    akzent = ablage.string(forKey: "akzent").flatMap(Gestalt.Akzent.init) ?? .messing
    aussehen = ablage.string(forKey: "aussehen").flatMap(Aussehen.init) ?? .system
    haptik = ablage.object(forKey: "haptik") as? Bool ?? true
    pausiert = ablage.bool(forKey: Mac.pausieren)
    pausiertHinten = ablage.bool(forKey: Mac.pausierenHinten)
    sparsam = ablage.bool(forKey: Mac.sparsam)
    anweisungen = ablage.string(forKey: "anweisungen") ?? ""
    stufe = ablage.string(forKey: "stufe").flatMap(Modell.Stufe.init) ?? .klein
    denken = ablage.bool(forKey: "denken")
  }
}

/// Geheimes gehört in den Schlüsselbund, nicht in die Einstellungen.
enum Schluesselbund {
  static func lesen(_ name: String) -> String? {
    var suche = eintrag(name)
    suche[kSecReturnData as String] = true
    var ergebnis: CFTypeRef?
    guard SecItemCopyMatching(suche as CFDictionary, &ergebnis) == errSecSuccess,
      let inhalt = ergebnis as? Data
    else { return nil }
    return String(decoding: inhalt, as: UTF8.self)
  }

  /// Leer oder `nil` löscht den Eintrag.
  static func schreiben(_ wert: String?, _ name: String) {
    SecItemDelete(eintrag(name) as CFDictionary)
    guard let wert, !wert.isEmpty else { return }
    var neu = eintrag(name)
    neu[kSecValueData as String] = Data(wert.utf8)
    neu[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
    SecItemAdd(neu as CFDictionary, nil)
  }

  private static func eintrag(_ name: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: Bundle.main.bundleIdentifier ?? "app",
      kSecAttrAccount as String: name,
    ]
  }
}
