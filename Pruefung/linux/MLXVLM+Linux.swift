// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

// Ersetzt MLXVLM in der Kopie von mlx-swift-lm. Der Bildteil braucht Apples CoreImage, auf Linux
// rechnet deshalb die Textfassung desselben Modells.

@_exported import MLXLLM

public typealias VLMModelFactory = LLMModelFactory
