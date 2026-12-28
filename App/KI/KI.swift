// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

/// Sucht zu einem Modell die passende Technik heraus.
enum KI {
  static func antrieb(fuer modell: Modell) -> any Antrieb {
    #if targetEnvironment(simulator)
      Attrappe()
    #else
      switch modell.technik {
      case .tensorfold:
        #if canImport(CTensorFold)
          return TensorFoldAntrieb()
        #else
          return MLXAntrieb()
        #endif
      case .dory:
        #if canImport(CDory)
          return DoryAntrieb()
        #else
          return MLXAntrieb()
        #endif
      case .mlx: return MLXAntrieb()
      case .llama:
        #if canImport(llama)
          return LlamaAntrieb()
        #else
          return MLXAntrieb()
        #endif
      }
    #endif
  }
}
