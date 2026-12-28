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
      case (_, .tensorfold): modell(.llama)
      }
    }
    /// Womit die Stufe gerechnet wird, wenn nichts anderes gewählt ist.
    var modell: Modell { modell(.llama) }
  }

  /// Womit das Modell gerechnet wird, siehe Antrieb.swift.
  enum Technik: String, Sendable, Codable, CaseIterable, Identifiable {
    case llama, mlx
    /// Nur für Versuchsmodelle, siehe TensorFoldAntrieb.
    case tensorfold

    /// Zur Wahl für die beiden Stufen. TensorFold rechnet nur seine eigenen Modelle.
    static let allCases: [Technik] = [.llama, .mlx]

    var id: String { rawValue }
    /// Nur für die versteckte Testseite.
    var name: String {
      switch self {
      case .llama: "llama.cpp"
      case .mlx: "MLX"
      case .tensorfold: "TensorFold"
      }
    }
  }

  /// Welche Modellfamilie TensorFold rechnet, danach richten sich seine Schalter.
  enum TensorFold: Sendable { case qwen, minicpm }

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
    /// Ort im Ablageordner, wenn er anders heißt als die Datei auf dem iPhone.
    var pfad: String? = nil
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
  /// MTP, von der Testseite: die Datei des Hilfsmodells, mit dem gerechnet werden soll.
  var hilfsdatei: URL? = nil
  /// Nur bei TensorFold.
  var tensorfold: TensorFold? = nil
  /// Nur bei TensorFold mit Qwen, von der Testseite: die Experten beim Laden auf 2 Bit verkleinern.
  var experten2Bit = false
  /// Nur bei TensorFold mit MiniCPM, von der Testseite: höchstens so viele MB für geladene Experten.
  var expertenCacheMB = 2048
  /// So viel Speicherplatz legt die Engine beim ersten Laden zusätzlich an.
  var zusatzPlatz: Int64 { tensorfold == .qwen ? 2_500_000_000 : 0 }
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

  /// Unter diesem Zusatz laufen Download und Merker. Zwei Dateien mit demselben Zusatz kämen sich
  /// bei iOS in die Quere, nur eine von ihnen würde laden.
  var lagerzusatz: String {
    (technik == .mlx ? "" : "." + technik.rawValue) + (stufe == .klein ? "" : "." + stufe.rawValue)
      + (zweck.isEmpty ? "" : "." + zweck)
      // Drei Hilfsmodelle haben dieselbe Stufe und denselben Zweck.
      + (zweck == "mtp" ? "." + fassung.prefix(12) : "")
  }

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

  /// Googles MTP-Hilfsmodell zu den vier Gemma-4-Dateien, ein eigener kleiner Download.
  var hilfsmodell: Modell? {
    let datei: Datei
    switch ablage {
    case "unsloth/gemma-4-E2B-it-GGUF":
      datei = Datei(
        name: "mtp-gemma-4-E2B-it.gguf", bytes: 97_817_664,
        sha256: "9eba819938efccfd6044f8af84e3bbfddc639a2bcf32ebc36420e6a649191919")
    case "unsloth/gemma-4-E4B-it-GGUF":
      datei = Datei(
        name: "mtp-gemma-4-E4B-it.gguf", bytes: 98_653_248,
        sha256: "b6a723115efa510d3b3215db1e26790dae84cd08c2134a764f3d194f1f0c3376")
    case "unsloth/gemma-4-E2B-it-qat-GGUF":
      datei = Datei(
        name: "mtp-gemma-4-E2B-it.gguf", bytes: 59_235_648,
        sha256: "586f2460b909008640981ec34060aa864e03c144fbabfb3173c4335087e4aae0")
    case "unsloth/gemma-4-E4B-it-qat-GGUF":
      datei = Datei(
        name: "mtp-gemma-4-E4B-it.gguf", bytes: 59_678_016,
        sha256: "423074e537504b4f9ec5eafed5c639fac82c96631626efccacdd3c4039b20605")
    default:
      return nil
    }
    var teil = Modell(
      stufe: stufe, technik: technik, name: name + ", Hilfsmodell", anbieter: anbieter, lizenz: lizenz, ablage: ablage,
      fassung: fassung, dateien: [datei], kontext: kontext, temperatur: temperatur, topP: topP, topK: topK,
      ramBedarf: 0, bildBedarf: 0)
    teil.zweck = "mtp"
    return teil
  }

  func adresse(_ datei: Datei) -> URL {
    URL(string: "https://huggingface.co/\(ablage)/resolve/\(fassung)/\(datei.pfad ?? datei.name)?download=true")!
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
      name: "Gemma 4 E2B QAT",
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
  static let entfernt = [
    "lfm2", "lfm25gross", "gemma26", "bonsai9", "bonsai4", "marco", "minicpm", "lfm25", "lfm3", "granite",
    "ling3", "gptoss",
  ]

  /// Nur zum Ausprobieren im Testchat. Temperatur und Auswahl wie vom Hersteller empfohlen, soweit
  /// bekannt. MoE-Modelle haben Experten, von denen je Wort nur ein kleiner Teil rechnet.
  static let versuche: [Modell] = [
    // Die QAT-Fassungen beider Stufen zum Vergleich (Leon, 27.12.2026). Sie rechnen in Gemmas Format,
    // das E2B ist dieselbe Datei wie beim Tempo-Vergleich.
    kleinQAT,
    versuch(
      "e4bqat", "Gemma 4 E4B QAT", "Google", "Apache License 2.0",
      "unsloth/gemma-4-E4B-it-qat-GGUF", "8c5a9e4fd5482e2be20fe0bf013b4c262a8f4265",
      Datei(
        name: "gemma-4-E4B-it-qat-UD-Q4_K_XL.gguf", bytes: 4_215_695_776,
        sha256: "df0fd4ee07072c607c29a0a1cb4f98918426cca12f45a2776bdd6ee6d09a4de3"),
      temperatur: 1.0, moe: false, ram: 3_000_000_000, chatml: nil),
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
    // Kaum Aktive, flüssiges Deutsch mit Fehlern.
    versuch(
      "marcomini", "Marco-Mini 17B (MoE, 0,9B aktiv)", "Alibaba", "Apache License 2.0",
      "mradermacher/Marco-Mini-Instruct-i1-GGUF", "2a00ec9a613496e92a47f57bd0fd5b59120412f0",
      Datei(
        name: "Marco-Mini-Instruct.i1-IQ4_XS.gguf", bytes: 9_240_989_504,
        sha256: "519af4e56e2360885c2dbda45d0928a684f4d57b03ae10e06141279e94415929"),
      temperatur: 0.7, moe: true, ram: 2_500_000_000,
      chatml: .init()),
    // Nur unsere Anweisung, ohne den langen Vorspann aus der Vorlage des Herstellers.
    versuch(
      "gigachat", "GigaChat 3.1 10B (MoE, 1,8B aktiv)", "Sber", "MIT License",
      "ai-sage/GigaChat3.1-10B-A1.8B-GGUF", "97045b260251cfa86f5ad25638fa2dd074153446",
      Datei(
        name: "GigaChat3.1-10B-A1.8B-q4_K_M.gguf", bytes: 6_474_702_976,
        sha256: "68a8732fb5cee04f83ebffd7924e15c534d4442c5a43d2ba9e2041fe310b8deb"),
      temperatur: 0.7, moe: true, ram: 2_500_000_000,
      chatml: .init(
        anfangszeichen: true, auf: "", rolleZu: "<|role_sep|>\n", zu: "<|message_sep|>\n\n")),
    // Testweise (Leon, 27.12.2026): mehr Aktive als gewünscht, Deutsch ist eine Trainingssprache.
    versuch(
      "villanova", "Villanova2 15B (MoE, 3,9B aktiv)", "Villanova.AI", "Apache License 2.0",
      "VillanovaAI/Villanova2-15B-A3B-GGUF", "4ce1353eac0ebf1600685b197356c7cfd8042a37",
      Datei(
        name: "Villanova2-15B-A3B-IQ4_NL.gguf", bytes: 8_884_177_344,
        sha256: "c8fa1bc2e261792295e0892961489fbc4e054e20b20c364228b0418d9deaf7d6"),
      temperatur: 0.7, moe: true, ram: 2_500_000_000,
      chatml: .init(
        kannDenken: true, denkenVorgeschrieben: true, vorFrueherer: "<think>\n\n</think>\n\n")),
    // Mit der Engine TensorFold (Leon, 27.12.2026): die Experten bleiben in den Dateien.
    tensorfold(
      .qwen, "tfqwen35", "Qwen4 35B (TensorFold, 3B aktiv)", "Alibaba",
      "RadixArk/Qwen4-35B-A3B-NVFP4", "7d83fac3c8f038eebf69d6373e332853fb5001a7", qwenDateien,
      ram: 4_500_000_000),
    tensorfold(
      .minicpm, "tfminicpm15", "MiniCPM5 15B (TensorFold, 2,5B aktiv)", "OpenBMB",
      "ThinkOff/MiniCPM5-15B-A2.5B-NVFP4-experts", "957bde59a6bcebacba1c597597d8c6dffd5dc9d1", minicpmDateien,
      ram: 2_800_000_000),
  ]

  private static func tensorfold(
    _ familie: TensorFold, _ zweck: String, _ name: String, _ anbieter: String, _ ablage: String,
    _ fassung: String, _ dateien: [Datei], ram: Int64
  ) -> Modell {
    var modell = Modell(
      stufe: .klein, technik: .tensorfold, name: name, anbieter: anbieter, lizenz: "Apache License 2.0",
      ablage: ablage, fassung: fassung, dateien: dateien, kontext: 4096, temperatur: 0.7, topP: 0.95, topK: 20,
      ramBedarf: ram, bildBedarf: 0)
    // Ohne Denken, die Engine stellt es selbst aus.
    (modell.zweck, modell.tensorfold, modell.chatml) = (zweck, familie, .init())
    return modell
  }

  private static let qwenDateien: [Datei] = [
      Datei(
        name: "config.json", bytes: 26_083,
        sha256: "a8ef46632c62dbc4a69372d806da844df0a7add1da899a8c9d4b973666f684e7"),
      Datei(
        name: "generation_config.json", bytes: 201,
        sha256: "fd7aeda4b1c5c23c80381ab32a06bde66a1da9a0266a3ae75eff7395c83a09fc"),
      Datei(
        name: "hf_quant_config.json", bytes: 19_278,
        sha256: "dacf3dea8f63a9bc102a4b87368266b19af6a5d1a15284921ce8e1f2902fe228"),
      Datei(
        name: "tokenizer_config.json", bytes: 7_334,
        sha256: "905ca410d792e6ac350c8b3047f49ea51ab5e9a2e83f054226a68cf458112d15"),
      Datei(
        name: "tokenizer.json", bytes: 13_305_274,
        sha256: "acfb8b5f1aefe5b6705cb33f4bd82e0525efcd6c26658f26a15397696983262e", pfad: "tokenizer-compat/tokenizer.json"),
      Datei(
        name: "chat_template.jinja", bytes: 11_373,
        sha256: "50383841da44f207c2963a785171af043576cd160e905140878537cf72dd4e78", pfad: "tokenizer-compat/chat_template.jinja"),
      Datei(
        name: "model.safetensors.index.json", bytes: 13_708_825,
        sha256: "d9a3a102b669ec1be69fb9fd532e4f8dab63a6505240c677ae3a276ab215294c"),
      Datei(
        name: "model-00001-of-00011.safetensors", bytes: 4_320_101_152,
        sha256: "566336d97ebfd9aeb83093cf024d40a73240790201dc6c4010e3aa442f189f63"),
      Datei(
        name: "model-00002-of-00011.safetensors", bytes: 4_320_101_160,
        sha256: "8cb0444328c504137fca8ade50c3b4a9f6220cdd94c4a41e25a0bd77d30d5ab5"),
      Datei(
        name: "model-00003-of-00011.safetensors", bytes: 4_320_101_160,
        sha256: "af172e98b6e71431dcaf0ce3c54c418af3b5771703d15d6bb11c19e52de9d35a"),
      Datei(
        name: "model-00004-of-00011.safetensors", bytes: 4_320_101_168,
        sha256: "082608a9178ef1ef898637e4efcdf538db94a22257f704cc9d359254e13950f3"),
      Datei(
        name: "model-00005-of-00011.safetensors", bytes: 3_200_074_952,
        sha256: "8fbb9547980711d6650a4711561d72df9495c657912726d5c567cf24070a970b"),
      Datei(
        name: "model-00006-of-00011.safetensors", bytes: 5_001_858_732,
        sha256: "ffb28872f4e6b7ded5d607543b3efe7a2e4227997cd6688b8d3a22da18c4899f"),
      Datei(
        name: "model-00007-of-00011.safetensors", bytes: 5_003_655_704,
        sha256: "a9c6ee89bdf9226257a667c6dde66d8a9ae981f1ae8282a8c8937439642b5bd3"),
      Datei(
        name: "model-00008-of-00011.safetensors", bytes: 4_985_053_736,
        sha256: "44312db528b88f06f84f33a2b18a5c8635ecbfa9d56fbfb10ab4474d2564239d"),
      Datei(
        name: "model-00009-of-00011.safetensors", bytes: 5_003_360_472,
        sha256: "268bd47f06b70c160ecd70a151e2ed5cc18c30af3c3b3f939b7841445fc8a307"),
      Datei(
        name: "model-00010-of-00011.safetensors", bytes: 4_783_456_968,
        sha256: "6679357c331d9c9939dfef1ae087a025c5160d9f7583a08cf915c56d92a885ba"),
      Datei(
        name: "model-00011-of-00011.safetensors", bytes: 1_620_050_576,
        sha256: "7b9c7021126ca84d276d0be9e93030d1b747985c794ed360cd7630d307172623"),
  ]

  private static let minicpmDateien: [Datei] = [
      Datei(
        name: "LICENSE", bytes: 11_358,
        sha256: "cfc7749b96f63bd31c3c42b5c471bf756814053e847c10f3eb003417bc523d30"),
      Datei(
        name: "config.json", bytes: 2_343,
        sha256: "a11ab8f3606c77313c398705b8a09c2454a0c7bb73d2f5afcee790d9fc15d24f"),
      Datei(
        name: "generation_config.json", bytes: 213,
        sha256: "9ac4f32e5f32358697a9f438a3ea89ef80e6ba786c72c49e932f9f21c122fdb1"),
      Datei(
        name: "hf_quant_config.json", bytes: 3_010,
        sha256: "a6a94f52beaf57414ae429375d058bdb1de7b2db6a095bac65acd2ce7e991f58"),
      Datei(
        name: "tokenizer.json", bytes: 9_894_271,
        sha256: "3e065a558a034185fe299917b398685c1facd0169a9eea1e629eb30c171fed81"),
      Datei(
        name: "tokenizer_config.json", bytes: 94_391,
        sha256: "daab558a87488612988d1700dc29b9989cc05b061e67d580cebb48cd81839112"),
      Datei(
        name: "special_tokens_map.json", bytes: 551,
        sha256: "82d96d7a9e6ced037f12394b7ea6a5b02e6ca87e0d11edaa8d60d9be857ce7db"),
      Datei(
        name: "chat_template.jinja", bytes: 5_862,
        sha256: "f921403fdf57b3c8ee5bfef4c8ede0260a80c89e1e4f51b2bf13f5fbdf707a55"),
      Datei(
        name: "model.safetensors.index.json", bytes: 3_719_473,
        sha256: "5a3123e84c474ba4f77c8a132a8b71149dfec81d78e8fa6e8c08b8c622377c2c"),
      Datei(
        name: "model-00000-of-00006.safetensors", bytes: 1_512_385_940,
        sha256: "c9cfe7a6893991e3a6379d9150e256f71c1542dca303c7450826091f38f964cd"),
      Datei(
        name: "model-00001-of-00006.safetensors", bytes: 1_510_882_320,
        sha256: "4f244a2a78019d96386d4eb3b3e4fce8cc40272276373a96c078107685089377"),
      Datei(
        name: "model-00002-of-00006.safetensors", bytes: 1_510_886_096,
        sha256: "b1ecd505432c0e66ba466b9e33b1e5eab44143ba1644d16cbfaa7ef170ec0d27"),
      Datei(
        name: "model-00003-of-00006.safetensors", bytes: 1_510_886_368,
        sha256: "67d22196f41b297e29c7abb0a051a633ec538f7e8b7fbf3b68ca558eed479800"),
      Datei(
        name: "model-00004-of-00006.safetensors", bytes: 1_591_192_992,
        sha256: "2d05941cccd4fcf93ae7f5f487262aae0c0c43556f166da6e657e2fe228cd81c"),
      Datei(
        name: "model-00005-of-00006.safetensors", bytes: 2_838_691_860,
        sha256: "52619a64d0baef61f286c89eaa6d8c27f94587528da93e9d72e9fa8e6eb4ac95"),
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
