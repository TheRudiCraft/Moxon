import Dispatch
import Foundation

/// Die Technik, die ein Modell rechnen lässt. Der Rest der App kennt nur diese Schnittstelle.
///
/// Für eine weitere Technik: einen Fall in `Modell.Technik` ergänzen, hier einen neuen Typ
/// anbinden und ihn in App/KI/KI.swift eintragen. Download, Import, Chat und Testseite bleiben gleich.
protocol Antrieb: Sendable {
  /// Ist besetzt, solange gerechnet wird. Beim Verlassen der App wartet der Hauptfaden darauf,
  /// weil iOS Apps beendet, die im Hintergrund die Grafikeinheit benutzen.
  var rechnet: DispatchGroup { get }

  /// Lädt das Modell aus `ordner` in den RAM. Ein vorher geladenes verschwindet zuerst.
  func laden(_ modell: Modell, ordner: URL) async throws

  /// Gibt den RAM des Modells frei. Der schon berechnete Chatverlauf darf liegen bleiben,
  /// er ist klein.
  func entladen() async

  /// Schreibt eine Antwort und meldet jedes Textstück an `stueck`. `chat` unterscheidet Chats,
  /// `verlauf` ist alles vor der Frage. Wird die umgebende Aufgabe abgebrochen, endet die Antwort
  /// sofort mit `.gestoppt`.
  func antworten(
    auf frage: String, chat: UUID, verlauf: [Nachricht], anweisung: String,
    stueck: @escaping @Sendable (String) -> Void
  ) async throws -> Antwortergebnis

  /// Beendet die laufende Antwort sauber, der berechnete Verlauf bleibt erhalten. `false`, wenn
  /// noch kein Text da ist, dann muss die Aufgabe abgebrochen werden.
  func stoppen() async -> Bool
}

enum Antwortende: Sendable { case fertig, gestoppt, abgeschnitten }

struct Antwortergebnis: Sendable {
  let ende: Antwortende
  /// Fehlt, wenn die Antwort mittendrin abgebrochen wurde.
  let messung: Antwortmessung?
}

enum Antriebsfehler: LocalizedError {
  case nichtGeladen

  var errorDescription: String? { "Es ist kein Modell geladen." }
}
