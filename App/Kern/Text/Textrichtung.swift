// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

/// In welche Richtung läuft ein Text? Wie im Unicode-Standard entscheidet der erste Buchstabe mit
/// eindeutiger Richtung.
enum Textrichtung {
  static func istRechtsNachLinks(_ text: String) -> Bool {
    for zeichen in text.unicodeScalars where zeichen.properties.isAlphabetic {
      switch zeichen.value {
      case 0x0590...0x08FF, 0xFB1D...0xFDFF, 0xFE70...0xFEFF, 0x10800...0x10FFF, 0x1E800...0x1EFFF: return true
      default: return false
      }
    }
    return false
  }
}
