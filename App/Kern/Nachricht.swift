import Foundation

struct Nachricht: Identifiable, Equatable, Sendable {
  enum Rolle: Sendable { case ich, ki }

  enum Stand: Equatable, Sendable {
    case fertig
    case laeuft
    /// Per Stopp-Knopf oder weil die App in den Hintergrund ging.
    case gestoppt
    /// Die Antwort war länger als erlaubt.
    case abgeschnitten
    case fehler(String)
  }

  var id = UUID()
  let rolle: Rolle
  var text: String
  var stand: Stand = .fertig
}
