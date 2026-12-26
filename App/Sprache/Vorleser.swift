// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import AVFoundation
import NaturalLanguage
import Observation

/// Liest Antworten mit den Stimmen von iOS vor. Läuft ohne Internet.
@MainActor
@Observable
final class Vorleser: NSObject, AVSpeechSynthesizerDelegate {
  /// Welche Nachricht gerade vorgelesen wird.
  private(set) var liest: UUID?
  @ObservationIgnored private let sprecher = AVSpeechSynthesizer()
  @ObservationIgnored private var offen = 0

  override init() {
    super.init()
    sprecher.delegate = self
  }

  func umschalten(_ nachricht: Nachricht) {
    if liest == nachricht.id {
      stoppen()
    } else {
      stoppen()
      vorlesen(nachricht)
    }
  }

  func stoppen() {
    guard liest != nil else { return }
    liest = nil
    offen = 0
    if sprecher.isSpeaking { sprecher.stopSpeaking(at: .immediate) }
    freigeben()
  }

  /// Sonst bliebe die Musik anderer Apps leise.
  private func freigeben() {
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
  }

  private func vorlesen(_ nachricht: Nachricht) {
    let absaetze = Reintext.vorlesen(nachricht.text)
    guard !absaetze.isEmpty else { return }
    try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: .duckOthers)
    try? AVAudioSession.sharedInstance().setActive(true)
    liest = nachricht.id
    offen = absaetze.count
    let ganzes = Self.sprache(nachricht.text) ?? "de"
    for absatz in absaetze {
      let satz = AVSpeechUtterance(string: absatz)
      // Kurze Absätze erkennt iOS schlecht, die bekommen die Sprache der ganzen Antwort.
      satz.voice = Self.stimme(absatz.count > 60 ? Self.sprache(absatz) ?? ganzes : ganzes)
      satz.postUtteranceDelay = 0.15
      sprecher.speak(satz)
    }
  }

  private static func sprache(_ text: String) -> String? {
    NLLanguageRecognizer.dominantLanguage(for: text)?.rawValue
  }

  /// Die beste Stimme, die auf dem iPhone geladen ist.
  private static func stimme(_ sprache: String) -> AVSpeechSynthesisVoice? {
    AVSpeechSynthesisVoice.speechVoices()
      .filter { $0.language.hasPrefix(sprache) && !$0.voiceTraits.contains(.isNoveltyVoice) }
      .max { ($0.quality.rawValue, $0.language == "de-DE" ? 1 : 0) < ($1.quality.rawValue, $1.language == "de-DE" ? 1 : 0) }
      ?? AVSpeechSynthesisVoice(language: "de-DE")
  }

  nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
    Task { @MainActor in
      guard offen > 0 else { return }
      offen -= 1
      if offen == 0 {
        liest = nil
        freigeben()
      }
    }
  }
}
