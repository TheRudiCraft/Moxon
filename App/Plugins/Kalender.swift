// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import EventKit
import Foundation

/// Liest Termine und legt neue an, aber nur nach einem Ja.
@MainActor
final class Kalender: Plugin {
  let kennung = "kalender"
  let name = "Kalender"
  let symbol = "calendar"
  let zweck = "Liest deine Termine und trägt neue ein, wenn du sie bestätigst."
  let daten = "Alles bleibt auf dem \(Geraetename.name)."
  let vonAnfangAn = false
  let werkzeuge = [Werkzeugliste.termine, Werkzeugliste.terminAnlegen]

  private let ablage = EKEventStore()

  func einschalten() async -> String? {
    let erlaubt = (try? await ablage.requestFullAccessToEvents()) ?? false
    return erlaubt ? nil : "Erlaube den Zugriff \(Geraetename.erlauben("Kalender"))."
  }

  func ausfuehren(_ aufruf: Werkzeugaufruf, _ lage: Pluginlage) async -> Werkzeugergebnis {
    guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
      return .fehler("Der Zugriff auf den Kalender ist nicht erlaubt. Sag das und verweise auf die \(Geraetename.einstellungen).")
    }
    return aufruf.werkzeug == Werkzeugliste.termine.name ? lesen(aufruf, lage) : await anlegen(aufruf, lage)
  }

  private func lesen(_ aufruf: Werkzeugaufruf, _ lage: Pluginlage) -> Werkzeugergebnis {
    lage.melden("Schaut in den Kalender")
    let kalender = Calendar.current
    let von = kalender.startOfDay(for: aufruf.zeitpunkt("von")?.zeit ?? Date())
    let letzter = max(von, aufruf.zeitpunkt("bis")?.zeit ?? von)
    let ende = kalender.date(byAdding: .day, value: 1, to: kalender.startOfDay(for: letzter)) ?? letzter
    let termine = ablage.events(matching: ablage.predicateForEvents(withStart: von, end: ende, calendars: nil))
      .sorted { $0.startDate < $1.startDate }
    lage.melden(termine.count == 1 ? "1 Termin gefunden" : "\(termine.count) Termine gefunden")
    let zeitraum = "\(Zeittext.tag(von)) bis \(Zeittext.tag(letzter))"
    guard !termine.isEmpty else { return Werkzeugergebnis(text: "Keine Termine vom \(zeitraum).") }
    let zeilen = termine.prefix(40).map { termin in
      let zeit =
        termin.isAllDay
        ? "\(Zeittext.tag(termin.startDate)), ganztägig"
        : "\(Zeittext.tag(termin.startDate)), \(Zeittext.uhr(termin.startDate)) bis \(Zeittext.uhr(termin.endDate)) Uhr"
      let ort = (termin.location?.isEmpty == false) ? ", \(termin.location!)" : ""
      return "- \(zeit): \(termin.title ?? "Ohne Titel")\(ort)"
    }
    return Werkzeugergebnis(
      text: Webtext.entschaerft("Termine vom \(zeitraum):\n" + zeilen.joined(separator: "\n")))
  }

  private func anlegen(_ aufruf: Werkzeugaufruf, _ lage: Pluginlage) async -> Werkzeugergebnis {
    guard let titel = aufruf.text("titel") else { return .fehler("Es fehlt der Name des Termins. Frag danach.") }
    guard let beginn = aufruf.zeitpunkt("beginn") else {
      return .fehler("Es fehlt, wann der Termin beginnt. Frag nach Tag und Uhrzeit.")
    }
    let termin = EKEvent(eventStore: ablage)
    termin.title = titel
    termin.startDate = beginn.zeit
    termin.isAllDay = !beginn.mitUhrzeit
    let ende = aufruf.zeitpunkt("ende")?.zeit ?? beginn.zeit.addingTimeInterval(beginn.mitUhrzeit ? 3600 : 0)
    termin.endDate = max(ende, beginn.zeit)
    termin.location = aufruf.text("ort")
    termin.calendar = ablage.defaultCalendarForNewEvents
    guard termin.calendar != nil else { return .fehler("Auf dem \(Geraetename.name) ist kein Kalender eingerichtet.") }

    lage.melden("Wartet auf dein Ja")
    let zeit =
      termin.isAllDay
      ? "Ganztägig"
      : "\(Zeittext.uhr(termin.startDate)) bis \(Zeittext.uhr(termin.endDate)) Uhr"
    let ja = await lage.bestaetigen(
      Vorschlag(
        symbol: symbol, titel: titel,
        zeilen: [Zeittext.tag(beginn.zeit), zeit, termin.location].compactMap { $0 }, ja: "Eintragen"))
    guard ja else {
      lage.melden("Termin nicht eingetragen")
      return Werkzeugergebnis(text: "Die Person möchte den Termin nicht eintragen. Es wurde nichts gespeichert.")
    }
    do {
      try ablage.save(termin, span: .thisEvent)
      lage.melden("Termin eingetragen")
      return Werkzeugergebnis(text: "Eingetragen: \(titel), \(Zeittext.tag(beginn.zeit)), \(zeit).")
    } catch {
      Protokoll.gemeinsam.schreiben("Termin nicht gespeichert: \(error)")
      return .fehler("Der Termin ließ sich nicht speichern.")
    }
  }
}

/// Liest Erinnerungen und legt neue an, aber nur nach einem Ja.
@MainActor
final class Erinnerungen: Plugin {
  let kennung = "erinnerungen"
  let name = "Erinnerungen"
  let symbol = "checklist"
  let zweck = "Liest deine offenen Erinnerungen und legt neue an, wenn du sie bestätigst."
  let daten = "Alles bleibt auf dem \(Geraetename.name)."
  let vonAnfangAn = false
  let werkzeuge = [Werkzeugliste.erinnerungen, Werkzeugliste.erinnerungAnlegen]

  private let ablage = EKEventStore()

  func einschalten() async -> String? {
    let erlaubt = (try? await ablage.requestFullAccessToReminders()) ?? false
    return erlaubt ? nil : "Erlaube den Zugriff \(Geraetename.erlauben("Erinnerungen"))."
  }

  func ausfuehren(_ aufruf: Werkzeugaufruf, _ lage: Pluginlage) async -> Werkzeugergebnis {
    guard EKEventStore.authorizationStatus(for: .reminder) == .fullAccess else {
      return .fehler("Der Zugriff auf Erinnerungen ist nicht erlaubt. Sag das und verweise auf die \(Geraetename.einstellungen).")
    }
    return aufruf.werkzeug == Werkzeugliste.erinnerungen.name ? await lesen(lage) : await anlegen(aufruf, lage)
  }

  private func lesen(_ lage: Pluginlage) async -> Werkzeugergebnis {
    lage.melden("Schaut in die Erinnerungen")
    let suche = ablage.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
    // EKReminder darf nicht zwischen Fäden wandern, Text schon.
    let zeilen: [String] = await withCheckedContinuation { weiter in
      ablage.fetchReminders(matching: suche) { liste in
        weiter.resume(
          returning: (liste ?? []).map { eintrag in
            (eintrag.title ?? "Ohne Titel", eintrag.dueDateComponents.flatMap { Calendar.current.date(from: $0) })
          }
          .sorted { ($0.1 ?? .distantFuture) < ($1.1 ?? .distantFuture) }.prefix(40)
          .map { "- \($0.0)" + ($0.1.map { ", fällig \(Zeittext.tag($0))" } ?? "") })
      }
    }
    lage.melden(zeilen.count == 1 ? "1 Erinnerung gefunden" : "\(zeilen.count) Erinnerungen gefunden")
    return Werkzeugergebnis(
      text: zeilen.isEmpty
        ? "Keine offenen Erinnerungen."
        : Webtext.entschaerft("Offene Erinnerungen:\n" + zeilen.joined(separator: "\n")))
  }

  private func anlegen(_ aufruf: Werkzeugaufruf, _ lage: Pluginlage) async -> Werkzeugergebnis {
    guard let titel = aufruf.text("titel") else { return .fehler("Es fehlt, woran erinnert werden soll. Frag danach.") }
    let erinnerung = EKReminder(eventStore: ablage)
    erinnerung.title = titel
    erinnerung.calendar = ablage.defaultCalendarForNewReminders()
    guard erinnerung.calendar != nil else { return .fehler("Auf dem \(Geraetename.name) ist keine Liste für Erinnerungen eingerichtet.") }
    var zeilen: [String] = []
    if let wann = aufruf.zeitpunkt("zeit") {
      zeilen = [Zeittext.tag(wann.zeit)]
      var teile: Set<Calendar.Component> = [.year, .month, .day]
      if wann.mitUhrzeit {
        teile.formUnion([.hour, .minute])
        zeilen.append("\(Zeittext.uhr(wann.zeit)) Uhr")
        erinnerung.addAlarm(EKAlarm(absoluteDate: wann.zeit))
      }
      erinnerung.dueDateComponents = Calendar.current.dateComponents(teile, from: wann.zeit)
    }

    lage.melden("Wartet auf dein Ja")
    guard await lage.bestaetigen(Vorschlag(symbol: symbol, titel: titel, zeilen: zeilen, ja: "Anlegen")) else {
      lage.melden("Erinnerung nicht angelegt")
      return Werkzeugergebnis(text: "Die Person möchte die Erinnerung nicht. Es wurde nichts gespeichert.")
    }
    do {
      try ablage.save(erinnerung, commit: true)
      lage.melden("Erinnerung angelegt")
      return Werkzeugergebnis(text: "Angelegt: " + ([titel] + zeilen).joined(separator: ", "))
    } catch {
      Protokoll.gemeinsam.schreiben("Erinnerung nicht gespeichert: \(error)")
      return .fehler("Die Erinnerung ließ sich nicht speichern.")
    }
  }
}

/// Datum und Uhrzeit, wie man sie sagt.
enum Zeittext {
  static func tag(_ zeit: Date) -> String { format("EEEE, d. MMMM yyyy", zeit) }
  static func uhr(_ zeit: Date) -> String { format("HH:mm", zeit) }

  private static func format(_ muster: String, _ zeit: Date) -> String {
    let format = DateFormatter()
    format.locale = Locale(identifier: "de_DE")
    format.dateFormat = muster
    return format.string(from: zeit)
  }
}
