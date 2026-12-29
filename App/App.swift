// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import SwiftUI
import UIKit

@main
struct ChatApp: App {
  @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegat
  @Environment(\.scenePhase) private var phase

  var body: some Scene {
    WindowGroup {
      let einstellungen = delegat.zentrale.einstellungen
      Hauptansicht()
        .environment(delegat.zentrale)
        .environment(\.akzent, einstellungen.akzent)
        .tint(einstellungen.akzent.text)
        .preferredColorScheme(einstellungen.aussehen.schema)
        .environment(\.locale, Locale(identifier: "de_DE"))
        .onChange(of: phase, initial: true) { _, neu in delegat.zentrale.szene(neu) }
        .onChange(of: delegat.zentrale.gespraech.lager?.stand) { _, neu in
          // Ist die KI fertig geladen, wacht sie gleich auf.
          if neu == .bereit { delegat.zentrale.betrieb.vorladen() }
        }
    }
    .commands { Befehle(zentrale: delegat.zentrale) }
  }
}

@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate {
  /// Entsteht schon hier, weil iOS die App nach einem Download auch ohne Oberfläche startet.
  let zentrale: Zentrale

  override init() {
    #if targetEnvironment(simulator)
      Selbsttest.vorbereiten()
    #endif
    zentrale = Zentrale()
    super.init()
  }

  #if targetEnvironment(simulator)
    func application(
      _ application: UIApplication,
      didFinishLaunchingWithOptions optionen: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
      Selbsttest.startenFallsGewuenscht(zentrale)
      return true
    }
  #endif

  func application(
    _ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
    completionHandler: @escaping () -> Void
  ) {
    let lager = zentrale.betrieb.alleLager.first { Modelllager.sitzungsname($0.modell) == identifier }
    if let lager { lager.hintergrundEreignisse(fertig: completionHandler) } else { completionHandler() }
  }
}
