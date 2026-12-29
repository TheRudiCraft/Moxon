# Moxon

An AI chat for the iPhone where the model runs on the phone itself.

**Status: early development.** [Deutsche Fassung weiter unten](#deutsch).

## What it is

Moxon is a chat app in the style of ChatGPT and Claude. The difference: the language model runs directly on the iPhone. It is free, there is no Moxon server, no account and no tracking.

The app is open source under the GPL-3.0. Own retrained models are planned and will have a separate, narrower license.

## Why it matters

Someone who writes about health, money, work or relationships may not want that text to end up on the servers of an AI provider. With a local model, the conversation is processed on the phone.

## What leaves your phone, and what does not

Your messages are answered by the model on your iPhone. Chats, photos and files are not sent to any AI service. There are no analytics and no tracking code.

Some features do use the network:

| Feature | What is sent | To whom | Default |
|---|---|---|---|
| Downloading a model (when you tap the button) | your IP address and which files you load | Hugging Face | only on request |
| Web search | search terms that the model writes based on your conversation | DuckDuckGo, or Tavily as a fallback | **on** |
| Reading web pages (search results, or a page you named) | a normal page request with your IP address; scripts of that page can run | the website | **on** |
| Wikipedia | the search term, plus app name, version and project address | Wikimedia | **on** |
| Weather | the place name | Open-Meteo | **on** |
| Places | the search term and a place or your approximate location | Apple Maps | off |

**Please note:** web search, Wikipedia and weather are switched on by default, and the model decides on its own when to use them. A search term can contain personal details from your conversation. For sensitive topics, switch these plugins off. This also applies to private chats: a private chat is not saved, but plugins still work in it.

Also good to know:

- Calendar and reminders are off by default. Moxon sends nothing itself, but entries you confirm are synced wherever your calendar syncs.
- Voice input uses on-device speech recognition only.
- Chats are stored on the phone. If iCloud Backup is enabled, they are part of your device backup. Downloaded models are excluded from the backup.
- Tapping a source link opens it in your browser.

## What works today

- Chat with streaming answers, stop, edit, regenerate, copy, share, read aloud
- Markdown, tables, highlighted code and math formulas
- Optional thinking mode with visible reasoning
- Two levels: Schnell (Gemma 4 E2B) and Flaggschiff (Gemma 4 E4B), both GGUF Q4_K_M via llama.cpp
- Photos, text files and PDFs as input, voice input
- Plugins: web search, Wikipedia, weather, places, calendar, reminders, files
- Saved chats, private chat, custom instructions
- Download or import of model files, verified by checksum
- A hidden test page with a llama.cpp comparison

**How tested:** chatting with the small model works on the test device (iPhone 16 Pro Max, iOS 27). Many newer features are tested on Linux and in the iOS simulator, where a stand-in replaces the AI, but not yet thoroughly on a real iPhone. The stability of the medium level is still being verified.

**Not there yet:** a large level, image generation, an App Store or TestFlight release.

## Small models: why now

There are only a few good small models today. They are getting better quickly, though, and when they do, the app should be ready. The AI engine sits behind a single interface and can be exchanged.

## What I learned while testing

Size alone says little. Format, compression, training and architecture matter just as much. Two examples from my own tests. This is a very small sample, not a benchmark:

- The heavily compressed mobile versions of Gemma 4 E2B and E4B made up words in German. The normal E2B did not.
- On a PC, Nemotron 3 Nano 4B solved a hard integral (after several attempts) that Gemma 4 E4B failed at.

## Planned

None of this exists yet.

- **Planned: cloud models** in addition to the local ones, with seamless switching. You will always see whether an answer comes from the phone or from the cloud, and nothing goes to the cloud unless you choose it. Local use stays free.
- **Planned: own retraining** for better reasoning, better German and thinking levels.

## Building it

The Xcode project is generated from `project.yml` with XcodeGen. On a Mac with Xcode 27: `xcodegen generate`, then build the `App` scheme. The GitHub workflow "IPA bauen" does the same and produces an IPA with a placeholder signature that can be installed with SideStore. The app needs the increased memory limit entitlement to load a model. The core logic has tests that run without an iPhone: `swift test`.

Code comments and project notes are written in German.

## License

- **App:** [GPL-3.0](LICENSE) with [additional terms](LICENSE-ADDITIONAL-TERMS.md) under section 7: keep the attribution, do not misrepresent the origin, mark modified versions, and do not use the name or logo "Moxon" for them.
- **Third-party components** (llama.cpp, libraries, fonts) keep their own licenses, see [Fremdlizenzen.txt](App/Texte/Fremdlizenzen.txt).
- **Gemma 4** is licensed by Google under Apache 2.0. The model files are not part of this repository; the app downloads them.
- **Own models (planned)** will not be under the GPL and will not live in this repository. Their license will be narrower: use only inside the official Moxon app. The app also works without them, with the public models.

## Contributions

Contributions are accepted only by prior agreement. Please open an issue before writing code; unrequested pull requests may be closed. Before anything is merged, the contributor has to agree in writing that TheRudiCraft may also distribute the contribution under other terms, including through Apple's App Store.

---

<a id="deutsch"></a>

# Moxon (Deutsch)

Ein KI-Chat fürs iPhone, bei dem das Modell auf dem Telefon selbst läuft.

**Stand: früh in Entwicklung.**

## Was es ist

Moxon ist ein Chat im Stil von ChatGPT und Claude. Der Unterschied: Das Sprachmodell läuft direkt auf dem iPhone. Die App ist kostenlos, es gibt keinen Moxon-Server, kein Konto und kein Tracking.

Die App ist Open Source unter der GPL-3.0. Eigene nachtrainierte Modelle sind geplant und bekommen eine eigene, engere Lizenz.

## Warum das wichtig ist

Wer über Gesundheit, Geld, Arbeit oder Beziehungen schreibt, will oft nicht, dass das auf den Servern eines KI-Anbieters landet. Bei einem lokalen Modell wird das Gespräch auf dem Telefon verarbeitet.

## Was das Gerät verlässt und was nicht

Deine Nachrichten beantwortet das Modell auf deinem iPhone. Chats, Fotos und Dateien gehen an keinen KI-Dienst. Es gibt keine Analyse und keinen Tracking-Code.

Einige Funktionen nutzen das Netz:

| Funktion | Was gesendet wird | An wen | Ab Werk |
|---|---|---|---|
| Modell laden (wenn du auf den Knopf tippst) | deine IP-Adresse und welche Dateien du lädst | Hugging Face | nur auf Wunsch |
| Websuche | Suchbegriffe, die das Modell aus deinem Gespräch formuliert | DuckDuckGo, ersatzweise Tavily | **an** |
| Webseiten lesen (Suchtreffer oder eine von dir genannte Seite) | ein normaler Seitenaufruf mit deiner IP-Adresse; Skripte der Seite können laufen | die Webseite | **an** |
| Wikipedia | der Suchbegriff sowie App-Name, Version und Projektadresse | Wikimedia | **an** |
| Wetter | der Ortsname | Open-Meteo | **an** |
| Orte | der Suchbegriff und ein Ort oder dein ungefährer Standort | Apple Karten | aus |

**Wichtig:** Websuche, Wikipedia und Wetter sind ab Werk eingeschaltet, und das Modell entscheidet selbst, wann es sie nutzt. Ein Suchbegriff kann persönliche Angaben aus deinem Gespräch enthalten. Bei sensiblen Themen schalte diese Plugins aus. Das gilt auch im privaten Chat: Er wird nicht gespeichert, die Plugins arbeiten dort aber trotzdem.

Außerdem:

- Kalender und Erinnerungen sind ab Werk aus. Moxon selbst sendet nichts, bestätigte Einträge werden aber dorthin abgeglichen, wohin dein Kalender abgleicht.
- Die Spracheingabe nutzt nur die Erkennung auf dem Gerät.
- Chats liegen auf dem Telefon. Ist das iCloud-Backup an, gehören sie zum Gerätebackup. Geladene Modelle sind davon ausgenommen.
- Tippst du auf einen Quellenlink, öffnet er sich in deinem Browser.

## Was heute funktioniert

- Chat mit laufender Ausgabe, Stoppen, Bearbeiten, neu erzeugen, Kopieren, Teilen, Vorlesen
- Markdown, Tabellen, Code mit Farben und mathematische Formeln
- Denkmodus zum Einschalten, mit sichtbaren Gedanken
- Zwei Stufen: Schnell (Gemma 4 E2B) und Flaggschiff (Gemma 4 E4B), beide als GGUF Q4_K_M über llama.cpp
- Fotos, Textdateien und PDFs als Eingabe, Spracheingabe
- Plugins: Websuche, Wikipedia, Wetter, Orte, Kalender, Erinnerungen, Dateien
- Gespeicherte Chats, privater Chat, eigene Anweisungen
- Modelldateien laden oder importieren, mit Prüfsumme
- Eine versteckte Testseite mit Vergleich gegen llama.cpp

**Wie getestet:** Chatten mit dem kleinen Modell läuft auf dem Testgerät (iPhone 16 Pro Max, iOS 27). Viele neuere Funktionen sind auf Linux und im iOS-Simulator getestet, wo ein Ersatz die KI vertritt, aber noch nicht gründlich auf einem echten iPhone. Ob die mittlere Stufe stabil läuft, wird noch geprüft.

**Noch nicht da:** eine große Stufe, Bilder erzeugen, eine Veröffentlichung im App Store oder über TestFlight.

## Kleine Modelle: warum jetzt

Gute kleine Modelle gibt es bisher nur wenige. Sie werden aber schnell besser, und dann soll die App bereit sein. Die KI steckt hinter einer einzigen Schnittstelle und lässt sich austauschen.

## Was ich beim Testen gelernt habe

Die Größe allein sagt wenig. Format, Komprimierung, Training und Aufbau zählen genauso. Zwei Beispiele aus meinen eigenen Tests. Das ist eine sehr kleine Stichprobe, kein Benchmark:

- Die stark komprimierten Mobile-Versionen von Gemma 4 E2B und E4B haben auf Deutsch Wörter erfunden. Das normale E2B nicht.
- Am PC hat Nemotron 3 Nano 4B ein schweres Integral gelöst (nach mehreren Versuchen), an dem Gemma 4 E4B gescheitert ist.

## Geplant

Nichts davon gibt es schon.

- **Geplant: Cloud-Modelle** zusätzlich zu den lokalen, mit nahtlosem Wechsel. Man sieht immer, ob gerade das Telefon oder die Cloud antwortet, und ohne eigenes Zutun geht nichts in die Cloud. Die lokale Nutzung bleibt kostenlos.
- **Geplant: eigenes Nachtraining** für besseres logisches Denken, besseres Deutsch und Denkstufen.

## Selbst bauen

Das Xcode-Projekt entsteht mit XcodeGen aus `project.yml`. Auf einem Mac mit Xcode 27: `xcodegen generate`, dann das Schema `App` bauen. Der GitHub-Ablauf „IPA bauen“ macht dasselbe und erzeugt eine IPA mit Platzhalter-Unterschrift, die sich mit SideStore installieren lässt. Zum Laden eines Modells braucht die App die Berechtigung für mehr Arbeitsspeicher. Die Kernlogik hat Tests, die ohne iPhone laufen: `swift test`.

Kommentare im Code und Projektnotizen sind auf Deutsch.

## Lizenz

- **App:** [GPL-3.0](LICENSE) mit [Zusätzen](LICENSE-ADDITIONAL-TERMS.md) nach Abschnitt 7: Urheberangabe erhalten, Herkunft nicht falsch darstellen, veränderte Versionen kennzeichnen und Name und Logo „Moxon“ dafür nicht benutzen.
- **Fremde Bestandteile** (llama.cpp, Bibliotheken, Schriften) behalten ihre eigenen Lizenzen, siehe [Fremdlizenzen.txt](App/Texte/Fremdlizenzen.txt).
- **Gemma 4** steht bei Google unter Apache 2.0. Die Modelldateien sind nicht Teil dieses Repositorys, die App lädt sie herunter.
- **Eigene Modelle (geplant)** stehen nicht unter der GPL und liegen nicht in diesem Repository. Ihre Lizenz ist enger: Nutzung nur in der offiziellen Moxon-App. Die App funktioniert auch ohne sie, mit den öffentlichen Modellen.

## Beiträge

Beiträge werden nur nach Absprache angenommen. Bitte eröffne zuerst ein Issue; unverlangte Pull Requests können geschlossen werden. Bevor etwas übernommen wird, muss die beitragende Person schriftlich zustimmen, dass TheRudiCraft den Beitrag auch unter anderen Bedingungen vertreiben darf, auch über Apples App Store.
