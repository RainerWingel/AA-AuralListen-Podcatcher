# Roadmap

Jeder Meilenstein = eigener Branch + Pull Request, CI muss grün sein. Erledigtes abhaken.

## M0 – Grundgerüst
- [x] Flutter aktualisiert (3.47.5 / Dart 3.13.4)
- [x] Projekt angelegt (`io.github.rainerwingel.aapodcastguru`, Android + iOS-Ordner)
- [x] AGENTS.md, CLAUDE.md (`@AGENTS.md`), Themen-Doku unter `docs/`
- [x] `.gitignore` für Secrets / SSH / Keystore
- [x] GitHub-Repo `RainerWingel/aa-podcast-guru` (öffentlich), erster Push
- [x] Lints verschärfen (`analysis_options.yaml`)
- [x] Grundpakete (Riverpod, go_router, intl) + App-Gerüst mit 5 Tabs, Beispiel-Counter entfernt
- [x] gen-l10n mit `app_de.arb`
- [x] GitHub Actions: analyze → test → debug-APK
- [x] Release-Keystore erzeugt
- [x] Keystore + `key.properties` extern gesichert (Benutzer, 2026-09-27)
- [x] App startet auf dem Galaxy S25 (Release-APK)

## M1 – Abos & Feeds
- [x] Drift-Schema v1 (`data-model.md`)
- [x] RSS-Parser inkl. iTunes-/Podcasting-2.0-Namespace, mit Tests (+ Smoke-Test gegen echte Feeds)
- [x] Abo per RSS-URL
- [x] Abo-Übersicht (Raster) + Podcast-Detail mit Folgenliste + Startseite „neueste Folgen"
- [x] Refresh bei App-Start + Pull-to-Refresh (ETag/Last-Modified, Redirects)
- [x] Abo kündigen (inkl. Cover-Cache)
- [x] Begrenzter Cover-Cache (300 Bilder / 30 Tage)

## M2 – Suche & Import
- [x] Suche: Apple Podcasts (iTunes) + fyyd, parallel, zusammengeführt, ohne Dubletten
- [x] Abonnieren direkt aus den Suchergebnissen
- [x] OPML-Import (Castbox-Export) mit Fortschritt und Ergebnis-Übersicht
- [x] Castbox-Export auf dem Handy importiert (Benutzer, 2026-09-27)

## M3 – Player → erste produktiv nutzbare Version
- [x] `audio_service`-Handler, Benachrichtigung, Sperrbildschirm, Bluetooth
- [x] Streaming, −15 s / +30 s, Hörposition, Gespielt-Regel (bis 2026-10-03 98 %, jetzt Dateiende)
- [x] Lautstärke-Boost (global + pro Podcast)
- [x] Mini-Player + Vollbild-Player
- [x] Folge antippen = abspielen; langes Drücken: Menü (als gespielt / ungespielt markieren)
- [x] DB-Schema v2 (`settings`) inkl. Migrationstest
- [x] Praxistest auf dem S25: Sperrbildschirm, Bluetooth, Anruf (Benutzer, 2026-09-28)
- [ ] Praxistest: 10 Minuten Pause → Benachrichtigung verschwindet, Play setzt an gleicher Stelle fort (Benutzer)

## M4 – Downloads & Eviction
- [x] Manueller Download (langes Drücken), Abbrechen, Löschen, erneut versuchen
- [x] Auto-Download pro Podcast (Aus / Nur WLAN / Immer, N Folgen) – Podcast-Einstellungen
- [x] Eviction komplett nach `eviction.md`: 96-h-Regel, Speicherlimit, Abgleich beim Start, Abo kündigen
- [x] Downloads-Tab mit Belegung, Optionen: Speicherlimit + „Jetzt aufräumen"
- [x] Player spielt heruntergeladene Datei statt Stream
- [x] DB-Schema v3 (`downloads`) inkl. Migrationstests
- [ ] Praxistest auf dem S25: Download im Hintergrund, Offline-Wiedergabe, Auto-Download (Benutzer)

## M5 – Playlists (Castbox-Ersatz komplett)
- [x] Mehrere Playlists (anlegen, umbenennen, löschen, sortieren), Standard „Wiedergabeliste"
- [x] Folgen hinzufügen (Folgen-Menü), sortieren (Drag & Drop), entfernen (Wischen, Rückgängig)
- [x] Weiterspielen nach `playlists.md`: gespielt → aus allen Playlists, nächste startet, dynamisch aus der DB
- [x] „Nächste Folge" (überspringen, bleibt ungespielt), aktive Playlist übersteht Neustart
- [x] DB-Schema v4 inkl. Migrationstests
- [ ] Praxistest auf dem S25 (Benutzer)

## Zusatz – Auto-Download nach Thema (WRINT)
- [x] Thema aus dem Folgen-Link, Schema v5, Migration mit erzwungenem Voll-Refresh
- [x] Checkbox-Liste in den Podcast-Einstellungen, Filter im Auto-Download
- [ ] Praxistest mit dem WRINT-Feed (Benutzer)

## Zusatz – Als gespielt markieren bis Datum / als ungespielt seit Datum
- [x] „Als ungespielt markieren seit …" (gespielte Folgen ab Datum → neu; angefangene bleiben)
- [x] Podcast-Menü → Kalender → Rückfrage mit Anzahl; Regeln wie „gespielt"

## M6 – Kapitel & Lesezeichen
- [x] Kapitel aus Feed (Podlove), JSON (url/href) und ID3-CHAP (lokal oder nur Tag per HTTP-Range)
- [x] Kapitelanzeige und -liste im Vollbild-Player, Sprung per Tippen
- [x] Lesezeichen mit Notiz, Liste pro Folge und global, Abspielen ab Lesezeichen
- [x] DB-Schema v6 inkl. Migrationstests
- [x] Praxistest Kapitel auf dem S25 (Benutzer, 2026-09-28)
## M7 – OPML-Export, Backup/Restore, Dark Mode, Feinschliff
- [x] OPML-Export über den Speichern-Dialog
- [x] Backup (ZIP: Manifest + SQLite-Schnappschuss) und Wiederherstellung ohne Neustart, alte Backups werden migriert
- [x] Dark Mode (System / Hell / Dunkel)
- [x] Praxistest Backup/Restore auf dem S25 (Benutzer, 2026-09-28)
## Zusatz – Kapitel überspringen
- [x] Chip „Skip" in der Kapitel-Liste, Sprung im Player-Handler, nur im Arbeitsspeicher
- [x] Praxistest auf dem S25 (Benutzer, 2026-09-28)

## M8 – Härtung: Leak-Tests, Soak-Test, Release-APK 1.0
- [x] Podcast-Umzug: `itunes:new-feed-url` beim Refresh/Abonnieren, Umzüge per Infobox, „Feed-Adresse ändern" (Benutzerwunsch)
- [x] Leak-Tests: leak_tracker in allen Widget-Tests, `dispose()`-Tests für Handler und Downloads
- [x] Fix: Downloads von `http://`-Links (CRE) scheiterten an Androids Klartext-Sperre
- [x] Soak-Test Refresh: 50 Refreshes, Speicher flach (`test/soak`)
- [x] Soak-Test auf dem S25: 2 h Wiedergabe mit `tool/soak_memory.sh`, kein Speicherwachstum
- [x] Eigenes App-Symbol (adaptiv, Designsymbol, Statusleiste)
- [x] Version 1.0.0: GitHub-Release `v1.0.0` mit signierter arm64-APK

## Zusatz – Akku-Optimierung
- [x] Ursache Abbruch im Dauertest: App war „Optimiert" (Samsung beendete sie nach ~40 min, Bildschirm aus)
- [x] System-Dialog „Nicht eingeschränkt" einmal beim ersten Abspielen, Status + Knopf unter Optionen → Hören
- [x] Praxistest auf dem S25 (Benutzer, 2026-09-28)

## Zusatz – Ungespielt-Zähler
- [x] Rotes Abzeichen mit Anzahl ungespielter Folgen an jeder Abo-Kachel, „99+" ab 100

## Zusatz – Hänger-Erkennung
- [x] Watchdog nur während der Wiedergabe, Neu-Laden an gleicher Stelle, Infobox bei Aufgabe / Ladefehler
- [x] Praxistest: Streamen, dann WLAN/Mobilfunk kurz aus (Benutzer, 2026-09-28)

## Zusatz – Sleep-Timer
- [x] Stoppuhr-Knopf neben „Lesezeichen setzen": Aus / 5 / 15 / 30 / 60 min (Spielzeit) / Bis Ende der Folge
- [x] Eigene Zeit 1–3600 Minuten
- [x] Ausblenden in den letzten 30 Sekunden (kubisch, letzte Sekunde stumm, volle Lautstärke erst beim nächsten Play)
- [x] Praxistest Ausblenden (Benutzer, 2026-09-28)
- [x] Praxistest auf dem S25 inkl. eigener Zeit (Benutzer, 2026-09-28)

## Bugfix – Zeitanzeige eingefroren nach Netzausfall
- [x] Player-Fehler → Player freigeben und frisch laden; keine parallelen Ladevorgänge; kein just_audio-Proxy
- [x] Praxistest auf dem S25 (Benutzer, 2026-09-28)

## Zusatz – Fehlerarten beim Abspielen
- [x] Kaputter Download → löschen + streamen; 404/410 → „nicht mehr verfügbar"; Format → Meldung; keine sinnlosen Wiederholungen
- [x] Gleiche Infobox auch beim zweiten Mal

## Bugfix – Neustart von vorn nach Netzausfall im Hintergrund
- [x] Wiederherstellung nutzt die zuletzt gemeldete Position statt just_audios veralteter
- [x] Praxistest auf dem S25 (Benutzer, 2026-09-28)

## Zusatz – Alle neuen / ungespielten Episoden spielen
- [x] Langes Drücken auf Abo-Kachel, „frisch" = Refresh < 96 h (ohne Abo-Import), Playlist-Wahl, älteste zuerst
- [ ] Praxistest auf dem S25 (Benutzer)

## Zusatz – Ungespielte Episoden seit … spielen
- [x] Abo-Menü: Kalender, ungespielte Folgen ab dem gewählten Tag in eine Playlist
- [ ] Praxistest auf dem S25 (Benutzer)

## Zusatz – Playlist-Menü
- [x] Sortieren nach Datum ↑/↓ und Namen ↑, Alles downloaden mit Rückfrage
- [x] Downloads-Liste: jede Folge „Zu Playlist hinzufügen…"
- [ ] Praxistest auf dem S25 (Benutzer)

## Umbenennung „AA-AuralListen Podcatcher" (2026-09-29)
- [x] Anzeigename voll / Launcher „AuralListen", applicationId `io.github.rainerwingel.aurallisten`, User-Agent, Backup-/OPML-Namen
- [x] Akku: kein Ausnahme-Dialog mehr, nur Knopf zu den App-Einstellungen
- [ ] Alte App deinstallieren, neue einrichten (Benutzer; keine Datenübernahme)
- [x] Datenschutzerklärung (`docs/datenschutz.md`, GitHub Pages)
- [x] GitHub-Repo umbenannt in `AA-AuralListen-Podcatcher`, Remote + Links angepasst

## Zusatz – Info-Seite
- [x] Optionen → Info: Version automatisch, Entwickler „Artem A.", Links (Datenschutz, GitHub)
- [x] Freiwillige Unterstützung per PayPal nur auf GitHub (README, Sponsor-Knopf)

## Zusatz – Englisch (2026-09-29)
- [x] `app_en.arb` mit allen Texten, Sprachwähler beim ersten Start, Optionen → Sprache
- [x] Datum/Größen in der gewählten Sprache, Kanalname der Benachrichtigung, Sprache bleibt beim Restore alter Backups
- [ ] Praxistest auf dem S25 (Benutzer)

## Zusatz – Französisch (2026-11-08)
- [x] `app_fr.arb` mit allen Texten, Français im Sprachwähler und unter Optionen → Sprache
- [x] Chart Frankreich, fyyd-Neuheiten auf Französisch, Größen „Go/Mo", französische Füllwörter für Sprachbefehle im Auto
- [x] F-Droid-Texte `fr-FR` (ohne Screenshots – F-Droid nimmt die englischen)
- [x] Ab v1.3.6 Changelogs auch in `fr-FR/changelogs/` (erledigt mit 1.3.6)

## Zusatz – Spanisch und Portugiesisch (2026-11-08)
- [x] `app_es.arb` (neutrales Spanisch) und `app_pt.arb` (Brasilien), Español/Português im Sprachwähler
- [x] Chart Spanien bzw. Brasilien, fyyd-Neuheiten `es`/`pt`, Füllwörter für Sprachbefehle im Auto
- [x] F-Droid-Texte `es-ES` und `pt-BR` (ohne Screenshots)
- [x] Ab v1.3.6 Changelogs auch in `es-ES/` und `pt-BR/changelogs/` (erledigt mit 1.3.6)

## Zusatz – Russisch (2026-11-08)
- [x] `app_ru.arb` mit drei Mehrzahl-Formen, Русский im Sprachwähler, Größen „ГБ/МБ"
- [x] Chart Russland, fyyd-Neuheiten `ru`, russische Füllwörter für Sprachbefehle im Auto
- [x] F-Droid-Texte `ru-RU` (ohne Screenshots)
- [x] Nach dem Update einmal anbieten, auf die neue Handysprache umzustellen (Dialog in dieser Sprache)
- [x] Durchsicht der Texte durch den Benutzer am A05s – „passt"
- [x] Ab v1.3.6 Changelogs auch in `ru-RU/changelogs/` (erledigt mit 1.3.6)

## Zusatz – Italienisch (2026-11-08)
- [x] `app_it.arb`, Italiano im Sprachwähler, Chart Italien, fyyd-Neuheiten `it`, Füllwörter für Sprachbefehle
- [x] F-Droid-Texte `it-IT` (ohne Screenshots)
- [x] Ab v1.3.6 Changelogs auch in `it-IT/changelogs/` (erledigt mit 1.3.6)

## Zusatz – Auto-Sleep-Timer (2026-11-12)
- [x] Optionen → Auto-Sleep-Timer: Aus / Ein / Nach Wochentag, Dauer, Zeitfenster (Standard Ein 22:00–04:00, 30 min)
- [x] Start nur bei Play in der App, nie im Auto; „Aus" gilt für die Nacht; Infobox mit „Abbrechen"
- [x] Ungültige Zeitfenster (Beginn = Ende, Überschneidung mit Nachbartag) abgelehnt, Meldung am Feld; Länge angezeigt
- [ ] Praxistest auf dem A05s (Benutzer), im Auto mit Android Auto (startet nicht)

## Zusatz – Video-Podcasts (2026-11-12, `playback.md` „Video")
- [x] Konzept mit drei Stufen, Stufe 1 freigegeben (Benutzer)
- [x] `just_audio` als angepasste Kopie: Texture am selben ExoPlayer, Video-Spur nur bei sichtbarem Bild
- [x] Parser nimmt `video/*`; alte Video-Folgen nach dem Update als gespielt (Schema v30)
- [x] Player: Video statt Cover, Vollbild quer, Steuerung zum Einblenden; Hintergrund/Auto nur Ton
- [x] 🎥 in Folgenlisten und Downloads; Auto-Download von Video nur über WLAN
- [x] Texte in sieben Sprachen, Store-Texte „Audio und Video", Tests
- [x] Praxistest auf dem A05s (Benutzer, 2026-11-12, „tagesschau in 100 Sekunden"): alles in Ordnung; erwartet fehlte
  nur Bild im Bild bei der Home-Taste (= Stufe 3). Weitere Test-Feeds: tagesthemen, logo! (ZDF), Sendung mit der Maus
  (meldet `video/mpeg` für MP4), TWiT (HD, ~3 GB je Folge)
- [x] Stufe 2a: Optionen → „Bild bei Video-Folgen" (aus = nur Ton)
- [x] Stufe 2b: Rückfrage beim Herunterladen von Video-Folgen (Nur WLAN / Sofort), „Alles herunterladen" lädt Video nur über WLAN
- [x] Praxistest Stufe 2 auf dem A05s (Benutzer, 2026-11-12): Schalter, Download-Rückfrage, „Alles herunterladen",
  Spul-Fix bei vorläufigen Podcasts – alles in Ordnung
- [ ] Akku-Vergleich: 20–30 min Video-Folge mit und ohne „Bild bei Video-Folgen" (Benutzer, später)
- [ ] Geparkt (2c): Audio-/Video-Fassung derselben Folge (`podcast:alternateEnclosure`) – nur bei echtem Bedarf
- [x] Stufe 3: Bild im Bild (PiP) mit −15/Play-Pause/+30 im Fenster, Optionen → „Bild im Bild", auf dem A05s geprüft
- [x] Praxistest Stufe 3 (Benutzer, 2026-11-12): erfolgreich

## Zusatz – Ideen-Recherche, Auswahl „Top 3 + D1“ (2026-12-02)
Bericht mit 12 Funktions- und 5 Design-Ideen (Web-Recherche), Benutzer wählte I4, I1, I2 + I3 und D1.
- [x] I1 Zeitstempel in Shownotes antippbar, Kapitel aus Zeitstempel-Zeilen (`playback.md`)
- [x] I3 Sleep-Timer „Bis Ende des Kapitels" (`playback.md`)
- [x] I2 Schütteln verlängert den Sleep-Timer, Schalter in Optionen → Hören (`playback.md`)
- [x] I4 Intro/Outro je Podcast überspringen (Schema v31, `playback.md`)
- [x] D1 Kapitel-Stücke in der Suchleiste, Blase beim Ziehen (`ui-ux.md`)
- [x] D2 Bedienfeld-Farbe aus dem Cover, Optionen → Design (`ui-ux.md`, Benutzerwunsch nachträglich 2026-12-02)
- [ ] Praxistest auf dem A05s (Benutzer): Folge mit Zeitstempeln in der Beschreibung, Antippen im Player und im
  Beschreibungs-Blatt, Kapitel-Liste; Sleep-Timer „Bis Ende des Kapitels" (Ausblenden, Pause genau am Kapitelende); Schütteln bei
  ausgeschaltetem Bildschirm (löst es zuverlässig aus, aber nicht beim Umdrehen im Bett? Haptik spürbar?);
  Intro/Outro bei einem Podcast mit festem Jingle (gestreamt und heruntergeladen); Kapitel-Stücke im Slider
  (hell/dunkel, alle Bedienfeld-Designs, Blase beim Ziehen am linken/rechten Rand); „Aus dem Cover" bei bunten,
  grauen und schwarz-weißen Covern, Folgenwechsel in einer Playlist

## Zusatz – Personen: Moderatoren und Gäste (I11, 2026-12-02)
- [x] `podcast:person` aus Kanal und Folge lesen, Tabelle `people` (Schema v32, im Backup), Refresh schreibt nur Geändertes
- [x] Reihe runder Fotos mit Name und Rolle in der Beschreibung (Player und Beschreibungs-Blatt), Antippen → Seite der Person
- [x] Datenschutzerklärung DE/EN ergänzt (Fotos von weiteren Servern)
- [ ] Praxistest auf dem A05s (Benutzer): ein Podcasting-2.0-Feed mit Personen (z. B. Podcasting 2.0 selbst,
  „Freak Show"?), Fotos, Initialen ohne Foto, viele Personen (seitlich scrollen), hell/dunkel, Antippen

## Zusatz – Playlist fortsetzen (2026-09-29)
- [x] Jede Playlist merkt sich die zuletzt daraus gespielte Folge (Schema v7), ▶ und „Fortsetzen" spielen sie weiter
- [x] Sortieren nur in der geöffneten Playlist, in der Übersicht stattdessen „Fortsetzen"
- [ ] Praxistest auf dem S25 (Benutzer)

## Zusatz – Playlist-Farben (2026-09-29)
- [x] 7 Regenbogenfarben + „Keine Farbe" im Playlist-Menü (Schema v9), Farbverlauf in Übersicht, Playlist-Fenster und „Zu Playlist hinzufügen…"
- [ ] Praxistest auf dem S25 (Benutzer)

## Zusatz – Android Auto (geplant, 2026-10-30)
- [x] Menü-Struktur und Tasten abgesegnet (Benutzer, 2026-10-30; `playback.md`)
- [x] Prüfen: Sichtbarkeit für Apps außerhalb des Play Stores („Unbekannte Quellen" nötig), Android-Auto-Vorgaben (Manifest, max. 4 Reiter, Cover nur `content://`)
- [x] DHU (Desktop Head Unit) auf dem Mac installiert (Benutzer stimmte Download zu)
- [x] Manifest-`meta-data` + `automotive_app_desc.xml`
- [x] Menübaum: `getChildren` / `getMediaItem` / `playFromMediaId` im `PodcastAudioHandler`, „Weiterhören" (`recentRootId`)
- [x] Tasten im Auto: −15 s / +30 s / Nächste Folge (−15/+30 liefert `audio_service` ab Android 13 als Custom Actions)
- [x] „Lesezeichen setzen" als Taste im Auto, Notiz = Datum + Uhrzeit (2026-12-02, `playback.md`)
- [x] Test der Lesezeichen-Taste mit der DHU (Benutzer, 2026-12-02): 4 Lesezeichen aus dem Auto (Freak Show, tagesthemen),
  Notiz „2.12.2026 21:51“ usw., keine Fehler im Log; im Handy (Android 15) steht die Taste in der aufgeklappten
  Mediensteuerung, eingeklappt bleiben −15 / Play / +30. Meldung „Lesezeichen bei … gesetzt“ kam im Auto, nur beim
  allerersten Tippen nicht (Lesezeichen wurde trotzdem gesetzt; Ursache offen, beobachten)
- [x] Cover per `ContentProvider` aus dem Cover-Cache
- [x] Tests (Menübaum, Playlist wird aktiv, Listen, IDs); keine Streams/Timer → kein eigener Leak-Test nötig
- [x] Datenschutzerklärung de/en: Übergabe von Titel/Cover an Android Auto auf dem Gerät
- [x] README: Hinweis „Unbekannte Quellen"
- [x] Store-Texte ergänzt (2026-11-08, alle sieben Sprachen, Abschnitt „Android Auto“)
- [x] A05s vorbereitet (2026-10-30): Android-Auto-Entwicklermodus, „Unbekannte Quellen" an, 1.3.5+Auto installiert, DHU verbindet
- [x] Test mit der DHU auf dem A05s (2026-10-30; Fund: ⏭ ohne Playlist ohne Wirkung → nur noch mit aktiver Playlist)
- [x] Sprachbefehle (weiterspielen, Playlist/Podcast per Namen) und Fehlermeldungen im Auto (2026-10-30)
- [x] Zuverlässigkeitstest mit der DHU: Kaltstart, Verbindungsabbruch, Lenkradtasten, Folgenende in Playlist (2026-10-30)
- [x] Speicher-Soak mit Android Auto (1 h, Menüs 103× geöffnet): flach; Fund: Google-Auto-Backup beendete die App → `allowBackup="false"`
- [ ] Praxistest im echten Auto nach Checkliste in `playback.md` (falls Gelegenheit; Sprachbefehle und Funkloch nur dort testbar)

## Zusatz – Stabilitäts-Durchsicht (2026-12-01, `decisions.md`)
- [x] Bericht mit priorisierter Liste, Benutzer gab Paket A + B frei
- [x] Wiedergabe: Folgenwechsel/Pause/Sprung/Stopp während des Ladens, System-Pause gibt Player frei, Suchlauf-Wettlauf,
  Kaltstart per Taste, Video-Vollbild bleibt bei Aussetzern (`playback.md`)
- [x] Downloads: Abgleich ↔ Einreihen, kein doppeltes Einreihen, Teildateien des Pakets, Ziel-Playlist nur einmal neu (`eviction.md`)
- [x] Feeds/Netzwerk: OPML-Import hängt nie, doppelte Adressen, echte Abbrüche, Kapitel-JSON begrenzt, Refresh liest neu (`feeds-and-directories.md`)
- [x] Cover-Cache max. 150 MB, `MainActivity`-Leck, robuster App-Start, Fehlerprotokoll (Optionen → Info), Meldung bei
  fehlgeschlagener Wiederherstellung, Lint `discarded_futures`
- [x] Praxistest (Benutzer, 2026-12-01): schneller Folgenwechsel bei Stream, Bluetooth trennen → nach 10 Min. ist die
  Benachrichtigung weg, Skip-Knopf kurz halten, Video-Vollbild beim Spulen, „Fehlerprotokoll speichern" – alle fünf
  ohne Fehler
- [x] Entscheidungen (Benutzer, 2026-12-01): Downloads ohne ETag weiter fortsetzen (Option 1); Gerät-zu-Gerät-Übertragung
  erlaubt, mit Regeln für einen sauberen Handywechsel (`backup.md`)
- [x] Kleine Punkte (Benutzer, 2026-12-01): Playlist-Änderungen in Transaktionen, Kapitelbilder nach Wiederherstellung
  neu, Links nur `http`/`https`/`mailto`
- [ ] Praxistest Handywechsel, falls Gelegenheit (Benutzer): Smart Switch/Kabel von einem Android-12+-Handy
- [ ] Optional (nur auf Wunsch): Feed-Parsing im Hintergrund-Isolate, WLAN-Sperre beim Streamen, nativer Kaltstart-Teil
  (`startForeground`)

## Offene Punkte
- keine

## Benachrichtigung bei neuen Folgen (Benutzerwunsch 2026-12-26)
Standard aus. Plan in drei Stufen, Details in `background-search.md`.
- [x] Stufe 1: Suche im Hintergrund (Schalter, Abstand, nur WLAN, „Letzte Suchen")
- [x] Messung auf dem A05s (26.–29.12.): 11 von 23 Läufen erfolgreich, Ursache der Fehlschläge gefunden und behoben
- [x] Messung mit der Korrektur (29.12., 2¼ Std., „Adaptiver Akku" an): 3 von 3 Läufen erfolgreich; im tiefen Ruhezustand und
      bei „selten benutzt" wartet Android
- [x] Stufe 2: Sammelmeldung „n neue Folgen", Auswahl je Podcast (anfangs alle), Berechtigung erst beim Einschalten; nicht
      gemeldet werden alte Folgen neuer Abos, abgewählte Themen und schon gesehene Folgen
- [x] Stufe 3: Datenschutzerklärung (Berechtigung), Backup (Spalte und Einstellungen liegen in der Datenbank)
- [x] Praxistest: echte neue Folgen über Nacht (Benutzer, 2026-12-30, A05s): 5 von 5 Suchen erfolgreich, „7 neue Folgen" gemeldet

## Tags für Podcasts (Benutzerwunsch 2026-12-30, GitHub-Issue 32)
Details in `tags.md`.
- [x] Eigene Tags in den Podcast-Einstellungen, Filter-Knopf im Abos-Tab, gefiltert herunterziehen = nur diese aktualisieren
- [x] Tag mit Funktion „Alle n Tage aktualisieren" (App-Start, Herunterziehen, Suche im Hintergrund)
- [x] Praxistest auf dem A05s (Benutzer, 2026-12-30)
- [ ] Ideen für später: weitere Tags mit Funktion, z. B. „nicht in der Benachrichtigung zeigen"
