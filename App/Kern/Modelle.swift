// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Einzige Stelle im Code, an der Modellnamen stehen.
///
/// Im Chat sieht man davon nichts, nur die Lizenzseite zeigt `name` und die Lizenz.
struct Modell: Identifiable, Equatable, Sendable {
  /// Stufe, die man in der App auswählen kann. Die Namen dahinter sind die, unter denen Chats
  /// und geladene Dateien gespeichert sind, sie bleiben deshalb.
  enum Stufe: String, Sendable, Codable, CaseIterable, Identifiable {
    case klein, mittel

    var id: String { rawValue }
    var name: String { self == .klein ? "Schnell" : "Flaggschiff" }
    /// Steht unter dem Namen in der Auswahl.
    var beschreibung: String { self == .klein ? "Für den Alltag" : "Gründlicher, braucht länger" }
    /// Dasselbe Modell, gerechnet mit `technik`.
    func modell(_ technik: Technik) -> Modell {
      switch (self, technik) {
      case (.klein, .mlx): .klein
      case (.mittel, .mlx): .mittel
      case (.klein, .llama): .kleinLlama
      case (.mittel, .llama): .mittelLlama
      }
    }
    /// Womit die Stufe gerechnet wird, wenn nichts anderes gewählt ist.
    var modell: Modell { modell(.llama) }
  }

  /// Womit das Modell gerechnet wird, siehe Antrieb.swift.
  enum Technik: String, Sendable, Codable, CaseIterable, Identifiable {
    case llama, mlx

    var id: String { rawValue }
    /// Nur für die versteckte Testseite.
    var name: String { self == .mlx ? "MLX" : "llama.cpp" }
  }

  /// Wie genau llama.cpp den berechneten Verlauf speichert. Weniger Bits brauchen weniger RAM.
  enum Genauigkeit: String, Sendable, Codable, CaseIterable, Identifiable {
    case voll, acht, fuenf, vier

    var id: String { rawValue }
    var name: String {
      switch self {
      case .voll: "Voll"
      case .acht: "8 Bit"
      case .fuenf: "5 Bit"
      case .vier: "4 Bit"
      }
    }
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

  /// So groß wird der Gesprächsspeicher beim Laden. llama.cpp vergrößert ihn bei Bedarf.
  var kontext: Int
  /// Darf der Gesprächsspeicher wachsen? Nur der Kontext-Test hält ihn fest.
  var waechst = true
  /// Genauigkeit des Gesprächsspeichers, nur für llama.cpp.
  var genauigkeit = Genauigkeit.voll
  /// Wie viel Zufall beim Schreiben erlaubt ist.
  var temperatur: Float
  /// Höchstens so viele Bildstücke je Bild. Mehr Stücke zeigen mehr Einzelheiten, kosten aber
  /// Zeit und Platz. `nil` heißt, was llama.cpp vorgibt, bei Gemma 4 sind das 280.
  var bildtoken: Int? = nil
  let topP: Float
  let topK: Int
  /// So viel RAM braucht das Modell ungefähr, damit es sicher läuft. Weniger, und iOS beendet die App.
  let ramBedarf: Int64
  /// So viel RAM kommt dazu, solange die KI ein Bild ansieht.
  let bildBedarf: Int64
  /// Leer für das Modell selbst, "bild" für den Teil, mit dem llama.cpp Bilder ansieht.
  var zweck = ""
  /// Sieht das Gespräch anders aus als bei Gemma 4? Nur bei den MoE-Versuchen.
  var chatml: Chatml.Art? = nil
  /// Bei MoE-Modellen bleiben die Experten in der Datei, iOS holt nur die gerade gebrauchten in
  /// den RAM. Dafür rechnet sie der Prozessor, der Rest läuft auf der Grafikeinheit.
  var expertenAufSpeicher = false
  /// Nur für Messungen im Testchat: so viele Prozessorkerne und worauf gerechnet wird.
  var kerne: Int? = nil
  var rechenwerk = Rechenwerk.auto
  /// Worauf wirklich gerechnet wird. Auf Leons iPhone liefen die MoE-Modelle auf dem Prozessor mit
  /// 6 Kernen deutlich schneller als mit der Grafikeinheit (26.12.2026: Bienenelfe 15 statt 8,
  /// Granite 25 statt 15 Token/s).
  var rechnetAuf: Rechenwerk { rechenwerk == .auto && expertenAufSpeicher ? .cpu : rechenwerk }
  /// Wie viele Kerne wirklich rechnen. `nil` heißt: was llama.cpp nimmt, das sind vier.
  func rechnetMitKernen(von vorhanden: Int) -> Int? { kerne ?? (expertenAufSpeicher ? vorhanden : nil) }

  enum Rechenwerk: String, Sendable, CaseIterable {
    /// Grafikeinheit, bei MoE-Modellen der Prozessor mit allen Kernen.
    case auto
    /// Alles auf der Grafikeinheit, auch die Experten. Die müssen dann ganz in den RAM passen.
    case gpu
    /// Alles auf dem Prozessor.
    case cpu

    var name: String { self == .auto ? "Auto" : rawValue.uppercased() }
  }

  var id: String { stufe.rawValue }
  var bytes: Int64 { dateien.reduce(0) { $0 + $1.bytes } }
  /// Ordnername auf dem iPhone. Hängt an der Fassung, damit sich zwei Fassungen nie mischen.
  var kennung: String { "\(stufe.rawValue)-\(zweck.isEmpty ? "" : zweck + "-")\(fassung.prefix(12))" }

  /// Der Bildteil für llama.cpp, eine eigene Datei mit eigenem Download. `nil` bei MLX, da steckt
  /// er im Modell.
  var bildteil: Modell? {
    guard technik == .llama else { return nil }
    let datei =
      stufe == .klein
      ? Datei(
        name: "mmproj-F16.gguf", bytes: 985_654_080,
        sha256: "140be8d7849741f88c50757d529b84373ee8e27052cc2236855b537f4a8215fa")
      : Datei(
        name: "mmproj-F16.gguf", bytes: 990_372_672,
        sha256: "ddf46c21d7078e95338cfc22306b19b276a29a5ad089023449dd54d4b6170a51")
    var teil = Modell(
      stufe: stufe, technik: technik, name: name, anbieter: anbieter, lizenz: lizenz, ablage: ablage,
      fassung: fassung, dateien: [datei], kontext: kontext, temperatur: temperatur, topP: topP, topK: topK,
      ramBedarf: 0, bildBedarf: 0)
    teil.zweck = "bild"
    return teil
  }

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
    // Vorläufig, bis der Kontext-Test auf dem iPhone den besten Wert zeigt.
    kontext: 32_768,
    temperatur: 1.0,
    topP: 0.95,
    topK: 64,
    // Geschätzt, die Datei wird nur eingeblendet. Auf dem iPhone noch nicht nachgemessen.
    ramBedarf: 1_500_000_000,
    bildBedarf: 1_200_000_000
  )

  /// Nur zum Vergleich auf der Testseite: dasselbe E2B, das Google schon mit Blick auf 4 Bit
  /// trainiert hat (QAT). Standard bleibt `kleinLlama`, bis Leon beide getestet hat.
  static let kleinQAT: Modell = {
    var modell = Modell(
      stufe: .klein,
      technik: .llama,
      name: "Gemma 4 E2B",
      anbieter: "Google",
      lizenz: "Apache License 2.0",
      ablage: "unsloth/gemma-4-E2B-it-qat-GGUF",
      fassung: "66a399f68ddd113b06dff02fca9523e55465d11d",
      dateien: [
        Datei(
          name: "gemma-4-E2B-it-qat-UD-Q4_K_XL.gguf", bytes: 2_620_370_976,
          sha256: "e531007218dfab990486a5de7676a6932d6ea8dea233d1f698d7c21cf8a16889")
      ],
      kontext: kleinLlama.kontext,
      temperatur: kleinLlama.temperatur,
      topP: kleinLlama.topP,
      topK: kleinLlama.topK,
      ramBedarf: kleinLlama.ramBedarf,
      bildBedarf: kleinLlama.bildBedarf
    )
    modell.zweck = "qat"
    return modell
  }()

  /// Frühere Versuche. Ihre geladenen Dateien räumt die App beim Start weg.
  static let entfernt = ["lfm2", "lfm25gross"]

  /// Nur zum Ausprobieren im Testchat. Temperatur und Auswahl wie vom Hersteller empfohlen, soweit
  /// bekannt. MoE-Modelle haben Experten, von denen je Wort nur ein kleiner Teil rechnet.
  static let versuche: [Modell] = [
    // Dasselbe Gesprächsformat wie Schnell und Flaggschiff. Je Wortstück rechnen 8 von 128 Experten,
    // dafür werden etwa 0,9 GB aus der Datei gebraucht (vermessen am 26.12.2026).
    versuch(
      "gemma26", "Gemma 4 26B (MoE, 4B aktiv)", "Google", "Apache License 2.0",
      "unsloth/gemma-4-26B-A4B-it-GGUF", "c099eb48e663fd284577b04978a94ffccb261841",
      Datei(
        name: "gemma-4-26B-A4B-it-UD-Q4_K_M.gguf", bytes: 16_947_541_728,
        sha256: "f2c28b3dc4776931ac6f879e11f203dec637ea0f14267a86ec8f6165f63f293f"),
      temperatur: 1.0, moe: true, ram: 3_500_000_000, chatml: nil),
    versuch(
      "bienenelfe", "Bienenelfe Mini 12B (MoE, 0,65B aktiv)", "Aleph Alpha", "Apache License 2.0",
      "Aleph-Alpha/Bienenelfe-Mini-GGUF", "0786ea75f40cceaf684456b03259fe507ee6b9cd",
      Datei(
        name: "Bienenelfe-Mini-Q4_K_M.gguf", bytes: 7_999_028_928,
        sha256: "3a78395348400a418bcd308401c8092ece5f352810a46087382c6b4057feb25c"),
      temperatur: 1.0, topP: 0.99, topK: 128, moe: true, ram: 2_500_000_000, chatml: bienenelfeFormat),
    // Dieselbe KI kleiner gepackt: weniger je Wortstück aus der Datei zu lesen.
    versuch(
      "bienenelfe_iq4", "Bienenelfe Mini 12B, IQ4_XS (kleiner)", "Aleph Alpha", "Apache License 2.0",
      "Aleph-Alpha/Bienenelfe-Mini-GGUF", "0786ea75f40cceaf684456b03259fe507ee6b9cd",
      Datei(
        name: "Bienenelfe-Mini-IQ4_XS.gguf", bytes: 6_567_016_128,
        sha256: "acd027eaba732127810321f9d0a3a41a91c5ed2e835edcea6163dfa926f42324"),
      temperatur: 1.0, topP: 0.99, topK: 128, moe: true, ram: 2_500_000_000, chatml: bienenelfeFormat),
    // Kleiner als Bienenelfe (7B, 1B aktiv). Auf Deutsch geprüft am 26.12.2026, siehe CLAUDE.md.
    versuch(
      "granite", "Granite 4.0 H-Tiny 7B (MoE, 1B aktiv)", "IBM", "Apache License 2.0",
      "ibm-granite/granite-4.0-h-tiny-GGUF", "240a43d5efe7bdcfa4205b0019bb95e4cc6e5315",
      Datei(
        name: "granite-4.0-h-tiny-Q4_K_M.gguf", bytes: 4_230_976_352,
        sha256: "5a38b08c441ae1adbafb1d2b8a7167e0d48734d83af68b268cefea1eec553dcd"),
      temperatur: 0.7, moe: true, ram: 2_500_000_000,
      chatml: .init(auf: "<|start_of_role|>", rolleZu: "<|end_of_role|>", zu: "<|end_of_text|>\n")),
    versuch(
      "bonsai9", "Ternary Bonsai 2 9B", "PrismML", "Apache License 2.0",
      "prism-ml/Ternary-Bonsai-2-9B-gguf", "82265ccc78ddaac4700286a35e9badcc32376dd9",
      Datei(
        name: "Ternary-Bonsai-2-9B-Q2_0.gguf", bytes: 2_556_640_128,
        sha256: "1f884aa56aacd2bbbb2e4b7abaead2b1102b74a9c75a23fc33dab916813a384d"),
      temperatur: 0.7, moe: false, ram: 3_500_000_000,
      chatml: .init(kannDenken: true, denkenVorgeschrieben: true)),
    versuch(
      "bonsai4", "Ternary Bonsai 2 4B", "PrismML", "Apache License 2.0",
      "prism-ml/Ternary-Bonsai-2-4B-gguf", "50ebba61be85e5be07e8083db468ace0fc1bac43",
      Datei(
        name: "Ternary-Bonsai-2-4B-Q2_0.gguf", bytes: 1_212_103_520,
        sha256: "64a5183b44921bdb5ac4a6f5f92007821d6ebe5c66997d3c147fd214ab9433d4"),
      temperatur: 0.7, moe: false, ram: 2_000_000_000,
      chatml: .init(kannDenken: true, denkenVorgeschrieben: true)),
    versuch(
      "marco", "Marco-Nano 8B (MoE, 0,6B aktiv)", "Alibaba", "Apache License 2.0",
      "mradermacher/Marco-Nano-INSTRUCT-8B-A0.6B-V2-GGUF", "6e452f05fb3ff3b9b6135d0f458092e869637447",
      Datei(
        name: "Marco-Nano-INSTRUCT-8B-A0.6B-V2.Q4_K_M.gguf", bytes: 5_371_987_168,
        sha256: "d5dbfc95663f10733f8c7562b73365952dd56af924fbcec27a2470473bc37863"),
      temperatur: 0.7, moe: true, ram: 2_000_000_000, chatml: .init()),
    versuch(
      "minicpm", "MiniCPM5 15B (MoE, 2,5B aktiv)", "OpenBMB", "Apache License 2.0",
      "openbmb/MiniCPM5-15B-A2.5B-GGUF", "b88a7997e986940c7c55bb6f584ff73d2322ae66",
      Datei(
        name: "MiniCPM5-15B-A2.5B-Q4_K_M.gguf", bytes: 9_115_883_936,
        sha256: "658e7b698a9ad0a7bd061b9a676a48c5c6acc0cf8bb98e327d6b3c8b306cf523"),
      temperatur: 0.7, moe: true, ram: 2_500_000_000,
      chatml: .init(anfangszeichen: true, kannDenken: true, denkenVorgeschrieben: true)),
    versuch(
      "lfm25", "LFM2.5 8B (MoE, 1,5B aktiv)", "Liquid AI", "LFM Open License 1.0",
      "LiquidAI/LFM2.5-8B-A1B-GGUF", "49c14831707011e64d70b2ebd8462ba08d608434",
      Datei(
        name: "LFM2.5-8B-A1B-Q4_K_M.gguf", bytes: 5_155_564_768,
        sha256: "4923ec14f06b968b74d663e5949867d2d9c3bf13a20b8be1a9f9af39989b2bb0"),
      temperatur: 0.2, topK: 80, moe: true, ram: 2_000_000_000,
      chatml: .init(anfangszeichen: true, kannDenken: true, denktImmer: true)),
    versuch(
      "lfm3", "LFM3 1,7B", "Liquid AI", "LFM Open License 1.0",
      "LiquidAI/LFM3-1.7B-GGUF", "cd0c74c575b5c416f3011b5b4c298077f26ca8c2",
      Datei(
        name: "LFM3-1.7B-Q4_K_M.gguf", bytes: 1_099_627_808,
        sha256: "3793e1e6e2266919d6e015287221b41100175a98eddaba92e111aed3b05c93c4"),
      temperatur: 0.1, topK: 50, moe: false, ram: 2_000_000_000,
      chatml: .init(
        anfangszeichen: true, kannDenken: true, denkenVorgeschrieben: true, denkAnfang: "<think>",
        leererGedanke: "<think></think>", vorFrueherer: "<think></think>")),
  ]

  /// Aus, niedrig, mittel und hoch, genau die Sätze aus der Vorlage des Modells. Niedrig ist der
  /// Anfang (Leon, 26.12.2026): in seinen Tests wurden damit alle Websites fertig, mit hoch keine.
  private static let bienenelfeFormat = Chatml.Art(
    kannDenken: true,
    // Den Satz hängt die Vorlage selbst an die Anweisung.
    zusatzOhne: denkaufwand("Reasoning is disabled. Proceed straight to answering according to the user's instructions."),
    stufen: [
      .niedrig: denkaufwand(
        "Reasoning effort is set to low. Think briefly through only the essential steps in the user's language, "
          + "then proceed directly to the answer."),
      .mittel: denkaufwand(
        "Reasoning effort is set to medium. Think through the task methodically in the user's language, check key "
          + "assumptions, and provide a well-supported answer."),
      .hoch: denkaufwand(
        "Reasoning effort is set to high. Think carefully through the task in the user's language, validate key "
          + "assumptions, consider plausible alternatives, and prioritize correctness and clarity."),
    ],
    startStufe: .niedrig)

  private static func denkaufwand(_ satz: String) -> String { "# Reasoning effort\n\n" + satz }

  private static func versuch(
    _ zweck: String, _ name: String, _ anbieter: String, _ lizenz: String, _ ablage: String,
    _ fassung: String, _ datei: Datei, temperatur: Float, topP: Float = 0.95, topK: Int = 64,
    moe: Bool, ram: Int64, chatml: Chatml.Art?
  ) -> Modell {
    var modell = Modell(
      stufe: .klein, technik: .llama, name: name, anbieter: anbieter, lizenz: lizenz, ablage: ablage,
      fassung: fassung, dateien: [datei], kontext: 16_384, temperatur: temperatur, topP: topP, topK: topK,
      // Geschätzt, bei MoE ohne die Experten, die bleiben in der Datei. Auf dem iPhone nicht gemessen.
      ramBedarf: ram, bildBedarf: 0)
    (modell.zweck, modell.chatml, modell.expertenAufSpeicher) = (zweck, chatml, moe)
    return modell
  }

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
    kontext: 16_384,
    temperatur: 1.0,
    topP: 0.95,
    topK: 64,
    // Geschätzt, die Datei wird nur eingeblendet. Auf dem iPhone noch nicht nachgemessen.
    ramBedarf: 3_000_000_000,
    bildBedarf: 1_200_000_000
  )
}
