# Datenmodell (Drift / SQLite)

Code: `lib/data/db/tables.dart` (Tabellen), `lib/data/db/app_database.dart` (DB, `schemaVersion`).
Aktuell **schemaVersion 36** (v20 = App 1.3.1/1.3.2; v21: `downloads.failedAttempts`; v22: `podcasts.rating`;
v23: `podcasts.provisional`; v24: `playlist_items.finishedAt`; v25: `podcasts.autoPlayedThemes`; v26: `episodes.finishedListening`, vorbefüllt aus `play_history`; v27: nur Daten – Merker ab 90 % der Länge, Folgen mit
Position ≥ 90 % nachgetragen; v28: nur Daten – `DELETE FROM chapters`, damit Kapitel samt Bildern neu gelesen werden; v29: `podcasts.speed`, eigenes Abspieltempo je Podcast; v30: nur Daten – `settings` `feeds.videoSince` = Zeitpunkt des Updates mit Video-Folgen, ETag/Last-Modified aller Abos gelöscht, `feeds-and-directories.md`; v31: `podcasts.skipIntroSeconds` +
`skipOutroSeconds`, Intro/Outro überspringen, `playback.md`; v32: Tabelle `people` (`podcast:person`), dazu
ETag/Last-Modified aller Abos gelöscht, damit der nächste Refresh die Personen findet, `feeds-and-directories.md`; v33: `episodes.playlistOffered`, schon
einmal in die Ziel-Playlist eingereiht, `eviction.md`; v34: `episodes.downloadDeclined` + `feedDurationMissing`;
v35: `podcasts.notifyNew`; v36: `podcasts.refreshEveryDays` und Tabelle `podcast_tags`, `tags.md`).
**Migriert wird erst ab v20** (`AppDatabase.oldestMigratedSchema`, Benutzerentscheidung 2026-10-05): Die Schritte
v1–v19 wurden gelöscht, weil keine älteren Installationen bekannt sind (GitHub-APKs nie heruntergeladen, F-Droid
startet mit 1.3.2). Eine ältere Datenbank wird **leer neu angelegt** statt abzustürzen. Folge: Backups aus App-Versionen
vor 1.3.1 lassen sich nicht mehr sinnvoll einspielen (ergäben leere Daten) – bewusst ohne eigene Prüfung (Benutzer).
Wie sich das Schema bis v20 entwickelt hat, steht in der Git-Historie dieser Datei.
Die übrigen Tabellen kommen mit ihren Meilensteinen.

### Schema ändern (Pflichtablauf)
0. Neue Tabelle? → auch in `BackupService._restoredTables` eintragen (`backup.md`).
1. Tabelle in `tables.dart` ändern/hinzufügen, `schemaVersion` erhöhen, Schritt in `onUpgrade` ergänzen (`if (from < N) …`).
2. `dart run build_runner build --delete-conflicting-outputs`
3. `dart run drift_dev schema dump lib/data/db/app_database.dart drift_schemas/` (Schnappschuss `drift_schema_vN.json`)
4. `dart run drift_dev schema generate drift_schemas/ test/generated_migrations/`
5. Testfall in `test/data/db/migration_test.dart` ergänzen (Upgrade + Daten bleiben erhalten).
Schnappschüsse in `drift_schemas/` **ab v20 nie** löschen oder ändern (v12 bleibt nur für den Test „ältere DB fängt
leer an"; v1–v11, v13–v19 wurden 2026-10-05 mit den alten Migrationen entfernt).
Nach Änderungen an Tabellen: `dart run build_runner build --delete-conflicting-outputs` (erzeugt `app_database.g.dart`, wird committet).

| Tabelle | Wichtige Spalten |
|---------|------------------|
| `podcasts` ✅ | id, feedUrl (unique), title, author, description, imageUrl, websiteUrl (nur http/https), fundingUrl + fundingLabel (v17, `podcast:funding`), serial (v18, `itunes:type` = serial → Hörreihenfolge), rating (v22, Bewertung 1–5 Sterne, 0 = keine; Sortierung im Abos-Tab, im Backup enthalten), provisional (v23, per „+"/Katalog hinzugefügt und noch nicht abonniert – nur streamen, `ui-ux.md`), autoPlayedThemes (v25, JSON-Liste von Themen, deren neue Folgen gleich als gespielt kommen, `feeds-and-directories.md`), etag, lastModified, lastRefreshAt, lastError (null = ok), subscribedAt, autoDownloadMode (off/wifiOnly/always), autoDownloadMaxEpisodes (3), autoDownloadThemes (v5, JSON-Liste, null = alle Themen), autoDeletePlayed (true), boostDb (null = global), speed (v29, eigenes Abspieltempo, null = global), skipIntroSeconds + skipOutroSeconds (v31, Sekunden, 0 = aus;
`playback.md` „Intro/Outro überspringen"), autoPlaylistId + autoPlaylistName (v10, Ziel-Playlist für Auto-Downloads, ohne FK – gelöschte wird unter dem Namen neu angelegt), episodeCounter (v11, true) + episodeNumberOffset (v11, 0, −9999…9999), episodeOwnCount (v12, false = Feed-Nummern), notifyNew (v35, true; neue Folgen gehören zur Benachrichtigung, `background-search.md`), streamVaries (v16, false; Server liefert Streams je Anfrage anders → Download-Tipp, `playback.md`) |
| `episodes` ✅ | id, podcastId (FK, ON DELETE CASCADE), guid (unique je Podcast), title, description (**seit v13 unbenutzt, immer NULL** – Spalte bleibt, weil Löschen die Tabelle samt
Fremdschlüsseln neu aufbauen würde), audioUrl, audioMimeType, audioSizeBytes (Namen historisch: seit v30 auch Video-Enclosures, Video = MIME `video/*`, `lib/data/video_episodes.dart`), durationMs, pubDate, imageUrl, chaptersUrl, theme (v5, z. B. `zum-thema`), episodeNumber (v11, `itunes:episode`), season (v18, `itunes:season` ≥ 1), status, positionMs, playedAt, playlistOffered (v33, war schon einmal in der Ziel-Playlist, `eviction.md`), downloadDeclined (v34, Download von Hand gelöscht/abgebrochen → Auto-Download lässt sie aus, `eviction.md`), feedDurationMissing (v34, Feed nennt keine Länge → durationMs kommt nur vom Player, `playback.md`), addedAt |
| `podcast_tags` ✅ (v36) | podcastId (FK, ON DELETE CASCADE), name (PK zusammen); eigene Tags, `tags.md` |
| `downloads` ✅ (v3) | episodeId (PK, FK → episodes, CASCADE), relativePath (`<id>.<ext>`), state (queued/running/done/failed), sizeBytes, wifiOnly, failedAttempts (v21, Zahl der Fehlschläge – Auto-Download gibt nach 3 auf), createdAt, completedAt. Regeln: `eviction.md` |
| `playlists` ✅ (v4) | id, name, sortOrder, createdAt, lastEpisodeId (v7, zuletzt aus der Playlist gespielte Folge für „Fortsetzen", ohne FK), color (v9, `PlaylistColor` als Name, null = keine). Standard-Playlist „Wiedergabeliste" (`AppDatabase.defaultPlaylistName`) |
| `playlist_items` ✅ (v4) | PK (playlistId, episodeId), beide FK mit CASCADE, position (aufsteigend, neu = max + 1), addedAt, finishedAt (v24, zu Ende gehört und behalten – Einstellung „Fertige Folgen aus Playlist entfernen", `playlists.md`) |
| `chapters` ✅ (v6) | PK (episodeId, startMs), FK CASCADE, title, url, imageUrl. Quellen: `playback.md` |
| `episode_notes` ✅ (v13) | episodeId (PK, FK → episodes, CASCADE), notes. Shownotes **getrennt von `episodes`**, damit Folgenlisten sie nicht in den Arbeitsspeicher laden; gelesen nur beim Anzeigen (`episodeNotesProvider`, autoDispose). Format: Text mit Zeilenumbrüchen und „• " für Aufzählungen, Links als `\uE000Text\uE001URL\uE002` (nur http/https), max. **18000** Zeichen inkl. URLs (Benutzerwunsch 2026-10-03, vorher 6000; nur beim Anzeigen im Speicher), Links werden beim Kürzen nie zerteilt (`htmlToNotes`/`parseNotes` in `lib/core/text_utils.dart`). Beim Feed-Refresh neu geschrieben; Folge ohne Shownotes → Zeile gelöscht. Die Abos-Suche sucht auch hier. |
| `people` ✅ (v32) | id, podcastId (FK CASCADE), episodeId (FK CASCADE, **null = Person des Podcasts**; Zeilen einer Folge ersetzen die des Podcasts), position (Reihenfolge im Feed), name, role (klein, z. B. `host`/`guest`), imageUrl, url (beide nur http/https). Indizes `people_episode`, `people_podcast`. Gelesen nur beim Anzeigen (`episodePeopleProvider`, autoDispose); Refresh schreibt nur Geändertes (`feeds-and-directories.md`) |
| `play_history` ✅ (v19) | id, feedUrl, guid, episodeTitle, podcastTitle, imageUrl, durationMs, playedAt. Abspielverlauf, max. 100 neueste; **ohne FK**, damit Einträge das Abo-Kündigen überleben; eindeutig über feedUrl + guid (`playback.md`) |
| `bookmarks` ✅ (v6) | id, episodeId (FK CASCADE), positionMs, note (null = keine), createdAt |
| `settings` ✅ (v2) | key (PK), value (Text). Schlüssel in `lib/data/settings_keys.dart`: `player.lastEpisodeId`, `player.boostDb`, `player.activePlaylistId`, `player.showTotalTime` (`true` = Gesamtlänge statt Restzeit, fehlt = Restzeit), `player.speed` (Abspieltempo, fehlt = 1,0), `player.customSpeeds` (eigene Tempi, älteste zuerst, `1.25,4.3`; fehlt = keine), `downloads.limitBytes`, `playlists.removeFinished` (`now`/`after5Minutes`/`never`, fehlt = after5Minutes), `ui.themeMode`, `ui.panelDesign` (`PanelDesign`-Name, fehlt = plain), `ui.language` (`de`/`en`/`fr`/`es`/`pt`/`ru`/`it`, fehlt = noch nicht gewählt), `ui.knownLanguages` (gesehene Sprachen, kommagetrennt; fehlt = `de,en`, `ui-ux.md`), `ui.appColor` (`AppColor`-Name, fehlt = wallpaper, ohne Wallpaper-Farben orange), `player.autoSleep` (JSON des Auto-Sleep-Timers: Modus, Fenster, Dauer; fehlt = Ein 22:00–04:00, 30 min; `playback.md`), `player.videoPicture` (`false` = Video-Folgen nur Ton; fehlt = Bild an; `playback.md` „Video"), `player.videoPip` (`false` = kein Bild im Bild; fehlt = an), `ui.panelColor` (`app` = Bedienfeld in der App-Farbe, fehlt = Cover-Farbe; `ui-ux.md`), `player.sleepShake` (`false` = Schütteln verlängert nicht; fehlt = an), `feeds.backgroundSearch` (JSON: an, Stunden, nur WLAN, Benachrichtigung; fehlt = aus; `background-search.md`), `feeds.newEpisodesSeenAt` + `feeds.newEpisodesPostedAt` (ms seit 1970: App zuletzt zu sehen / letzte Meldung; `background-search.md`), `feeds.videoSince` (ms seit 1970, von Migration v30; fehlt = mit Video-Unterstützung installiert; `feeds-and-directories.md`) |
| ~~`player_state`~~ | entfällt – letzte Folge und aktive Playlist stehen in `settings` |

## Episoden-Status
- `neu` → `angefangen` (Position ≥ **15 s**, `PlaybackRepository.inProgressFrom`, Benutzerwunsch 2026-09-29) →
  `gespielt`. Darunter wird nur die Position gespeichert, die Folge bleibt „neu". Der Status geht beim Speichern der
  Position nur vorwärts (Zurückspulen auf 0 macht eine angefangene Folge nicht wieder neu).
- Gilt genauso beim **erneuten Abspielen** einer gespielten Folge: unter 15 s bleibt sie `gespielt` (Position und
  `playedAt` unverändert), ab 15 s wird sie `angefangen` (`playedAt` gelöscht).
- Migration v8 (einmalig): Folgen, die nach der alten Regel schon nach wenigen Sekunden `angefangen` wurden
  (Position < 15 s), sind wieder `neu` mit Position 0. Gilt auch für ältere Backups beim Wiederherstellen.
- **Gespielt** = die Datei ist **bis zum Ende** abgelaufen (Benutzerwunsch 2026-10-03; vorher ab 98 %), oder manuell
  markiert, oder letztes Kapitel übersprungen. `playedAt` wird dabei gesetzt –
  daran hängt die 96-h-Löschregel (`eviction.md`).
- Manuell „als gespielt / ungespielt markieren" (langes Drücken auf eine Folge). „Ungespielt" → `neu`, Position 0, `playedAt` = null.
- Podcast → ⋮ → „Als gespielt markieren bis …": alle **ungespielten** Folgen mit `pubDate` bis einschließlich des gewählten
  Tages (lokale Zeit) werden `gespielt` – gleiche Regeln wie `markPlayed` (aus allen Playlists, `playedAt` = jetzt →
  Downloads nach 96 h weg). Folgen ohne Datum und bereits gespielte (ihr `playedAt` bleibt) sind nicht betroffen.
  Code: `PlaybackRepository.markPlayedUntil`, Tests: `test/data/playback_repository_test.dart`.
- Podcast → ⋮ → „Als ungespielt markieren seit …" (Benutzerwunsch 2026-09-28): alle **gespielten** Folgen mit `pubDate` ab
  Beginn des gewählten Tags werden `newEpisode` (Position 0, `playedAt` = null → keine Eviction). Angefangene Folgen
  bleiben unverändert (Hörposition), Folgen ohne Datum werden übersprungen. Kalender → Rückfrage mit Anzahl → Infobox.
  Sie kommen **nicht** automatisch zurück in Playlists.
- Beim Gespielt-Werden wird `positionMs` auf 0 gesetzt; Details zur Wiedergabe in `playback.md`.
- Enums werden als Text gespeichert (`textEnum`) – Umbenennen eines Enum-Werts braucht eine Migration.
- Beim Refresh werden Feed-Felder bekannter Folgen aktualisiert, **nie** aber Hörzustand (status, positionMs, playedAt).
- Folgen, die aus dem Feed verschwinden, bleiben in der DB (Historie, Hörposition).
- `PRAGMA foreign_keys = ON` wird bei jedem Öffnen gesetzt (sonst ignoriert SQLite die Cascade-Löschung).
- Drift liefert `DateTime` in **lokaler** Zeit zurück – in Tests mit `isAtSameMomentAs` vergleichen.
- Pfade in `downloads` sind **relativ** zum App-Verzeichnis (absolute Pfade können sich bei Android-Updates ändern).
