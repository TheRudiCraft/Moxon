// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI
import UIKit

/// Alles, was das Aussehen ausmacht, steht in dieser Datei: Farben, Schriften, Abstände, Formen
/// und das Zeichen mit seinen Bewegungen. Wer hier etwas ändert, ändert es in der ganzen App.
enum Gestalt {
  // MARK: Farben

  enum Farbe {
    static let hintergrund = Color(hell: 0xF5F6F8, dunkel: 0x10141C)
    static let flaeche = Color(hell: 0xFFFFFF, dunkel: 0x1A202B)
    static let text = Color(hell: 0x10141C, dunkel: 0xEEF1F6)
    static let nebentext = Color(hell: 0x566072, dunkel: 0x9AA4B5)
    static let linie = Color(hell: 0xDCE0E7, dunkel: 0x2A3240)
    /// Feiner Rand um Flächen. Im Dunkeln heben sie sich schon von selbst ab.
    static let flaechenrand = Color(hell: 0xDFE3EA, dunkel: 0x1A202B)
    static let warnung = Color(hell: 0xB3261E, dunkel: 0xFF9088)
    /// Schrift und Symbole auf einer Fläche in der Akzentfarbe.
    static let aufAkzent = Color(hell: 0x10141C, dunkel: 0x10141C)
    /// Nicht bedienbare Knöpfe.
    static let ruhend = Color(hell: 0xE3E6EC, dunkel: 0x2A3240)
  }

  /// Zur Auswahl in den Einstellungen. Messing ist der Standard.
  ///
  /// Die App hat drei Farbrollen: den ruhigen Grundton (oben in `Farbe`), eine Hauptfarbe für
  /// alles, was man antippt (Senden, Knöpfe, außen am Zeichen), und eine Zweitfarbe für das, was
  /// die KI tut und zeigt (Denken, Plugins, Quellen, Links, innen am Zeichen).
  enum Akzent: String, CaseIterable, Identifiable {
    case messing, koralle, moos, petrol, stahl

    var id: String { rawValue }
    var name: String { rawValue.capitalized }

    /// Hauptfarbe für Flächen und das Zeichen.
    var flaeche: Color { Color(hell: werte.haupt.flaeche, dunkel: werte.haupt.flaeche) }
    /// Hauptfarbe für Schrift und Linien. Auf hellem Grund dunkler, sonst kann man es nicht lesen.
    var text: Color { Color(hell: werte.haupt.schrift, dunkel: werte.haupt.flaeche) }
    /// Zweitfarbe, ebenso für Flächen und für Schrift.
    var zweit: Color { Color(hell: werte.zweit.flaeche, dunkel: werte.zweit.flaeche) }
    var zweittext: Color { Color(hell: werte.zweit.schrift, dunkel: werte.zweit.flaeche) }

    private typealias Ton = (flaeche: UInt32, schrift: UInt32)

    /// Die Paare liegen sich im Farbkreis gegenüber, warm zu kühl.
    private var werte: (haupt: Ton, zweit: Ton) {
      switch self {
      case .messing: ((0xF2B705, 0x8A6400), (0x2EC4B6, 0x0A6B63))
      case .koralle: ((0xFF7A59, 0xA8381B), (0x4CC9C0, 0x0A6B66))
      case .moos: ((0x8CC152, 0x42700F), (0xF0A45B, 0x93500C))
      case .petrol: ((0x35C2C1, 0x0B6C6C), (0xFF8F70, 0xA63A1E))
      case .stahl: ((0x86AEF0, 0x2F5CA8), (0xF5B65C, 0x8C5300))
      }
    }
  }

  /// Farben im Code. Bleiben zurückhaltend, damit der Akzent etwas Besonderes ist.
  enum Codefarbe {
    static let schluessel = Color(hell: 0x9A3B12, dunkel: 0xF0A070)
    static let zeichenkette = Color(hell: 0x3D6B21, dunkel: 0xA9CF86)
    static let zahl = Color(hell: 0x1F5F8B, dunkel: 0x8CC4E8)
    static let name = Color(hell: 0x2B4FA3, dunkel: 0xA8BEF5)
    static let kommentar = Color(hell: 0x566072, dunkel: 0x8993A5)
  }

  // MARK: Schriften

  /// Alle Schriften wachsen mit der Schriftgröße, die in iOS eingestellt ist.
  enum Schrift {
    /// Nur auf dem leeren Chat.
    static let gruss = Font.system(.largeTitle).weight(.semibold).width(.expanded)
    static let titel = Font.system(.title3).weight(.semibold).width(.expanded)
    static let text = Font.body
    static let betont = Font.body.weight(.semibold)
    static let klein = Font.subheadline
    static let winzig = Font.footnote
    static let abschnitt = Font.subheadline.weight(.medium)
    static let code = Font.system(.subheadline, design: .monospaced)

    static func ueberschrift(_ stufe: Int) -> Font {
      switch stufe {
      case 1: .system(.title2).weight(.semibold).width(.expanded)
      case 2: .system(.title3).weight(.semibold).width(.expanded)
      case 3: .system(.headline).weight(.semibold).width(.expanded)
      default: .headline
      }
    }

    /// Zusätzlicher Abstand zwischen den Zeilen einer Antwort.
    static let zeilenabstand: CGFloat = 5
  }

  // MARK: Abstände und Größen

  enum Mass {
    /// Rand links und rechts.
    static let rand: CGFloat = 20
    /// Zwischen zwei Absätzen einer Antwort.
    static let absatz: CGFloat = 14
    /// Zwischen Frage und Antwort.
    static let nachricht: CGFloat = 26
    /// Kleinste Fläche, die man sicher trifft.
    static let tippflaeche: CGFloat = 44
    static let innen: CGFloat = 16
    /// Schnitt an den Ecken.
    static let schnitt: CGFloat = 12
    static let seitenleiste: CGFloat = 320
    /// Nur am Mac: die feste Seitenleiste, die breiteste Textspalte und das kleinste Fenster.
    static let seitenleisteMac: CGFloat = 270
    static let lesebreite: CGFloat = 760
    static let fensterMindestens = CGSize(width: 760, height: 560)
  }

  // MARK: Bewegung

  enum Bewegung {
    static let ruhig = Animation.smooth(duration: 0.32)
    static let schnell = Animation.smooth(duration: 0.2)
    /// Für das, was man antippt. Federt ein wenig nach.
    static let federnd = Animation.spring(duration: 0.3, bounce: 0.35)
    /// So klein wird ein Knopf unter dem Finger.
    static let gedrueckt: CGFloat = 0.96
    /// Der Auftritt des Zeichens im leeren Chat: Die Klingen fallen nacheinander an ihren Platz.
    static func auftritt(_ klinge: Int) -> Animation {
      .spring(duration: 0.55, bounce: 0.3).delay(0.07 * Double(klinge))
    }
    /// Von so weit oben, auf dem Feld von 100 mal 100.
    static let fallhoehe: CGFloat = 34
  }

  // MARK: Das Zeichen

  /// Vier getrennte, kantige Klingen, die zusammen ein M ergeben. Punkte auf einem Feld von
  /// 100 mal 100, von links nach rechts. Ein anderes Zeichen braucht nur andere Punkte.
  static let zeichen: [[CGPoint]] = [
    [(5, 95), (5, 5), (25, 25), (25, 95)],
    [(31, 17), (47, 33), (47, 72), (31, 56)],
    [(69, 17), (53, 33), (53, 72), (69, 56)],
    [(95, 95), (95, 5), (75, 25), (75, 95)],
  ].map { $0.map { CGPoint(x: $0.0, y: $0.1) } }

  /// Die beiden mittleren Klingen tragen die Zweitfarbe.
  static func istInnen(_ klinge: Int) -> Bool { klinge == 1 || klinge == 2 }

  /// Was das Zeichen gerade ausdrückt.
  enum Regung: Equatable { case ruhe, denkt, sucht, schreibt }

  /// Wohin eine Klinge zur Zeit `t` (Sekunden) wandert, auf dem Feld von 100 mal 100.
  static func versatz(_ klinge: Int, _ regung: Regung, t: Double) -> CGSize {
    let innen = istInnen(klinge)
    let seite: Double = klinge < 2 ? -1 : 1
    switch regung {
    case .ruhe:
      return .zero
    case .denkt:
      // Langsames Öffnen und Schließen. Die inneren Klingen tauchen ab, die äußeren weichen aus.
      let atem = (1 - cos(t * 2 * .pi / 2.6)) / 2
      return innen ? CGSize(width: 0, height: 20 * atem) : CGSize(width: seite * 6 * atem, height: 0)
    case .sucht:
      // Eine Welle läuft quer hindurch, wie ein Blick von links nach rechts.
      return CGSize(width: 0, height: -13 * sin(t * 2 * .pi / 1.3 - Double(klinge) * 0.95))
    case .schreibt:
      // Kurze Anschläge, eine Klinge nach der anderen.
      let schlag = (t / 0.2).rounded(.down)
      guard Int(schlag) % 4 == [0, 2, 1, 3][klinge] else { return .zero }
      return CGSize(width: 0, height: 11 * sin((t / 0.2 - schlag) * .pi))
    }
  }

  /// Für "Bewegung reduzieren": Die Klingen bleiben stehen, nur ihre Deckkraft ändert sich.
  static func deckkraft(_ klinge: Int, _ regung: Regung, t: Double) -> Double {
    switch regung {
    case .ruhe: 1
    case .denkt: 0.7 + 0.3 * cos(t * 2 * .pi / 2.6)
    case .sucht: 0.7 + 0.3 * cos(t * 2 * .pi / 2.6 - Double(klinge) * 0.95)
    case .schreibt: 0.8 + 0.2 * cos(t * 2 * .pi / 1.6 - Double(klinge) * 0.5)
    }
  }
}

// MARK: Formen

/// Rechteck mit schräg abgeschnittenen Ecken, die eigene Form der App.
struct Kante: InsettableShape {
  struct Ecken: OptionSet {
    let rawValue: Int
    static let obenLinks = Ecken(rawValue: 1)
    static let obenRechts = Ecken(rawValue: 2)
    static let untenRechts = Ecken(rawValue: 4)
    static let untenLinks = Ecken(rawValue: 8)
  }

  var ecken: Ecken = .untenRechts
  var schnitt = Gestalt.Mass.schnitt
  private var rand: CGFloat = 0

  init(_ ecken: Ecken = .untenRechts, schnitt: CGFloat = Gestalt.Mass.schnitt) {
    self.ecken = ecken
    self.schnitt = schnitt
  }

  func inset(by weite: CGFloat) -> Kante {
    var neu = self
    neu.rand += weite
    return neu
  }

  func path(in aussen: CGRect) -> Path {
    let r = aussen.insetBy(dx: rand, dy: rand)
    let s = min(schnitt, r.width / 2, r.height / 2)
    func weite(_ ecke: Ecken) -> CGFloat { ecken.contains(ecke) ? s : 0 }
    var pfad = Path()
    pfad.move(to: CGPoint(x: r.minX + weite(.obenLinks), y: r.minY))
    pfad.addLine(to: CGPoint(x: r.maxX - weite(.obenRechts), y: r.minY))
    pfad.addLine(to: CGPoint(x: r.maxX, y: r.minY + weite(.obenRechts)))
    pfad.addLine(to: CGPoint(x: r.maxX, y: r.maxY - weite(.untenRechts)))
    pfad.addLine(to: CGPoint(x: r.maxX - weite(.untenRechts), y: r.maxY))
    pfad.addLine(to: CGPoint(x: r.minX + weite(.untenLinks), y: r.maxY))
    pfad.addLine(to: CGPoint(x: r.minX, y: r.maxY - weite(.untenLinks)))
    pfad.addLine(to: CGPoint(x: r.minX, y: r.minY + weite(.obenLinks)))
    pfad.closeSubpath()
    return pfad
  }
}

extension Color {
  /// Zwei Farbwerte, einer für den hellen und einer für den dunklen Modus.
  init(hell: UInt32, dunkel: UInt32) {
    self.init(
      uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(wert: dunkel) : UIColor(wert: hell) })
  }
}

extension UIColor {
  fileprivate convenience init(wert: UInt32) {
    self.init(
      red: CGFloat(wert >> 16 & 0xFF) / 255, green: CGFloat(wert >> 8 & 0xFF) / 255,
      blue: CGFloat(wert & 0xFF) / 255, alpha: 1)
  }
}

extension EnvironmentValues {
  /// Die gewählte Akzentfarbe.
  @Entry var akzent = Gestalt.Akzent.messing
}
