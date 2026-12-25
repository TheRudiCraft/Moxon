import SwiftUI
import UIKit

@main
struct ChatApp: App {
  @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegat
  @Environment(\.scenePhase) private var phase

  var body: some Scene {
    WindowGroup {
      Hauptansicht()
        .environment(delegat.chat)
        .onChange(of: phase, initial: true) { _, neu in delegat.chat.szene(neu) }
        .onChange(of: delegat.chat.lager.stand) { delegat.chat.ladenFallsNoetig() }
    }
  }
}

@MainActor
final class AppDelegate: NSObject, UIApplicationDelegate {
  /// Entsteht schon hier, weil iOS die App nach einem Download auch ohne Oberfläche startet.
  let chat = Chat()

  #if targetEnvironment(simulator)
    func application(
      _ application: UIApplication,
      didFinishLaunchingWithOptions optionen: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
      Selbsttest.startenFallsGewuenscht(chat)
      return true
    }
  #endif

  func application(
    _ application: UIApplication, handleEventsForBackgroundURLSession identifier: String,
    completionHandler: @escaping () -> Void
  ) {
    chat.lager.hintergrundEreignisse(fertig: completionHandler)
  }
}

struct Hauptansicht: View {
  @Environment(Chat.self) private var chat

  var body: some View {
    if chat.lager.stand == .bereit {
      ChatAnsicht()
    } else {
      Einrichtung()
    }
  }
}
