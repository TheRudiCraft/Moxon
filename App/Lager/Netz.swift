// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import Network
import Observation

/// Weiß, ob das iPhone gerade Internet hat und worüber.
@MainActor
@Observable
final class Netz {
  enum Stand { case keins, wlan, mobil }

  static let gemeinsam = Netz()

  private(set) var stand = Stand.wlan
  @ObservationIgnored private let beobachter = NWPathMonitor()

  private init() {
    beobachter.pathUpdateHandler = { [weak self] pfad in
      let neu: Stand = pfad.status != .satisfied ? .keins : pfad.isExpensive ? .mobil : .wlan
      DispatchQueue.main.async { MainActor.assumeIsolated { self?.stand = neu } }
    }
    beobachter.start(queue: DispatchQueue(label: "Netz"))
  }
}
