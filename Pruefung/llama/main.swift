// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

// Lässt App/KI/LlamaAntrieb.swift auf Linux mit dem echten Modell antworten.
// Aufruf: llamapruefung ORDNER [form | e2b | groesse STUFE]
import Foundation

final class Protokoll: @unchecked Sendable {
  static let gemeinsam = Protokoll()
  func schreiben(_ text: String) { sagen("  [Protokoll] \(text.trimmingCharacters(in: .newlines))") }
}

enum Geraet {
  static var ramFrei: Int64 { 0 }
  static var waerme: String { "normal" }
  static func ram() -> (jetzt: Int64, spitze: Int64) { (0, 0) }
}

func sagen(_ text: String) {
  FileHandle.standardOutput.write(Data((text + "\n").utf8))
}

final class Puffer: @unchecked Sendable {
  var text = ""
  var gedanken = ""
  var aufrufe: [String] = []
}

let ordner = URL(fileURLWithPath: CommandLine.arguments[1])
let was = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "e2b"
let vorlage = try String(contentsOfFile: "App/Texte/Anweisung.txt", encoding: .utf8)
let anweisung = Anweisung.ausfuellen(vorlage, appName: "Moxon", heute: Date())
let suche = Werkzeug(
  name: "websuche", erklaerung: "Sucht im Web nach aktuellen Informationen.",
  angaben: [.init(name: "frage", erklaerung: "Die Suchanfrage")])
var fehler = 0

func pruefen(_ gut: Bool, _ was: String) {
  sagen((gut ? "OK: " : "FALSCH: ") + was)
  if !gut { fehler += 1 }
}

// MARK: Vorlage

if was == "form" {
  let wetter = Werkzeug(
    name: "wetter", erklaerung: "Zeigt das Wetter an einem Ort.",
    angaben: [
      .init(name: "ort", erklaerung: "Der Ort"),
      .init(name: "tage", art: .zahl, erklaerung: "Wie viele Tage", pflicht: false),
    ])
  let frueher = [Nachricht(rolle: .ich, text: "Hallo"), Nachricht(rolle: .ki, text: "Hi, was gibts?")]
  var faelle: [[String: Any]] = []
  for (denken, werkzeuge, verlauf) in [
    (false, [Werkzeug](), [Nachricht]()), (true, [], frueher), (false, [suche, wetter], frueher), (true, [wetter], []),
  ] {
    var auftrag = Auftrag(chat: UUID(), frage: Nachricht(rolle: .ich, text: "Wie ist das Wetter?"), anweisung: "Sei nett.")
    auftrag.denken = denken
    auftrag.werkzeuge = werkzeuge
    auftrag.verlauf = verlauf
    let text = Gemmaformat.gespraech(auftrag, verlauf: verlauf, mitBildern: false).teile.map { teil -> String in
      switch teil {
      case .steuer(let t), .text(let t): t
      case .bild: "<|image|>"
      }
    }.joined()
    let nachrichten =
      [["role": "system", "content": "Sei nett."]]
      + (verlauf + [auftrag.frage]).map { ["role": $0.rolle == .ich ? "user" : "assistant", "content": $0.text] }
    faelle.append([
      "denken": denken, "nachrichten": nachrichten, "werkzeuge": werkzeuge.map { $0.schema as [String: Any] },
      "text": text,
    ])
  }
  let daten = try JSONSerialization.data(withJSONObject: faelle, options: [.sortedKeys])
  FileHandle.standardOutput.write(daten)
  exit(0)
}

// MARK: Antworten

func fragen(
  _ ki: LlamaAntrieb, _ auftrag: Auftrag, werkzeugantwort: String = "", zeigen: Bool = true
) async throws -> (Puffer, Antwortergebnis) {
  if zeigen { sagen("\n> \(auftrag.frage.text.prefix(150))") }
  let puffer = Puffer()
  let beginn = Date()
  let ergebnis = try await ki.antworten(auftrag) { aufruf in
    puffer.aufrufe.append("\(aufruf.werkzeug) \(aufruf.angaben)")
    return werkzeugantwort
  } ereignis: {
    switch $0 {
    case .text(let stueck): puffer.text += stueck
    case .gedanke(let stueck): puffer.gedanken += stueck
    case .gedankenNeu(let alles): puffer.gedanken = alles
    case .vonVorn: break
    }
  }
  if zeigen {
    for aufruf in puffer.aufrufe { sagen("  [Aufruf] \(aufruf)") }
    sagen(String(puffer.text.prefix(400)))
    sagen("  [\(ergebnis.ende), \(Int(-beginn.timeIntervalSinceNow)) s] \(ergebnis.messung?.zeile ?? "keine Messung")")
  }
  if puffer.text.isEmpty || puffer.text.contains("<|") || puffer.text.contains("<channel") || puffer.text.contains("<tool") {
    pruefen(false, "leere Antwort oder Steuerzeichen: \(puffer.text.suffix(200))")
  }
  return (puffer, ergebnis)
}

func auftrag(_ text: String, chat: UUID = UUID(), verlauf: [Nachricht] = [], anweisung: String = anweisung) -> Auftrag {
  var a = Auftrag(chat: chat, frage: Nachricht(rolle: .ich, text: text), anweisung: anweisung)
  a.verlauf = verlauf
  return a
}

func laden(_ modell: Modell) async throws -> LlamaAntrieb {
  let ki = LlamaAntrieb()
  let beginn = Date()
  try await ki.laden(modell, ordner: ordner)
  sagen("geladen in \(Int(-beginn.timeIntervalSinceNow)) s")
  return ki
}

if was == "groesse" {
  var modell = CommandLine.arguments[3] == "mittel" ? Modell.mittelLlama : Modell.kleinLlama
  for genauigkeit in Modell.Genauigkeit.allCases {
    modell.genauigkeit = genauigkeit
    modell.kontext = 32_768
    sagen("\n== \(modell.name), 32K, \(genauigkeit.name)")
    let ki = try await laden(modell)
    await ki.entladen()
    await ki.verwerfen()
  }
  exit(0)
}

var modell = Modell.kleinLlama
modell.kontext = 8192

sagen("\n== Grundfrage und Folgefrage")
var ki = try await laden(modell)
let chat = UUID()
var erste = auftrag("Schreib mir eine Geschichte über einen Leuchtturm, ungefähr 600 Wörter.", chat: chat)
let (p1, e1) = try await fragen(ki, erste)
var verlauf = [erste.frage, Nachricht(rolle: .ki, text: p1.text.trimmingCharacters(in: .whitespacesAndNewlines))]
let (_, e2) = try await fragen(ki, auftrag("Wie heißt die Hauptfigur? Antworte in einem Satz.", chat: chat, verlauf: verlauf))
if let m = e2.messung {
  pruefen(m.wiederverwendet > m.gelesen, "Folgefrage liest wenig neu: \(m.gelesen) neu, \(m.wiederverwendet) aus dem Speicher")
}

sagen("\n== Zurückspulen weit hinter das Fenster (die Antwort im Verlauf ist kürzer als die geschriebene)")
await ki.verwerfen()
modell.temperatur = 0
await ki.entladen()
ki = try await laden(modell)
let (lang, _) = try await fragen(ki, erste)
sagen("  Länge \(lang.text.count) Zeichen")
verlauf = [erste.frage, Nachricht(rolle: .ki, text: "Es ging um einen Leuchtturmwärter namens Emil.")]
let zweite = auftrag("Wie heißt die Hauptfigur? Antworte in einem Satz.", chat: chat, verlauf: verlauf)
let (mit, m1) = try await fragen(ki, zweite)
await ki.entladen()
await ki.verwerfen()
ki = try await laden(modell)
let (frisch, m2) = try await fragen(ki, zweite)
if let a = m1.messung, let b = m2.messung {
  pruefen(a.wiederverwendet > 0, "Zwischenstand benutzt: \(a.gelesen) neu, \(a.wiederverwendet) aus dem Speicher (frisch: \(b.gelesen))")
}
pruefen(mit.text == frisch.text, "mit Zwischenstand dieselbe Antwort wie frisch gelesen")

sagen("\n== Titel dazwischen")
_ = try await ki.nebenbei("Gib diesem Chat eine Überschrift mit zwei Wörtern: Leuchtturm", hoechstens: 16)
verlauf += [zweite.frage, Nachricht(rolle: .ki, text: frisch.text.trimmingCharacters(in: .whitespacesAndNewlines))]
let (_, m3) = try await fragen(ki, auftrag("Und wo steht der Turm?", chat: chat, verlauf: verlauf))
if let m = m3.messung { pruefen(m.wiederverwendet > m.gelesen, "nach dem Titel noch im Speicher: \(m.wiederverwendet)") }

sagen("\n== Entladen und wieder laden, etwa nach dem Wechsel in eine andere App")
erste = auftrag("Fass diesen Text in einem Satz zusammen:\n" + String(repeating: "Der Bäcker hat am Morgen Brot gebacken. ", count: 150))
let (p4, _) = try await fragen(ki, erste)
await ki.entladen()
try await ki.laden(modell, ordner: ordner)
let (_, m4) = try await fragen(
  ki, auftrag("Wer hat gebacken?", verlauf: [erste.frage, Nachricht(rolle: .ki, text: p4.text.trimmingCharacters(in: .whitespacesAndNewlines))]))
if let m = m4.messung { pruefen(m.wiederverwendet > m.gelesen, "Verlauf kam mit zurück: \(m.wiederverwendet) Token") }

sagen("\n== Speicher wächst")
await ki.entladen()
await ki.verwerfen()
var klein = modell
klein.kontext = 1024
ki = try await laden(klein)
let (_, m5) = try await fragen(
  ki, auftrag("Fass das zusammen:\n" + String(repeating: "Die Ärztin hat einen langen Brief geschrieben. ", count: 60) + "\nDann schreib dazu eine Geschichte mit 500 Wörtern."))
pruefen(m5.ende == .fertig, "Antwort passt in den gewachsenen Speicher")

sagen("\n== Nachdenken")
await ki.entladen()
await ki.verwerfen()
modell.temperatur = 1
ki = try await laden(modell)
var denken = auftrag("Anna ist 3 Jahre älter als Ben, zusammen sind sie 21. Wie alt ist Ben?")
denken.denken = true
let (d1, _) = try await fragen(ki, denken)
sagen("  Gedanken: \(d1.gedanken.count) Zeichen")
pruefen(!d1.gedanken.isEmpty && d1.text.contains("9"), "denkt nach und rechnet richtig")
var folge = auftrag("Und Anna?", verlauf: [denken.frage, Nachricht(rolle: .ki, text: d1.text)])
folge.denken = true
let (d2, m6) = try await fragen(ki, folge)
if let m = m6.messung { pruefen(m.wiederverwendet > 0, "nach dem Denken nicht alles neu: \(m.gelesen) neu, \(m.wiederverwendet) behalten") }
pruefen(d2.text.contains("12"), "Folgefrage richtig")

sagen("\n== Websuche")
let mitSuche = Anweisung.ausfuellen(vorlage, appName: "Moxon", heute: Date(), werkzeuge: [suche])
var s = auftrag("Wie steht der Bitcoin gerade?", anweisung: mitSuche)
s.werkzeuge = [suche]
for denkt in [false, true] {
  s.denken = denkt
  let (w, _) = try await fragen(ki, s, werkzeugantwort: "Bitcoin heute: 81.234 Euro (Quelle: boerse.example)")
  pruefen(!w.aufrufe.isEmpty && w.text.contains("81"), "sucht und nennt das Ergebnis, Denken \(denkt)")
}
for (frage, braucht) in [
  ("Was kostet gerade ein Liter Super in Deutschland?", true), ("Wer ist gerade Bundeskanzler?", true),
  ("Was sind 17 mal 24?", false), ("Erzähl mir einen Witz.", false),
] {
  var a = auftrag(frage, anweisung: mitSuche)
  a.werkzeuge = [suche]
  let (w, _) = try await fragen(ki, a, werkzeugantwort: "Stand heute: 1,74 Euro. Bundeskanzler ist Friedrich Merz.")
  pruefen(w.aufrufe.isEmpty != braucht, braucht ? "sucht bei: \(frage)" : "sucht nicht bei: \(frage)")
}

sagen("\n== Bild")
var bild = auftrag("Welche Farbe hat die Fläche auf dem Bild? Und welche Form?")
bild.frage.anhaenge = [Anhang(art: .bild, name: "form.png", ablage: "form.png")]
bild.anhaenge = ordner
bild.bildteil = ordner.appending(path: "mmproj-F16.gguf")
let (b1, m7) = try await fragen(ki, bild)
pruefen(b1.text.lowercased().contains("rot"), "erkennt die rote Fläche")
var danach = auftrag("War die Fläche blau?", verlauf: [bild.frage, Nachricht(rolle: .ki, text: b1.text)])
danach.anhaenge = bild.anhaenge
danach.bildteil = bild.bildteil
let (_, m8) = try await fragen(ki, danach)
if let a = m7.messung, let b = m8.messung { sagen("  Bild: erst \(a.gelesen) gelesen, danach \(b.gelesen) neu") }

sagen("\n== Genauigkeiten")
await ki.entladen()
await ki.verwerfen()
for genauigkeit in Modell.Genauigkeit.allCases {
  var m = modell
  m.genauigkeit = genauigkeit
  m.temperatur = 0
  sagen("\n-- \(genauigkeit.name)")
  ki = try await laden(m)
  let (g, _) = try await fragen(
    ki, auftrag("Der Code für den Keller ist 4719. " + String(repeating: "Der Hausmeister hat die Regale gestrichen. ", count: 120) + "Wie lautet der Code?"))
  // Bei 5 und 4 Bit ist ein Fehler ein Ergebnis für den Vergleich, kein Fehler der App.
  if genauigkeit == .voll || genauigkeit == .acht {
    pruefen(g.text.contains("4719"), "\(genauigkeit.name): findet den Code")
  } else {
    sagen("HINWEIS: \(genauigkeit.name): Code \(g.text.contains("4719") ? "gefunden" : "NICHT gefunden")")
  }
  await ki.entladen()
  await ki.verwerfen()
}

sagen(fehler == 0 ? "\nalles in Ordnung" : "\n\(fehler) Fehler")
exit(fehler == 0 ? 0 : 1)
