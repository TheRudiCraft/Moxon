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
// Pruefung fragen ORDNER [ZUFALL]  zeigt Antworten auf ein paar Fragen, zum Durchlesen

setvbuf(stdout, nil, _IOLBF, 0)
var modell = Modell.klein
let befehl = CommandLine.arguments.dropFirst().first ?? ""
var fehler = 0

func pruefen(_ was: String, _ stimmt: Bool) {
  if !stimmt { fehler += 1 }
  print(stimmt ? "ok      \(was)" : "FEHLER  \(was)")
}

/// Führt einen Chat so, wie es App/Chat.swift tut.
final class Gespraech {
  let ki: any Antrieb
  let anweisung: String
  var chat = UUID()
  var verlauf: [Nachricht] = []
  var messung: Antwortmessung?

  /// `kurz` nimmt eine winzige Anweisung. Auf dem Prozessor dauert jedes Token fast eine Sekunde.
  init(_ ki: any Antrieb, kurz: Bool = false) throws {
    self.ki = ki
    if kurz {
      anweisung = "Antworte kurz auf Deutsch."
      return
    }
    let datei = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
      .appendingPathComponent("../../../App/Texte/Anweisung.txt").standardized
    anweisung = Anweisung.ausfuellen(
      try String(contentsOf: datei, encoding: .utf8), appName: "Test", heute: Date())
  }

  enum Unterbrechung { case stopp, abbruch }

  /// `nachZeichen` unterbricht die Antwort, sobald so viel Text da ist.
  @discardableResult
  func fragen(_ frage: String, _ art: Unterbrechung? = nil, nachZeichen: Int = 0) async throws -> String {
    print("\n> \(frage)")
    let text = Text()
    let (ki, chat, verlauf, anweisung) = (ki, chat, verlauf, anweisung)
    let aufgabe = Task {
      try await ki.antworten(auf: frage, chat: chat, verlauf: verlauf, anweisung: anweisung) {
        text.anhaengen($0)
        print($0, terminator: "")
      }
    }
    if let art {
      while text.inhalt.count < nachZeichen { try await Task.sleep(for: .milliseconds(20)) }
      switch art {
      case .stopp: pruefen("Stopp wird angenommen", await ki.stoppen())
      case .abbruch: aufgabe.cancel()
      }
    }
    let ergebnis = try await aufgabe.value
    messung = ergebnis.messung
    print("\n  [\(ergebnis.ende)] \(ergebnis.messung?.zeile ?? "ohne Messwerte")")
    pruefen("endet wie erwartet", ergebnis.ende == (art == nil ? .fertig : .gestoppt))
    self.verlauf += [
      Nachricht(rolle: .ich, text: frage),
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
  for frage in [
    "Wer bist du?",
    "Mein Rad quietscht beim Bremsen. Was kann das sein? Zwei Sätze reichen.",
    "Schreib eine kurze Nachricht an meinen Nachbarn, dass sein Paket bei mir liegt.",
    "Kannst du das für mich umrechnen?",
    "Was ist der Unterschied zwischen dem und den? Ein Satz und zwei Beispiele.",
    "Ich hab morgen eine Prüfung und bin mega nervös. Sag mal was Nettes, zwei Sätze.",
    "Warum ist der Himmel blau? In zwei Sätzen.",
    "What is the capital of Australia?",
    "Was sind 17 mal 24?",
    "Welchen Film soll ich heute gucken?",
  ] {
    try await Gespraech(ki).fragen(frage)
  }

default:
  print("Aufruf: Pruefung liste | chat ORDNER | ram ORDNER | fragen ORDNER [ZUFALL]")
}
if fehler > 0 { print("\nPRÜFUNG MIT \(fehler) FEHLERN") }
exit(fehler == 0 ? 0 : 1)
