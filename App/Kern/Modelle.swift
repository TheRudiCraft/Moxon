// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Einzige Stelle im Code, an der Modellnamen stehen.
///
/// Im Chat sieht man davon nichts, nur die Lizenzseite zeigt `name` und die Lizenz.
struct Modell: Identifiable, Equatable, Sendable {
  /// Stufe, die man in der App auswählen kann.
  enum Stufe: String, Sendable, Codable, CaseIterable, Identifiable {
    case klein, mittel, gross

    var id: String { rawValue }
    var name: String {
      switch self {
      case .klein: "Klein"
      case .mittel: "Mittel"
      case .gross: "Groß"
      }
    }
    /// Steht unter dem Namen in der Auswahl.
    var beschreibung: String {
      switch self {
      case .klein: "Schnell, für den Alltag"
      case .mittel: "Gründlicher, braucht länger"
      case .gross: "Aktuell noch nicht verfügbar"
      }
    }
    /// Dasselbe Modell, gerechnet mit `technik`.
    func modell(_ technik: Technik) -> Modell? {
      switch (self, technik) {
      case (.klein, .llama): .kleinLlama
      case (.mittel, .llama): .mittelLlama
      default: modell
      }
    }
    /// Das Modell zu dieser Stufe. `nil`, solange es noch keines gibt.
    var modell: Modell? {
      switch self {
      case .klein: .klein
      case .mittel: .mittel
      case .gross: nil
      }
    }
  }

  /// Womit das Modell gerechnet wird, siehe Antrieb.swift.
  enum Technik: String, Sendable, Codable, CaseIterable, Identifiable {
    case mlx, llama

    var id: String { rawValue }
    /// Nur für die versteckte Testseite.
    var name: String { self == .mlx ? "MLX" : "llama.cpp" }
  }

  struct Datei: Equatable, Sendable {
    let name: String
    let bytes: Int64
    let sha256: String
  }

  let stufe: Stufe
  let technik: Technik
  /// Name für die Lizenzseite.
  let name: String
  let anbieter: String
  let lizenz: String

  /// Ort auf Hugging Face, festgenagelt auf eine Fassung.
  let ablage: String
  let fassung: String
  let dateien: [Datei]

  /// Längstes Gespräch in Token. Danach fällt der älteste Teil weg.
  var kontext: Int
  /// Wie viel Zufall beim Schreiben erlaubt ist.
  var temperatur: Float
  let topP: Float
  let topK: Int
  /// So viel RAM braucht das Modell ungefähr, damit es sicher läuft. Weniger, und iOS beendet die App.
  let ramBedarf: Int64
  /// So viel RAM kommt dazu, solange die KI ein Bild ansieht.
  let bildBedarf: Int64

  var id: String { stufe.rawValue }
  var bytes: Int64 { dateien.reduce(0) { $0 + $1.bytes } }
  /// Ordnername auf dem iPhone. Hängt an der Fassung, damit sich zwei Fassungen nie mischen.
  var kennung: String { "\(stufe.rawValue)-\(fassung.prefix(12))" }

  func adresse(_ datei: Datei) -> URL {
    URL(string: "https://huggingface.co/\(ablage)/resolve/\(fassung)/\(datei.name)?download=true")!
  }

  static let klein = Modell(
    stufe: .klein,
    technik: .mlx,
    name: "Gemma 4 E2B",
    anbieter: "Google",
    lizenz: "Apache License 2.0",
    ablage: "mlx-community/gemma-4-e2b-it-4bit",
    fassung: "238767527555cb75a05732a84dff5d6ba0dd6809",
    dateien: [
      Datei(
        name: "config.json", bytes: 6395,
        sha256: "6397cb6eca41b911d1dcab74e17941351057bd759284052a2331918ff6f9246c"),
      Datei(
        name: "generation_config.json", bytes: 208,
        sha256: "d4226bbe3117d2d253ba4609720ba82c6c4ce4627a9a6ae05387c78983ac03de"),
      Datei(
        name: "processor_config.json", bytes: 1316,
        sha256: "de3e580aebdc98272d4c4547daffe6525fcbae18a83a0e0bcf0d7444d4ee6f37"),
      Datei(
        name: "chat_template.jinja", bytes: 17336,
        sha256: "2f1b4d75d067bae3fe44e676721c7f077d243bc007156cb9c2f8b5836613d082"),
      Datei(
        name: "tokenizer_config.json", bytes: 2740,
        sha256: "080d9e1aff284e2f6043889cd05367966f7c7b80e025fbc0b06745e218158656"),
      Datei(
        name: "tokenizer.json", bytes: 32_169_626,
        sha256: "cc8d3a0ce36466ccc1278bf987df5f71db1719b9ca6b4118264f45cb627bfe0f"),
      Datei(
        name: "model.safetensors", bytes: 3_550_670_554,
        sha256: "038e39a37a7667373d2c3991375446b10c96ae1d717a68674870343db376b76e"),
    ],
    // Vorläufig, bis der Kontext-Test auf dem iPhone den besten Wert zeigt.
    kontext: 8192,
    temperatur: 1.0,
    topP: 0.95,
    topK: 64,
    // Geschätzt aus der Größe der Gewichte, die Worttabellen bleiben in der Datei. Auf dem iPhone
    // noch nicht nachgemessen.
    ramBedarf: 2_000_000_000,
    bildBedarf: 700_000_000
  )

  static let mittel = Modell(
    stufe: .mittel,
    technik: .mlx,
    name: "Gemma 4 E4B",
    anbieter: "Google",
    lizenz: "Apache License 2.0",
    ablage: "mlx-community/gemma-4-e4b-it-4bit",
    fassung: "475b9088d29754a3379866cf5aeb6b41acd313c2",
    dateien: [
      Datei(
        name: "config.json", bytes: 6628,
        sha256: "780ccb3a514a5f1ced161d383f948fc22eca9b84b752ca19494f625bd9bad7a6"),
      Datei(
        name: "generation_config.json", bytes: 208,
        sha256: "d4226bbe3117d2d253ba4609720ba82c6c4ce4627a9a6ae05387c78983ac03de"),
      Datei(
        name: "processor_config.json", bytes: 1316,
        sha256: "de3e580aebdc98272d4c4547daffe6525fcbae18a83a0e0bcf0d7444d4ee6f37"),
      Datei(
        name: "chat_template.jinja", bytes: 17336,
        sha256: "2f1b4d75d067bae3fe44e676721c7f077d243bc007156cb9c2f8b5836613d082"),
      Datei(
        name: "tokenizer_config.json", bytes: 2740,
        sha256: "080d9e1aff284e2f6043889cd05367966f7c7b80e025fbc0b06745e218158656"),
      Datei(
        name: "tokenizer.json", bytes: 32_169_626,
        sha256: "cc8d3a0ce36466ccc1278bf987df5f71db1719b9ca6b4118264f45cb627bfe0f"),
      Datei(
        name: "model.safetensors", bytes: 5_146_800_534,
        sha256: "932b8271fc3fe65adcc78b96c10c6268bbfb13e8f67d1358727c0d6ee97e1eff"),
    ],
    kontext: 8192,
    temperatur: 1.0,
    topP: 0.95,
    topK: 64,
    ramBedarf: 3_700_000_000,
    bildBedarf: 700_000_000
  )

  static let kleinLlama = Modell(
    stufe: .klein,
    technik: .llama,
    name: "Gemma 4 E2B",
    anbieter: "Google",
    lizenz: "Apache License 2.0",
    ablage: "unsloth/gemma-4-E2B-it-GGUF",
    fassung: "0314792d7f1f7e229411f620751375812bb9faf2",
    dateien: [
      Datei(
        name: "gemma-4-E2B-it-Q4_K_M.gguf", bytes: 3_106_738_272,
        sha256: "740185b21d22ceb83a11c3aa62ad5842ef32c70f6096d756bbee85a1e4ec34b8")
    ],
    kontext: 8192,
    temperatur: 1.0,
    topP: 0.95,
    topK: 64,
    // Geschätzt, die Datei wird nur eingeblendet. Auf dem iPhone noch nicht nachgemessen.
    ramBedarf: 1_500_000_000,
    bildBedarf: 0
  )

  static let mittelLlama = Modell(
    stufe: .mittel,
    technik: .llama,
    name: "Gemma 4 E4B",
    anbieter: "Google",
    lizenz: "Apache License 2.0",
    ablage: "unsloth/gemma-4-E4B-it-GGUF",
    fassung: "bfc15c382204943c3a8fff0c750b94ae2364d7a3",
    dateien: [
      Datei(
        name: "gemma-4-E4B-it-Q4_K_M.gguf", bytes: 4_977_171_584,
        sha256: "85a896a047553e842f25297ee5b031d64ff30147d9c4af17b1e4b394cd1fab87")
    ],
    kontext: 8192,
    temperatur: 1.0,
    topP: 0.95,
    topK: 64,
    // Geschätzt, die Datei wird nur eingeblendet. Auf dem iPhone noch nicht nachgemessen.
    ramBedarf: 3_000_000_000,
    bildBedarf: 0
  )
}
