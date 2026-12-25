import Foundation

/// Einzige Stelle im Code, an der Modellnamen stehen.
///
/// Im Chat sieht man davon nichts, nur die Lizenzseite zeigt `name` und die Lizenz.
struct Modell: Identifiable, Equatable, Sendable {
  /// Stufe, die man in der App auswählen kann.
  enum Stufe: String, Sendable {
    case klein
  }

  /// Womit das Modell gerechnet wird, siehe Antrieb.swift.
  enum Technik: String, Sendable {
    case mlx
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
  let kontext: Int
  /// Wie viel Zufall beim Schreiben erlaubt ist.
  var temperatur: Float
  let topP: Float
  let topK: Int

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
    topK: 64
  )
}
