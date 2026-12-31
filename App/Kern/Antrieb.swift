// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Dispatch
import Foundation

/// Die Technik, die ein Modell rechnen lässt. Der Rest der App kennt nur diese Schnittstelle.
///
/// Für eine weitere Technik: einen Fall in `Modell.Technik` ergänzen, hier einen neuen Typ
/// anbinden und ihn in App/KI/KI.swift eintragen. Download, Import, Chat und Testseite bleiben gleich.
protocol Antrieb: Sendable {
  /// Ist besetzt, solange gerechnet wird. Beim Verlassen der App wartet der Hauptfaden darauf,
  /// weil iOS Apps beendet, die im Hintergrund die Grafikeinheit benutzen. Während ein Werkzeug
  /// arbeitet, wird nicht gerechnet.
  var rechnet: DispatchGroup { get }

  /// Lädt das Modell aus `ordner` in den RAM. Ein vorher geladenes verschwindet zuerst.
  func laden(_ modell: Modell, ordner: URL) async throws

  /// Gibt den RAM des Modells frei. Der schon berechnete Chatverlauf darf liegen bleiben,
  /// er ist klein.
  func entladen() async

  /// Schreibt eine Antwort und meldet dabei alles an `ereignis`. Ruft die KI ein Werkzeug auf,
  /// läuft `ausfuehren` und die KI liest das Ergebnis. Wird die umgebende Aufgabe abgebrochen,
  /// endet die Antwort sofort mit `.gestoppt`.
  func antworten(
    _ auftrag: Auftrag,
    ausfuehren: @escaping @Sendable (Werkzeugaufruf) async -> String,
    ereignis: @escaping @Sendable (Ereignis) -> Void
  ) async throws -> Antwortergebnis

  /// Liest, was jede erste Frage gemeinsam hat (Anweisung und Werkzeuge), schon vor dem Senden.
  /// `auftrag` ist der eines leeren Chats, seine Frage zählt nicht. Nur llama.cpp kann das.
  func vorauslesen(_ auftrag: Auftrag) async

  /// Beantwortet eine kleine Frage neben dem Chat her, etwa für die Überschrift. Der Chat und
  /// sein berechneter Verlauf merken davon nichts.
  func nebenbei(_ frage: String, anweisung: String, hoechstens token: Int) async throws -> String

  /// So viele Token müsste die KI für diesen Auftrag lesen. `nil`, wenn es die Technik nicht
  /// sagen kann oder nichts geladen ist. Nur der Kontext-Test braucht das.
  func zaehlen(_ auftrag: Auftrag) async -> Int?

  /// Beendet die laufende Antwort sauber, der berechnete Verlauf bleibt erhalten. `false`, wenn
  /// noch kein Text da ist, dann muss die Aufgabe abgebrochen werden.
  func stoppen() async -> Bool

  /// Beendet nur das Nachdenken, die Antwort kommt danach.
  func jetztAntworten()

  /// Vergisst alles, was vom Chat noch berechnet im RAM liegt, damit ein Test frisch beginnt.
  func verwerfen() async

  /// Wie `entladen`, behält aber nichts im RAM, was schon als Datei gespeichert ist.
  func sparen() async
}

extension Antrieb {
  func verwerfen() async {}
  func sparen() async { await entladen() }
  func vorauslesen(_ auftrag: Auftrag) async {}
  func zaehlen(_ auftrag: Auftrag) async -> Int? { nil }
}

/// Wie gründlich nachgedacht wird, für Modelle, die mehr können als an und aus.
enum Denkstufe: String, CaseIterable, Sendable {
  case niedrig, mittel, hoch
  var name: String { rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

struct Auftrag: Sendable {
  /// Unterscheidet Chats.
  var chat: UUID
  /// Alles vor der Frage.
  var verlauf: [Nachricht] = []
  var frage: Nachricht
  var anweisung: String
  var denken = false
  /// Gilt nur mit `denken` und bei Modellen mit Stufen. `nil`: die, mit der das Modell beginnt.
  var denkstufe: Denkstufe? = nil
  var werkzeuge: [Werkzeug] = []
  /// Wo die Bilder liegen.
  var anhaenge = URL(fileURLWithPath: "/")
  /// Der Bildteil für llama.cpp, wenn er geladen ist. Ohne ihn sieht die KI keine Bilder.
  var bildteil: URL?
  /// So viele Token je Bild höchstens, mehr sieht Kleines besser. `nil`: wie das Modell.
  var bildtoken: Int? = nil
  /// Höchstens so viele Werkzeugaufrufe je Antwort.
  var aufrufe = 4
  /// So viel Platz bleibt für die Antwort frei, bevor alter Verlauf wegfällt.
  var reserve = Gedaechtnis.reserve
  /// Für den Kerne-Test, nur llama.cpp: nach so vielen Token aufhören.
  var hoechstens = Int.max
  /// Für Messläufe: die Zeiten je Token messen.
  var messen = false
  /// Versuch auf der Testseite, nur llama.cpp: das nächste Wort auf der Grafikeinheit auswählen.
  var wahlAufGrafik = false
  /// Den berechneten Stand des Chats als Datei behalten, nur llama.cpp. Nie bei privaten Chats.
  var standMerken = false
}

enum Ereignis: Sendable, Equatable {
  case text(String)
  case gedanke(String)
  /// Die Gedanken sind jetzt nur noch diese, nach einer Schleife.
  case gedankenNeu(String)
  /// Alles Bisherige verwerfen, die Antwort beginnt noch einmal.
  case vonVorn
}

enum Antwortende: Sendable { case fertig, gestoppt, abgeschnitten }

struct Antwortergebnis: Sendable {
  let ende: Antwortende
  /// Fehlt, wenn die Antwort mittendrin abgebrochen wurde.
  let messung: Antwortmessung?
  /// Nur, wenn nachgedacht wurde.
  var denkende: Denkende? = nil
  /// Der Gesprächsspeicher musste für diese Antwort über den Standard hinaus wachsen.
  var gewachsen = false
}

enum Antriebsfehler: LocalizedError {
  case nichtGeladen

  var errorDescription: String? { "Es ist kein Modell geladen." }
}
