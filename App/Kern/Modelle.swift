import Foundation

/// Einzige Stelle im Code, an der Modellnamen stehen.
///
/// Im Chat sieht man davon nichts, nur die Lizenzseite zeigt `name` und die Lizenz.
/// Die Prüfung in .github/workflows/modell.yml liest `ablage`, `datei` und `fassung` ebenfalls hier.
struct Modell: Identifiable, Equatable, Sendable {
  /// Stufe, die man in der App auswählen kann.
  enum Stufe: String, Sendable {
    case klein
  }

  let stufe: Stufe
  /// Name für die Lizenzseite.
  let name: String
  let anbieter: String
  let lizenz: String
  let lizenzSeite: String

  /// Ort der Datei auf Hugging Face, festgenagelt auf eine Fassung.
  let ablage: String
  let datei: String
  let fassung: String
  let bytes: Int64
  let sha256: String

  /// Größe des Gesprächsspeichers in Token.
  let kontext: Int

  var id: String { stufe.rawValue }

  var adresse: URL {
    URL(string: "https://huggingface.co/\(ablage)/resolve/\(fassung)/\(datei)?download=true")!
  }

  static let klein = Modell(
    stufe: .klein,
    name: "Gemma 4 E2B",
    anbieter: "Google",
    lizenz: "Apache License 2.0",
    lizenzSeite: "https://huggingface.co/litert-community/gemma-4-E2B-it-litert-lm",
    ablage: "litert-community/gemma-4-E2B-it-litert-lm",
    datei: "gemma-4-E2B-it.litertlm",
    fassung: "c6a1202a829ddd234650c1adaebfa7215c935c8b",
    bytes: 2_481_831_936,
    sha256: "3bbd6af6e175fec302cf1a0ebbbf13a0dd15a446215e20abec980042d9f27415",
    kontext: 4096
  )
}
