// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import UIKit
import os

/// Messwerte vom iPhone selbst.
enum Geraet {
  /// RAM, den iOS der App anrechnet, jetzt und als Höchstwert seit dem Start.
  static func ram() -> (jetzt: Int64, spitze: Int64) {
    var info = task_vm_info_data_t()
    var anzahl = mach_msg_type_number_t(
      MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
    let status = withUnsafeMutablePointer(to: &info) { zeiger in
      zeiger.withMemoryRebound(to: integer_t.self, capacity: Int(anzahl)) {
        task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &anzahl)
      }
    }
    guard status == KERN_SUCCESS else { return (0, 0) }
    return (Int64(info.phys_footprint), info.ledger_phys_footprint_peak)
  }

  /// So viele Bytes hat die App seit dem Start aus Dateien nachladen müssen. Bei MoE-Modellen sind
  /// das die Experten, die gerade nicht im RAM lagen.
  static var nachgeladen: Int64 {
    var info = task_events_info_data_t()
    var anzahl = mach_msg_type_number_t(
      MemoryLayout<task_events_info_data_t>.size / MemoryLayout<integer_t>.size)
    let status = withUnsafeMutablePointer(to: &info) { zeiger in
      zeiger.withMemoryRebound(to: integer_t.self, capacity: Int(anzahl)) {
        task_info(mach_task_self_, task_flavor_t(TASK_EVENTS_INFO), $0, &anzahl)
      }
    }
    guard status == KERN_SUCCESS else { return 0 }
    return Int64(info.pageins) * Int64(getpagesize())
  }

  /// So viel RAM darf die App noch belegen, bevor iOS sie beendet.
  static var ramFrei: Int64 { Int64(os_proc_available_memory()) }
  /// So viel RAM gibt iOS der App insgesamt.
  static var ramGrenze: Int64 { ram().jetzt + ramFrei }

  /// Steht die Freigabe für mehr RAM im Profil, mit dem die App installiert wurde?
  static let mehrRamImProfil: Bool = {
    guard let datei = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
      let inhalt = try? Data(contentsOf: datei)
    else { return false }
    return inhalt.range(of: Data("com.apple.developer.kernel.increased-memory-limit".utf8)) != nil
  }()

  static var ramGesamt: Int64 { Int64(ProcessInfo.processInfo.physicalMemory) }

  static var typ: String {
    #if targetEnvironment(macCatalyst)
      // `uname` sagt am Mac nur „arm64“.
      var laenge = 0
      sysctlbyname("hw.model", nil, &laenge, nil, 0)
      var modell = [UInt8](repeating: 0, count: max(laenge, 1))
      sysctlbyname("hw.model", &modell, &laenge, nil, 0)
      return String(decoding: modell.prefix { $0 != 0 }, as: UTF8.self)
    #else
    var info = utsname()
    uname(&info)
    return withUnsafeBytes(of: &info.machine) { puffer in
      String(decoding: puffer.prefix { $0 != 0 }, as: UTF8.self)
    }
    #endif
  }

  static var waerme: String {
    switch ProcessInfo.processInfo.thermalState {
    case .nominal: "normal"
    case .fair: "leicht warm"
    case .serious: "heiß, iOS bremst"
    case .critical: "zu heiß"
    @unknown default: "unbekannt"
    }
  }

  /// Ladestand in Prozent, im Simulator unbekannt. Seit iOS 17 kommt er nur grob, meist in
  /// 5er-Schritten, für eine einzelne Antwort ist das zu ungenau.
  @MainActor static var akku: Int? {
    UIDevice.current.isBatteryMonitoringEnabled = true
    let stand = UIDevice.current.batteryLevel
    return stand < 0 ? nil : Int((stand * 100).rounded())
  }

  /// Hängt am Ladegerät. Dann sagt der Ladestand nichts über den Verbrauch.
  @MainActor static var laedt: Bool {
    UIDevice.current.isBatteryMonitoringEnabled = true
    return [.charging, .full].contains(UIDevice.current.batteryState)
  }

  static var speicherFrei: Int64 {
    let werte = try? URL.documentsDirectory.resourceValues(
      forKeys: [.volumeAvailableCapacityForImportantUsageKey])
    if let frei = werte?.volumeAvailableCapacityForImportantUsage, frei > 0 { return frei }
    // Der Simulator kennt den Wert oben nicht.
    let system = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory())
    return (system?[.systemFreeSize] as? NSNumber)?.int64Value ?? 0
  }
}

enum AppInfo {
  static let name = eintrag("CFBundleDisplayName")
  static let version = eintrag("CFBundleShortVersionString")
  static let fassung = "\(version) (\(eintrag("CFBundleVersion")))"

  private static func eintrag(_ name: String) -> String {
    Bundle.main.object(forInfoDictionaryKey: name) as? String ?? ""
  }
}

extension Int64 {
  /// Zum Beispiel "2,48 GB".
  var alsGroesse: String { formatted(.byteCount(style: .file)) }
}
