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
    var modell: Modell { self == .klein ? .kleinLlama : .mittelLlama }
  }

  /// Womit das Modell gerechnet wird, siehe Antrieb.swift.
  enum Technik: String, Sendable {
    case llama
    /// Nur für Versuchsmodelle, siehe TensorFoldAntrieb.
    case tensorfold
  }

  /// Welche Modellfamilie TensorFold rechnet, danach richten sich seine Schalter.
  enum TensorFold: Sendable { case qwen }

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
  /// Das Hilfsmodell rät nur mit, solange die KI denkt.
  var hilfeNurBeimDenken = false
  /// Nur bei TensorFold.
  var tensorfold: TensorFold? = nil
  /// Nur bei TensorFold mit Qwen, von der Testseite: die Experten beim Laden auf 2 Bit verkleinern.
  var experten2Bit = false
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

  /// Ob die Anweisung den Notrufsatz wörtlich vorgibt. Ohne schreibt das E2B „Wenn du befürchtest,
  /// dass …“, mit plappert ihn das E4B auch bei Geldfragen nach (gemessen am 29.12.2026).
  var notrufWoertlich: Bool { !name.hasPrefix("Gemma 4 E4B") }

  var id: String { stufe.rawValue }
  var bytes: Int64 { dateien.reduce(0) { $0 + $1.bytes } }
  /// Ordnername auf dem iPhone. Hängt an der Fassung, damit sich zwei Fassungen nie mischen.
  var kennung: String { "\(stufe.rawValue)-\(zweck.isEmpty ? "" : zweck + "-")\(fassung.prefix(12))" }

  /// Unter diesem Zusatz laufen Download und Merker. Zwei Dateien mit demselben Zusatz kämen sich
  /// bei iOS in die Quere, nur eine von ihnen würde laden.
  var lagerzusatz: String {
    "." + technik.rawValue + (stufe == .klein ? "" : "." + stufe.rawValue)
      + (zweck.isEmpty ? "" : "." + zweck)
      // Drei Hilfsmodelle haben dieselbe Stufe und denselben Zweck.
      + (zweck == "mtp" ? "." + fassung.prefix(12) : "")
  }

  /// Der Bildteil für llama.cpp, eine eigene Datei mit eigenem Download.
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

  /// Googles MTP-Hilfsmodell zu den Gemma-4-Dateien, ein eigener kleiner Download.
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

  /// Die Ordner der früheren MLX-Fassungen beider Stufen (rund 3,6 und 5,2 GB) und der Hilfsmodelle zu
  /// den QAT-Fassungen. Sie werden beim Start gelöscht.
  static let entfernteOrdner = ["klein-238767527555", "mittel-475b9088d297", "klein-mtp-66a399f68ddd", "klein-mtp-8c5a9e4fd548"]

  /// Frühere Versuche. Ihre geladenen Dateien räumt die App beim Start weg.
  static let entfernt = [
    "lfm2", "lfm25gross", "gemma26", "bonsai9", "bonsai4", "marco", "minicpm", "lfm25", "lfm3", "granite",
    "ling3", "gptoss", "tfminicpm15", "dory", "atlantic",
    "bienenelfe_iq4", "marcomini", "gigachat", "villanova", "qat", "e4bqat", "e4bqatg", "qwen35mini", "qwen3mini",
  ]

  /// Nur zum Ausprobieren im Testchat. Temperatur und Auswahl wie vom Hersteller empfohlen, soweit
  /// bekannt. MoE-Modelle haben Experten, von denen je Wort nur ein kleiner Teil rechnet.
  static let versuche: [Modell] = [
    // Zum Vergleich mit Flaggschiff und Schnell, siehe `mittelQ3` und `kleinQ5`.
    mittelQ3,
    kleinQ5,
    // Weitere Fassungen von Schnell für den Zusammenfass-Test (Leon, 30.12.2026).
    kleinQ3,
    kleinQ2,
    kleinQAT,
    kleinQATGoogle,
    versuch(
      "bienenelfe", "Bienenelfe Mini 12B (MoE, 0,65B aktiv)", "Aleph Alpha", "Apache License 2.0",
      "Aleph-Alpha/Bienenelfe-Mini-GGUF", "0786ea75f40cceaf684456b03259fe507ee6b9cd",
      Datei(
        name: "Bienenelfe-Mini-Q4_K_M.gguf", bytes: 7_999_028_928,
        sha256: "3a78395348400a418bcd308401c8092ece5f352810a46087382c6b4057feb25c"),
      temperatur: 1.0, topP: 0.99, topK: 128, moe: true, ram: 2_500_000_000, chatml: bienenelfeFormat),
    // Dieselbe KI genauer gepackt (Leon, 29.12.2026). Aleph Alpha hat selbst keine Q5, die hier
    // lässt die ständig rechnenden Teile in 8 Bit und packt die Experten in 5 Bit.
    versuch(
      "bienenelfe_q5", "Bienenelfe Mini 12B, Q5 (genauer)", "Aleph Alpha", "Apache License 2.0",
      "Me-Daniel/Bienenelfe-Mini-GGUF", "0826d10f207d59b3f5f5213eeb60b34254cbca3c",
      Datei(
        name: "Bienenelfe-Mini-8.5G-Q5_K_M.gguf", bytes: 8_454_657_888,
        sha256: "81ea690a2139317941782324b93c84816babe9fa763c097b468ef63238bdf7ad"),
      temperatur: 1.0, topP: 0.99, topK: 128, moe: true, ram: 2_500_000_000, chatml: bienenelfeFormat),
    // Von Leon gewünscht (29.12.2026): das Original von Qwen. Kein MoE, rechnet auf der Grafikeinheit.
    // Auswahl wie von Qwen für Antworten ohne Denken empfohlen.
    versuch(
      "qwen35", "Qwen 3.5 4B", "Alibaba", "Apache License 2.0",
      "unsloth/Qwen3.5-4B-GGUF", "e87f176479d0855a907a41277aca2f8ee7a09523",
      Datei(
        name: "Qwen3.5-4B-Q4_K_M.gguf", bytes: 2_740_937_888,
        sha256: "00fe7986ff5f6b463e62455821146049db6f9313603938a70800d1fb69ef11a4"),
      temperatur: 0.7, topP: 0.8, topK: 20, moe: false, ram: 3_000_000_000,
      chatml: .init(kannDenken: true, denkenVorgeschrieben: true)),
    // Kleine Modelle für den Zusammenfass-Test (Leon, 30.12.2026).
    versuch(
      "zfqwen2b", "Qwen 3.5 2B", "Alibaba", "Apache License 2.0",
      "unsloth/Qwen3.5-2B-GGUF", "f6d5376be1edb4d416d56da11e5397a961aca8ae",
      Datei(
        name: "Qwen3.5-2B-Q4_K_M.gguf", bytes: 1_280_835_840,
        sha256: "aaf42c8b7c3cab2bf3d69c355048d4a0ee9973d48f16c731c0520ee914699223"),
      temperatur: 0.7, topP: 0.8, topK: 20, moe: false, ram: 2_000_000_000,
      chatml: .init(kannDenken: true, denkenVorgeschrieben: true)),
    versuch(
      "zflfm", "LFM2.5 1.2B", "Liquid AI", "LFM Open License 1.0",
      "LiquidAI/LFM2.5-1.2B-Instruct-GGUF", "8ed288026e23958ad9dfa92d53ed773a8eee7125",
      Datei(
        name: "LFM2.5-1.2B-Instruct-Q4_K_M.gguf", bytes: 730_895_168,
        sha256: "b1b3de114215d9507409a662a501a631095a479a419584e8a2ded6304b19b4f5"),
      temperatur: 0.1, topP: 1.0, topK: 50, moe: false, ram: 1_500_000_000,
      chatml: .init(anfangszeichen: true)),
    versuch(
      "zfsmollm", "SmolLM3 3B", "Hugging Face", "Apache License 2.0",
      "unsloth/SmolLM3-3B-GGUF", "a7bc17204c8a326d6bd6e466e076959eddae2025",
      Datei(
        name: "SmolLM3-3B-Q4_K_M.gguf", bytes: 1_915_306_528,
        sha256: "4de907d2d388a5508fb7cb443a06effe14cce3518b0a78d3bdd9e74d9edce989"),
      temperatur: 0.6, topP: 0.95, topK: 64, moe: false, ram: 2_500_000_000,
      chatml: .init(kannDenken: true, leererGedanke: "<think>\n\n</think>\n")),
    // Die winzigen mit Millionen statt Milliarden Parametern, ebenfalls zum Zusammenfassen
    // (Leon, 30.12.2026).
    versuch(
      "zflfm350", "LFM2.5 350M", "Liquid AI", "LFM Open License 1.0",
      "LiquidAI/LFM2.5-350M-GGUF", "657e078c94084481950a2d555a941481f715536b",
      Datei(
        name: "LFM2.5-350M-Q4_K_M.gguf", bytes: 229_312_224,
        sha256: "7e6f72643caafc9a68256686638c4d7916f2cec76d1df478d4c3ddcd95a6aed4"),
      temperatur: 0.1, topP: 1.0, topK: 50, moe: false, ram: 700_000_000,
      chatml: .init(anfangszeichen: true)),
    versuch(
      "zflfm700", "LFM2 700M", "Liquid AI", "LFM Open License 1.0",
      "LiquidAI/LFM2-700M-GGUF", "fd39e80d7a5ac61494ffff577e61bbbfddbd0d02",
      Datei(
        name: "LFM2-700M-Q4_K_M.gguf", bytes: 468_624_320,
        sha256: "684e8406dc13321452b3f6aeca432776e2a6a7e1ad6c23f7887b8fe3efbe2efa"),
      temperatur: 0.3, topP: 1.0, topK: 50, moe: false, ram: 1_000_000_000,
      chatml: .init(anfangszeichen: true)),
    versuch(
      "zfsmol360", "SmolLM2 360M", "Hugging Face", "Apache License 2.0",
      "unsloth/SmolLM2-360M-Instruct-GGUF", "391ed11137586e383b1be0fab9acf01d282c2e11",
      Datei(
        name: "SmolLM2-360M-Instruct-Q4_K_M.gguf", bytes: 270_590_560,
        sha256: "16c7f1667fea34bacad196a57b548effcb37614db4ab5677a20c8c7b823b9e63"),
      temperatur: 0.2, topP: 0.9, topK: 50, moe: false, ram: 700_000_000, chatml: .init()),
    // Von Leon wieder gewünscht (30.12.2026). Format wie in der Vorlage, ohne Denken mit leerem Gedanken.
    versuch(
      "zflfm3", "LFM3 1.7B", "Liquid AI", "LFM Open License 1.0",
      "LiquidAI/LFM3-1.7B-GGUF", "cd0c74c575b5c416f3011b5b4c298077f26ca8c2",
      Datei(
        name: "LFM3-1.7B-Q4_K_M.gguf", bytes: 1_099_627_808,
        sha256: "3793e1e6e2266919d6e015287221b41100175a98eddaba92e111aed3b05c93c4"),
      temperatur: 0.1, topK: 50, moe: false, ram: 2_000_000_000,
      chatml: .init(
        anfangszeichen: true, kannDenken: true, denkenVorgeschrieben: true, denkAnfang: "<think>",
        leererGedanke: "<think></think>", vorFrueherer: "<think></think>")),
    // Mit der Engine TensorFold (Leon, 27.12.2026): die Experten bleiben in den Dateien.
    tensorfold(
      .qwen, "tfqwen35", "Qwen4 35B (TensorFold, 3B aktiv)", "Alibaba",
      "RadixArk/Qwen4-35B-A3B-NVFP4", "7d83fac3c8f038eebf69d6373e332853fb5001a7", qwenDateien,
      ram: 4_500_000_000),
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

  /// Nur zum Vergleich auf der Testseite (Leon, 30.12.2026): dasselbe E4B in 3 Bit, rund 0,9 GB
  /// kleiner. Standard bleibt `mittelLlama`, bis Leon beide verglichen hat.
  static let mittelQ3: Modell = {
    var modell = Modell(
      stufe: .mittel,
      technik: .llama,
      name: "Gemma 4 E4B Q3",
      anbieter: "Google",
      lizenz: "Apache License 2.0",
      ablage: mittelLlama.ablage,
      fassung: mittelLlama.fassung,
      dateien: [
        Datei(
          name: "gemma-4-E4B-it-Q3_K_M.gguf", bytes: 4_058_137_728,
          sha256: "0980898d0e7d9c75cea05141bf4010393312101ef6cf5b31f8197e0de18655f4")
      ],
      kontext: mittelLlama.kontext,
      temperatur: mittelLlama.temperatur,
      topP: mittelLlama.topP,
      topK: mittelLlama.topK,
      ramBedarf: mittelLlama.ramBedarf,
      bildBedarf: mittelLlama.bildBedarf
    )
    modell.zweck = "q3"
    return modell
  }()

  /// Schnell in 5 Bit, nur zum Vergleichen auf der Testseite.
  static let kleinQ5: Modell = {
    var modell = Modell(
      stufe: .klein,
      technik: .llama,
      name: "Gemma 4 E2B Q5",
      anbieter: "Google",
      lizenz: "Apache License 2.0",
      ablage: kleinLlama.ablage,
      fassung: kleinLlama.fassung,
      dateien: [
        Datei(
          name: "gemma-4-E2B-it-Q5_K_M.gguf", bytes: 3_356_037_216,
          sha256: "90293b8cdaf9c973012bf4df8a1e92bde7d74ad66a4fe56cf905ccd563d660c5")
      ],
      kontext: kleinLlama.kontext,
      temperatur: kleinLlama.temperatur,
      topP: kleinLlama.topP,
      topK: kleinLlama.topK,
      ramBedarf: kleinLlama.ramBedarf,
      bildBedarf: kleinLlama.bildBedarf
    )
    modell.zweck = "q5"
    return modell
  }()

  static let kleinQ3 = fassungVonSchnell(
    "e2bq3", "Gemma 4 E2B Q3", kleinLlama.ablage, kleinLlama.fassung,
    Datei(
      name: "gemma-4-E2B-it-Q3_K_M.gguf", bytes: 2_536_786_016,
      sha256: "086e2f5ba85057f8f19712e3160a644728f74f323c9feeac4cd73fab11b43085"))

  static let kleinQ2 = fassungVonSchnell(
    "e2bq2", "Gemma 4 E2B Q2", kleinLlama.ablage, kleinLlama.fassung,
    Datei(
      name: "gemma-4-E2B-it-UD-Q2_K_XL.gguf", bytes: 2_403_614_816,
      sha256: "2bfeb49803da8db274b3fbac3c1d471903be64d382c237c6f509ccaa9cc141a2"))

  /// Googles Nachtraining für kleine Dateien, gepackt von unsloth.
  static let kleinQAT = fassungVonSchnell(
    "e2bqat", "Gemma 4 E2B QAT unsloth", "unsloth/gemma-4-E2B-it-qat-GGUF",
    "66a399f68ddd113b06dff02fca9523e55465d11d",
    Datei(
      name: "gemma-4-E2B-it-qat-UD-Q4_K_XL.gguf", bytes: 2_620_370_976,
      sha256: "e531007218dfab990486a5de7676a6932d6ea8dea233d1f698d7c21cf8a16889"))

  /// Dasselbe Nachtraining, von Google selbst in Q4_0 gepackt.
  static let kleinQATGoogle = fassungVonSchnell(
    "e2bqatg", "Gemma 4 E2B QAT Google", "google/gemma-4-E2B-it-qat-q4_0-gguf",
    "675cff42a74c774d6cb76f76d8eacb49b48c9b93",
    Datei(
      name: "gemma-4-E2B_q4_0-it.gguf", bytes: 3_349_516_256,
      sha256: "fa401b55b07ee70a54c6dae3903c783a6e65064312529ea57175cb5f8dec6634"))

  private static func fassungVonSchnell(
    _ zweck: String, _ name: String, _ ablage: String, _ fassung: String, _ datei: Datei
  ) -> Modell {
    var modell = Modell(
      stufe: .klein, technik: .llama, name: name, anbieter: "Google", lizenz: "Apache License 2.0",
      ablage: ablage, fassung: fassung, dateien: [datei], kontext: kleinLlama.kontext,
      temperatur: kleinLlama.temperatur, topP: kleinLlama.topP, topK: kleinLlama.topK,
      ramBedarf: kleinLlama.ramBedarf, bildBedarf: kleinLlama.bildBedarf)
    modell.zweck = zweck
    return modell
  }
}
