// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import ImageIO
import PDFKit
import UIKit
import UniformTypeIdentifiers
import Vision

/// Macht aus Fotos und Dateien Anhänge für den Chat. Läuft abseits der Oberfläche.
enum Dateileser {
  enum Fehler: LocalizedError {
    case unbekannt, leer, zuGross, bild

    var errorDescription: String? {
      switch self {
      case .unbekannt: "Diese Art von Datei kann ich nicht lesen. PDF, Text, Tabellen als CSV und Bilder gehen."
      case .leer: "In der Datei steht kein Text."
      case .zuGross: "Die Datei ist zu groß."
      case .bild: "Das Bild ließ sich nicht öffnen."
      }
    }
  }

  /// Welche Dateien man auswählen kann.
  static let arten: [UTType] = [.pdf, .image, .plainText, .text, .sourceCode, .json, .xml, .commaSeparatedText, .rtf, .html]

  /// Längste Seite eines Bildes. Die KI sieht es noch kleiner, mehr braucht nur Platz.
  private static let bildkante = 1600

  static func anhang(aus datei: URL, archiv: Archiv) async throws -> Anhang {
    let zugriff = datei.startAccessingSecurityScopedResource()
    defer { if zugriff { datei.stopAccessingSecurityScopedResource() } }
    let art = (try? datei.resourceValues(forKeys: [.contentTypeKey]))?.contentType ?? UTType(filenameExtension: datei.pathExtension)
    guard (Teilordner.groesse(datei) ?? 0) < 200_000_000 else { throw Fehler.zuGross }
    if art?.conforms(to: .image) == true {
      return try bild(datei, name: datei.lastPathComponent, archiv: archiv)
    }

    let text = try await lesen(datei, art: art).trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { throw Fehler.leer }
    var anhang = try archiv.ablegen(
      Data(contentsOf: datei), art: .datei, name: datei.lastPathComponent, endung: datei.pathExtension)
    anhang.zeichen = text.count
    anhang.auszug = String(Webtext.entschaerft(text).prefix(Gedaechtnis.dateiauszug))
    try Data(text.utf8).write(to: archiv.volltext(anhang), options: .atomic)
    return anhang
  }

  static func bild(_ daten: Data, name: String = "Foto", archiv: Archiv) throws -> Anhang {
    try verkleinern(CGImageSourceCreateWithData(daten as CFData, nil), name: name, archiv: archiv)
  }

  /// Liest das Bild gleich aus der Datei, das Original muss dafür nicht in den RAM.
  static func bild(_ datei: URL, name: String = "Foto", archiv: Archiv) throws -> Anhang {
    try verkleinern(CGImageSourceCreateWithURL(datei as CFURL, nil), name: name, archiv: archiv)
  }

  /// Dreht das Bild richtig herum und verkleinert es, ohne es ganz in den RAM zu laden.
  private static func verkleinern(_ quelle: CGImageSource?, name: String, archiv: Archiv) throws -> Anhang {
    let wahl: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceThumbnailMaxPixelSize: bildkante,
    ]
    // Was beim Lesen nebenbei entsteht, gleich wieder freigeben, nicht erst nach dem letzten Bild.
    let jpeg: Data? = autoreleasepool {
      quelle.flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, wahl as CFDictionary) }
        .flatMap { UIImage(cgImage: $0).jpegData(compressionQuality: 0.85) }
    }
    guard let jpeg else { throw Fehler.bild }
    return try archiv.ablegen(jpeg, art: .bild, name: name, endung: "jpg")
  }

  private static func lesen(_ datei: URL, art: UTType?) async throws -> String {
    if art?.conforms(to: .pdf) == true { return try await pdf(datei) }
    let daten = try Data(contentsOf: datei)
    if art?.conforms(to: .rtf) == true {
      return try NSAttributedString(
        data: daten, options: [.documentType: NSAttributedString.DocumentType.rtf], documentAttributes: nil
      ).string
    }
    // Alles, was sich als Text lesen lässt, auch wenn iOS die Endung nicht kennt.
    guard let text = String(data: daten, encoding: .utf8) ?? String(data: daten, encoding: .utf16)
      ?? (art?.conforms(to: .text) == true ? String(data: daten, encoding: .isoLatin1) : nil),
      !text.unicodeScalars.prefix(2000).contains(where: { $0.value == 0 })
    else { throw Fehler.unbekannt }
    guard art?.conforms(to: .html) == true else { return text }
    return text.replacingOccurrences(of: "(?is)<(script|style)[^>]*>.*?</\\1>", with: "", options: .regularExpression)
      .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
  }

  private static func pdf(_ datei: URL) async throws -> String {
    guard let dokument = PDFDocument(url: datei) else { throw Fehler.unbekannt }
    var seiten: [String] = []
    var erkannt = 0
    for nummer in 0..<dokument.pageCount {
      guard let seite = dokument.page(at: nummer) else { continue }
      var text = seite.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      // Eingescannte Seiten haben keinen Text, den liest iOS dann vom Bild ab.
      if text.count < 20, erkannt < 15 {
        erkannt += 1
        let bild = autoreleasepool {
          seite.thumbnail(of: CGSize(width: 1600, height: 2200), for: .mediaBox).cgImage
        }
        if let bild { text = ablesen(bild) }
      }
      if !text.isEmpty { seiten.append("Seite \(nummer + 1)\n\(text)") }
    }
    return seiten.joined(separator: "\n\n")
  }

  private static func ablesen(_ bild: CGImage) -> String {
    let anfrage = VNRecognizeTextRequest()
    anfrage.recognitionLevel = .accurate
    anfrage.recognitionLanguages = ["de-DE", "en-US"]
    try? VNImageRequestHandler(cgImage: bild).perform([anfrage])
    return (anfrage.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
  }
}
