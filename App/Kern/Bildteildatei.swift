// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Die Datei mit dem Bildteil (GGUF) bringt bei Gemma 4 auch den Audioteil mit. llama.cpp lädt ihn
/// in den RAM, sobald im Kopf der Datei `clip.has_audio_encoder` auf ja steht. Die App braucht
/// ihn nicht und stellt dieses eine Byte auf nein, die Gewichte bleiben ungelesen in der Datei.
enum Bildteildatei {
  private static let schalter = "clip.has_audio_encoder"

  /// Gibt `true` zurück, wenn der Audioteil gerade abgeschaltet wurde. War er schon aus oder ist
  /// die Datei nicht lesbar, bleibt alles, wie es ist.
  @discardableResult
  static func ohneAudio(_ pfad: String) -> Bool {
    guard let stelle = stelle(pfad), stelle.wert != 0, let datei = FileHandle(forUpdatingAtPath: pfad) else {
      return false
    }
    defer { try? datei.close() }
    do {
      try datei.seek(toOffset: stelle.ort)
      try datei.write(contentsOf: Data([0]))
      return true
    } catch {
      return false
    }
  }

  /// Wo der Schalter steht und was er gerade sagt.
  static func stelle(_ pfad: String) -> (ort: UInt64, wert: UInt8)? {
    guard let datei = FileHandle(forReadingAtPath: pfad) else { return nil }
    defer { try? datei.close() }
    var ort: UInt64 = 0
    func lesen(_ anzahl: Int) -> [UInt8]? {
      guard anzahl >= 0, anzahl <= 1_000_000, let daten = try? datei.read(upToCount: anzahl), daten.count == anzahl
      else { return nil }
      ort += UInt64(anzahl)
      return [UInt8](daten)
    }
    func zahl(_ breite: Int) -> UInt64? {
      lesen(breite).map { $0.reversed().reduce(0) { $0 << 8 | UInt64($1) } }
    }
    func ueberspringen(_ anzahl: UInt64) -> Bool {
      guard anzahl < 1 << 40, (try? datei.seek(toOffset: ort + anzahl)) != nil else { return false }
      ort += anzahl
      return true
    }
    /// Feste Breite je Wertart, `nil` bei Text und Listen.
    func breite(_ art: UInt64) -> UInt64? {
      switch art {
      case 0, 1, 7: 1
      case 2, 3: 2
      case 4, 5, 6: 4
      case 10, 11, 12: 8
      default: nil
      }
    }
    func wertUeberspringen(_ art: UInt64) -> Bool {
      if let breite = breite(art) { return ueberspringen(breite) }
      if art == 8 { return zahl(8).map(ueberspringen) ?? false }
      guard art == 9, let innen = zahl(4), let anzahl = zahl(8), anzahl < 10_000_000 else { return false }
      if let breite = breite(innen) { return ueberspringen(breite * anzahl) }
      guard innen == 8 else { return false }
      for _ in 0..<anzahl where !(zahl(8).map(ueberspringen) ?? false) { return false }
      return true
    }

    guard lesen(4) == Array("GGUF".utf8), zahl(4) != nil, zahl(8) != nil, let eintraege = zahl(8), eintraege < 100_000
    else { return nil }
    for _ in 0..<eintraege {
      guard let laenge = zahl(8), let name = lesen(Int(clamping: laenge)), let art = zahl(4) else { return nil }
      if String(decoding: name, as: UTF8.self) == schalter {
        guard art == 7 else { return nil }
        let hier = ort
        return lesen(1).map { (hier, $0[0]) }
      }
      guard wertUeberspringen(art) else { return nil }
    }
    return nil
  }
}
