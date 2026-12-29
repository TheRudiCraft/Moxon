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
  /// Ob die KI wartet, solange das Fenster klein gemacht oder geschlossen ist.
  static let pausieren = "pausiertImHintergrund"
  static let pausierenHinten = "pausiertOhneFokus"
  static let sparsam = "ramNachAntwortFreigeben"

  @MainActor static func fensterEinrichten() {
    #if targetEnvironment(macCatalyst)
      for szene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
        szene.sizeRestrictions?.minimumSize = Gestalt.Mass.fensterMindestens
        szene.titlebar?.titleVisibility = .hidden
      }
    #endif
  }

  #if targetEnvironment(macCatalyst)
    @MainActor private static var beiEnter: (() -> Void)?
    @MainActor private static let enter: UIKeyCommand = {
      let taste = UIKeyCommand(input: "\r", modifierFlags: [], action: #selector(UIViewController.enterGedrueckt))
      // Sonst nimmt sich das Textfeld die Taste und macht eine neue Zeile.
      taste.wantsPriorityOverSystemBehavior = true
      return taste
    }()

    /// Solange das Eingabefeld den Cursor hat, ruft Enter `tun` auf, mit `nil` gehört die Taste wieder
    /// dem Textfeld. Umschalt und Wahltaste mit Enter bleiben immer beim Textfeld.
    @MainActor static func enterSendet(_ tun: (() -> Void)?) {
      beiEnter = tun
      for szene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
        for fenster in szene.windows {
          // Auch alles, was darüber liegt: Beim Testchat kommt die Taste am untersten nicht an.
          var ansicht = fenster.rootViewController
          while let oben = ansicht {
            oben.removeKeyCommand(enter)
            if tun != nil { oben.addKeyCommand(enter) }
            ansicht = oben.presentedViewController
          }
        }
      }
    }

    @MainActor fileprivate static func enterGedrueckt() { beiEnter?() }
  #endif

  /// Ruft `tun` auf, kurz bevor der Mac schläft, etwa beim Zuklappen. Die Meldung gibt es nur bei
  /// AppKit, das eine Catalyst-App nicht direkt ansprechen darf, deshalb der Umweg über die Namen.
  /// Ruft `tun(true)`, wenn eine andere App nach vorne kommt, und `tun(false)`, wenn diese wieder vorne ist.
  @MainActor static func beimWechseln(_ tun: @escaping @MainActor (Bool) -> Void) {
    #if targetEnvironment(macCatalyst)
      // Das Fenster bleibt dabei sichtbar, davon erfährt UIKit nichts, nur AppKit.
      for (name, hinten) in [("NSApplicationDidResignActiveNotification", true), ("NSApplicationDidBecomeActiveNotification", false)] {
        NotificationCenter.default.addObserver(forName: Notification.Name(name), object: nil, queue: .main) { _ in
          MainActor.assumeIsolated { tun(hinten) }
        }
      }
    #endif
  }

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

#if targetEnvironment(macCatalyst)
  extension UIViewController {
    @objc fileprivate func enterGedrueckt() { Mac.enterGedrueckt() }
  }
#endif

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
