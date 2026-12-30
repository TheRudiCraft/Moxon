// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

/// Alle Werkzeuge, die es gibt, so wie die KI sie beschrieben bekommt. Was sie tun, steht bei den
/// Plugins in App/Plugins. Jedes Wort hier liest die KI bei jeder Frage mit, deshalb knapp halten.
enum Werkzeugliste {
  static let websuche = Werkzeug(
    name: "websuche",
    erklaerung:
      "Sucht im Internet und liest die besten Seiten. Für alles, was sich ändert oder neu ist.",
    angaben: [.init(name: "suche", erklaerung: "Suchbegriffe, kurz und genau")])

  static let pruefen = Werkzeug(
    name: "pruefen",
    erklaerung:
      "Sieht mehrere Namen oder Dinge einzeln im Web nach, zum Beispiel ob Namen schon vergeben sind. Vorschläge immer zuerst hiermit prüfen.",
    angaben: [
      .init(name: "liste", erklaerung: "Die Kandidaten, durch Komma getrennt, am besten 6"),
      .init(name: "wozu", erklaerung: "Wofür, ein bis drei Wörter, zum Beispiel KI Projekt", pflicht: false),
    ])

  static let rechner = Werkzeug(
    name: "rechner", erklaerung: "Rechnet genau: plus, minus, mal, geteilt, Prozent und Klammern.",
    angaben: [.init(name: "rechnung", erklaerung: "Der Ausdruck, zum Beispiel (1290+45)*19%")])

  static let webseite = Werkzeug(
    name: "webseite", erklaerung: "Liest eine Internetseite, deren Adresse im Chat steht.",
    angaben: [.init(name: "adresse", erklaerung: "Adresse, zum Beispiel https://www.zeit.de")])

  static let wikipedia = Werkzeug(
    name: "wikipedia",
    erklaerung:
      "Schlägt bei Wikipedia nach. Für genaue Fakten zu Personen, Orten, Geschichte und Fachbegriffen, die du nicht sicher weißt.",
    angaben: [.init(name: "thema", erklaerung: "Worum es geht, zum Beispiel ein Name")])

  static let wetter = Werkzeug(
    name: "wetter", erklaerung: "Wetter jetzt und in den nächsten Tagen.",
    angaben: [
      .init(name: "ort", erklaerung: "Stadt oder Ort"),
      .init(name: "tage", art: .zahl, erklaerung: "Wie viele Tage, 1 bis 7", pflicht: false),
    ])

  static let orte = Werkzeug(
    name: "orte", erklaerung: "Findet Läden, Lokale, Adressen und andere Orte auf der Karte.",
    angaben: [
      .init(name: "suche", erklaerung: "Was gesucht wird, zum Beispiel Apotheke"),
      .init(
        name: "bei", erklaerung: "Stadt oder Adresse. Weglassen für die Umgebung der Person.",
        pflicht: false),
    ])

  static let termine = Werkzeug(
    name: "termine", erklaerung: "Liest Termine aus dem Kalender der Person.",
    angaben: [
      .init(name: "von", erklaerung: "Erster Tag, JJJJ-MM-TT"),
      .init(name: "bis", erklaerung: "Letzter Tag, JJJJ-MM-TT", pflicht: false),
    ])

  static let terminAnlegen = Werkzeug(
    name: "termin_anlegen",
    erklaerung: "Schlägt einen neuen Termin vor. Die Person bestätigt ihn selbst.",
    angaben: [
      .init(name: "titel", erklaerung: "Name des Termins"),
      .init(name: "beginn", erklaerung: "JJJJ-MM-TT HH:MM, ganztägig ohne Uhrzeit"),
      .init(name: "ende", erklaerung: "JJJJ-MM-TT HH:MM", pflicht: false),
      .init(name: "ort", erklaerung: "Wo", pflicht: false),
    ])

  static let erinnerungen = Werkzeug(
    name: "erinnerungen", erklaerung: "Liest offene Erinnerungen der Person.")

  static let erinnerungAnlegen = Werkzeug(
    name: "erinnerung_anlegen",
    erklaerung: "Schlägt eine neue Erinnerung vor. Die Person bestätigt sie selbst.",
    angaben: [
      .init(name: "titel", erklaerung: "Woran erinnert werden soll"),
      .init(name: "zeit", erklaerung: "JJJJ-MM-TT HH:MM", pflicht: false),
    ])

  static let merken = Werkzeug(
    name: "merken",
    erklaerung:
      "Speichert etwas Dauerhaftes über die Person für spätere Chats, zum Beispiel Name, Beruf, Familie oder Vorlieben.",
    angaben: [.init(name: "text", erklaerung: "Ein kurzer Satz, zum Beispiel: Wohnt in Kiel")])

  static let vergessen = Werkzeug(
    name: "vergessen", erklaerung: "Löscht etwas Gemerktes, wenn die Person das will oder es nicht mehr stimmt.",
    angaben: [.init(name: "nummer", art: .zahl, erklaerung: "Nummer aus der Liste")])

  static let chatsSuchen = Werkzeug(
    name: "chats_suchen", erklaerung: "Sucht in früheren Chats mit dieser Person.",
    angaben: [.init(name: "begriff", erklaerung: "Stichwörter, zum Beispiel: Urlaub Italien")])

  static let datei = Werkzeug(
    name: "datei_lesen",
    erklaerung: "Liest weitere Stellen aus einer angehängten Datei, von der im Chat nur der Anfang steht.",
    angaben: [
      .init(name: "name", erklaerung: "Name der Datei"),
      .init(name: "suche", erklaerung: "Wonach in der Datei gesucht wird"),
    ])
}
