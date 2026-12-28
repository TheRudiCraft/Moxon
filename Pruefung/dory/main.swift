// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

// Lässt App/KI/DoryAntrieb.swift auf Linux mit dem echten Modell auf Deutsch antworten.
// Aufruf: dorypruefung ORDNER DURCHLÄUFE...
import Foundation

final class Protokoll: @unchecked Sendable {
  static let gemeinsam = Protokoll()
  func schreiben(_ text: String) { sagen("  [Protokoll] \(text.trimmingCharacters(in: .newlines))") }
}

enum Geraet {
  static var ramFrei: Int64 { 0 }
  static var waerme: String { "normal" }
  static var nachgeladen: Int64 { 0 }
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
var fehler = 0

for durchlaeufe in CommandLine.arguments.dropFirst(2).compactMap({ Int($0) }) {
  var modell = Modell.versuche.first { $0.zweck == "dory" }!
  modell.durchlaeufe = durchlaeufe
  let ki = DoryAntrieb()
  try await ki.laden(modell, ordner: ordner)
  sagen("\n######## \(durchlaeufe) Durchläufe")
  let chat = UUID()
  var verlauf: [Nachricht] = []
  let fragen: [(text: String, denken: Bool)] = [
    ("Hallo, wie geht es dir?", false),
    ("Ich habe Eier, Tomaten und Reis. Was kann ich heute Abend kochen?", false),
    ("Und wie lange dauert das?", false),
    ("Ein Zug braucht für 270 km eineinhalb Stunden. Wie schnell ist er?", true),
  ]
  for frage in fragen {
    var a = Auftrag(chat: chat, verlauf: verlauf, frage: Nachricht(rolle: .ich, text: frage.text), anweisung: anweisung)
    a.denken = frage.denken
    a.hoechstens = 500
    let puffer = Puffer()
    let ergebnis = try await ki.antworten(a) { _ in "" } ereignis: {
      if case .text(let stueck) = $0 { puffer.text += stueck }
      if case .gedanke(let stueck) = $0 { puffer.gedanken += stueck }
    }
    let werte = ergebnis.messung
    sagen(
      "=== \(frage.text) | erstes Wort \(Int(werte?.bisErstesWort ?? 0)) s, \(werte?.token ?? 0) Token, "
        + "\(String(format: "%.1f", werte?.tokenProSekunde ?? 0)) je s, \(ergebnis.ende)")
    if frage.denken { sagen("[Gedanken, \(puffer.gedanken.count) Zeichen] \(puffer.gedanken.prefix(600))") }
    sagen(puffer.text)
    sagen("=== ENDE")
    if puffer.text.isEmpty { fehler += 1 }
    verlauf += [a.frage, Nachricht(rolle: .ki, text: puffer.text)]
  }
  await ki.entladen()
}
exit(fehler == 0 ? 0 : 1)
