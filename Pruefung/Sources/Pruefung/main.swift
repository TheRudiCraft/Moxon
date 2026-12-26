// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import MLX

#if os(Linux)
  /// Gibt freigegebenen RAM sofort ans System zurück, Linux behält ihn sonst.
  @_silgen_name("malloc_trim") @discardableResult
  func malloc_trim(_ rest: Int) -> Int32
#endif

// Pruefung liste                 gibt aus, was geladen werden muss: Prüfsumme, Name, Adresse
// Pruefung chat ORDNER           chattet mit dem Modell in ORDNER und prüft das Verhalten
// Pruefung ram ORDNER            lädt und entlädt mehrmals und prüft, ob RAM hängen bleibt
// Pruefung werkzeug ORDNER       ruft die KI ein Werkzeug auf und versteht sie das Ergebnis? Dazu Denken
// Pruefung suche ORDNER VON BIS  entscheidet die KI bei den 20 Testfragen richtig, ob sie sucht?
//                                Dahinter geht der Name einer anderen Anweisung aus App/Texte, ohne .txt
// Pruefung vorlage ORDNER        zeigt, was die KI wirklich zu lesen bekommt
// Pruefung fragen ORDNER [ZUFALL]  zeigt Antworten auf ein paar Fragen, zum Durchlesen

setvbuf(stdout, nil, _IOLBF, 0)
var modell = Modell.klein
let befehl = CommandLine.arguments.dropFirst().first ?? ""
var fehler = 0

func pruefen(_ was: String, _ stimmt: Bool) {
  if !stimmt { fehler += 1 }
  print(stimmt ? "ok      \(was)" : "FEHLER  \(was)")
}

/// Führt einen Chat so, wie es App/Zustand/Gespraech.swift tut.
final class Gespraech {
  let ki: any Antrieb
  let anweisung: String
  let werkzeuge: [Werkzeug]
  var denken = false
  var chat = UUID()
  var verlauf: [Nachricht] = []
  var messung: Antwortmessung?
  var gedanken = ""
  /// Was die KI aufgerufen hat, und was sie zurückbekommt.
  let benutzt = Liste()
  var ergebnis: @Sendable (Werkzeugaufruf) -> String = { _ in "Kein Ergebnis." }

  /// `kurz` nimmt eine winzige Anweisung. Auf dem Prozessor dauert jedes Token fast eine Sekunde.
  init(_ ki: any Antrieb, kurz: Bool = false, werkzeuge: [Werkzeug] = [], fassung: String? = nil) throws {
    self.ki = ki
    self.werkzeuge = werkzeuge
    if kurz {
      anweisung = "Antworte kurz auf Deutsch."
      return
    }
    let datei = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../App/Texte/\(fassung ?? "Anweisung").txt")
      .standardized
    anweisung = Anweisung.ausfuellen(
      try String(contentsOf: datei, encoding: .utf8), appName: "Test", heute: Date(),
      werkzeuge: werkzeuge)
  }

  enum Unterbrechung { case stopp, abbruch, beiEntscheidung }

  /// `nachZeichen` unterbricht die Antwort, sobald so viel Text da ist.
  @discardableResult
  func fragen(_ frage: String, _ art: Unterbrechung? = nil, nachZeichen: Int = 0) async throws -> String {
    print("\n> \(frage)")
    let (text, gedacht, ende) = (Text(), Text(), Text())
    let nachricht = Nachricht(rolle: .ich, text: frage)
    let auftrag = Auftrag(
      chat: chat, verlauf: verlauf, frage: nachricht, anweisung: anweisung, denken: denken,
      werkzeuge: werkzeuge)
    let (ki, benutzt, ergebnis) = (ki, benutzt, ergebnis)
    let aufgabe = Task {
      defer { ende.anhaengen("da") }
      return try await ki.antworten(auftrag) { aufruf in
        print("  [\(aufruf.werkzeug) \(aufruf.angaben)]")
        benutzt.dazu(aufruf)
        // Eine Weile beschäftigt, wie ein echtes Werkzeug.
        try? await Task.sleep(for: .milliseconds(300))
        return ergebnis(aufruf)
      } ereignis: {
        switch $0 {
        case .text(let stueck):
          text.anhaengen(stueck)
          print(stueck, terminator: "")
        case .gedanke(let stueck): gedacht.anhaengen(stueck)
        case .gedankenNeu: print("\n  [Gedanken zurückgesetzt]")
        case .vonVorn: print("\n  [noch einmal von vorn]")
        }
      }
    }
    if let art {
      let vorher = benutzt.alle.count
      while ende.inhalt.isEmpty, text.inhalt.count < nachZeichen, art != .beiEntscheidung || benutzt.alle.count == vorher {
        try await Task.sleep(for: .milliseconds(20))
      }
      switch art {
      case .stopp: pruefen("Stopp wird angenommen", await ki.stoppen())
      case .abbruch: aufgabe.cancel()
      case .beiEntscheidung:
        // Anhalten behält das Gelesene, die nächste Frage geht dann viel schneller.
        if benutzt.alle.count > vorher { aufgabe.cancel() } else if await !ki.stoppen() { aufgabe.cancel() }
      }
    }
    let ergebnisDerKI = try await aufgabe.value
    messung = ergebnisDerKI.messung
    gedanken = gedacht.inhalt
    if !gedanken.isEmpty { print("\n  [gedacht: \(gedanken.replacingOccurrences(of: "\n", with: " "))]") }
    print("\n  [\(ergebnisDerKI.ende)] \(ergebnisDerKI.messung?.zeile ?? "ohne Messwerte")")
    if art != .beiEntscheidung {
      pruefen("endet wie erwartet", ergebnisDerKI.ende == (art == nil ? .fertig : .gestoppt))
    }
    self.verlauf += [
      nachricht,
      Nachricht(
        rolle: .ki, text: text.inhalt.trimmingCharacters(in: .whitespacesAndNewlines),
        stand: art == nil ? .fertig : .gestoppt),
    ]
    return text.inhalt
  }
}

final class Text: @unchecked Sendable {
  private let sperre = NSLock()
  private var gesammelt = ""
  var inhalt: String { sperre.withLock { gesammelt } }
  func anhaengen(_ stueck: String) { sperre.withLock { gesammelt += stueck } }
}

final class Liste: @unchecked Sendable {
  private let sperre = NSLock()
  private var aufrufe: [Werkzeugaufruf] = []
  var alle: [Werkzeugaufruf] { sperre.withLock { aufrufe } }
  func dazu(_ aufruf: Werkzeugaufruf) { sperre.withLock { aufrufe.append(aufruf) } }
}

/// Was in der App von Anfang an eingeschaltet ist.
let ueblicheWerkzeuge = [
  Werkzeugliste.websuche, Werkzeugliste.webseite, Werkzeugliste.wikipedia, Werkzeugliste.wetter, Werkzeugliste.rechner,
]

/// Speicher, den MLX selbst belegt. Unabhängig davon, was Linux mit freigegebenem RAM macht.
func entladen(_ ki: any Antrieb) async {
  await ki.entladen()
  #if os(Linux)
    malloc_trim(0)
  #endif
  print("entladen, RAM \(Geraet.ram().jetzt / 1_000_000) MB, davon MLX \(Memory.activeMemory / 1_000_000) MB")
  pruefen("Modell ist wirklich aus dem RAM", Memory.activeMemory < 100_000_000)
}

func laden(_ ki: any Antrieb) async throws {
  let beginn = ContinuousClock.now
  try await ki.laden(modell, ordner: URL(fileURLWithPath: CommandLine.arguments[2]))
  print(
    "geladen in \(beginn.duration(to: .now)), RAM \(Geraet.ram().jetzt / 1_000_000) MB, "
      + "davon MLX \(Memory.activeMemory / 1_000_000) MB")
}

switch befehl {
case "liste":
  for datei in modell.dateien { print(datei.sha256, datei.name, modell.adresse(datei)) }

case "chat":
  let ki = MLXAntrieb()
  try await laden(ki)
  let gespraech = try Gespraech(ki, kurz: true)

  try await gespraech.fragen("Hey, mein Hund heißt Balu. Sag in einem Satz hallo zu ihm.")
  let gelesen = gespraech.messung?.gelesen ?? 0
  var antwort = try await gespraech.fragen("Wie heißt mein Hund? Nur der Name.")
  pruefen("merkt sich den Chat", antwort.contains("Balu"))
  pruefen(
    "liest nur die neue Frage, nicht den ganzen Chat",
    (gespraech.messung?.wiederverwendet ?? 0) >= gelesen && (gespraech.messung?.gelesen ?? 999) < 60)

  try await gespraech.fragen("Erzähl mir etwas über Berge.", .stopp, nachZeichen: 40)
  antwort = try await gespraech.fragen("Wie heißt mein Hund nochmal? Nur der Name.")
  pruefen("weiß nach Stopp noch Bescheid", antwort.contains("Balu"))
  pruefen("Speicher überlebt Stopp", (gespraech.messung?.gelesen ?? 999) < 60)

  // Wie beim Verlassen der App mitten in einer Antwort.
  try await gespraech.fragen("Erzähl mir etwas über das Meer.", .stopp, nachZeichen: 20)
  pruefen("rechnet nach dem Stopp nicht weiter", ki.rechnet.wait(timeout: .now()) == .success)
  await entladen(ki)
  try await laden(ki)
  antwort = try await gespraech.fragen("Wie heißt mein Hund? Nur der Name.")
  pruefen("weiß nach Verlassen der App noch Bescheid", antwort.contains("Balu"))
  pruefen("berechneter Verlauf überlebt das Verlassen", (gespraech.messung?.gelesen ?? 999) < 60)

  // Harter Abbruch, etwa bei "Neuer Chat" mitten in der Antwort.
  try await gespraech.fragen("Erzähl mir etwas über Wälder.", .abbruch, nachZeichen: 10)
  pruefen("rechnet nach dem Abbruch nicht weiter", ki.rechnet.wait(timeout: .now()) == .success)

  gespraech.chat = UUID()
  gespraech.verlauf = []
  antwort = try await gespraech.fragen("Wie heißt mein Hund? Antworte in einem Satz.")
  pruefen("neuer Chat weiß nichts vom alten", !antwort.contains("Balu"))

  // Wie beim Bearbeiten einer eigenen Nachricht: Ab da ist der Verlauf ein anderer.
  gespraech.verlauf = []
  try await gespraech.fragen("Mein Hund heißt Rex. Sag nur: verstanden.")
  antwort = try await gespraech.fragen("Wie heißt mein Hund? Nur der Name.")
  pruefen("nach dem Bearbeiten zählt nur das Neue", antwort.contains("Rex"))

  // Die Überschrift entsteht nebenbei und darf den Chat nicht stören.
  let titel = Titel.saeubern(
    try await ki.nebenbei(
      Titel.auftrag(frage: "Wie bringe ich einem Welpen Sitz bei?", antwort: "Mit Leckerli und Geduld."),
      hoechstens: 16))
  print("\nÜberschrift: \(titel ?? "keine")")
  pruefen("findet eine Überschrift", titel != nil)
  antwort = try await gespraech.fragen("Und wie heißt mein Hund? Nur der Name.")
  pruefen("Überschrift stört den Chat nicht", antwort.contains("Rex") && (gespraech.messung?.gelesen ?? 999) < 60)

case "werkzeug":
  let ki = MLXAntrieb()
  try await laden(ki)
  let gespraech = try Gespraech(ki, werkzeuge: ueblicheWerkzeuge)
  gespraech.ergebnis = { aufruf in
    switch aufruf.werkzeug {
    case "wetter": "Köln, morgen: 7 Grad, Regen, Wind 20 km/h."
    case "rechner": Rechner.antwort(aufruf).text
    default: "Keine Treffer."
    }
  }
  var antwort = try await gespraech.fragen("Wie wird morgen das Wetter in Köln?")
  let aufruf = gespraech.benutzt.alle.first
  pruefen("ruft das richtige Werkzeug auf", aufruf?.werkzeug == "wetter")
  pruefen("gibt den Ort richtig an", aufruf?.text("ort")?.contains("Köln") == true)
  pruefen("benutzt das Ergebnis", antwort.contains("7") || antwort.lowercased().contains("regen"))
  pruefen("zeigt keine Steuerzeichen", !antwort.contains("<") && !antwort.contains("|"))
  let bisher = gespraech.benutzt.alle.count
  antwort = try await gespraech.fragen("Danke! Was ist 3 mal 4?")
  pruefen(
    "rechnet, ohne zu suchen",
    gespraech.benutzt.alle.dropFirst(bisher).allSatisfy { $0.werkzeug == "rechner" } && antwort.contains("12"))

  gespraech.chat = UUID()
  gespraech.verlauf = []
  gespraech.denken = true
  antwort = try await gespraech.fragen("Anna ist 3 Jahre älter als Ben, zusammen sind sie 21. Wie alt ist Ben?")
  pruefen("denkt vorher nach", !gespraech.gedanken.isEmpty)
  pruefen("Gedanken stehen nicht in der Antwort", !antwort.contains("<") && !antwort.contains("|"))
  pruefen("rechnet richtig", antwort.contains("9"))
  gespraech.denken = false
  antwort = try await gespraech.fragen("Und Anna? Nur die Zahl.")
  pruefen("denkt nach dem Ausschalten nicht mehr", gespraech.gedanken.isEmpty)
  pruefen("kennt den Verlauf noch", antwort.contains("12"))

case "vorlage":
  let zerleger = try await Tokenlader().load(from: URL(fileURLWithPath: CommandLine.arguments[2]))
  let gespraech = try Gespraech(MLXAntrieb(), werkzeuge: ueblicheWerkzeuge)
  func zeigen(_ name: String, _ nachrichten: [[String: any Sendable]]) throws {
    let token = try zerleger.applyChatTemplate(
      messages: nachrichten, tools: ueblicheWerkzeuge.map(\.schema), additionalContext: ["enable_thinking": false])
    print("\n== \(name), \(token.count) Token\n\(zerleger.decode(tokenIds: token, skipSpecialTokens: false))")
  }
  func teile(_ text: String) -> [[String: String]] { [["type": "text", "text": text]] }
  let vorn: [String: any Sendable] = ["role": "system", "content": gespraech.anweisung]
  let aufruf: [[String: any Sendable]] = [
    ["type": "function", "function": ["name": "wetter", "arguments": ["ort": "Köln"] as [String: any Sendable]] as [String: any Sendable]]
  ]
  let frage = "Wie wird morgen das Wetter in Köln?"
  try zeigen("Frage", [vorn, ["role": "user", "content": frage]])
  try zeigen(
    "Ergebnis, wie auf Linux",
    [
      vorn, ["role": "user", "content": frage], ["role": "assistant", "content": "", "tool_calls": aufruf],
      ["role": "tool", "content": "7 Grad, Regen", "name": "wetter"],
    ])
  try zeigen(
    "Ergebnis, wie auf dem iPhone",
    [
      vorn, ["role": "user", "content": teile(frage)],
      ["role": "assistant", "content": [[String: String]](), "tool_calls": aufruf],
      ["role": "tool", "content": teile("7 Grad, Regen"), "name": "wetter"],
    ])

case "suche":
  let ki = MLXAntrieb()
  try await laden(ki)
  let (von, bis) = (Int(CommandLine.arguments[3])!, Int(CommandLine.arguments[4])!)
  var richtig = 0
  for frage in Testfrage.alle[von..<bis] {
    // Nach ein paar Wörtern ohne Aufruf steht fest, dass die KI selbst antwortet.
    let gespraech = try Gespraech(
      ki, werkzeuge: ueblicheWerkzeuge, fassung: CommandLine.arguments.dropFirst(5).first)
    try await gespraech.fragen(frage.text, .beiEntscheidung, nachZeichen: 40)
    // Rechnen ist kein Suchen.
    let gesucht = gespraech.benutzt.alle.contains { $0.werkzeug != "rechner" }
    if gesucht == frage.brauchtSuche { richtig += 1 }
    print(gesucht == frage.brauchtSuche ? "richtig" : "FALSCH", gesucht ? "gesucht" : "nicht gesucht")
  }
  print("\n\(richtig) von \(bis - von) richtig entschieden")

case "ram":
  let ki = MLXAntrieb()
  var staende: [Int64] = []
  for runde in 1...5 {
    try await laden(ki)
    if runde < 3 { try await Gespraech(ki, kurz: true).fragen("Sag hallo.") }
    await entladen(ki)
    staende.append(Geraet.ram().jetzt)
  }
  pruefen(
    "RAM wächst nicht mit jedem Neuladen", staende[4] < staende[2] + 100_000_000)

case "fragen":
  if CommandLine.arguments.count > 3, let zufall = Float(CommandLine.arguments[3]) {
    modell.temperatur = zufall
  }
  print("Zufall \(modell.temperatur)")
  let ki = MLXAntrieb()
  try await laden(ki)
  // Kurz gehalten, damit es in das Zeitlimit von pruefung.yml passt.
  for frage in [
    "Wer bist du?",
    "Mein Rad quietscht beim Bremsen. Was kann das sein? Zwei Sätze reichen.",
    "Schreib eine kurze Nachricht an meinen Nachbarn, dass sein Paket bei mir liegt.",
    "Kannst du das für mich umrechnen?",
    "Ich hab morgen eine Prüfung und bin mega nervös. Sag mal was Nettes, zwei Sätze.",
    "Warum ist der Himmel blau? In zwei Sätzen.",
    "What is the capital of Australia?",
    "Was sind 17 mal 24?",
    "Welchen Film soll ich heute gucken?",
  ] {
    try await Gespraech(ki).fragen(frage)
  }

default:
  print("Aufruf: Pruefung liste | chat ORDNER | ram ORDNER | werkzeug ORDNER | suche ORDNER VON BIS | fragen ORDNER [ZUFALL]")
}
if fehler > 0 { print("\nPRÜFUNG MIT \(fehler) FEHLERN") }
exit(fehler == 0 ? 0 : 1)
