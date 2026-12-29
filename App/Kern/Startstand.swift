// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Der berechnete Start eines Gesprächs (Anweisung und Werkzeuge) als Datei, damit er nach dem
/// Öffnen geladen statt neu gerechnet wird. Chats stehen nie darin.
struct Startstand: Equatable, Sendable {
  /// Die Token, zu denen `daten` gehört. Nur wenn die Eingabe genau so beginnt, passt er.
  let ids: [Int32]
  let daten: [UInt8]

  /// So viele bleiben höchstens liegen: je Modell mit und ohne Denken, etwas Luft dazu.
  static let hoechstens = 6

  private struct Inhalt: Codable {
    let kennung: String
    let ids: [Int32]
    let daten: Data
  }

  /// Dateiname für diese Token. Anweisung mit Datum, Werkzeuge und Denken stecken in den Token,
  /// jede Abweichung gibt also eine andere Datei.
  static func name(kennung: String, ids: [Int32]) -> String {
    var pruefzahl: UInt64 = 0xcbf2_9ce4_8422_2325
    for byte in kennung.utf8 { pruefzahl = (pruefzahl ^ UInt64(byte)) &* 0x100_0000_01b3 }
    for id in ids { pruefzahl = (pruefzahl ^ UInt64(UInt32(bitPattern: id))) &* 0x100_0000_01b3 }
    return "start-\(String(pruefzahl, radix: 16)).bin"
  }

  /// `nil`, wenn es die Datei nicht gibt, sie kaputt ist oder zu etwas anderem gehört.
  static func lesen(_ datei: URL, kennung: String, ids: [Int32]) -> Startstand? {
    guard let roh = try? Data(contentsOf: datei),
      let inhalt = try? PropertyListDecoder().decode(Inhalt.self, from: roh),
      inhalt.kennung == kennung, inhalt.ids == ids, !inhalt.daten.isEmpty
    else { return nil }
    return Startstand(ids: inhalt.ids, daten: [UInt8](inhalt.daten))
  }

  /// Schreibt die Datei und räumt die ältesten weg. Geht das nicht, wird eben neu gerechnet.
  func schreiben(_ datei: URL, kennung: String) {
    let ordner = datei.deletingLastPathComponent()
    try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
    let packer = PropertyListEncoder()
    packer.outputFormat = .binary
    guard let roh = try? packer.encode(Inhalt(kennung: kennung, ids: ids, daten: Data(daten))),
      (try? roh.write(to: datei, options: .atomic)) != nil
    else { return }
    Self.aufraeumen(ordner)
  }

  static func aufraeumen(_ ordner: URL) {
    let alle = (try? FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil)) ?? []
    let mitZeit = alle.filter { $0.lastPathComponent.hasPrefix("start-") }.map { datei in
      let zeit = (try? FileManager.default.attributesOfItem(atPath: datei.path))?[.modificationDate] as? Date
      return (datei: datei, zeit: zeit ?? .distantPast)
    }
    for alt in mitZeit.sorted(by: { $0.zeit > $1.zeit }).dropFirst(hoechstens) {
      try? FileManager.default.removeItem(at: alt.datei)
    }
  }
}

/// Der berechnete Stand eines ganzen Chats als Datei auf dem Gerät, nicht im RAM, damit ein älterer
/// Chat gleich bereit ist. Er wird nach jeder Antwort neu geschrieben und mit dem Chat gelöscht.
/// Im RAM liegt immer nur der offene Chat.
struct Chatstand {
  /// Die Token, zu denen `daten` gehört.
  let ids: [Int32]
  let daten: Data
  /// Der Ring an der Stelle, bis zu der bei der nächsten Frage alles gleich bleibt.
  let ringStelle: Int?
  let ring: Data

  static var ablage: URL {
    FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appending(path: "Chatstaende")
  }
  /// So viel Platz nehmen alle zusammen höchstens, die am längsten nicht benutzten gehen zuerst.
  static let hoechstensBytes = 1_000_000_000
  /// Schreiben und Löschen nacheinander, sonst käme ein gelöschter Chat wieder.
  private static let schlange = DispatchQueue(label: "chatstand", qos: .utility)
  /// Gelöschte Chats seit dem Start, nur in der Schlange benutzt. Eine Antwort, die im selben
  /// Augenblick fertig wird, schreibt sie so nicht wieder.
  nonisolated(unsafe) private static var geloescht: Set<String> = []

  private static let zeichen = Data("MXC1".utf8)

  static func datei(chat: UUID, modell: String, in ordner: URL) -> URL {
    var pruefzahl: UInt64 = 0xcbf2_9ce4_8422_2325
    for byte in modell.utf8 { pruefzahl = (pruefzahl ^ UInt64(byte)) &* 0x100_0000_01b3 }
    return ordner.appending(path: "\(chat.uuidString)-\(String(pruefzahl, radix: 16)).bin")
  }

  /// Schreibt im Hintergrund. Geht das nicht, wird der Chat beim nächsten Mal eben neu gelesen.
  static func schreiben(
    _ datei: URL, kennung: String, ids: [Int32], daten: [UInt8], ringStelle: Int?, ring: [UInt8],
    hoechstens: Int = hoechstensBytes
  ) {
    schlange.async {
      guard !geloescht.contains(where: { datei.lastPathComponent.hasPrefix($0) }) else { return }
      let ordner = datei.deletingLastPathComponent()
      let neu = datei.appendingPathExtension("neu")
      try? FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
      guard FileManager.default.createFile(atPath: neu.path, contents: nil),
        let ziel = try? FileHandle(forWritingTo: neu)
      else { return }
      do {
        var kopf = zeichen
        zahl(kennung.utf8.count, &kopf)
        kopf.append(contentsOf: kennung.utf8)
        zahl(ids.count, &kopf)
        ids.withUnsafeBytes { kopf.append(contentsOf: $0) }
        zahl(ringStelle ?? -1, &kopf)
        zahl(daten.count, &kopf)
        zahl(ring.count, &kopf)
        try ziel.write(contentsOf: kopf)
        // Die großen Stücke direkt, ohne sie noch einmal zu kopieren.
        for stueck in [daten, ring] {
          try stueck.withUnsafeBytes { puffer in
            guard let anfang = puffer.baseAddress, !puffer.isEmpty else { return }
            let ohneKopie = Data(
              bytesNoCopy: UnsafeMutableRawPointer(mutating: anfang), count: puffer.count, deallocator: .none)
            try ziel.write(contentsOf: ohneKopie)
          }
        }
        try ziel.close()
        try? FileManager.default.removeItem(at: datei)
        try FileManager.default.moveItem(at: neu, to: datei)
      } catch {
        try? ziel.close()
        try? FileManager.default.removeItem(at: neu)
        return
      }
      aufraeumen(ordner, hoechstens: hoechstens, behalten: datei)
    }
  }

  /// `nil`, wenn es die Datei nicht gibt, sie kaputt ist oder zu etwas anderem gehört.
  static func lesen(_ datei: URL, kennung: String) -> Chatstand? {
    // Erst nach allem, was noch geschrieben wird.
    schlange.sync {}
    guard let roh = try? Data(contentsOf: datei, options: .mappedIfSafe), roh.starts(with: zeichen) else {
      return nil
    }
    var stelle = roh.startIndex + zeichen.count
    func stueck(_ laenge: Int) -> Data? {
      guard laenge >= 0, laenge <= roh.endIndex - stelle else { return nil }
      defer { stelle += laenge }
      return roh[stelle..<(stelle + laenge)]
    }
    func zahl() -> Int? {
      stueck(8).map { $0.reversed().reduce(0) { $0 << 8 | Int($1) } }
    }
    guard let namenlaenge = zahl(), let name = stueck(namenlaenge), name.elementsEqual(kennung.utf8),
      let anzahl = zahl(), anzahl > 0, anzahl < 10_000_000, let roheIds = stueck(anzahl * 4),
      let ringStelle = zahl(), let datenlaenge = zahl(), datenlaenge > 0, let ringlaenge = zahl(),
      let daten = stueck(datenlaenge), let ring = stueck(ringlaenge), stelle == roh.endIndex
    else { return nil }
    var ids = [Int32](repeating: 0, count: anzahl)
    _ = ids.withUnsafeMutableBytes { roheIds.copyBytes(to: $0) }
    // Benutzt heißt: Er bleibt beim Aufräumen länger.
    try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: datei.path)
    return Chatstand(
      ids: ids, daten: daten, ringStelle: ringStelle >= 0 && ringStelle <= anzahl ? ringStelle : nil, ring: ring)
  }

  /// Alles zu diesem Chat weg, mit ihm gelöscht.
  static func loeschen(chat: UUID, in ordner: URL = ablage) {
    schlange.async {
      geloescht.insert(chat.uuidString)
      let alle = (try? FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil)) ?? []
      for datei in alle where datei.lastPathComponent.hasPrefix(chat.uuidString) {
        try? FileManager.default.removeItem(at: datei)
      }
    }
  }

  static func alleLoeschen(in ordner: URL = ablage) {
    schlange.async { try? FileManager.default.removeItem(at: ordner) }
  }

  /// Nur zum Prüfen: bis alles geschrieben und gelöscht ist.
  static func warten() { schlange.sync {} }

  private static func zahl(_ wert: Int, _ an: inout Data) {
    withUnsafeBytes(of: Int64(wert).littleEndian) { an.append(contentsOf: $0) }
  }

  private static func aufraeumen(_ ordner: URL, hoechstens: Int, behalten: URL) {
    let alle = (try? FileManager.default.contentsOfDirectory(at: ordner, includingPropertiesForKeys: nil)) ?? []
    let mitAngaben = alle.map { datei in
      let angaben = try? FileManager.default.attributesOfItem(atPath: datei.path)
      return (
        datei: datei, zeit: angaben?[.modificationDate] as? Date ?? .distantPast,
        bytes: (angaben?[.size] as? NSNumber)?.intValue ?? 0)
    }
    var summe = 0
    for eintrag in mitAngaben.sorted(by: { $0.zeit > $1.zeit }) {
      summe += eintrag.bytes
      // Der gerade geschriebene bleibt immer.
      if summe > hoechstens, eintrag.datei.lastPathComponent != behalten.lastPathComponent {
        try? FileManager.default.removeItem(at: eintrag.datei)
      }
    }
  }
}

/// Die Anweisung behält das Datum, an dem der Chat begann, sonst passte der gespeicherte Stand am
/// nächsten Tag nicht mehr. Wird später weitergeschrieben, steht der Tag bei der Nachricht.
enum Tageswechsel {
  static func vermerken(
    _ verlauf: [Nachricht], frage: Nachricht, zeitzone: TimeZone = .current
  ) -> (verlauf: [Nachricht], frage: Nachricht, beginn: Date) {
    let beginn = verlauf.first?.zeit ?? frage.zeit
    var kalender = Calendar(identifier: .gregorian)
    kalender.timeZone = zeitzone
    let datum = Anweisung.datumsform(zeitzone)
    func vermerkt(_ nachricht: Nachricht) -> Nachricht {
      guard nachricht.rolle == .ich, !kalender.isDate(nachricht.zeit, inSameDayAs: beginn) else { return nachricht }
      var nachricht = nachricht
      nachricht.tagesvermerk = "(Heute ist \(datum.string(from: nachricht.zeit)).)"
      return nachricht
    }
    return (verlauf.map(vermerkt), vermerkt(frage), beginn)
  }
}
