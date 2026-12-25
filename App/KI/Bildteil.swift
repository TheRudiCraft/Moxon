// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import MLX
import MLXLMCommon
import MLXNN

/// Der Teil des Modells, der Bilder ansieht, etwa 340 MB. MLX liest ihn beim Laden mit ein, obwohl
/// ihn die meisten Chats nie brauchen.
///
/// Zum Auslagern bekommt er Gewichte, die noch nicht aus der Datei gelesen sind. MLX liest sie von
/// selbst nach, sobald das nächste Bild kommt.
enum Bildteil {
  private static let teile = ["vision_tower", "embed_vision"]

  static func auslagern(aus modell: any BaseLanguageModel, ordner: URL) {
    let module = modell.namedModules().filter { teile.contains($0.0) }
    guard !module.isEmpty else { return }
    do {
      let datei = try loadArrays(url: ordner.appending(path: "model.safetensors"))
      for (name, modul) in module {
        var frisch: [(String, MLXArray)] = []
        for (pfad, alt) in modul.parameters().flattened() {
          guard let neu = datei["\(name).\(pfad)"] ?? datei["model.\(name).\(pfad)"],
            neu.shape == alt.shape, neu.dtype == alt.dtype
          else {
            Protokoll.gemeinsam.schreiben("Bildteil bleibt im RAM, \(name).\(pfad) passt nicht")
            return
          }
          frisch.append((pfad, neu))
        }
        try modul.update(parameters: ModuleParameters.unflattened(frisch), verify: .none)
      }
      Memory.clearCache()
    } catch {
      Protokoll.gemeinsam.schreiben("Bildteil bleibt im RAM: \(error)")
    }
  }
}
