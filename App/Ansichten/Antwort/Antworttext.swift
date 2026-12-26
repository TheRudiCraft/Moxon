// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI

/// Zeigt eine Antwort mit Absätzen, Listen, Tabellen, Code und Formeln über die volle Breite.
///
/// Zerlegt hat den Text schon `Textaufbau`. Hier geht es nur noch ums Zeichnen.
struct Antworttext: View {
  let bloecke: [Textaufbau.Block]

  var body: some View {
    Blockliste(bloecke: bloecke, abstand: Gestalt.Mass.absatz)
      .foregroundStyle(gedacht ? Gestalt.Farbe.nebentext : Gestalt.Farbe.text)
      .frame(maxWidth: .infinity, alignment: .leading)
      .messeBreite()
  }

  @Environment(\.absatzschrift) private var absatzschrift
  private var gedacht: Bool { absatzschrift != .text }
}

extension View {
  /// Kleiner und grauer, für das, was die KI vor der Antwort denkt.
  func gedankenschrift() -> some View { environment(\.absatzschrift, .gedanke) }
}

extension Antworttext {
  /// Für fertige Nachrichten. Das Zerlegen merkt sich die App, damit das Blättern flüssig bleibt.
  init(_ text: String) { bloecke = Blockspeicher.bloecke(text) }
}

private enum Blockspeicher {
  private final class Kiste {
    let bloecke: [Textaufbau.Block]
    init(_ bloecke: [Textaufbau.Block]) { self.bloecke = bloecke }
  }
  nonisolated(unsafe) private static let speicher = NSCache<NSString, Kiste>()

  static func bloecke(_ text: String) -> [Textaufbau.Block] {
    if let kiste = speicher.object(forKey: text as NSString) { return kiste.bloecke }
    let neue = Textaufbau.bloecke(text)
    speicher.setObject(Kiste(neue), forKey: text as NSString)
    return neue
  }
}

/// Blöcke untereinander. Kommt auch in Listen und Zitaten vor.
struct Blockliste: View {
  let bloecke: [Textaufbau.Block]
  let abstand: CGFloat

  var body: some View {
    VStack(alignment: .leading, spacing: abstand) {
      ForEach(Array(bloecke.enumerated()), id: \.offset) { nummer, block in
        // Beim Schreiben ändert sich nur der letzte Block, die anderen bleiben, wie sie sind.
        Blockansicht(block: block, ganzOben: nummer == 0).equatable()
      }
    }
  }
}

private struct Blockansicht: View, Equatable {
  let block: Textaufbau.Block
  let ganzOben: Bool
  @Environment(\.absatzschrift) private var absatzschrift
  @Environment(\.akzent) private var akzent

  nonisolated static func == (a: Blockansicht, b: Blockansicht) -> Bool {
    a.block == b.block && a.ganzOben == b.ganzOben
  }

  var body: some View {
    switch block {
    case .absatz(let laeufe):
      Zeilen(laeufe: laeufe, schrift: absatzschrift)
    case .ueberschrift(let stufe, let laeufe):
      Zeilen(laeufe: laeufe, schrift: .ueberschrift(stufe))
        .padding(.top, ganzOben ? 0 : stufe < 3 ? 12 : 6)
        .accessibilityAddTraits(.isHeader)
    case .liste(let liste):
      Listenansicht(liste: liste)
    case .tabelle(let tabelle):
      Tabellenansicht(tabelle: tabelle)
    case .code(let sprache, let text):
      Codeansicht(sprache: sprache, text: text)
    case .formel(let latex):
      Formelzeile(latex: latex)
    case .zitat(let bloecke):
      Blockliste(bloecke: bloecke, abstand: 8)
        .foregroundStyle(Gestalt.Farbe.nebentext)
        .padding(.leading, 16)
        .overlay(alignment: .leading) { Rectangle().fill(akzent.zweit).frame(width: 3) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Zitat")
    case .linie:
      Rectangle().fill(Gestalt.Farbe.linie).frame(height: 1).padding(.vertical, 6)
        .accessibilityHidden(true)
    }
  }
}

private struct Listenansicht: View {
  let liste: Textaufbau.Liste
  @Environment(\.listentiefe) private var tiefe
  @Environment(\.akzent) private var akzent
  @ScaledMetric(relativeTo: .body) private var spalte = 22.0
  @ScaledMetric(relativeTo: .body) private var punktgroesse = 6.0

  var body: some View {
    VStack(alignment: .leading, spacing: liste.locker ? 12 : 7) {
      ForEach(Array(liste.punkte.enumerated()), id: \.offset) { nummer, punkt in
        HStack(alignment: .firstTextBaseline, spacing: 8) {
          marke(punkt, nummer)
            .frame(minWidth: spalte, alignment: liste.ab == nil ? .leading : .trailing)
          Blockliste(bloecke: punkt.inhalt, abstand: 7)
        }
        .accessibilityElement(children: .combine)
      }
    }
    .environment(\.listentiefe, tiefe + 1)
    .environment(\.layoutDirection, Schreibrichtung.von(liste))
  }

  @ViewBuilder
  private func marke(_ punkt: Textaufbau.Liste.Punkt, _ nummer: Int) -> some View {
    if let erledigt = punkt.erledigt {
      Image(systemName: erledigt ? "checkmark.square.fill" : "square")
        .foregroundStyle(erledigt ? Gestalt.Farbe.text : Gestalt.Farbe.nebentext)
        .accessibilityLabel(erledigt ? "Erledigt" : "Offen")
    } else if let ab = liste.ab {
      Text(verbatim: "\(ab + nummer).").font(Gestalt.Schrift.text).monospacedDigit()
        .foregroundStyle(Gestalt.Farbe.nebentext)
    } else {
      // Passend zum kantigen Zeichen: Quadrat, in der zweiten Ebene hohl, ab der dritten ein Strich.
      let hoehe = tiefe > 1 ? punktgroesse * 0.35 : punktgroesse
      Group {
        if tiefe == 1 {
          Rectangle().strokeBorder(akzent.zweittext, lineWidth: 1.5)
        } else {
          Rectangle().fill(akzent.zweittext)
        }
      }
        .frame(width: punktgroesse, height: hoehe)
        .alignmentGuide(.firstTextBaseline) { $0[.bottom] + 0.27 * spalte - hoehe / 2 }
        .padding(.leading, 6)
        .accessibilityHidden(true)
    }
  }
}

// MARK: Text mit Formeln

/// Größe und Schnitt einer Zeile.
struct Zeilenschrift: Equatable {
  let stil: Font.TextStyle
  let groesse: CGFloat
  let schrift: Font

  static let text = Zeilenschrift(stil: .body, groesse: 17, schrift: Gestalt.Schrift.text)
  static let gedanke = Zeilenschrift(stil: .subheadline, groesse: 15, schrift: Gestalt.Schrift.klein)
  static let zelle = Zeilenschrift(stil: .subheadline, groesse: 15, schrift: Gestalt.Schrift.klein)
  static let kopfzelle = Zeilenschrift(stil: .subheadline, groesse: 15, schrift: Gestalt.Schrift.abschnitt)
  static func ueberschrift(_ stufe: Int) -> Zeilenschrift {
    let schrift = Gestalt.Schrift.ueberschrift(stufe)
    return switch stufe {
    case 1: Zeilenschrift(stil: .title2, groesse: 22, schrift: schrift)
    case 2: Zeilenschrift(stil: .title3, groesse: 20, schrift: schrift)
    default: Zeilenschrift(stil: .headline, groesse: 17, schrift: schrift)
    }
  }
}

/// Ein Absatz. Formeln stehen mitten im Text. Ist eine breiter als die Zeile, bekommt sie eine
/// eigene, die man seitlich wischen kann.
struct Zeilen: View {
  let laeufe: [Textaufbau.Lauf]
  let schrift: Zeilenschrift
  /// In Tabellen bestimmt die Spalte die Ausrichtung.
  var fuellend = true

  @Environment(\.zeilenbreite) private var breite
  @Environment(\.displayScale) private var schaerfe
  @Environment(\.akzent) private var akzent
  @Environment(\.dynamicTypeSize) private var schriftgroesse
  @Environment(\.colorScheme) private var schema

  private enum Teil { case text([Textaufbau.Lauf]), breit(String) }

  var body: some View {
    let groesse = UIFontMetrics(forTextStyle: schrift.stil.uiStil).scaledValue(for: schrift.groesse)
    let teile = aufteilen(groesse)
    VStack(alignment: .leading, spacing: 8) {
      ForEach(Array(teile.enumerated()), id: \.offset) { _, teil in
        switch teil {
        case .text(let laeufe):
          text(laeufe, groesse)
            .textRenderer(Codeflaechen())
            .font(schrift.schrift)
            .lineSpacing(Gestalt.Schrift.zeilenabstand)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: fuellend ? .infinity : nil, alignment: .leading)
            .gesprochen(laeufe)
        case .breit(let latex):
          Formelzeile(latex: latex)
        }
      }
    }
    .environment(\.layoutDirection, fuellend ? Schreibrichtung.von(laeufe) : .leftToRight)
  }

  private func aufteilen(_ groesse: CGFloat) -> [Teil] {
    guard fuellend, laeufe.contains(where: { $0.art == .formel }) else { return [.text(laeufe)] }
    var teile: [Teil] = []
    var gesammelt: [Textaufbau.Lauf] = []
    for lauf in laeufe {
      if lauf.art == .formel, let bild = Formelbild.holen(lauf.text, groesse, schaerfe, schema), bild.breite > breite {
        if !gesammelt.isEmpty { teile.append(.text(gesammelt)) }
        teile.append(.breit(lauf.text))
        gesammelt = []
      } else {
        gesammelt.append(lauf)
      }
    }
    if !gesammelt.isEmpty { teile.append(.text(gesammelt)) }
    return teile
  }

  private func text(_ laeufe: [Textaufbau.Lauf], _ groesse: CGFloat) -> Text {
    var ganz = Text(verbatim: "")
    var gesammelt = AttributedString()
    for lauf in laeufe {
      if lauf.art == .formel, let bild = Formelbild.holen(lauf.text, groesse, schaerfe, schema) {
        if !gesammelt.characters.isEmpty { ganz = ganz + Text(gesammelt) }
        gesammelt = AttributedString()
        ganz = ganz + Text(bild.bild).baselineOffset(-bild.tiefe)
      } else if lauf.art == .code {
        if !gesammelt.characters.isEmpty { ganz = ganz + Text(gesammelt) }
        gesammelt = AttributedString()
        ganz = ganz + Text(stueck(lauf, groesse)).customAttribute(Codemarke())
      } else {
        gesammelt.append(stueck(lauf, groesse))
      }
    }
    return gesammelt.characters.isEmpty ? ganz : ganz + Text(gesammelt)
  }

  private func stueck(_ lauf: Textaufbau.Lauf, _ groesse: CGFloat) -> AttributedString {
    // Lässt sich eine Formel nicht zeichnen, steht sie als lesbarer Text da.
    var stueck = AttributedString(lauf.art == .formel ? Formel.lesbar(lauf.text) : lauf.text)
    var font = schrift.schrift
    if lauf.art == .code {
      font = .system(size: groesse * 0.88, design: .monospaced)
    }
    if lauf.hoch || lauf.tief {
      font = .system(size: groesse * 0.7)
      stueck.baselineOffset = lauf.hoch ? groesse * 0.35 : -groesse * 0.15
    }
    if lauf.fett { font = font.weight(.semibold) }
    if lauf.kursiv { font = font.italic() }
    stueck.font = font
    if lauf.durchgestrichen { stueck.strikethroughStyle = .single }
    if lauf.unterstrichen { stueck.underlineStyle = .single }
    if let link = lauf.link {
      stueck.link = link
      stueck.foregroundColor = akzent.zweittext
      stueck.underlineStyle = .single
    }
    return stueck
  }
}

/// Merkt sich, wo mitten im Text Code steht.
private struct Codemarke: TextAttribute {}

/// Malt hinter Code im Text eine Fläche, die eng am Text sitzt.
private struct Codeflaechen: TextRenderer {
  func draw(layout: Text.Layout, in kontext: inout GraphicsContext) {
    for zeile in layout {
      var flaechen: [CGRect] = []
      for lauf in zeile where lauf[Codemarke.self] != nil {
        let feld = lauf.typographicBounds.rect
        if let letzte = flaechen.last, abs(letzte.maxX - feld.minX) < 1 {
          flaechen[flaechen.count - 1] = letzte.union(feld)
        } else {
          flaechen.append(feld)
        }
      }
      for feld in flaechen {
        kontext.fill(Path(feld.insetBy(dx: -2.5, dy: -1)), with: .color(Gestalt.Farbe.linie.opacity(0.75)))
      }
      kontext.draw(zeile)
    }
  }
}

extension Font.TextStyle {
  fileprivate var uiStil: UIFont.TextStyle {
    switch self {
    case .title2: .title2
    case .title3: .title3
    case .headline: .headline
    case .subheadline: .subheadline
    default: .body
    }
  }
}

extension View {
  /// VoiceOver kann Bilder von Formeln nicht lesen und bekommt sie deshalb in Worten.
  @ViewBuilder
  fileprivate func gesprochen(_ laeufe: [Textaufbau.Lauf]) -> some View {
    if laeufe.contains(where: { $0.art == .formel }) {
      accessibilityLabel(
        Text(laeufe.map { $0.art == .formel ? Formel.gesprochen($0.text) : $0.text }.joined(separator: " ")))
    } else {
      self
    }
  }

  func messeBreite() -> some View { modifier(Breitenmesser()) }
}

/// Reicht die Breite des Textes nach innen weiter, damit zu breite Formeln auffallen.
private struct Breitenmesser: ViewModifier {
  @State private var breite: CGFloat = 0

  func body(content: Content) -> some View {
    content
      .environment(\.zeilenbreite, breite > 0 ? breite : 340)
      .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { breite = $0 }
  }
}

extension EnvironmentValues {
  @Entry var zeilenbreite: CGFloat = 340
  @Entry fileprivate var listentiefe = 0
  @Entry fileprivate var absatzschrift = Zeilenschrift.text
}

// MARK: Schreibrichtung

/// Arabisch, Hebräisch und andere Schriften laufen von rechts nach links.
enum Schreibrichtung {
  static func von(_ laeufe: [Textaufbau.Lauf]) -> LayoutDirection {
    von(laeufe.lazy.filter { $0.art == .text }.map(\.text).joined())
  }

  static func von(_ liste: Textaufbau.Liste) -> LayoutDirection {
    guard case .absatz(let laeufe)? = liste.punkte.first?.inhalt.first else { return .leftToRight }
    return von(laeufe)
  }

  static func von(_ text: String) -> LayoutDirection {
    Textrichtung.istRechtsNachLinks(text) ? .rightToLeft : .leftToRight
  }
}
