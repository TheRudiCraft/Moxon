// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import JavaScriptCore
import SwiftUI

/// Code mit Farben, Sprache und Kopierknopf.
struct Codeansicht: View {
  let sprache: String
  let text: String
  @State private var bunt: AttributedString?

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack {
        Text(Codefarben.name(sprache)).font(Gestalt.Schrift.winzig).foregroundStyle(Gestalt.Farbe.nebentext)
        Spacer()
        Kopierknopf(name: "Code kopieren") { text }
      }
      .padding(.leading, 14)
      Seitlich {
        Text(bunt.map { String($0.characters) == text ? $0 : AttributedString(text) } ?? AttributedString(text))
          .font(Gestalt.Schrift.code)
          .lineSpacing(3)
          .fixedSize()
          .padding(.horizontal, 14)
          .padding(.bottom, 14)
      }
    }
    .flaeche()
    .task(id: text) {
      // Während die KI schreibt, ändert sich der Text dauernd. Erst einfärben, wenn kurz Ruhe ist.
      if bunt == nil { try? await Task.sleep(for: .milliseconds(120)) }
      guard !Task.isCancelled else { return }
      let neu = await Codefarben.gemeinsam.faerben(text, sprache)
      if !Task.isCancelled { bunt = neu }
    }
  }
}

/// Färbt Code mit highlight.js, das iOS in seiner eingebauten Javascript-Maschine ausführt.
actor Codefarben {
  static let gemeinsam = Codefarben()

  private lazy var maschine: JSContext? = {
    guard let datei = Bundle.main.url(forResource: "highlight.min", withExtension: "js"),
      let skript = try? String(contentsOf: datei, encoding: .utf8), let maschine = JSContext()
    else { return nil }
    maschine.evaluateScript(skript)
    maschine.evaluateScript(
      """
      function faerben(text, sprache) {
        if (sprache && hljs.getLanguage(sprache))
          return hljs.highlight(text, { language: sprache, ignoreIllegals: true }).value;
        return sprache ? null : hljs.highlightAuto(text).value;
      }
      """)
    return maschine
  }()

  func faerben(_ text: String, _ sprache: String) -> AttributedString? {
    guard text.utf8.count < 60_000,
      let html = maschine?.objectForKeyedSubscript("faerben")?.call(withArguments: [text, sprache.lowercased()]),
      html.isString, let html = html.toString()
    else { return nil }
    return Codemarken.lesen(html).reduce(into: AttributedString()) { ganz, stueck in
      var teil = AttributedString(stueck.text)
      if let farbe = Self.farbe(stueck.art) { teil.foregroundColor = farbe }
      ganz.append(teil)
    }
  }

  private static func farbe(_ art: String?) -> Color? {
    guard let art else { return nil }
    switch art.split(separator: " ").first.map(String.init) ?? art {
    case "keyword", "selector-tag", "meta", "doctag", "tag", "operator": return Gestalt.Codefarbe.schluessel
    case "string", "regexp", "char", "link", "addition", "template-tag": return Gestalt.Codefarbe.zeichenkette
    case "number", "literal", "symbol", "bullet": return Gestalt.Codefarbe.zahl
    case "title", "name", "section", "type", "built_in", "class", "attr", "attribute", "property", "selector-class",
      "selector-id":
      return Gestalt.Codefarbe.name
    case "comment", "quote", "deletion": return Gestalt.Codefarbe.kommentar
    default: return nil
    }
  }

  /// So heißt die Sprache über dem Code.
  static func name(_ sprache: String) -> String {
    let bekannt = [
      "js": "JavaScript", "javascript": "JavaScript", "ts": "TypeScript", "typescript": "TypeScript", "py": "Python",
      "sh": "Shell", "bash": "Shell", "zsh": "Shell", "shell": "Shell", "console": "Shell", "html": "HTML",
      "css": "CSS", "json": "JSON", "xml": "XML", "yaml": "YAML", "yml": "YAML", "sql": "SQL", "cpp": "C++",
      "c++": "C++", "csharp": "C#", "cs": "C#", "c#": "C#", "php": "PHP", "md": "Markdown", "tex": "LaTeX",
      "latex": "LaTeX", "text": "Text", "txt": "Text", "plaintext": "Text", "kt": "Kotlin", "rb": "Ruby", "rs": "Rust",
      "objc": "Objective-C", "": "Code",
    ]
    return bekannt[sprache.lowercased()] ?? sprache.prefix(1).uppercased() + sprache.dropFirst()
  }
}
