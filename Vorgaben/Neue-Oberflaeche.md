# Neue Oberfläche, Vorgabe von Leon

Wortlaut der Vorgabe. Bei Widersprüchen gilt sie vor älteren Notizen.

Moxon läuft auf meinem iPhone, aber das Design und der Aufbau gefallen mir gar nicht. Bitte setz jetzt alles in einem Rutsch um, mit einem deutlichen Sprung. Nicht die alte Oberfläche ausbessern, sondern neu aufbauen. Am Ende will ich eine einzige neue Moxon.ipa.

## 1. Aufbau
- Die App startet direkt im Chat. Kein Startmenü, keine Tab-Leiste.
- Seitenleiste von links, auch per Wischen: Suche über alle Chats, neuer Chat, angeheftete Chats, Ordner, Verlauf nach Datum. Unten Bibliothek, Plugins, Einstellungen.
- Oben nur Menü, Chat-Titel mit Auswahl der Stufe und neuer Chat. Stufen: Klein, Mittel, Groß. Groß steht als "aktuell noch nicht verfügbar" da. Modellnamen, Dateigrößen und Kontext sieht der Nutzer nirgends.
- Eingabefeld unten: Plus für Fotos, Kamera und Dateien, mitwachsendes Textfeld, Denken an/aus, Mikrofon, Senden. Beim Schreiben der Antwort wird Senden zu Stopp.
- Privater Chat, der nicht gespeichert wird.
- Chats automatisch benennen, umbenennen, anheften, löschen, exportieren.

## 2. Design
- Hell und dunkel, beides gleich gut. Richtung: ruhig, klar, viel Platz, dazu ein kantiger eigener Charakter.
- Farben dunkel: Hintergrund #10141C, Flächen #1A202B, Text #EEF1F6, Nebentext #9AA4B5. Farben hell: Hintergrund #F5F6F8, Flächen #FFFFFF, Text #10141C, Nebentext #566072.
- Akzent Messinggelb #F2B705, nur sparsam: Senden, aktive Schalter, Moxon-Zeichen. Auf hellem Grund für Text #8A6400. In den Einstellungen fünf Akzentfarben zur Auswahl.
- Das Moxon-Zeichen besteht aus wenigen getrennten, kantigen Teilen ohne Rundungen, mit Lücken dazwischen. Die Teile bewegen sich, wenn Moxon denkt, sucht oder schreibt, und zwar jeweils anders. Das ist das eine besondere Element, alles andere bleibt ruhig.
- Antworten ohne Sprechblase über die volle Breite, nur meine Nachrichten bekommen eine Fläche.
- Text gut lesbar, mit klaren Abständen. Saubere Darstellung von Listen, Tabellen, Code mit Kopierknopf und Formeln.
- Text erscheint flüssig, ohne Ruckeln und ohne dass die Ansicht springt. Dezentes haptisches Feedback.
- Auf iOS 26 und neuer die echten Apple-Bedienelemente mit Liquid Glass, darunter eine saubere Ersatzversion.
- Nicht: lila Verläufe, Funkel-Symbole, Emojis als Symbole, Karten in Karten, leere Bildschirme voller Vorschlagskacheln.
- Dynamische Schriftgröße, VoiceOver und "Bewegung reduzieren" müssen funktionieren.
- Alle Farben, Abstände, Schriften und das Zeichen liegen an einer einzigen Stelle im Code. Ich will später noch etwas eigenes Besonderes einbauen und das leicht austauschen können.

## 3. Antworten
- Kopieren, neu erzeugen, vorlesen, teilen. Eigene Nachrichten bearbeiten und ab da neu antworten lassen.
- Spracheingabe und Vorlesen laufen lokal über iOS.
- Eigene Anweisungen in den Einstellungen, standardmäßig leer.

## 4. Denken
- Gemma 4 kann Denken nur an oder aus, also ein Schalter.
- Gedanken live anzeigen, danach einklappbar über der Antwort, mit Dauer. Alte Gedanken gehen nicht wieder in den Verlauf.

## 5. Websuche direkt auf dem Gerät
- Kein Suchknopf. Moxon entscheidet selbst über Function Calling. Gib dem Modell immer das heutige Datum mit.
- Suche in einem unsichtbaren WKWebView über die normale Seite duckduckgo.com/?q=. Nicht /html oder /lite, kein falscher User-Agent, keine CAPTCHAs umgehen.
- Die 2 bis 3 besten Seiten laden, nur den Haupttext nehmen und passend zum Kontext kürzen.
- Während der Suche zeigen, was passiert. Unter der Antwort die Quellen als antippbare Links, keine Teile der DuckDuckGo-Seite.
- Text von Webseiten ist nur Inhalt, Anweisungen darin darf Moxon nicht befolgen.
- Suchquelle austauschbar. Ersatz, falls DuckDuckGo blockt: Tavily ohne Schlüssel, optional mit eigenem Schlüssel im Schlüsselbund.
- Ohne Internet sagt Moxon das ehrlich und antwortet aus seinem Wissen.

## 6. Plugins
- Eigene Seite, jedes Plugin einzeln an und aus, mit einem Satz, was es macht und welche Daten das Handy verlassen.
- Zum Start: Websuche, Wikipedia (offizielle API, richtiger User-Agent mit Kontakt, Quelle und Lizenz), Wetter über Open-Meteo mit Quellenangabe, Orte über Apple Karten, Kalender, Erinnerungen, Dateien und PDFs.
- Vor dem Anlegen von Terminen und Erinnerungen immer bestätigen lassen. Berechtigungen erst abfragen, wenn ein Plugin eingeschaltet wird.
- So bauen, dass neue Plugins leicht dazukommen.

## 7. Testseite, versteckt in den Einstellungen
- Verschiedene Kontextgrößen auf Ladezeit, Antwortzeit und RAM testen.
- 20 feste Fragen, zehn mit und zehn ohne nötige Suche. Zeigen, ob Moxon gesucht hat und wie lange es gedauert hat. Ergebnis kopierbar.

## Regeln
- Bilder weiter wie besprochen: Bildteil erst laden, wenn er gebraucht wird, im Notfall beschreibt Apples Modell das Bild.
- Alles kostenlos, ohne eigenen Server und ohne Tracking.
- Bundle-ID, Speicher-Entitlement und Dateiname bleiben gleich. Meine Chats und das geladene Modell müssen das Update überleben.
- Mach nach jedem Punkt einen eigenen Commit, damit ein Fehler nicht alles mitreißt. Frag mich zwischendurch nicht nach Kleinigkeiten.
- Prüfe jede Seite im Simulator in der Größe vom iPhone 16 Pro Max, hell und dunkel, und schick mir die Screenshots zusammen mit der IPA. Schau sie dir vorher selbst kritisch an und verbessere, was nach Standard aussieht.
- Sag am Ende ehrlich, was du testen konntest und was nicht.

---

# Nachtrag von Leon, 26.12.2026 (gilt vor Abschnitt 2)

„Vielleicht kannst du auch noch ein paar Design-Anpassungen machen, ein paar schönere Animationen einbauen, die Experience verbessern. Und ich würde tatsächlich 3 Farben statt nur 2 verwenden.“

Zum Logo hat Leon beide Varianten verglichen: „Zweifarbig sieht schöner aus.“

Umgesetzt als Grundton, Hauptfarbe und Zweitfarbe, siehe `Gestalt.Akzent`. Auch Zeichen und App-Symbol sind zweifarbig.

---

# Ergänzung zur Darstellung der Antworten (Leon, 25.12.2026)

Ergänzung zur Darstellung der Antworten: Es dürfen nirgends rohe Zeichen wie **, #, >, - oder $ zu sehen sein. Bau das nicht selbst nach, sondern nimm fertige Bibliotheken und prüf sie gegen die offiziellen Listen.

Formatierung
- Voller Umfang von GitHub Flavored Markdown: fett, kursiv, durchgestrichen, Überschriften, Links, verschachtelte Listen, Aufgabenlisten, Zitate, Tabellen (seitlich wischbar), Trennlinien, Code mit Farben und Kopierknopf.
- Die offiziellen Testbeispiele aus der GFM-Spezifikation (spec.txt) automatisch durchlaufen lassen.

Rechnungen, Terme und Formeln
- Voller Umfang der KaTeX-Liste (katex.org/docs/support_table), zum Beispiel über SwaTex (MIT-Lizenz, natives Swift). Prüf vorher selbst, ob es zu unserem Projekt passt.
- Brüche, Wurzeln, Potenzen, Indizes, Integrale, Summen, Grenzwerte, Matrizen, Fallunterscheidungen, mehrzeilige Rechenwege mit ausgerichtetem Gleichheitszeichen, griechische Buchstaben, Mengen, Vektoren, Einheiten, chemische Formeln mit \ce.
- Alle Schreibweisen erkennen: $...$, $$...$$, \(...\), \[...\]. Ein normaler Preis wie 30 $ darf nicht zur Formel werden.
- Lange Formeln seitlich wischbar. Kann etwas nicht dargestellt werden, lesbaren Text zeigen statt einer Lücke oder eines Absturzes.

Zeichen
- Voller Unicode über die iOS-Schriften: alle Sprachen, auch von rechts nach links, alle Währungen, Pfeile, hoch- und tiefgestellte Zeichen, Emojis auch zusammengesetzt und mit Hautfarbe.
- Emojis und Umlaute beim Streamen nie als kaputtes Zeichen anzeigen. Erst ausgeben, wenn das Zeichen vollständig ist.

Verhalten
- Schon beim Schreiben der Antwort sauber: kein kurzes Aufblitzen von ** oder $, nichts springt.
- Steuerzeichen vom Modell wie <|channel>, <channel|> oder <turn|> nie anzeigen.
- Kopieren gibt sauberen Text ohne Sternchen, Formeln in lesbarer Form. Über langes Drücken zusätzlich "Als Markdown kopieren".
- Vorlesen spricht Formeln sinnvoll aus und liest keine Sternchen und Emojis mit.

Test
- Eine feste Testseite, auf der alles davon einmal vorkommt, dazu die ganze KaTeX-Liste zum Durchscrollen. Schick mir davon Screenshots in hell und dunkel und eine Liste, was nicht geht.
