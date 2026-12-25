// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import MLXLMCommon
import Tokenizers

/// Verbindet den Textzerleger von Hugging Face mit MLX.
struct Tokenlader: MLXLMCommon.TokenizerLoader {
  func load(from directory: URL) async throws -> any MLXLMCommon.Tokenizer {
    Zerleger(innen: try await AutoTokenizer.from(modelFolder: directory))
  }
}

private struct Zerleger: MLXLMCommon.Tokenizer {
  let innen: any Tokenizers.Tokenizer

  var bosToken: String? { innen.bosToken }
  var eosToken: String? { innen.eosToken }
  var unknownToken: String? { innen.unknownToken }

  func encode(text: String, addSpecialTokens: Bool) -> [Int] {
    innen.encode(text: text, addSpecialTokens: addSpecialTokens)
  }

  func decode(tokenIds: [Int], skipSpecialTokens: Bool) -> String {
    innen.decode(tokens: tokenIds, skipSpecialTokens: skipSpecialTokens)
  }

  func convertTokenToId(_ token: String) -> Int? { innen.convertTokenToId(token) }
  func convertIdToToken(_ id: Int) -> String? { innen.convertIdToToken(id) }

  func applyChatTemplate(
    messages: [[String: any Sendable]], tools: [[String: any Sendable]]?,
    additionalContext: [String: any Sendable]?
  ) throws -> [Int] {
    do {
      return try innen.applyChatTemplate(
        messages: messages, tools: tools, additionalContext: additionalContext)
    } catch Tokenizers.TokenizerError.missingChatTemplate {
      throw MLXLMCommon.TokenizerError.missingChatTemplate
    }
  }
}
