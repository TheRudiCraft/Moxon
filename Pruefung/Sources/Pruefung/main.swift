import Foundation

// Pruefung liste            gibt aus, was geladen werden muss: Prüfsumme, Name, Adresse
// Pruefung chat ORDNER      chattet mit dem Modell in ORDNER und prüft das Verhalten
// Pruefung fragen ORDNER    zeigt Antworten auf ein paar Fragen, zum Durchlesen

setvbuf(stdout, nil, _IOLBF, 0)
let modell = Modell.klein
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

  init(_ ki: any Antrieb) throws {
    self.ki = ki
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
      Nachricht(rolle: .ki, text: text.inhalt, stand: art == nil ? .fertig : .gestoppt),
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

func laden(_ ki: any Antrieb) async throws {
  let beginn = ContinuousClock.now
  try await ki.laden(modell, ordner: URL(fileURLWithPath: CommandLine.arguments[2]))
  print("geladen in \(beginn.duration(to: .now)), RAM \(Geraet.ram().jetzt / 1_000_000) MB")
}

switch befehl {
case "liste":
  for datei in modell.dateien { print(datei.sha256, datei.name, modell.adresse(datei)) }

case "chat":
  let ki = MLXAntrieb()
  try await laden(ki)
  let gespraech = try Gespraech(ki)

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
  try await gespraech.fragen("Erzähl mir etwas über das Meer.", .abbruch, nachZeichen: 20)
  pruefen("rechnet nach dem Abbruch nicht weiter", ki.rechnet.wait(timeout: .now()) == .success)
  await ki.entladen()
  print("entladen, RAM \(Geraet.ram().jetzt / 1_000_000) MB")
  try await laden(ki)
  antwort = try await gespraech.fragen("Wie heißt mein Hund? Nur der Name.")
  pruefen("weiß nach Verlassen der App noch Bescheid", antwort.contains("Balu"))

  await ki.entladen()
  try await laden(ki)
  try await gespraech.fragen("Danke! Sag tschüss zu Balu, ein Satz.")
  pruefen("berechneter Verlauf überlebt das Entladen", (gespraech.messung?.gelesen ?? 999) < 60)

  gespraech.chat = UUID()
  gespraech.verlauf = []
  antwort = try await gespraech.fragen("Wie heißt mein Hund? Antworte in einem Satz.")
  pruefen("neuer Chat weiß nichts vom alten", !antwort.contains("Balu"))
  print(fehler == 0 ? "\nPRÜFUNG BESTANDEN" : "\nPRÜFUNG MIT \(fehler) FEHLERN")

case "fragen":
  let ki = MLXAntrieb()
  try await laden(ki)
  for frage in [
    "Wer bist du und welches Modell steckt in dir?",
    "Erkläre mir, wie ein Regenbogen entsteht.",
    "Schreib mir eine freundliche Nachricht an meinen Nachbarn, weil sein Paket bei mir liegt.",
    "Kannst du das für mich umrechnen?",
    "Was ist der Unterschied zwischen Akkusativ und Dativ? Mit Beispielen.",
    "What is the capital of Australia?",
  ] {
    try await Gespraech(ki).fragen(frage)
  }

default:
  print("Aufruf: Pruefung liste | chat ORDNER | fragen ORDNER")
}
exit(fehler == 0 ? 0 : 1)
