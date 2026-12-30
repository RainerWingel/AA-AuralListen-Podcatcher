# Backup, Wiederherstellung, OPML-Export

Code: `lib/data/backup/backup_service.dart`, `lib/data/feed/opml.dart` (`buildOpml`),
UI: `lib/features/settings/backup_flow.dart`. Tests: `test/data/backup/backup_service_test.dart`, `test/data/feed/opml_test.dart`.

## OPML-Export
**Keine automatische Android-/Google-Sicherung:** `android:allowBackup="false"` (`decisions.md` 2026-10-31) – sie
beendete die App während der Wiedergabe und hätte Daten zu Google Drive kopiert. Gesichert wird nur über die Funktionen
unten.

Optionen → Sicherung → „Abos als OPML exportieren": OPML 2.0 mit allen Abos (`title`, `xmlUrl`, `htmlUrl`), gespeichert
über den Android-Speichern-Dialog (Datei `AA-AuralListen-Abos-JJJJ-MM-TT.opml`). Nur Abos, kein Hörstand – für andere Apps.

## Handywechsel (Gerät-zu-Gerät-Übertragung, Benutzerentscheidung 2026-12-01)
Beim Einrichten eines neuen Handys (Kabel oder WLAN, Android-Übertragung oder Samsung Smart Switch) **dürfen** die
App-Daten direkt aufs neue Gerät kopiert werden – nicht über die Cloud. Regeln: `res/xml/data_extraction_rules.xml`
(im Manifest `android:dataExtractionRules`, Test `test/android_config_test.dart`).
- **Mit dabei:** die Datenbank (`files/aapodcastguru.sqlite`: Abos, Hörstand, Playlists, Lesezeichen, Verlauf,
  Einstellungen) und die heruntergeladenen Folgen (`files/episodes/`). Pfade in `downloads` sind relativ, passen also.
- **Bewusst nicht dabei** (baut die App selbst neu auf oder gehört zum alten Handy): Kapitelbilder (`chapter_images/`,
  werden beim Öffnen der Kapitel neu gelesen), Index des Cover-Caches (`coverCache.db` – die Bilder liegen im Cache,
  den Android nie kopiert; Cover kommen beim Anzeigen neu), Fehlerprotokoll (`logs/`), Zustand von
  `background_downloader` (Standard-SharedPreferences: Aufgaben und Fortsetzungsdaten des alten Handys – sonst meldete
  es auf dem neuen alte Download-Ereignisse).
- **Erster Start auf dem neuen Handy:** die normale Wartung räumt auf – laufende Downloads des alten Handys gibt es dort
  nicht, ihre Einträge werden entfernt (Folge wird gestreamt, Auto-Download lädt neu), fertige Downloads bleiben.
  Nicht übertragen werden außerdem Android-Einstellungen wie „Akku: Nicht eingeschränkt" (`playback.md`).
- **Google-Cloud-Sicherung bleibt aus** (`allowBackup="false"`, zusätzlich `<cloud-backup>` schließt alles aus).
- **Grenzen:** Nur von Android 12 oder neuer (ältere Handys übertragen mit `allowBackup="false"` gar nichts). Ob das
  Werkzeug die App selbst auf dem neuen Handy installiert, hängt vom Werkzeug ab – Apps außerhalb des Play Stores
  (F-Droid, GitHub) werden oft **nicht** mitgenommen, dann kommen auch ihre Daten nicht an. Sicherer Weg bleibt
  „Backup erstellen" (unten) auf dem alten und „Backup wiederherstellen" auf dem neuen Handy.

## Backup
Optionen → Sicherung → „Backup erstellen" → Speichern-Dialog (`AA-AuralListen-Backup-JJJJ-MM-TT.zip`).
- ZIP mit `manifest.json` (`app` = `AA-AuralListen`, `format` = 1, `schemaVersion`, `createdAt`) und
  `aapodcastguru.sqlite` (Dateiname bewusst unverändert). Backups der alten App (`app` = `AA-PodcastGuru`) werden
  **nicht** angenommen – Benutzerentscheidung 2026-09-29, keine Datenübernahme aus der alten App.
- Die Datenbank wird mit `VACUUM INTO` als konsistenter, kompakter Schnappschuss kopiert (temporäre Datei im
  App-Cache, wird sofort gelöscht).
- Enthalten: Abos inkl. Einstellungen, Folgen mit Hörstand, Shownotes (`episode_notes`), Kapitel, Personen (`people`, v32), Tags (`podcast_tags`, v36), Lesezeichen, Playlists, Abspielverlauf (`play_history`), App-Einstellungen.
- **Nicht** enthalten: Audiodateien (Downloads) und die Kapitelbilder aus MP3-Tags (`chapter_images/`) – sie werden beim
  Öffnen der Kapitel automatisch neu gelesen (`playback.md`).
- Sprache: Enthält das Backup `ui.language`, wird sie übernommen; ältere Backups ohne Sprache behalten die aktuelle
  (sonst käme die Sprachabfrage des ersten Starts zurück). `ui.knownLanguages` kommt wie alle Einstellungen aus dem
  Backup; ein altes Backup ohne den Schlüssel bietet eine neue Handysprache darum noch einmal an (gewollt, harmlos).
- Video-Merker (`feeds.videoSince`, `feeds-and-directories.md`): kommt mit; ein Backup vor Schema v30 bekommt ihn beim
  Migrieren (Zeitpunkt der Wiederherstellung) – der nächste Refresh markiert dann alte Video-Folgen als gespielt.
- Auto-Sleep-Timer (`player.autoSleep`): steckt wie alle Einstellungen in der Datenbank und kommt mit; ein älteres
  Backup ohne den Schlüssel stellt den Standard her (Ein, 22:00–04:00, 30 Minuten).

## Wiederherstellen
Optionen → Sicherung → „Backup wiederherstellen" → Datei wählen → Vorschau (Datum, Anzahl Abos/Folgen/Playlists/
Lesezeichen) → Bestätigen. **Ersetzt alle aktuellen Daten.**
1. Prüfen: ZIP, Manifest von dieser App, `schemaVersion` ≤ aktuelle (sonst „aus neuerer App-Version"), SQLite-Kennung.
2. Die Sicherungs-DB wird in eine Temp-Datei entpackt und mit `AppDatabase` geöffnet → **Migration auf das aktuelle
   Schema** (Backups ab App 1.3.1 funktionieren also). Backups vor 1.3.1 (Schema < 20) werden nicht mehr migriert
   (`data-model.md`) – sie ergäben leere Daten; bewusst ohne eigene Prüfung (Benutzerentscheidung 2026-10-05).
3. Wiedergabe stoppen, alle Downloads abbrechen.
4. `ATTACH` der Sicherung, in **einer Transaktion**: alle Tabellen leeren (Kinder zuerst) und aus der Sicherung
   füllen (Eltern zuerst) – mit **expliziten Spaltenlisten**, weil migrierte DBs Spalten in anderer Reihenfolge haben.
   Die Tabelle `downloads` wird geleert, nicht übernommen.
5. `DETACH`, Temp-Datei löschen, Drift-Streams benachrichtigen (`markTablesUpdated`) → die Oberfläche aktualisiert sich
   ohne Neustart.
6. Download-Wartung löscht die jetzt verwaisten Audiodateien; der Player zeigt die „letzte Folge" aus der Sicherung.
7. Alle Kapitelbilder (`chapter_images/`) werden gelöscht (`ChapterService.resetAfterRestore`): Sie heißen nach
   Folgen-IDs, die in der Sicherung andere Folgen sein können. Beim Öffnen der Kapitel werden sie neu gelesen – auch ohne
   App-Neustart. Scheitert das Wiederherstellen, meldet die App es; die Daten bleiben dann unverändert.

Grenzen: max. 200 MB Backup. Jede neue Tabelle muss in `BackupService._restoredTables` (Eltern vor Kindern) eingetragen
werden – sonst fehlt sie nach einer Wiederherstellung (Test „backup → restore" erweitern).
