// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation
import Observation
import SwiftUI
import UIKit

/// Der offene Chat: nimmt Fragen an, lässt die KI antworten und zeigt dabei, was sie tut.
@MainActor
@Observable
final class Gespraech: Identifiable {
  private(set) var chat: Unterhaltung
  /// Die Antwort, die gerade entsteht.
  private(set) var laufend: Laufend?
  /// Fragen aus dieser Sitzung. Nur bei ihnen rückt die neue Frage nach oben.
  private(set) var ebenGestellt: UUID?
  /// Dorthin soll der Chat blättern, etwa nach einer Suche.
  var sprungziel: UUID?
  var eingabe = ""
  /// Bilder und Dateien für die nächste Frage.
  var anhaenge: [Anhang] = []
  /// Werden gerade vorbereitet, zum Beispiel ein großes PDF.
  private(set) var laedtAnhang = 0
  var hinweis: String?
  /// Die KI fasst gerade den Chat zusammen. Bis dahin lässt sich nichts senden.
  private(set) var fasstZusammen = false
  /// Diese eigene Nachricht wird gerade bearbeitet.
  private(set) var bearbeitet: UUID?
  /// Der Testchat gehört zum Versuchsmodell, alle anderen Chats zum normalen.
  @ObservationIgnored var istTest = false

  @ObservationIgnored private unowned let zentrale: Zentrale
  @ObservationIgnored private var aufgabe: Task<Void, Never>?
  @ObservationIgnored private var verworfen = false
  /// Nachrichten, die gerade erst dazugekommen sind und noch weich erscheinen dürfen.
  @ObservationIgnored private var frisch: Set<UUID> = []

  nonisolated var id: ObjectIdentifier { ObjectIdentifier(self) }

  init(_ chat: Unterhaltung, zentrale: Zentrale) {
    self.chat = chat
    self.zentrale = zentrale
  }

  var antwortet: Bool { laufend != nil }
  var istUnbenutzt: Bool { chat.nachrichten.isEmpty && anhaenge.isEmpty && eingabe.isEmpty }
  var kannSenden: Bool {
    !antwortet && !fasstZusammen && laedtAnhang == 0 && lager?.stand == .bereit
      && (!eingabe.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !anhaenge.isEmpty)
  }

  /// Die Dateien der KI für diese Stufe.
  var lager: Modelllager? { zentrale.betrieb.aktiv(chat.stufe) }

  /// Das Versuchsmodell, falls dies der Testchat ist.
  var versuch: Modell? { chat.stufe == .klein ? zentrale.betrieb.versuch?.modell : nil }

  private var modell: Modell { lager?.modell ?? chat.stufe.modell }

  // MARK: Vorauslesen

  /// Ändert sich, wenn es sich lohnt, (noch einmal) vorauszulesen.
  var vorausAnlass: String {
    let betrieb = zentrale.betrieb
    return "\(betrieb.vorauslesen) \(betrieb.stand == .bereit) \(String(describing: betrieb.geladen)) "
      + "\(chat.id) \(chat.stufe) \(chat.denken) \(denkstufe?.rawValue ?? "") \(chat.nachrichten.isEmpty)"
  }

  func vorauslesen() {
    let betrieb = zentrale.betrieb
    let stufe = chat.stufe
    // Einmal nach dem Download, still im Hintergrund, auch wenn das Vorauslesen aus ist.
    let vorbereiten = !istTest && betrieb.vorbereitungOffen(stufe)
    // Nur in einem leeren Chat, sonst ginge der berechnete Verlauf verloren.
    guard betrieb.vorauslesen || vorbereiten, chat.nachrichten.isEmpty, !antwortet,
      istTest == (betrieb.versuch != nil), zentrale.pruefstand.laeuft == nil
    else { return }
    let leer = auftrag(Nachricht(rolle: .ich, text: ""), nach: [])
    Task {
      guard await betrieb.imVoraus(leer, stufe, vorbereiten: vorbereiten), vorbereiten else { return }
      betrieb.vorbereitet(stufe)
      // Dasselbe einmal mit beziehungsweise ohne Denken, dann ist beides bereit.
      var andere = leer
      andere.denken.toggle()
      try? await Task.sleep(for: .milliseconds(300))
      guard chat.nachrichten.isEmpty, !antwortet else { return }
      await betrieb.imVoraus(andere, stufe, vorbereiten: true)
    }
  }

  // MARK: Einstellungen des Chats

  func aendern(_ aenderung: (inout Unterhaltung) -> Void) {
    aenderung(&chat)
    sichern()
  }

  func stufeWaehlen(_ stufe: Modell.Stufe) {
    aendern { $0.stufe = stufe }
    zentrale.einstellungen.stufe = stufe
    zentrale.betrieb.vorladen(stufe)
  }

  func denkenUmschalten() {
    aendern { $0.denken.toggle() }
    // Der Testchat merkt sich seine eigene Wahl, die für die normalen Chats bleibt, wie sie ist.
    if versuch == nil {
      zentrale.einstellungen.denken = chat.denken
    } else {
      zentrale.betrieb.versuchDenken = chat.denken
    }
  }

  private func sichern() {
    if !verworfen { zentrale.sichern(chat) }
  }

  // MARK: Fragen

  func senden() {
    guard kannSenden else { return }
    if versuch != nil, anhaenge.contains(where: { $0.art == .bild }) {
      hinweis = "Die Testmodelle sehen noch keine Bilder."
      return
    }
    let frage = Nachricht(
      rolle: .ich, text: eingabe.trimmingCharacters(in: .whitespacesAndNewlines), anhaenge: anhaenge)
    var davor = chat.nachrichten
    if let bearbeitet, let stelle = davor.firstIndex(where: { $0.id == bearbeitet }) {
      davor.removeSubrange(stelle...)
    }
    guard passt(frage, nach: davor) else {
      hinweis = "Das ist zu lang für mich. Teil es am besten auf."
      return
    }
    bearbeitet = nil
    chat.nachrichten = davor
    eingabe = ""
    anhaenge = []
    if chat.titel.isEmpty, !chat.privat {
      let titel = Titel.vorlaeufig(frage.text)
      chat.titel = titel.isEmpty ? (frage.anhaenge.first?.name ?? "") : titel
    }
    beantworten(frage)
  }

  /// Nach einer abgeschnittenen Antwort. Was schon im Eingabefeld steht, bleibt dort.
  func weiterschreiben() {
    guard !antwortet, lager?.stand == .bereit else { return }
    bearbeitenAbbrechen()
    beantworten(Nachricht(rolle: .ich, text: "Schreib genau da weiter, wo du aufgehört hast."))
  }

  /// Schickt die Frage vor dieser Antwort noch einmal ab.
  func neuErzeugen(_ antwort: UUID) {
    guard !antwortet, let stelle = chat.nachrichten.firstIndex(where: { $0.id == antwort }),
      let frage = chat.nachrichten[..<stelle].last(where: { $0.rolle == .ich })
    else { return }
    bearbeitenAbbrechen()
    chat.kuerzen(ab: frage.id)
    beantworten(frage)
  }

  func bearbeiten(_ nachricht: Nachricht) {
    guard !antwortet, nachricht.rolle == .ich else { return }
    bearbeitet = nachricht.id
    eingabe = nachricht.text
    anhaenge = nachricht.anhaenge
  }

  func bearbeitenAbbrechen() {
    guard bearbeitet != nil else { return }
    bearbeitet = nil
    eingabe = ""
    anhaenge = []
  }

  func stoppen() {
    guard let laufend, let aufgabe else { return }
    laufend.vonHandGestoppt = true
    laufend.vorschlag?.antworten(false)
    let betrieb = zentrale.betrieb
    Task {
      // Die Antwort endet am nächsten vollständigen Wort. Klappt das nicht gleich, wird sie
      // hart abgebrochen.
      if laufend.rechnet, await betrieb.sanftAnhalten() { try? await Task.sleep(for: .seconds(2)) }
      aufgabe.cancel()
    }
  }

  /// Der Chat wird gelöscht oder war privat.
  func verwerfen() {
    verworfen = true
    laufend?.vonHandGestoppt = true
    laufend?.vorschlag?.antworten(false)
    aufgabe?.cancel()
  }

  // MARK: Anhänge

  @ObservationIgnored private var letzterAnhang: Task<Void, Never>?

  func anhaengen(_ was: @escaping @Sendable (Archiv) async throws -> Anhang) {
    laedtAnhang += 1
    let archiv = zentrale.archiv
    // Einer nach dem anderen: Fünf große Fotos gleichzeitig zu öffnen kostet fünfmal den RAM.
    let davor = letzterAnhang
    letzterAnhang = Task {
      await davor?.value
      do {
        let anhang = try await Task.detached(priority: .userInitiated) { try await was(archiv) }.value
        anhaenge.append(anhang)
      } catch {
        hinweis = (error as? LocalizedError)?.errorDescription ?? "Das konnte ich nicht öffnen."
        Protokoll.gemeinsam.schreiben("Anhang nicht gelesen: \(error)")
      }
      laedtAnhang -= 1
    }
  }

  /// Wirft weg, was im Eingabefeld hängt und noch nicht abgeschickt ist. Beim Bearbeiten hängen
  /// dort auch Dateien, die schon zu einer Nachricht gehören, die bleiben liegen.
  func entwurfVerwerfen() {
    let vergeben = Set(chat.nachrichten.flatMap(\.anhaenge).map(\.id))
    anhaenge.filter { !vergeben.contains($0.id) }.forEach(zentrale.archiv.loeschen)
    bearbeitenAbbrechen()
    anhaenge = []
  }

  func anhangEntfernen(_ anhang: Anhang) {
    anhaenge.removeAll { $0.id == anhang.id }
    // Beim Bearbeiten hängt er noch an der alten Nachricht.
    if bearbeitet == nil { zentrale.archiv.loeschen(anhang) }
  }

  // MARK: Antworten

  private func passt(_ frage: Nachricht, nach verlauf: [Nachricht]) -> Bool {
    return Gedaechtnis.fragePasst(auftrag(frage, nach: verlauf), kontext: modell.kontextBeiBedarf)
  }

  private func auftrag(_ frage: Nachricht, nach verlauf: [Nachricht]) -> Auftrag {
    // Was schon zusammengefasst ist, steht in der Anweisung und nicht mehr im Verlauf.
    let verdichtet = Verdichtung.stand(verlauf, zusammenfassung: chat.zusammenfassung, bis: chat.zusammenfassungBis)
    let (verlauf, frage, beginn) = Tageswechsel.vermerken(verdichtet.offen, frage: frage)
    // Die Versuchsmodelle bekommen weder Werkzeuge noch Bilder.
    let versuch = self.versuch
    let werkzeuge =
      versuch == nil
      ? zentrale.plugins.werkzeuge(dateien: Self.dateien(verlauf + [frage]), fruehere: !andereChats.isEmpty) : []
    // Was beim Beginn des Chats gemerkt war. Ein leerer Chat nimmt, was jetzt da ist.
    let gemerkt =
      versuch == nil && !chat.privat && zentrale.plugins.gedaechtnisAn
      ? zentrale.merkliste.liste.absatz(
        chat.gemerkt ?? (chat.nachrichten.isEmpty ? zentrale.merkliste.liste.eintraege.map(\.id) : [])) : nil
    let bild = versuch == nil ? zentrale.betrieb.bildlager(chat.stufe) : nil
    var auftrag = Auftrag(
      chat: chat.id, verlauf: verlauf, frage: frage,
      anweisung: Verdichtung.anweisung(
        Anweisungstext.fertig(
          werkzeuge, eigene: zentrale.einstellungen.anweisungen,
          fuer: zentrale.betrieb.aktiv(chat.stufe)?.modell ?? chat.stufe.modell, heute: beginn, gemerkt: gemerkt),
        zusammenfassung: verdichtet.text),
      // Manche Versuchsmodelle denken immer, andere gar nicht.
      denken: versuch?.chatml?.denktImmer == true || chat.denken && versuch?.chatml?.kannDenken != false,
      denkstufe: zentrale.betrieb.versuchDenkstufe, werkzeuge: werkzeuge, anhaenge: zentrale.archiv.anhaenge,
      bildteil: bild?.stand == .bereit ? bild.map { $0.ordner.appending(path: $0.modell.dateien[0].name) } : nil,
      bildtoken: zentrale.betrieb.bildtoken,
      aufrufe: Schritte.aufrufe)
    // Private Chats und der Testchat hinterlassen nichts.
    auftrag.standMerken = !chat.privat && versuch == nil
    return auftrag
  }

  /// Bei Versuchsmodellen mit Stufen steht die Stufe beim Messwert.
  private var denkart: String {
    guard versuch?.chatml?.stufen.isEmpty == false else { return "" }
    return ", Denken " + (denkstufe?.name.lowercased() ?? "aus")
  }

  /// Die Stufe, mit der gerade gedacht wird. `nil` heißt Denken aus.
  var denkstufe: Denkstufe? {
    chat.denken ? versuch?.chatml?.stufe(gewaehlt: zentrale.betrieb.versuchDenkstufe) : nil
  }

  /// `nil` heißt Denken aus.
  func denkstufeWaehlen(_ stufe: Denkstufe?) {
    if let stufe { zentrale.betrieb.versuchDenkstufe = stufe }
    if chat.denken != (stufe != nil) { denkenUmschalten() }
  }

  private var andereChats: [Unterhaltung] { zentrale.chats.filter { $0.id != chat.id } }

  private static func dateien(_ nachrichten: [Nachricht]) -> [Anhang] {
    nachrichten.flatMap(\.anhaenge).filter { $0.art == .datei }
  }

  private func beantworten(_ frage: Nachricht) {
    let antwort = Nachricht(rolle: .ki, text: "", stand: .laeuft)
    let verlauf = chat.nachrichten
    frisch = [frage.id]
    if chat.gemerkt == nil, verlauf.isEmpty, !chat.privat {
      chat.gemerkt = zentrale.merkliste.liste.eintraege.map(\.id)
    }
    chat.nachrichten += [frage, antwort]
    chat.geaendert = Date()
    ebenGestellt = frage.id
    hinweis = nil
    let laufend = Laufend(antwort.id)
    self.laufend = laufend
    sichern()

    aufgabe = Task {
      var ergebnis = antwort
      do {
        try await schreiben(frage, nach: verlauf, laufend)
        ergebnis.stand = laufend.ende == .abgeschnitten ? .abgeschnitten : laufend.ende == .fertig ? .fertig : .gestoppt
      } catch is CancellationError {
        ergebnis.stand = .gestoppt
      } catch let fehler as KIBetrieb.Fehler {
        ergebnis.stand = .fehler(fehler.errorDescription ?? "")
      } catch {
        Protokoll.gemeinsam.schreiben("Fehler bei der Antwort: \(error)")
        ergebnis.stand = .fehler("Da ist etwas schiefgegangen.")
      }
      ergebnis.text = laufend.puffer.text.trimmingCharacters(in: .whitespacesAndNewlines)
      ergebnis.gedanken = laufend.puffer.gedanken.trimmingCharacters(in: .whitespacesAndNewlines)
      ergebnis.denkdauer = laufend.denkdauer
      ergebnis.schritte = laufend.schritte
      ergebnis.quellen = laufend.quellen
      if ergebnis.stand == .fertig, ergebnis.text.isEmpty { ergebnis.stand = .fehler("Da kam keine Antwort.") }
      if let fussnote = laufend.fussnote, !ergebnis.text.isEmpty { ergebnis.text += "\n\n" + fussnote }
      abschliessen(ergebnis, frage: frage, gewachsen: laufend.gewachsen)
    }
  }

  /// Einmal wahr für jede neue Nachricht, damit beim Zurückblättern nichts noch einmal hereinfliegt.
  func istFrisch(_ id: UUID) -> Bool { frisch.remove(id) != nil }

  private func abschliessen(_ antwort: Nachricht, frage: Nachricht, gewachsen: Bool) {
    frisch.insert(antwort.id)
    if let stelle = chat.nachrichten.lastIndex(where: { $0.id == antwort.id }) {
      chat.nachrichten[stelle] = antwort
    }
    chat.geaendert = Date()
    laufend = nil
    aufgabe = nil
    sichern()
    // Nach einer fertigen Antwort, nie mitten in einer: Musste der Speicher wachsen oder ist er bei
    // drei Vierteln des Standards, fasst die KI den Chat zusammen, bevor die nächste Frage kommt.
    if antwort.stand == .fertig, versuch == nil, !chat.privat {
      let verdichtet = Verdichtung.stand(
        chat.nachrichten, zusammenfassung: chat.zusammenfassung, bis: chat.zusammenfassungBis)
      let belegt = Verdichtung.belegt(
        verdichtet.offen, zusammenfassung: verdichtet.text,
        vorspann: Gedaechtnis.schaetzung(vorspann: auftrag(frage, nach: [])))
      if Verdichtung.braucht(belegt: belegt, kontext: modell.kontext, gewachsen: gewachsen) {
        zusammenfassen(bis: antwort.id)
      }
    }
    if antwort.stand == .fertig, versuch == nil, !chat.privat, zentrale.plugins.gedaechtnisAn,
      Merkauszug.lohntSich(frage.text)
    {
      merken(aus: frage.text, unter: antwort.id)
    }
    zentrale.antwortFertig(self)
    if zentrale.gespraech === self, UIApplication.shared.applicationState == .active,
      zentrale.einstellungen.haptik, antwort.stand == .fertig
    {
      UIImpactFeedbackGenerator(style: .soft).impactOccurred(intensity: 0.6)
    }
    if UIAccessibility.isVoiceOverRunning, zentrale.gespraech === self {
      UIAccessibility.post(notification: .announcement, argument: "Antwort fertig")
    }
    if antwort.stand == .fertig, !chat.titelVonHand, !chat.privat, chat.nachrichten.count == 2 {
      benennen(frage: frage.text, antwort: antwort.text)
    }
    let zentrale = zentrale
    // Zählt, was im gerade offenen Chat steht, auch wenn man inzwischen gewechselt hat.
    zentrale.betrieb.sparenNachAntwort {
      let offen: Gespraech = zentrale.testchat ?? zentrale.gespraech
      return offen.antwortet || !offen.eingabe.isEmpty || !offen.anhaenge.isEmpty || offen.laedtAnhang > 0
    }
  }

  /// Lässt die geladene KI den Chat zusammenfassen. Die Zusammenfassung landet im Chat, die Nachrichten
  /// bis `bis` fallen danach aus dem Verlauf. Gezeigt wird nur ein kurzer Hinweis.
  private func zusammenfassen(bis: UUID) {
    guard !fasstZusammen else { return }
    fasstZusammen = true
    hinweis = "Das Gespräch wird kurz zusammengefasst, danach geht es weiter."
    let betrieb = zentrale.betrieb
    let stufe = chat.stufe
    let id = chat.id
    let verdichtet = Verdichtung.stand(
      chat.nachrichten, zusammenfassung: chat.zusammenfassung, bis: chat.zusammenfassungBis)
    let anweisung = Verdichtung.anweisung(
      Anweisungstext.fertig(
        [], eigene: zentrale.einstellungen.anweisungen,
        fuer: betrieb.aktiv(stufe)?.modell ?? stufe.modell),
      zusammenfassung: verdichtet.text)
    let bitte = Nachricht(rolle: .ich, text: Verdichtung.bitte(bisher: verdichtet.text))
    Task {
      defer {
        fasstZusammen = false
        hinweis = nil
      }
      do {
        let text: String = try await betrieb.dran("Chat zusammenfassen", stufe) {
        } _: { ki in
          var auftrag = Auftrag(chat: id, verlauf: verdichtet.offen, frage: bitte, anweisung: anweisung)
          auftrag.hoechstens = Verdichtung.token
          let sammler = Textsammler()
          let ohne: @Sendable (Werkzeugaufruf) async -> String = { _ in "Jetzt kein Werkzeug, antworte direkt." }
          let ergebnis = try await ki.antworten(auftrag, ausfuehren: ohne) { sammler.nehmen($0) }
          // Halb fertig, etwa beim Verlassen der App: lieber keine als eine mit Lücken.
          return ergebnis.ende == .gestoppt ? "" : sammler.text
        }
        let zusammenfassung = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !zusammenfassung.isEmpty, chat.nachrichten.contains(where: { $0.id == bis }) {
          chat.zusammenfassung = zusammenfassung
          chat.zusammenfassungBis = bis
          sichern()
        }
      } catch {
        Protokoll.gemeinsam.schreiben("Zusammenfassen hat nicht geklappt: \(error)")
      }
    }
  }

  private func schreiben(_ frage: Nachricht, nach verlauf: [Nachricht], _ laufend: Laufend) async throws {
    // Passt ein Bild nicht in den Speicher, beschreibt es Apples Modell.
    let frage = try await bilderVorbereiten(frage, laufend)
    let auftrag = auftrag(frage, nach: verlauf)
    let kontext = modell.kontextBeiBedarf
    let lage = Pluginlage(
      frage: frage.text,
      gesagt: verlauf.filter { $0.rolle == .ich }.map(\.text).joined(separator: "\n"),
      zeichen: Gedaechtnis.platzFuerWerkzeug(
        belegt: Gedaechtnis.schaetzung(vorspann: auftrag)
          + (verlauf + [frage]).reduce(0) { $0 + Gedaechtnis.schaetzung($1) },
        kontext: kontext),
      dateien: Self.dateien(verlauf + [frage]).map { ($0, zentrale.archiv.volltext($0)) },
      melden: { laufend.melden($0) },
      bestaetigen: { await laufend.fragen($0) },
      merker: Suchmerker(),
      fruehere: andereChats)
    let plugins = zentrale.plugins

    // Auch nach einem Abbruch steht unter der Antwort, was bis dahin nachgesehen wurde.
    defer { laufend.fussnote = lage.merker?.fussnote }
    let anzeige = Task { await laufend.anzeigen() }
    // Beendet iOS die App mittendrin, etwa bei Hitze, ist der Text bis dahin trotzdem da.
    let sicherung = Task { await zwischendurchSichern(laufend) }
    defer {
      anzeige.cancel()
      sicherung.cancel()
    }
    while true {
      laufend.phase = zentrale.betrieb.stand == .bereit ? .wartet : .startet
      let puffer = laufend.puffer
      let ergebnis = try await zentrale.betrieb.dran("Antwort schreiben", chat.stufe) {
        laufend.phase = .liest
        laufend.rechnet = true
      } _: { ki in
        try await ki.antworten(auftrag) { aufruf in
          await laufend.ausfuehren(aufruf, plugins, lage)
        } ereignis: { puffer.annehmen($0) }
      }
      laufend.rechnet = false
      if let messung = ergebnis.messung { zentrale.betrieb.merken(
          messung, art: zentrale.betrieb.messart(chat.stufe) + denkart, ende: ergebnis.ende) }
      laufend.ende = ergebnis.ende
      laufend.gewachsen = laufend.gewachsen || ergebnis.gewachsen
      if ergebnis.denkende == .kontextVoll {
        hinweis = "Der Platz wurde knapp, deshalb hat \(AppInfo.name) früher geantwortet."
      }
      // Ging die App in den Hintergrund, bevor ein Wort dastand, fängt sie danach von vorn an.
      if ergebnis.ende == .gestoppt, !laufend.vonHandGestoppt, puffer.text.isEmpty {
        laufend.vonVorn()
        lage.merker?.leeren()
        continue
      }
      break
    }
    await laufend.ausschreiben()
  }

  private func zwischendurchSichern(_ laufend: Laufend) async {
    var gesichert = 0
    while !Task.isCancelled {
      try? await Task.sleep(for: .seconds(3))
      let (text, gedanken) = (laufend.puffer.text, laufend.puffer.gedanken)
      guard !Task.isCancelled, text.utf8.count + gedanken.utf8.count != gesichert,
        let stelle = chat.nachrichten.lastIndex(where: { $0.id == laufend.id })
      else { continue }
      gesichert = text.utf8.count + gedanken.utf8.count
      chat.nachrichten[stelle].text = text
      chat.nachrichten[stelle].gedanken = gedanken
      sichern()
    }
  }

  private func bilderVorbereiten(_ frage: Nachricht, _ laufend: Laufend) async throws -> Nachricht {
    var frage = frage
    guard !frage.bilder.isEmpty, let modell = lager?.modell else { return frage }
    // llama.cpp sieht Bilder nur mit dem Bildteil. Fehlt er, beschreibt Apples Modell das Bild.
    if modell.technik != .llama || zentrale.betrieb.bildlager(chat.stufe)?.stand == .bereit {
      guard Geraet.ramFrei > 0 else { return frage }
      // Der Platz zählt erst, wenn die KI geladen ist.
      laufend.phase = .startet
      try await zentrale.betrieb.dran("Bild vorbereiten", chat.stufe) { _ in }
      guard Geraet.ramFrei < modell.bildBedarf else { return frage }
      Protokoll.gemeinsam.schreiben("Zu wenig RAM für den Bildteil, frei \(Geraet.ramFrei.alsGroesse)")
    }
    laufend.phase = .bild
    for stelle in frage.anhaenge.indices where frage.anhaenge[stelle].art == .bild {
      frage.anhaenge[stelle].auszug = await Bildbeschreiber.beschreiben(
        zentrale.archiv.adresse(frage.anhaenge[stelle]), frage: frage.text)
    }
    if let stelle = chat.nachrichten.lastIndex(where: { $0.id == frage.id }) { chat.nachrichten[stelle] = frage }
    return frage
  }

  /// Sucht im Hintergrund einen besseren Namen als den Anfang der Frage.
  /// Fragt die geladene KI in einem eigenen kleinen Schritt, was aus der Nachricht gemerkt oder
  /// vergessen werden soll, und zeigt das unter der Antwort.
  private func merken(aus nachricht: String, unter antwort: UUID) {
    let betrieb = zentrale.betrieb
    let speicher = zentrale.merkliste
    let stufe = chat.stufe
    Task {
      var ergebnis = Merkauszug.Ergebnis()
      do {
        let neu = try await betrieb.dran("Gedächtnis", stufe) {
          try await $0.nebenbei(Merkauszug.kurz(nachricht), anweisung: Merkauszug.merken, hoechstens: Merkauszug.token)
        }
        ergebnis = Merkauszug.lesen(neu)
        let eintraege = speicher.liste.eintraege
        if Merkauszug.klingtNachLoeschen(nachricht), !eintraege.isEmpty {
          let weg = try await betrieb.dran("Gedächtnis", stufe) {
            try await $0.nebenbei(
              Merkauszug.loeschfrage(nachricht, liste: eintraege), anweisung: Merkauszug.vergessen,
              hoechstens: Merkauszug.token)
          }
          ergebnis.vergessen = Merkauszug.lesen(weg).vergessen
          // Eine reine Löschbitte soll nicht gleich wieder gemerkt werden.
          if !ergebnis.vergessen.isEmpty, Merkauszug.bittetUmLoeschen(nachricht) { ergebnis.merken = [] }
        } else {
          ergebnis.vergessen = []
        }
      } catch {
        Protokoll.gemeinsam.schreiben("Gedächtnis: \(error)")
        return
      }
      guard !verworfen else { return }
      var zeilen = ergebnis.vergessen.compactMap { speicher.vergessen($0) }.map { "Vergessen: \($0.text)" }
      for satz in ergebnis.merken {
        switch speicher.merken(satz) {
        case .gemerkt(let neu): zeilen.append("Gemerkt: \(neu.text)")
        case .voll: zeilen.append("Gedächtnis ist voll, nicht gemerkt")
        case .schonBekannt, .leer: break
        }
      }
      guard !zeilen.isEmpty, let stelle = chat.nachrichten.firstIndex(where: { $0.id == antwort }) else { return }
      chat.nachrichten[stelle].schritte += zeilen.map { Schritt(plugin: Merken.kennung, text: $0, stand: .fertig) }
      sichern()
    }
  }

  private func benennen(frage: String, antwort: String) {
    let betrieb = zentrale.betrieb
    Task {
      let roh = try? await betrieb.dran("Titel finden", chat.stufe) {
        try await $0.nebenbei(Titel.auftrag(frage: frage, antwort: antwort), anweisung: "", hoechstens: 16)
      }
      guard let roh, let titel = Titel.saeubern(roh), !chat.titelVonHand, !verworfen else { return }
      chat.titel = titel
      sichern()
    }
  }
}

/// Setzt die feste Anweisung zusammen, die vor jedem Chat steht.
enum Anweisungstext {
  private static let vorlage: String = {
    let datei = Bundle.main.url(forResource: "Anweisung", withExtension: "txt")
    return datei.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
  }()

  static func fertig(
    _ werkzeuge: [Werkzeug], eigene: String, fuer modell: Modell, heute: Date = Date(), gemerkt: String? = nil
  ) -> String {
    Anweisung.ausfuellen(
      vorlage.replacingOccurrences(of: "direkt auf dem iPhone", with: "direkt auf dem \(Geraetename.name)"),
      appName: AppInfo.name, heute: heute, werkzeuge: werkzeuge, eigene: eigene,
      notrufWoertlich: modell.notrufWoertlich, gemerkt: gemerkt)
  }
}
