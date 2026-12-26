// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import AVFoundation
import Observation
import Speech

/// Macht aus Gesprochenem Text. Läuft nur auf dem iPhone, nichts geht an einen Server.
@MainActor
@Observable
final class Diktat {
  enum Fehler: LocalizedError {
    case mikrofon, erkennung, nurOnline, kaputt

    var errorDescription: String? {
      switch self {
      case .mikrofon: "Erlaube das Mikrofon in den iOS-Einstellungen unter Apps, \(AppInfo.name)."
      case .erkennung: "Erlaube die Spracherkennung in den iOS-Einstellungen unter Apps, \(AppInfo.name)."
      case .nurOnline:
        "Dein iPhone kann Deutsch noch nicht ohne Internet verstehen. Schalte in den iOS-Einstellungen unter Allgemein, Tastatur die Diktierfunktion ein und warte kurz."
      case .kaputt: "Das Mikrofon lässt sich gerade nicht benutzen."
      }
    }
  }

  private(set) var hoertZu = false
  /// Zwischen 0 und 1, für die Anzeige.
  private(set) var pegel = 0.0

  @ObservationIgnored private let motor = AVAudioEngine()
  @ObservationIgnored private var anfrage: SFSpeechAudioBufferRecognitionRequest?
  @ObservationIgnored private var erkennung: SFSpeechRecognitionTask?
  /// Zählt die Aufnahmen. Meldungen einer alten dürfen die neue nicht beenden.
  @ObservationIgnored private var aufnahme = 0

  /// `text` bekommt laufend alles, was bisher verstanden wurde.
  func starten(text: @escaping @MainActor (String) -> Void) async throws {
    guard !hoertZu else { return }
    guard await AVAudioApplication.requestRecordPermission() else { throw Fehler.mikrofon }
    let erlaubt = await withCheckedContinuation { weiter in
      SFSpeechRecognizer.requestAuthorization { weiter.resume(returning: $0 == .authorized) }
    }
    guard erlaubt else { throw Fehler.erkennung }
    guard let erkenner = SFSpeechRecognizer(locale: Locale(identifier: "de-DE")), erkenner.supportsOnDeviceRecognition
    else { throw Fehler.nurOnline }

    do {
      let ton = AVAudioSession.sharedInstance()
      try ton.setCategory(.record, mode: .measurement, options: .duckOthers)
      try ton.setActive(true, options: .notifyOthersOnDeactivation)
      let anfrage = SFSpeechAudioBufferRecognitionRequest()
      anfrage.requiresOnDeviceRecognition = true
      anfrage.shouldReportPartialResults = true
      anfrage.addsPunctuation = true
      self.anfrage = anfrage
      let eingang = motor.inputNode
      let format = eingang.outputFormat(forBus: 0)
      guard format.sampleRate > 0 else { throw Fehler.kaputt }
      Self.abhoeren(eingang, format, anfrage) { [weak self] laut in Task { @MainActor in self?.pegel = laut } }
      motor.prepare()
      try motor.start()
      hoertZu = true
      var fertig = ""
      var zuletzt = ""
      aufnahme += 1
      let diese = aufnahme
      erkennung = erkenner.recognitionTask(with: anfrage) { [weak self] ergebnis, fehler in
        let (neu, ende) = (ergebnis?.bestTranscription.formattedString, ergebnis?.isFinal ?? false || fehler != nil)
        Task { @MainActor in
          guard diese == self?.aufnahme else { return }
          if let neu {
            // Nach einer Pause fängt iOS mit dem Text von vorn an. Das Alte soll stehen bleiben.
            if neu.count < zuletzt.count / 2, zuletzt.count > 10 { fertig += zuletzt + " " }
            zuletzt = neu
            if self?.hoertZu == true { text(fertig + neu) }
          }
          if ende { self?.stoppen() }
        }
      }
    } catch {
      stoppen()
      throw error is Fehler ? error : Fehler.kaputt
    }
  }

  func stoppen() {
    guard hoertZu || anfrage != nil else { return }
    motor.stop()
    motor.inputNode.removeTap(onBus: 0)
    anfrage?.endAudio()
    erkennung?.finish()
    anfrage = nil
    erkennung = nil
    hoertZu = false
    pegel = 0
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }

  /// Der Ton kommt auf einem eigenen Faden an, deshalb ausdrücklich nicht auf dem Hauptfaden.
  private nonisolated static func abhoeren(
    _ eingang: AVAudioInputNode, _ format: AVAudioFormat, _ anfrage: SFSpeechAudioBufferRecognitionRequest,
    lautstaerke: @escaping @Sendable (Double) -> Void
  ) {
    eingang.installTap(onBus: 0, bufferSize: 2048, format: format) { puffer, _ in
      anfrage.append(puffer)
      guard let werte = puffer.floatChannelData?[0], puffer.frameLength > 0 else { return }
      var summe: Float = 0
      for stelle in 0..<Int(puffer.frameLength) { summe += werte[stelle] * werte[stelle] }
      let db = 10 * log10(summe / Float(puffer.frameLength) + 1e-9)
      lautstaerke(Double(min(1, max(0, (db + 50) / 40))))
    }
  }
}
