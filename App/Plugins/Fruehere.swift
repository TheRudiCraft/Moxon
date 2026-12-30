// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Die KI kann in früheren Chats nachsehen. Die Suche selbst steht in App/Kern/Rueckblick.swift.
@MainActor
final class Fruehere: Plugin {
  static let kennung: String = "fruehere"
  let kennung: String = "fruehere"
  let name = "Frühere Chats"
  let symbol = "clock.arrow.circlepath"
  let zweck = "Sieht in früheren Chats nach, wenn du dich auf etwas davon beziehst. Private Chats sind nie dabei."
  let daten = "Alles bleibt auf dem \(Geraetename.name)."
  let vonAnfangAn = true
  let werkzeuge = [Werkzeugliste.chatsSuchen]

  func ausfuehren(_ aufruf: Werkzeugaufruf, _ lage: Pluginlage) async -> Werkzeugergebnis {
    lage.melden("In früheren Chats nachgesehen")
    return Werkzeugergebnis(
      text: Rueckblick.antwort(aufruf.text("begriff") ?? lage.frage, in: lage.fruehere, zeichen: lage.zeichen))
  }
}
