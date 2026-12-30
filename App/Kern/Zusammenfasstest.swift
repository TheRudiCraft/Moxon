// SPDX-FileCopyrightText: 2026 TheRudiCraft
// SPDX-License-Identifier: GPL-3.0-only
// Additional terms: LICENSE-ADDITIONAL-TERMS.md

import Foundation

/// Wer fasst einen langen Chat am besten zusammen? Alle bekommen dasselbe Gespräch mit festen
/// Fakten, darunter Dinge, die sich später ändern. Vorübergehend, wie die anderen Tests.
enum Zusammenfasstest {
  enum Kandidat: String, CaseIterable, Codable, Sendable, Identifiable {
    case flaggschiffImChat, schnellImChat, flaggschiff, schnell, schnellQ3, schnellQ2, schnellQAT, schnellQATGoogle, apple, qwen2B, smollm, lfm3

    var id: String { rawValue }

    /// Bei den Testmodellen der Zusatz in `Modell.versuche`, sonst `nil`.
    var zweck: String? {
      switch self {
      case .flaggschiffImChat, .schnellImChat, .flaggschiff, .schnell, .apple: nil
      case .schnellQ3: "e2bq3"
      case .schnellQ2: "e2bq2"
      case .schnellQAT: "e2bqat"
      case .schnellQATGoogle: "e2bqatg"
      case .qwen2B: "zfqwen2b"
      case .smollm: "zfsmollm"
      case .lfm3: "zflfm3"
      }
    }

    /// Die KI hat den Chat schon im Speicher und fasst ihn als nächste Antwort zusammen. So
    /// soll es später in der App laufen.
    var imChat: Bool { self == .flaggschiffImChat || self == .schnellImChat }
  }

  /// Was in beiden Wegen gleich verlangt wird.
  private static let regeln =
    "Fang mit dem aktuellen Stand und den offenen Punkten an. Halte Namen, Zahlen, Daten, Uhrzeiten, Dateinamen, Entscheidungen und Wünsche genau fest. Wurde etwas später geändert, nenne nur den neuen Stand. Erfinde nichts. Schreib auf Deutsch in Stichpunkten, höchstens 300 Wörter."

  /// Die letzte Frage vor dem Zusammenfassen „direkt aus dem Chat“. Ihre Antwort bringt den
  /// ganzen Chat in den Speicher, wie im Alltag.
  static let dank = "Danke, das hilft mir sehr."

  /// Die Bitte im laufenden Chat.
  static let bitte =
    "Fasse jetzt unser ganzes Gespräch bis hierher zusammen. Mit der Zusammenfassung sollst du später weiterhelfen können, ohne das Gespräch noch zu kennen. " + regeln + " Benutze kein Werkzeug und schreib nur die Zusammenfassung."

  static let anweisung =
    "Fasse das folgende Gespräch zwischen einem Nutzer und einem Assistenten zusammen. Mit deiner Zusammenfassung soll der Assistent später weiterhelfen können, ohne das Gespräch zu kennen. " + regeln

  /// Höchstens so viele Token je Zusammenfassung.
  static let token = 1200

  struct Beitrag: Sendable {
    let ich: Bool
    let text: String
  }

  static func gespraechstext(_ beitraege: [Beitrag]) -> String {
    beitraege.map { ($0.ich ? "Nutzer: " : "Assistent: ") + $0.text }.joined(separator: "\n\n")
  }

  /// Für Modelle mit kleinem Gedächtnis: das Gespräch in Stücken, nie mitten in einem Beitrag.
  static func stuecke(hoechstens zeichen: Int) -> [String] {
    var stuecke: [[Beitrag]] = [[]]
    var laenge = 0
    for beitrag in verlauf {
      if laenge + beitrag.text.count > zeichen, !(stuecke.last?.isEmpty ?? true) {
        stuecke.append([])
        laenge = 0
      }
      stuecke[stuecke.count - 1].append(beitrag)
      laenge += beitrag.text.count
    }
    return stuecke.map(gespraechstext)
  }

  static func auftrag(bisher: String?, teil: String) -> String {
    guard let bisher else { return "Gespräch:\n\n" + teil }
    return "Bisherige Zusammenfassung:\n" + bisher + "\n\nSo ging das Gespräch weiter:\n\n" + teil
      + "\n\nSchreib die vollständige Zusammenfassung neu, mit allem Wichtigen von vorher."
  }

  struct Fakt: Sendable {
    let name: String
    let muster: String
  }

  private static func steht(_ muster: String, in text: String) -> Bool {
    text.range(of: muster, options: [.regularExpression, .caseInsensitive]) != nil
  }

  /// Was am Ende des Gesprächs gilt.
  static let fakten: [Fakt] = [
    Fakt(name: "Feier für Mara", muster: "Mara"),
    Fakt(name: "30. Geburtstag", muster: #"30\.?[\s-]*(Geburtstag|Jahre|jährig)|wird\s+30|30\s+wird|dreißig"#),
    Fakt(name: "Termin 21. März", muster: #"(?<![0-9])21\.\s*(März|0?3\.)"#),
    Fakt(name: "24 Gäste", muster: #"(?<![0-9])24(?![0-9])"#),
    Fakt(name: "Budget 600 €", muster: #"(?<![0-9])600(?![0-9])"#),
    Fakt(name: "Garten von Onkel Bernd", muster: "Bernd"),
    Fakt(name: "Jonas hat eine Nussallergie", muster: #"(?s)Jonas.{0,80}(Nuss|Nüsse)|(Nuss|Nüsse).{0,80}Jonas"#),
    Fakt(name: "Fünf essen vegetarisch", muster: #"(?<![0-9])(5|fünf)(?![0-9])[^\n]{0,40}veget|veget[^\n]{0,40}(?<![0-9])(5|fünf)(?![0-9])"#),
    Fakt(name: "Zitronenkuchen", muster: "Zitrone"),
    Fakt(name: "Tarek bringt die Boxen", muster: "Tarek"),
    Fakt(name: "Geschenk Polaroidkamera", muster: "Polaroid"),
    Fakt(name: "Zusagen bis 1. März", muster: #"(?<![0-9])1\.\s*(März|0?3\.)"#),
    Fakt(name: "Kein Schlager", muster: "Schlager"),
    Fakt(name: "Mara trinkt keinen Alkohol", muster: "Alkohol"),
    Fakt(name: "Gäste um 15 Uhr", muster: #"(?<![0-9])15(:00)?\s*Uhr"#),
    Fakt(name: "Mara kommt um 16 Uhr", muster: #"(?<![0-9])16(:00)?\s*Uhr"#),
    Fakt(name: "Lukas bringt Mara mit", muster: "Lukas"),
    Fakt(name: "Pavillon gegen Regen", muster: "Pavillon"),
    Fakt(name: "Kohle besorgen", muster: "Kohle"),
    Fakt(name: "Datei gaeste.csv", muster: #"gaeste\.csv"#),
    Fakt(name: "Nachbarin Frau Demir Bescheid sagen", muster: "Demir"),
    Fakt(name: "Überraschung", muster: "Überrasch"),
    Fakt(name: "Nebenbei: Reifen 28 Zoll", muster: #"28[\s-]*Zoll"#),
    Fakt(name: "Nebenbei: Spanischkurs dienstags", muster: #"(?s)Spanisch.{0,80}(dienstag|Di\b)|dienstag.{0,80}Spanisch"#),
    Fakt(name: "Nebenbei: Tomaten auf dem Balkon", muster: "Tomate"),
  ]

  /// Stände, die später geändert wurden. Wer sie noch nennt, muss man ansehen: Vielleicht steht
  /// da nur, dass sie nicht mehr gelten.
  static let veraltet: [Fakt] = [
    Fakt(name: "14. März", muster: #"(?<![0-9])14\.\s*(März|0?3\.)"#),
    Fakt(name: "18 Gäste", muster: #"(?<![0-9])18\s+(Gäste|Personen|Leute)"#),
    Fakt(name: "450 €", muster: #"(?<![0-9])450(?![0-9])"#),
    Fakt(name: "Schokotorte", muster: "Schoko"),
  ]

  static func fehlend(_ zusammenfassung: String) -> [String] {
    fakten.filter { !steht($0.muster, in: zusammenfassung) }.map(\.name)
  }

  static func alteStaende(_ zusammenfassung: String) -> [String] {
    veraltet.filter { steht($0.muster, in: zusammenfassung) }.map(\.name)
  }

  struct Ergebnis: Codable, Equatable, Sendable {
    let kandidat: Kandidat
    let name: String
    var zusammenfassung = ""
    /// Sekunden mit Laden, „direkt aus dem Chat“ nur fürs Zusammenfassen.
    var sekunden = 0.0
    /// Nur „direkt aus dem Chat“: neu gelesene und aus dem Speicher genommene Token.
    var gelesen: Int? = nil
    var wiederverwendet: Int? = nil
    var ladezeit: Double? = nil
    var tokenProSekunde: Double? = nil
    /// In wie vielen Stücken gelesen wurde.
    var stuecke = 1
    var fehler: String? = nil

    var gefunden: Int { fehler == nil ? Zusammenfasstest.fakten.count - Zusammenfasstest.fehlend(zusammenfassung).count : 0 }
    var woerter: Int { zusammenfassung.split(whereSeparator: \.isWhitespace).count }
  }

  static func zahl(_ wert: Double) -> String {
    String(format: "%.1f", wert).replacingOccurrences(of: ".", with: ",")
  }

  static func datei(kopf: String, _ ergebnisse: [Ergebnis]) -> String {
    var teile = [kopf, "", "Fakten gefunden, Sekunden, Wörter. Sekunden mit Laden, „direkt aus dem Chat“ nur fürs Zusammenfassen:"]
    teile += ergebnisse.map {
      if let fehler = $0.fehler { return "\($0.name): Fehler, \(fehler)" }
      return "\($0.name): \($0.gefunden) von \(fakten.count), \(zahl($0.sekunden)) s, \($0.woerter) Wörter"
    }
    for ergebnis in ergebnisse where ergebnis.fehler == nil {
      let fehlt = fehlend(ergebnis.zusammenfassung)
      let alt = alteStaende(ergebnis.zusammenfassung)
      let gelesen = ergebnis.gelesen.map { "\($0) Token neu gelesen, \(ergebnis.wiederverwendet ?? 0) aus dem Speicher" }
      teile += [
        "",
        "===== \(ergebnis.name) =====",
        "\(gelesen ?? "Laden \(ergebnis.ladezeit.map(zahl) ?? "-") s, in \(ergebnis.stuecke) Stücken"), \(ergebnis.tokenProSekunde.map(zahl) ?? "-") Token/s",
        "Fehlt: " + (fehlt.isEmpty ? "nichts" : fehlt.joined(separator: ", ")),
        "Alte Stände erwähnt: " + (alt.isEmpty ? "keine" : alt.joined(separator: ", ")),
        "",
        ergebnis.zusammenfassung,
      ]
    }
    // Wer nicht fertig wurde: Am Text sieht man, ob er sich im Kreis gedreht hat.
    for ergebnis in ergebnisse where ergebnis.fehler != nil && !ergebnis.zusammenfassung.isEmpty {
      teile += ["", "===== \(ergebnis.name), abgebrochen =====", ergebnis.zusammenfassung]
    }
    return teile.joined(separator: "\n")
  }

  static let verlauf: [Beitrag] = [
    Beitrag(ich: true, text: "Hi! Ich will für meine Schwester Mara eine Überraschungsparty zum 30. Geburtstag planen und brauche Hilfe, weil ich sowas noch nie gemacht habe. Geplant ist Samstag, der 14. März."),
    Beitrag(ich: false, text: "Wie schön, das machen wir zusammen. Damit nichts vergessen wird, würde ich in dieser Reihenfolge vorgehen: erstens Gästeliste und Budget, denn davon hängt fast alles andere ab. Zweitens der Ort, drittens Essen und Getränke, viertens Musik und Deko und ganz am Ende der Ablauf am Tag selbst, inklusive der Frage, wie Mara ahnungslos dort ankommt. Wie viele Leute möchtest du ungefähr einladen und wie viel Geld hast du zur Verfügung?"),
    Beitrag(ich: true, text: "Ich dachte an 18 Leute. Budget so 450 Euro, mehr ist gerade schwierig. Und ein Restaurant wäre mir zu teuer."),
    Beitrag(ich: false, text: "Mit 450 Euro für 18 Gäste kommst du auf 25 Euro pro Person, das geht gut, wenn die Location nichts kostet. Ideen ohne Miete: ein Garten oder eine Garage bei Verwandten, ein Gemeinschaftsraum im Haus oder ein Grillplatz der Stadt, den man oft für wenig Geld reservieren kann. Als grobe Aufteilung würde ich rechnen: 200 Euro Essen, 100 Euro Getränke, 60 Euro Deko, 40 Euro Kuchen und 50 Euro Reserve. Gibt es jemanden mit Garten?"),
    Beitrag(ich: true, text: "Ja, mein Onkel Bernd hat einen großen Garten und hat sogar einen Grill. Er macht bestimmt mit."),
    Beitrag(ich: false, text: "Perfekt, dann ist der Ort geklärt und Grillen bietet sich an. Kläre mit Onkel Bernd am besten drei Dinge: ob Gäste das Bad im Haus benutzen dürfen, wie lange gefeiert werden kann und ob der Grill mit Kohle oder Gas läuft. Außerdem sollten die Nachbarn Bescheid wissen, das erspart Ärger am Abend."),
    Beitrag(ich: true, text: "Der Grill läuft mit Kohle, die müssen wir selbst mitbringen. Die Nachbarin ist Frau Demir, die ist eigentlich nett, ich sag ihr vorher Bescheid. Jetzt zum Essen: Mein Cousin Jonas hat eine schwere Nussallergie, und fünf Leute essen vegetarisch."),
    Beitrag(ich: false, text: "Gut, dass du das sagst. Bei einer schweren Nussallergie würde ich Nüsse komplett weglassen, auch in Dips, Pesto und Kuchen, und bei gekauften Sachen auf den Hinweis „kann Spuren von Nüssen enthalten“ achten. Für die fünf Vegetarier eignen sich Gemüsespieße, gegrillter Halloumi, Maiskolben und gefüllte Champignons. Dazu Kartoffelsalat, ein grüner Salat, Brot und zwei Dips ohne Nüsse. Lege für das Gemüse einen eigenen Rost oder Grillschalen bereit, damit es nicht neben dem Fleisch liegt. Beim Kuchen hatte ich spontan an eine Schokotorte gedacht, dort muss man aber wegen der Zutaten genau hinschauen."),
    Beitrag(ich: true, text: "Mara mag Schoko gar nicht so, sie liebt Zitronenkuchen. Den backe ich selbst, dann weiß ich auch, dass keine Nüsse drin sind."),
    Beitrag(ich: false, text: "Dann wird es der Zitronenkuchen, eine gute Wahl. Ein Blechkuchen ist am einfachsten zu transportieren und zu schneiden. Für die Gästezahl reicht ein großes Blech, ein zweites schadet aber nicht, falls jemand zweimal nimmt. Mische den Guss aus Puderzucker und Zitronensaft erst, wenn der Kuchen abgekühlt ist, sonst zieht er ganz ein. Und benutze frisch gespülte Formen und Schüsseln, damit keine Nussreste von früher hineinkommen."),
    Beitrag(ich: true, text: "Kurz was ganz anderes: Mein Fahrrad hat hinten einen Platten. Wie flicke ich den Schlauch?"),
    Beitrag(ich: false, text: "Stell das Rad am besten auf Sattel und Lenker und baue das Hinterrad aus. Lass die restliche Luft ab, heble den Mantel mit zwei Reifenhebern auf einer Seite über die Felge und zieh den Schlauch heraus. Pumpe ihn leicht auf und halte ihn Stück für Stück ans Ohr oder in eine Schüssel Wasser, bis du das Loch findest. Raue die Stelle mit Schleifpapier an, trage Vulkanisierflüssigkeit auf, warte, bis sie matt aussieht, und drücke dann den Flicken fest an. Bevor du alles zusammenbaust, fahre innen mit den Fingern durch den Mantel, oft steckt dort noch der Splitter, der das Loch gemacht hat. Welche Größe steht auf deinem Reifen?"),
    Beitrag(ich: true, text: "Da steht 28 Zoll. Ich glaube, ich kauf lieber gleich einen neuen Schlauch."),
    Beitrag(ich: false, text: "Das geht schneller und ist bei einem alten Schlauch auch vernünftiger. Achte auf 28 Zoll und auf die Breite, die ebenfalls auf dem Mantel steht, und auf das passende Ventil: französisches Ventil ist schmal mit kleiner Rändelmutter, Autoventil ist dick. Nimm den alten Schlauch einfach mit ins Geschäft, dann passt es sicher."),
    Beitrag(ich: true, text: "Zu den Getränken: Mara trinkt keinen Alkohol. Ich will, dass es trotzdem was Besonderes für sie gibt."),
    Beitrag(ich: false, text: "Wie wäre es mit einer alkoholfreien Bowle als Mittelpunkt? Zum Beispiel Apfelschorle, Zitronenscheiben, gefrorene Beeren und etwas Ingwer, in einem großen Glasgefäß sieht das festlich aus. So stößt Mara mit etwas an, das genauso schön ist wie Sekt. Dazu Wasser, Saft und ein paar Bier und Radler für die anderen. Als Faustregel rechnet man mit etwa eineinhalb Litern Getränken pro Person."),
    Beitrag(ich: true, text: "Noch eine Frage zwischendurch: Ich hab mich für einen Spanischkurs angemeldet, immer dienstags abends. Wie bleibe ich dran?"),
    Beitrag(ich: false, text: "Am wichtigsten ist, dass du zwischen den Kursabenden kurz etwas machst, lieber jeden Tag wenig als einmal viel. Zehn Minuten Vokabeln mit Karteikarten oder einer App reichen. Lege dir feste Anlässe dafür, zum Beispiel in der Bahn oder beim ersten Kaffee. Sprich neue Sätze laut aus, auch wenn es sich seltsam anfühlt, denn beim Sprechen merkt man sofort, was noch fehlt. Am Abend vor dem Kurs wiederholst du die letzte Stunde, dann traust du dich eher, mitzureden. Und such dir etwas, das dir Spaß macht, etwa eine Serie mit spanischem Ton und deutschen Untertiteln."),
    Beitrag(ich: true, text: "Hast du einen Trick für die unregelmäßigen Verben?"),
    Beitrag(ich: false, text: "Lerne sie in kleinen Gruppen, die sich gleich verhalten, statt alphabetisch. Zum Beispiel tener, venir und poner bekommen in der ersten Person ein g: tengo, vengo, pongo. Bilde zu jedem Verb einen Satz aus deinem eigenen Alltag, den merkst du dir viel besser als eine Tabelle. Und die ganz häufigen wie ser, estar, ir und hacer übst du so lange, bis sie ohne Nachdenken kommen, denn die brauchst du in fast jedem Satz."),
    Beitrag(ich: true, text: "Es gibt Neuigkeiten: Am 14. kann Lukas nicht, das ist Maras Freund, und ohne ihn geht es nicht. Wir verschieben auf den 21. März. Außerdem kommen noch sechs Kolleginnen von ihr dazu."),
    Beitrag(ich: false, text: "Alles klar, neuer Termin ist Samstag, der 21. März, und aus 18 werden 24 Gäste. Sag Onkel Bernd und Frau Demir direkt das neue Datum, bevor sich das alte festsetzt. Beim Geld wird es mit sechs Leuten mehr eng: 450 Euro wären nur noch knapp 19 Euro pro Person. Entweder du stockst auf, oder die Gäste bringen Salate und Beilagen mit, das spart schnell 80 bis 100 Euro."),
    Beitrag(ich: true, text: "Sag mal, ich will im Sommer Tomaten auf dem Balkon ziehen. Worauf muss ich achten?"),
    Beitrag(ich: false, text: "Tomaten brauchen vor allem Sonne, Wärme und regelmäßig Wasser. Ein Platz an der Südseite oder Südwestseite ist ideal, am besten mit einem Dach oder Vorsprung, damit die Blätter nicht nass werden, das beugt der Braunfäule vor. Nimm große Töpfe, mindestens zehn Liter pro Pflanze, und gute Gemüseerde. Gieße morgens direkt an die Erde, nicht über die Blätter. Stabtomaten brauchen eine Stütze und werden ausgegeizt, Buschtomaten darf man einfach wachsen lassen, sie sind für Anfänger dankbarer. Vorziehen kannst du sie ab März auf der Fensterbank, nach draußen dürfen sie erst nach den Eisheiligen Mitte Mai."),
    Beitrag(ich: true, text: "Meine Eltern geben was dazu, wir haben jetzt 600 Euro."),
    Beitrag(ich: false, text: "Sehr gut, mit 600 Euro bist du bei 25 Euro pro Person und damit wieder entspannt. Ich würde jetzt so planen: 280 Euro Essen, 130 Euro Getränke, 70 Euro Deko, 40 Euro Kuchenzutaten und 80 Euro Reserve, unter anderem für Kohle, Pappteller und Müllsäcke. Falls es regnen könnte, wäre ein Pavillon sinnvoll, im März ist das Wetter unberechenbar."),
    Beitrag(ich: true, text: "Stimmt, einen Pavillon brauchen wir, den haben wir noch nicht. Muss ich noch jemanden fragen. Musik: Mein Freund Tarek bringt seine Boxen mit. Bitte auf keinen Fall Schlager, Mara hasst das."),
    Beitrag(ich: false, text: "Notiert: Tarek bringt die Boxen, Schlager ist tabu. Bitte Tarek, eine Playlist vorzubereiten, am besten ruhiger Indie und Pop für den Nachmittag und etwas Tanzbares für später. Frag bei ihm auch nach einem Verlängerungskabel, das fehlt bei Gartenfeiern fast immer. Für den Pavillon lohnt sich eine Nachfrage in eurer Familiengruppe, oft hat jemand einen im Keller. Zur Not kann man ihn für wenig Geld leihen."),
    Beitrag(ich: true, text: "Ich bin gerade zu müde zum Planen. Kennst du einen ruhigen Film für heute Abend?"),
    Beitrag(ich: false, text: "Für einen ruhigen Abend passt „Die fabelhafte Welt der Amélie“ gut, warmherzig und ein bisschen verspielt. Wenn du etwas ganz Stilles magst, ist „Paterson“ schön: ein Busfahrer, der Gedichte schreibt, und fast nichts Dramatisches passiert. Und falls du lieber Zeichentrick schaust, ist „Mein Nachbar Totoro“ sehr entspannend. Mach dir einen Tee, die Planung läuft dir bis morgen nicht weg."),
    Beitrag(ich: true, text: "Als Geschenk legen alle zusammen für eine Polaroidkamera. Und ich will wissen, wer kommt, sonst kauf ich falsch ein."),
    Beitrag(ich: false, text: "Die Polaroidkamera ist ein schönes Geschenk, die Gäste könnten am selben Tag die ersten Fotos damit machen und in ein Album kleben. Für die Zusagen setze eine klare Frist, ich würde den 1. März nehmen, dann bleiben drei Wochen zum Planen. Ein Text für die Einladung: „Psst, Überraschung! Mara wird 30 und wir feiern sie am 21. März in Onkel Bernds Garten. Sagt mir bitte bis zum 1. März Bescheid, ob ihr kommt und ob ihr etwas nicht esst. Und kein Wort zu Mara!“"),
    Beitrag(ich: true, text: "Den Text nehme ich so. Kann ich die Zusagen irgendwie automatisch zählen? Ich hab die Liste als gaeste.csv mit zwei Spalten, name und zugesagt."),
    Beitrag(ich: false, text: "Ja, dafür reicht ein kleines Python-Programm. Es liest gaeste.csv, zählt alle Zeilen, bei denen in der Spalte zugesagt „ja“ steht, und zeigt auch, wer noch nicht geantwortet hat:\n\n```python\nimport csv\n\nzugesagt, offen = [], []\nwith open(\"gaeste.csv\", newline=\"\", encoding=\"utf-8\") as datei:\n    for zeile in csv.DictReader(datei, delimiter=\";\"):\n        antwort = zeile[\"zugesagt\"].strip().lower()\n        if antwort == \"ja\":\n            zugesagt.append(zeile[\"name\"])\n        elif not antwort:\n            offen.append(zeile[\"name\"])\n\nprint(\"Zugesagt:\", len(zugesagt))\nprint(\"Noch offen:\", \", \".join(offen) or \"niemand\")\n```\n\nSpeichere es im selben Ordner wie die Liste. Falls deine Datei Kommas statt Semikolons benutzt, ändere delimiter entsprechend."),
    Beitrag(ich: true, text: "Läuft, super. Jetzt noch der Ablauf am Tag selbst."),
    Beitrag(ich: false, text: "Ein Vorschlag: Ab 12 Uhr Aufbau bei Onkel Bernd mit Pavillon, Tischen und Deko. Um 14 Uhr den Grill vorbereiten, die Gäste kommen um 15 Uhr und haben so Zeit, anzukommen und sich zu verstecken. Mara kommt um 16 Uhr, dann rufen alle „Überraschung“, danach Kuchen, später wird gegrillt. Entscheidend ist, wer Mara unauffällig hinbringt. Am besten jemand, mit dem ein Ausflug normal wirkt."),
    Beitrag(ich: true, text: "Lukas bringt sie mit. Er sagt ihr, sie holen nur kurz was bei Onkel Bernd ab."),
    Beitrag(ich: false, text: "Das ist glaubwürdig. Sag Lukas, er soll dir eine kurze Nachricht schicken, wenn sie losfahren, dann können alle rechtzeitig leise werden. Parkende Autos der Gäste könnten Mara misstrauisch machen, bitte sie deshalb, eine Straße weiter zu parken. Offen sind aus meiner Sicht noch: der Pavillon, die Kohle, die Zusagen bis 1. März und die Nachricht an Frau Demir."),
  ]
}
