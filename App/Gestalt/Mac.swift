// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI
import UIKit

/// Was nur die Mac-App anders macht: Fenster, Menüleiste und Ruhezustand. Auf dem iPhone tut
/// alles hier nichts.
enum Mac {
  /// Unter diesem Namen merkt sich die App, ob die Seitenleiste zu sehen ist.
  static let leiste = "leisteSichtbar"

  @MainActor static func fensterEinrichten() {
    #if targetEnvironment(macCatalyst)
      for szene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
        szene.sizeRestrictions?.minimumSize = Gestalt.Mass.fensterMindestens
        szene.titlebar?.titleVisibility = .hidden
      }
    #endif
  }

  /// Ruft `tun` auf, kurz bevor der Mac schläft, etwa beim Zuklappen. Die Meldung gibt es nur bei
  /// AppKit, das eine Catalyst-App nicht direkt ansprechen darf, deshalb der Umweg über die Namen.
  @MainActor static func vorDemSchlafen(_ tun: @escaping @MainActor () -> Void) {
    #if targetEnvironment(macCatalyst)
      let arbeitsplatz = NSClassFromString("NSWorkspace").flatMap {
        ($0 as AnyObject).perform(NSSelectorFromString("sharedWorkspace"))?.takeUnretainedValue()
      }
      guard let meldungen = (arbeitsplatz as? NSObject)?.value(forKey: "notificationCenter") as? NotificationCenter
      else { return }
      meldungen.addObserver(
        forName: Notification.Name("NSWorkspaceWillSleepNotification"), object: nil, queue: .main
      ) { _ in
        MainActor.assumeIsolated { tun() }
      }
    #endif
  }
}

/// Die Einträge in der Menüleiste mit ihren Tastenkürzeln.
struct Befehle: Commands {
  let zentrale: Zentrale
  @AppStorage(Mac.leiste) private var leisteSichtbar = true

  var body: some Commands {
    #if targetEnvironment(macCatalyst)
      CommandGroup(replacing: .newItem) {
        Button("Neuer Chat") { zentrale.neuerChat() }.keyboardShortcut("n")
        Button("Privater Chat") { zentrale.neuerChat(privat: true) }.keyboardShortcut("n", modifiers: [.command, .shift])
      }
      CommandGroup(replacing: .appSettings) {
        Button("Einstellungen …") { zentrale.seite = .einstellungen }.keyboardShortcut(",")
      }
      CommandMenu("Chat") {
        Button("Antwort anhalten") { zentrale.gespraech.stoppen() }.keyboardShortcut(".")
        Button("Seitenleiste ein- oder ausblenden") { leisteSichtbar.toggle() }
          .keyboardShortcut("s", modifiers: [.command, .control])
        Divider()
        Button("Bibliothek") { zentrale.seite = .bibliothek }
        Button("Plugins") { zentrale.seite = .plugins }
      }
    #else
      EmptyCommands()
    #endif
  }
}

extension View {
  /// Am Mac bleiben die Zeilen auch in einem breiten Fenster gut lesbar.
  @ViewBuilder
  func lesebreite() -> some View {
    #if targetEnvironment(macCatalyst)
      frame(maxWidth: Gestalt.Mass.lesebreite).frame(maxWidth: .infinity)
    #else
      self
    #endif
  }
}
