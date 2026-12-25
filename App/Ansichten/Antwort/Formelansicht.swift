import SwaTex
import SwaTexRender
import SwiftUI

/// Eine Formel auf eigener Zeile. Passt sie nicht in die Breite, kann man sie seitlich wischen.
struct Formelzeile: View {
  let latex: String
  @ScaledMetric(relativeTo: .body) private var groesse = 19.0
  @Environment(\.zeilenbreite) private var breite

  var body: some View {
    if let zeichenbar = Formel.zeichenbar(latex) {
      Seitlich {
        MathView(zeichenbar).font(size: groesse).mathColor(Gestalt.Farbe.text)
          .padding(.vertical, 4)
          .frame(minWidth: breite)
      }
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(Formel.gesprochen(latex))
    } else {
      Text(Formel.lesbar(latex))
        .font(Gestalt.Schrift.text)
        .frame(maxWidth: .infinity)
        .multilineTextAlignment(.center)
        .accessibilityLabel(Formel.gesprochen(latex))
    }
  }
}

/// Seitlich wischbar, sobald der Inhalt breiter ist als der Platz. Wo es weitergeht, läuft er aus.
struct Seitlich<Inhalt: View>: View {
  @ViewBuilder let inhalt: Inhalt

  var body: some View {
    ScrollView(.horizontal) { inhalt }
      .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
      .scrollIndicators(.hidden)
      .modifier(Auslauf())
      // Formeln, Tabellen und Code laufen immer von links nach rechts.
      .environment(\.layoutDirection, .leftToRight)
  }
}

private struct Auslauf: ViewModifier {
  @State private var links = false
  @State private var rechts = false

  func body(content: Content) -> some View {
    content
      .onScrollGeometryChange(for: Bool.self) { mass in
        mass.contentOffset.x > 4
      } action: { _, neu in
        links = neu
      }
      .onScrollGeometryChange(for: Bool.self) { mass in
        mass.contentSize.width - mass.contentOffset.x - mass.containerSize.width > 4
      } action: { _, neu in
        rechts = neu
      }
      .mask {
        HStack(spacing: 0) {
          rand(links, .leading, .trailing)
          Color.black
          rand(rechts, .trailing, .leading)
        }
      }
  }

  private func rand(_ blass: Bool, _ aussen: UnitPoint, _ innen: UnitPoint) -> some View {
    LinearGradient(
      colors: [Color.black.opacity(blass ? 0 : 1), Color.black], startPoint: aussen, endPoint: innen
    )
    .frame(width: 26)
  }
}

/// Formeln mitten im Text sind Bilder, die SwiftUI wie einen Buchstaben setzt.
@MainActor
enum Formelbild {
  final class Bild {
    let bild: Image
    let breite: CGFloat
    /// So weit reicht die Formel unter die Schriftlinie.
    let tiefe: CGFloat

    init(bild: Image, breite: CGFloat, tiefe: CGFloat) {
      self.bild = bild
      self.breite = breite
      self.tiefe = tiefe
    }
  }

  private static let speicher = NSCache<NSString, Bild>()

  static func holen(_ latex: String, _ groesse: CGFloat, _ schaerfe: CGFloat, _ schema: ColorScheme) -> Bild? {
    let schluessel = "\(groesse)|\(schaerfe)|\(schema == .dark)|\(latex)" as NSString
    if let bild = speicher.object(forKey: schluessel) { return bild }
    guard let zeichenbar = Formel.zeichenbar(latex) else { return nil }
    // Einfarbige Formeln übernehmen die Farbe des Textes, bunte behalten ihre eigenen.
    let bunt = latex.contains("color")
    let farbe = Gestalt.Farbe.text.resolve(in: umgebung(schema))
    let tinte =
      bunt
      ? SwaTex.Color(r: farbe.red, g: farbe.green, b: farbe.blue, a: 1) : SwaTex.Color(r: 0, g: 0, b: 0, a: 1)
    var angaben = RenderOptions()
    angaben.fontSize = groesse * 1.05
    angaben.padding = 0.5
    guard let liste = try? SwaTexEngine.displayList(for: zeichenbar, style: .text, color: tinte),
      let punkte = SwaTexRender.ImageRenderer.image(for: liste, options: angaben, displayScale: schaerfe)
    else { return nil }
    let mass = DisplayListRenderer.metrics(for: liste, options: angaben)
    let bild = Bild(
      bild: Image(decorative: punkte, scale: schaerfe).renderingMode(bunt ? .original : .template),
      breite: mass.width, tiefe: mass.height - mass.baseline)
    speicher.setObject(bild, forKey: schluessel)
    return bild
  }

  private static func umgebung(_ schema: ColorScheme) -> EnvironmentValues {
    var werte = EnvironmentValues()
    werte.colorScheme = schema
    return werte
  }
}
