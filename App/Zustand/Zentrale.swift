// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import Observation
import SwiftUI
import UIKit

/// Hält alles zusammen: die Chats, den offenen Chat, die KI, Plugins und Einstellungen.
@MainActor
@Observable
final class Zentrale {
  let betrieb = KIBetrieb()
  let einstellungen = Einstellungen()
  let merkliste: Merkspeicher
  let plugins: Pluginverwaltung
  let vorleser = Vorleser()
  let archiv = Archiv(ordner: Ordner.chats)
  let pruefstand: Pruefstand

  /// Was gerade über oder neben dem Chat zu sehen ist.
  var leisteOffen = false
  var seite: Seite?

  private(set) var chats: [Unterhaltung] = []
  private(set) var ordner: [Chatordner] = []
  /// Der offene Chat.
  private(set) var gespraech: Gespraech!
  /// Der Chat auf der Testseite, solange er offen ist. Steht hier und nicht in der Ansicht: Ein
  /// Blatt bekommt Änderungen an `@State` der Seite darunter nicht immer mit, es blieb beim Ladekreis.
  private(set) var testchat: Gespraech?
  /// Chats, in denen noch eine Antwort läuft, obwohl sie nicht mehr offen sind.
  @ObservationIgnored private var laufende: [UUID: Gespraech] = [:]
  @ObservationIgnored private let schreiber = DispatchQueue(label: "Archiv", qos: .utility)

  init() {
    let merkliste = Merkspeicher()
    self.merkliste = merkliste
    plugins = Pluginverwaltung(merkliste: merkliste)
    pruefstand = Pruefstand(betrieb: betrieb, plugins: plugins)
    Protokoll.gemeinsam.laufzeitMitschreiben()
    // Am Mac gibt es keine RAM-Grenze für die App und kein Profil.
    let ram = Geraet.ramFrei > 0
      ? "iOS erlaubt \(Geraet.ramGrenze.alsGroesse) RAM, Freigabe im Profil: \(Geraet.mehrRamImProfil ? "ja" : "nein")"
      : "RAM eingebaut \(Geraet.ramGesamt.alsGroesse)"
    Protokoll.gemeinsam.schreiben("Start, Fassung \(AppInfo.fassung), \(Geraet.typ), \(Geraet.system), \(ram)")
    NotificationCenter.default.addObserver(
      forName: UIApplication.didReceiveMemoryWarningNotification, object: nil, queue: .main
    ) { _ in
      Protokoll.gemeinsam.schreiben(
        "Speicherwarnung von \(Geraetename.system), belegt \(Geraet.ram().jetzt.alsGroesse)"
          + (Geraet.ramFrei > 0 ? ", frei \(Geraet.ramFrei.alsGroesse)" : ""))
    }
    chats = archiv.laden()
    ordner = archiv.ladeOrdner()
    archiv.verwaisteAnhaengeLoeschen(chats)
    gespraech = leeresGespraech()
    if let absturz = pruefstand.abgestuerztBei {
      gespraech.hinweis = "Der Kontext-Test ist abgestürzt bei: \(absturz). Die Ergebnisse davor stehen auf der Testseite."
    }
  }

  // MARK: Chats öffnen

  private func leeresGespraech(privat: Bool = false) -> Gespraech {
    Gespraech(
      Unterhaltung(stufe: einstellungen.stufe, denken: einstellungen.denken, privat: privat),
      zentrale: self)
  }

  /// Der Chat auf der Testseite: wie ein privater, nur mit einem Versuchsmodell.
  func testchatBeginnen() {
    // Manche Versuchsmodelle beginnen mit eingeschaltetem Denken, außer du hattest es ausgeschaltet.
    let format = betrieb.versuch?.modell.chatml
    // Ohne eigenes Format ist es Gemma, das kann Denken auch.
    let denken = format?.kannDenken != false && (betrieb.versuchDenken ?? (format?.startStufe != nil))
    let test = Gespraech(Unterhaltung(stufe: .klein, denken: denken, privat: true), zentrale: self)
    test.istTest = true
    testchat = test
  }

  /// Vom Testchat bleibt nichts übrig.
  func testchatSchliessen() {
    guard let test = testchat else { return }
    testchat = nil
    vorleser.stoppen()
    test.verwerfen()
    test.entwurfVerwerfen()
    test.chat.nachrichten.flatMap(\.anhaenge).forEach(archiv.loeschen)
  }

  func neuerChat(privat: Bool = false) {
    // Ein leerer Chat muss nicht noch einmal leer werden.
    if gespraech.istUnbenutzt, gespraech.chat.privat == privat { return }
    wechseln(zu: leeresGespraech(privat: privat))
  }

  /// `nachricht` ist die Stelle, an der der Chat aufgehen soll.
  func oeffnen(_ id: UUID, bei nachricht: UUID? = nil) {
    if id != gespraech.chat.id {
      if let laufend = laufende[id] {
        wechseln(zu: laufend)
      } else if let chat = chats.first(where: { $0.id == id }) {
        wechseln(zu: Gespraech(chat, zentrale: self))
      }
    }
    gespraech.sprungziel = nachricht
  }

  private func wechseln(zu neues: Gespraech) {
    vorleser.stoppen()
    let altes = gespraech!
    if altes.chat.privat {
      // Von einem privaten Chat bleibt nichts übrig.
      altes.verwerfen()
      altes.chat.nachrichten.flatMap(\.anhaenge).forEach(archiv.loeschen)
    }
    altes.entwurfVerwerfen()
    if altes.antwortet, !altes.chat.privat { laufende[altes.chat.id] = altes }
    laufende[neues.chat.id] = nil
    gespraech = neues
    betrieb.vorladen(neues.chat.stufe)
  }

  /// Das Gespräch zu einem Chat, falls es gerade im Speicher ist.
  private func offenes(_ id: UUID) -> Gespraech? {
    gespraech.chat.id == id ? gespraech : laufende[id]
  }

  func istAmAntworten(_ id: UUID) -> Bool { offenes(id)?.antwortet == true }

  // MARK: Chats verwalten

  /// Ein Gespräch meldet, dass sich etwas geändert hat.
  func sichern(_ chat: Unterhaltung) {
    guard !chat.privat, !chat.nachrichten.isEmpty else { return }
    if let stelle = chats.firstIndex(where: { $0.id == chat.id }) {
      chats[stelle] = chat
    } else {
      chats.append(chat)
    }
    schreiber.async { [archiv] in
      do {
        try archiv.sichern(chat)
      } catch {
        Protokoll.gemeinsam.schreiben("Chat nicht gesichert: \(error)")
      }
    }
  }

  func antwortFertig(_ gespraech: Gespraech) { laufende[gespraech.chat.id] = nil }

  private func aendern(_ id: UUID, _ aenderung: (inout Unterhaltung) -> Void) {
    if let offenes = offenes(id) {
      offenes.aendern(aenderung)
    } else if var chat = chats.first(where: { $0.id == id }) {
      aenderung(&chat)
      sichern(chat)
    }
  }

  func umbenennen(_ id: UUID, _ titel: String) {
    let titel = titel.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !titel.isEmpty else { return }
    aendern(id) {
      $0.titel = titel
      $0.titelVonHand = true
    }
  }

  func anheften(_ id: UUID, _ ja: Bool) { aendern(id) { $0.angeheftet = ja } }

  func verschieben(_ id: UUID, in ordner: UUID?) { aendern(id) { $0.ordner = ordner } }

  func loeschen(_ id: UUID) {
    offenes(id)?.verwerfen()
    laufende[id] = nil
    Chatstand.loeschen(chat: id)
    guard let stelle = chats.firstIndex(where: { $0.id == id }) else { return }
    let chat = chats.remove(at: stelle)
    if gespraech.chat.id == id {
      vorleser.stoppen()
      gespraech = leeresGespraech()
    }
    schreiber.async { [archiv] in archiv.loeschen(chat) }
  }

  func alleLoeschen() { chats.map(\.id).forEach(loeschen) }

  // MARK: Ordner

  @discardableResult
  func ordnerAnlegen(_ name: String) -> Chatordner? {
    let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty else { return nil }
    let neu = Chatordner(name: name)
    ordner.append(neu)
    ordnerSichern()
    return neu
  }

  func ordnerUmbenennen(_ id: UUID, _ name: String) {
    let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty, let stelle = ordner.firstIndex(where: { $0.id == id }) else { return }
    ordner[stelle].name = name
    ordnerSichern()
  }

  /// Die Chats darin bleiben erhalten, sie liegen danach wieder im Verlauf.
  func ordnerLoeschen(_ id: UUID) {
    ordner.removeAll { $0.id == id }
    for chat in chats where chat.ordner == id { verschieben(chat.id, in: nil) }
    ordnerSichern()
  }

  private func ordnerSichern() {
    schreiber.async { [archiv, ordner] in try? archiv.sichern(ordner) }
  }

  // MARK: Bibliothek

  /// Löscht ein Bild oder eine Datei aus dem Chat, in dem es steckt.
  func anhangLoeschen(_ anhang: Anhang, aus chat: UUID) {
    aendern(chat) { chat in
      for stelle in chat.nachrichten.indices {
        chat.nachrichten[stelle].anhaenge.removeAll { $0.id == anhang.id }
      }
    }
    schreiber.async { [archiv] in archiv.loeschen(anhang) }
  }

  // MARK: Export

  /// Legt den Chat als Textdatei ab, zum Teilen.
  func exportieren(_ id: UUID) -> URL? {
    guard let chat = offenes(id)?.chat ?? chats.first(where: { $0.id == id }) else { return nil }
    let datei = URL.temporaryDirectory.appending(path: Chatexport.dateiname(chat))
    do {
      try Chatexport.markdown(chat, appName: AppInfo.name).write(to: datei, atomically: true, encoding: .utf8)
      return datei
    } catch {
      Protokoll.gemeinsam.schreiben("Export nicht möglich: \(error)")
      return nil
    }
  }

  // MARK: Vordergrund

  func szene(_ phase: ScenePhase) {
    switch phase {
    case .active: betrieb.appIstDa()
    case .inactive: betrieb.appWirdInaktiv()
    case .background: break  // siehe KIBetrieb.wirdVerlassen
    @unknown default: break
    }
  }

  /// Wartet, bis alles auf dem iPhone gespeichert ist.
  func ausgeschrieben() { schreiber.sync {} }

  // MARK: Dateien der KI

  func kiLoeschen(_ stufe: Modell.Stufe) {
    guard let paket = betrieb.paket(stufe) else { return }
    gespraech.stoppen()
    Task {
      if betrieb.geladen == stufe { await betrieb.entladen(alles: true) }
      paket.loeschen()
    }
  }
}
