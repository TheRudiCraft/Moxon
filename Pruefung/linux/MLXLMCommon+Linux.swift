// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

// Kommt in die Kopie von mlx-swift-lm: kleiner Ersatz für Dinge, die es nur bei Apple gibt.

import Dispatch
import Foundation

extension CMTime: @unchecked Sendable {}

final class DispatchSerialQueue: SerialExecutor {
  private let queue: DispatchQueue

  init(label: String) { queue = DispatchQueue(label: label) }

  func enqueue(_ job: consuming ExecutorJob) {
    let job = UnownedJob(job)
    queue.async { job.runSynchronously(on: self.asUnownedSerialExecutor()) }
  }

  func asUnownedSerialExecutor() -> UnownedSerialExecutor { UnownedSerialExecutor(ordinary: self) }
}

/// Hält die Schlüssel fest statt schwach, für die Prüfung egal.
final class NSMapTable<Key: AnyObject, Value: AnyObject> {
  private var inhalt: [ObjectIdentifier: (Key, Value)] = [:]

  static func weakToStrongObjects() -> NSMapTable { NSMapTable() }
  func object(forKey key: Key) -> Value? { inhalt[ObjectIdentifier(key)]?.1 }
  func setObject(_ value: Value?, forKey key: Key) {
    inhalt[ObjectIdentifier(key)] = value.map { (key, $0) }
  }
}

func CFBooleanGetTypeID() -> Int { 1 }
func CFGetTypeID(_ zahl: NSNumber) -> Int { String(cString: zahl.objCType) == "c" ? 1 : 0 }

extension URLResourceKey {
  static let volumeAvailableCapacityForImportantUsageKey = volumeAvailableCapacityKey
}

extension URLResourceValues {
  var volumeAvailableCapacityForImportantUsage: Int64? { nil }
}
