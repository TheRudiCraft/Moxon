# Plan: andere Chats ansehen und Erinnerungen (gebaut am 30.12.2026, die Chats als ein Werkzeug statt zwei)

Beides passt in das, was schon da ist: Werkzeuge, die die KI selbst aufruft (`App/Plugins`,
`App/Kern/Werkzeugliste.swift`). Der Antrieb muss dafür nicht geändert werden.

## Andere Chats ansehen
- Zwei Werkzeuge in einem Plugin: `chats_suchen(begriff)` liefert Titel, Datum und Fundstelle,
  `chat_lesen(nummer)` liefert einen Ausschnitt.
- Die Daten liegen schon im Archiv (`App/Kern/Unterhaltung.swift`). Private Chats tauchen nie auf,
  sie werden ja nicht gespeichert.
- Das Ergebnis muss kurz sein (etwa 1.000 bis 2.000 Token), sonst frisst es den Kontext.

## Erinnerungen
- Eine kleine Datei auf dem iPhone: je Eintrag Text, Datum, Herkunft (welcher Chat).
- Werkzeuge `merken(text)` und `vergessen(nummer)`.
- Die Einträge stehen am Ende der Anweisung, mit fester Obergrenze (etwa 800 Token). Ändern sie sich,
  wird der Chat einmal ganz neu gelesen, weil sich der Anfang ändert. Deshalb erst beim nächsten
  neuen Chat oder nach längerer Pause übernehmen.
- Der Nutzer sieht alles auf einer eigenen Seite und kann löschen oder alles abschalten.

## Schon beachtet
- Werkzeugaufrufe gehen jetzt auch mit llama.cpp.
- `Gedaechtnis.behalten` rechnet alles, was in `Gedaechtnis.schaetzung(vorspann:)` steht, vom Platz ab.
  Die Erinnerungen gehören dort hinein.
