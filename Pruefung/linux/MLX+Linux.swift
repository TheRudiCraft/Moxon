// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

// Kommt in die Kopie von mlx-swift: Auf Linux ohne CUDA fehlt GPU, mlx-swift-lm fragt es aber ab.

public enum GPU {
  public struct DeviceInfo: Sendable {
    public let architecture = "cpu"
  }

  public static func deviceInfo() -> DeviceInfo { DeviceInfo() }
  public static func maxRecommendedWorkingSetBytes() -> Int? { nil }
}
