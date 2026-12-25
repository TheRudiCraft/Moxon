// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

// Lässt App/KI/LlamaAntrieb.swift auf Linux mit dem echten Modell antworten.
// Aufruf: llamapruefung ORDNER_MIT_GGUF
import Foundation

final class Protokoll: @unchecked Sendable {
  static let gemeinsam = Protokoll()
  func schreiben(_ text: String) { sagen("  [Protokoll] \(text)") }
}

enum Geraet {
  static var ramFrei: Int64 { 0 }
  static func ram() -> (jetzt: Int64, spitze: Int64) { (0, 0) }
}

func sagen(_ text: String) {
  FileHandle.standardOutput.write(Data((text + "\n").utf8))
}

final class Puffer: @unchecked Sendable {
  var text = ""
  var gedanken = ""
}

let ordner = URL(fileURLWithPath: CommandLine.arguments[1])
let vorlage = try String(contentsOfFile: "App/Texte/Anweisung.txt", encoding: .utf8)
let anweisung = Anweisung.ausfuellen(vorlage, appName: "Moxon", heute: Date())
let ki = LlamaAntrieb()
var fehler = 0

func fragen(_ text: String, denken: Bool = false, jetztNach: Double? = nil) async throws {
  sagen("\n> \(text)")
  var auftrag = Auftrag(chat: UUID(), frage: Nachricht(rolle: .ich, text: text), anweisung: anweisung)
  auftrag.denken = denken
  let puffer = Puffer()
  if let jetztNach {
    Task.detached {
      try await Task.sleep(for: .seconds(jetztNach))
      ki.jetztAntworten()
    }
  }
  let beginn = Date()
  let ergebnis = try await ki.antworten(auftrag) { _ in "" } ereignis: {
    switch $0 {
    case .text(let stueck): puffer.text += stueck
    case .gedanke(let stueck): puffer.gedanken += stueck
    case .gedankenNeu(let alles): puffer.gedanken = alles
    case .vonVorn: break
    }
  }
  sagen(puffer.text)
  if denken { sagen("  Gedanken (\(puffer.gedanken.count) Zeichen): \(puffer.gedanken.suffix(300))") }
  sagen("  [\(ergebnis.ende), \(Int(-beginn.timeIntervalSinceNow)) s] \(ergebnis.messung?.zeile ?? "keine Messung")")
  if puffer.text.isEmpty || puffer.text.contains("<|") || puffer.text.contains("<channel") {
    fehler += 1
    sagen("FALSCH: leere Antwort oder Steuerzeichen")
  }
}

for runde in 1...2 {
  sagen("\n== Runde \(runde): lädt")
  try await ki.laden(Modell.kleinLlama, ordner: ordner)
  sagen("geladen")
  try await fragen("Erklär mir in ein paar Absätzen, warum der Himmel blau ist.")
  if runde == 2 {
    try await fragen("Anna ist 3 Jahre älter als Ben, zusammen sind sie 21. Wie alt ist Ben?", denken: true)
    try await fragen("Wie viele Primzahlen gibt es unter 100? Zähl sie auf.", denken: true, jetztNach: 40)
  }
  await ki.entladen()
  sagen("entladen")
}
sagen(fehler == 0 ? "\nalles in Ordnung" : "\n\(fehler) Fehler")
exit(fehler == 0 ? 0 : 1)
