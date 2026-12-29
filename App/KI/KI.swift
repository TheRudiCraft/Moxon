// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

/// Sucht zu einem Modell die passende Technik heraus.
enum KI {
  static func antrieb(fuer modell: Modell) -> any Antrieb {
    #if targetEnvironment(simulator)
      Attrappe()
    #else
      #if canImport(CTensorFold)
        if modell.technik == .tensorfold { return TensorFoldAntrieb() }
      #endif
      return LlamaAntrieb()
    #endif
  }
}
