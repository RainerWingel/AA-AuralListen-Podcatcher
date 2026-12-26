# Eviction & Speicherlecks (Kernanforderung)

Speicherlecks – im Arbeitsspeicher wie auf dem Datenträger – gelten als **Fehler höchster Priorität**.

## Datenträger (M4 ✅)

Code: `lib/data/storage/download_service.dart` (alle Regeln), `download_engine.dart` (Download-Paket-Kapsel),
Tests: `test/data/storage/download_service_test.dart` (inkl. Mutationsprobe der 96-h-Regel).

### Ablage
- Nur im **app-spezifischen internen Speicher** (`getApplicationSupportDirectory()/episodes/`).
  Keine Speicher-Berechtigung nötig; wird bei Deinstallation automatisch entfernt. Keine SD-Karte (Gerät hat keine).
- Dateiname = `<episodeId>.<ext>` (Endung aus MIME-Typ, sonst URL, sonst `mp3`), damit Zuordnung eindeutig ist.

### Invarianten
1. Jede Audiodatei im Ordner hat einen `downloads`-Eintrag (nicht `failed`) – und jeder `done`-Eintrag eine Datei.
2. `background_downloader` lädt in eine **temporäre Datei** (App-Cache) und verschiebt sie erst nach Erfolg in den
   Episoden-Ordner. Halbfertige Dateien landen also nie dort. Meist räumt das Paket seine Teildatei selbst auf –
   **nicht** nach endgültigem Fehlschlag mit Fortsetzungsdaten (Server kann `Range`, > 1 MB) und nicht, wenn der Prozess
   mitten im Download endet; die Reste löscht `reconcile` (unten, „Abgleich").
   **Fortsetzen** (nach der 9-Minuten-Grenze von Android bzw. einem Abbruch ab 1 MB, per `Range`): Das Paket vergleicht
   den `ETag`; fehlt er auf beiden Seiten, setzt es trotzdem fort. Bei Servern mit wechselnder Werbung
   (`podcasts.streamVaries`) könnte eine Datei so theoretisch aus zwei Fassungen bestehen – bewusst hingenommen
   (Benutzerentscheidung 2026-12-01, `decisions.md`): Fortsetzen spart Daten, der Fall braucht Teilanfragen auf eine neu
   gemischte Datei und ist nie beobachtet worden.
3. Unsere Tabelle `downloads` ist die einzige Buchführung: Das Paket-eigene Tracking (`trackTasks`) wird **nicht** genutzt,
   damit keine zweite, wachsende Datenbank entsteht.
4. Jeder Code, der eine Datei anlegt, hat auch den Löschpfad (inkl. Fehlerfall).
5. Der `DownloadService` hört ab seiner Erzeugung auf Download-Ereignisse; `start()` holt Ereignisse nach, die passiert
   sind, während die App geschlossen war.
6. Zustände: `queued` = wartet (auf WLAN bei „Nur WLAN", auf Netz, auf den nächsten Versuch, oder pausiert – Android
   pausiert Downloads nach 9 min und setzt sie dank `allowPause` selbst fort), `running` = Bytes fließen. Die Paket-Status
   `enqueued`/`waitingToRetry`/`paused` werden zu `DownloadWaiting` (`downloadEventFor`) und setzen `running` zurück auf
   `queued`, **nicht** auf „0 % Fortschritt" (Bug 2026-10-05: der Ring bei 0 % war eine leere Lücke). `done`/`failed`
   bleiben davon unberührt.
   **Auch „abgebrochen" (`DownloadCanceled`) setzt nur `running` zurück auf `queued`** und löscht nichts (Bug 2026-10-21):
   Das Paket meldet „abgebrochen" auch, wenn Android den Arbeiter stoppt (z. B. Netz weg, Wechsel WLAN ↔ Mobilfunk);
   WorkManager startet ihn später neu (dann **von Byte 0**, `decisions.md` 2026-10-21). Früher löschte die App dabei die
   Zeile, die Folge stand wieder als „nicht geladen" da, ein neuer Tipp reihte einen zweiten Arbeiter ein – im Fehlerbericht
   liefen zeitweise drei für dieselbe Datei. Eigene Abbrüche (`cancel`, `deleteForPodcast`, `downloadNow`) entfernen oder
   ersetzen die Zeile selbst; bleibt ein Eintrag ohne Aufgabe zurück, räumt ihn `reconcile` auf.
7. **„Wird gerade eingereiht"** (`DownloadService._enqueuing`): Zwischen Zeile anlegen und Annahme durch das Paket
   vergehen bis zu Sekunden (`resolveProtocolSwitches` fragt erst das Netz). Solange steht die Folge-ID in dieser Menge:
   `reconcile` lässt ihre Zeile in Ruhe (sonst: Zeile gelöscht, Datei kommt später an und wird als Waise gelöscht), und
   ein zweites `download`/`downloadNow` derselben Folge kehrt sofort zurück (sonst zwei Arbeiter für eine Aufgabe, z. B.
   Auto-Download + „Alles herunterladen"). Jede ID wird im `finally` entfernt – die Menge wächst nicht.

### Automatisches Löschen (Regel des Benutzers)
- Eine Folge gilt als **gespielt**, sobald sie bis zum Ende abgelaufen ist (`data-model.md`; bis 2026-10-03: ab 98 %).
- Heruntergeladene, **gespielte** Folgen werden **96 Stunden nach `playedAt`** automatisch gelöscht
  (sofern „Gespielte Folgen löschen" für den Podcast an ist – Standard: an).
- **Nach dem Hören erneut heruntergeladen** (von Hand, `completedAt` nach `playedAt`): Die 96 Stunden zählen ab dem
  Download, so lange löscht auch das Speicherlimit sie nicht (`_downloadedAgainSince`, Bug 2026-12-26: Eine vor Tagen
  gehörte Folge verschwand beim nächsten Aufräumen gleich wieder).
- **Nicht gespielte** Folgen werden **nie** automatisch gelöscht.
- Gespielte Folgen, die **noch in einer Playlist** stehen (zu Ende gehört aus einer anderen Playlist, `playlists.md`),
  werden ebenfalls nicht gelöscht – weder nach 96 h noch bei vollem Speicher (`DownloadService._notInAnyPlaylist`).
  Ausnahme: Einträge, die nur als **fertig** in ihrer Playlist stehen bleiben (Einstellung „Nach 5 Minuten"/„Nie",
  `playlist_items.finishedAt`), schützen nicht (Benutzerentscheidung 2026-10-06) – sonst würde bei „Nie" nie gelöscht.
- Die Folge im Player wird nie automatisch gelöscht.
- Wird eine Folge wieder „ungespielt" markiert oder erneut abgespielt, entfällt die Löschung (`playedAt` = null).

### Speicherlimit
- Einstellbar in Optionen: 1 / 2 / 5 / 10 / 20 GB (Standard 5 GB, `settings['downloads.limitBytes']`).
- Über dem Limit: gespielte Downloads werden gelöscht, **älteste zuerst** (nach `playedAt`) – auch vor Ablauf der 96 h.
- **Ungespielte Downloads werden nie wegen des Limits gelöscht**; stattdessen lädt Auto-Download nichts Neues mehr.

### Auto-Download
- Pro Podcast (Podcast → ⋮ → Podcast-Einstellungen): Aus / Nur WLAN / Immer, „Anzahl ungespielter Folgen auf dem Gerät" (bis 2026-09-30:
  „Neueste ungespielte Folgen behalten" – umbenannt, weil es nichts löscht): 1/2/3/5/10, mit Hinweiszeile darunter.
- Geladen werden die **neuesten** Folgen mit Status `neu` (stehen sie in der Ziel-Playlist, auch `angefangen`,
  Benutzerwunsch 2026-12-26) ohne Download, bis N ungespielte Downloads existieren –
  bei **Serien-Podcasts** (`podcasts.serial`) stattdessen die **nächsten in Hörreihenfolge** (`ui-ux.md` „Staffeln").
  Ist eine **Ziel-Playlist** eingestellt, kommen zuerst die Folgen des Podcasts, die dort warten, in der Reihenfolge der
  Playlist (Benutzerwunsch 2026-12-26) – sonst lüde die App die neueste, während die Playlist die älteste streamt.
  Fehlgeschlagene zählen nicht mit. Gehört eine fehlgeschlagene Folge noch zu den N, die geladen würden, versucht
  Auto-Download sie bei der nächsten Wartung **erneut** (Benutzerwunsch 2026-10-05) – bis sie insgesamt
  `DownloadService.maxAutoAttempts` = 3-mal fehlgeschlagen ist (`downloads.failedAttempts`, jeder Fehlschlag schon nach
  den 3 eigenen Versuchen des Pakets). Danach bleibt ⚠ stehen (z. B. toter Link) und die nächste Folge wird geladen;
  von Hand geht „Erneut herunterladen" weiterhin.
- **Themen-Filter** (Netzwerk-Feeds): Ist `autoDownloadThemes` gesetzt, zählen und laden nur Folgen dieser Themen
  (leere Liste = nichts). Folgen ohne Thema fallen bei gesetztem Filter heraus. Neue Themen sind nicht automatisch dabei.
- Budget: Feed-Größenangabe (`audioSizeBytes`) gegen das Speicherlimit. Belegt sind fertige **und** wartende/laufende
  Downloads (`_waitingBytes`; sonst reihte jede Wartung ohne WLAN weitere ein). Passt eine Folge nicht mehr, wird nur
  **sie** ausgelassen; kleinere und die anderen Podcasts laden weiter (Bug 2026-12-26: Vorher endete der ganze Lauf).
- **Von Hand gelöscht oder abgebrochen = abgelehnt** (`episodes.downloadDeclined`, v34, Bug 2026-12-26):
  `DownloadService.removeByHand` merkt das bei ungespielten Folgen, Auto-Download lässt sie danach aus und nimmt die
  nächste. Erst ein Download von Hand hebt es auf. Neue Lösch-/Abbrechen-Knöpfe müssen `removeByHand` nehmen, nicht
  `delete`/`cancel` (die sind für das Aufräumen).
- **Video-Folgen** (MIME `video/*`, Benutzerwunsch 2026-11-12) lädt Auto-Download **immer nur über WLAN**, auch bei
  „Immer" – sie sind ein Vielfaches größer. „Jetzt über Mobilfunk laden" geht wie sonst von Hand. **Von Hand**
  (Folgen-Menü → Herunterladen / Erneut herunterladen) fragt die App bei Video-Folgen vorher nach
  (`askVideoDownloadWifiOnly`, Stufe 2b): „Video-Folge herunterladen? – Video-Folgen sind groß – diese hat ca. X"
  (ohne Feed-Größe: „meist sehr groß") mit **Nur WLAN** (vorgeschlagen) / Sofort laden / Abbrechen. Playlist → „Alles
  herunterladen" lädt Video-Folgen nur über WLAN (Satz im Bestätigungsdialog); Audio unverändert sofort. Dateiendung aus dem
  MIME-Typ (`mp4`, `m4v`, `mov`, `webm`); 96-h-Regel und Speicherlimit gelten unverändert.
- **Ziel-Playlist** (optional pro Podcast, „Neue Folgen zur Playlist hinzufügen"; Benutzerwunsch 2026-09-30): jede
  **neue** Folge kommt beim Refresh sofort ans Ende dieser Playlist, ob sie geladen wird oder nicht (siehe nächster
  Punkt); **ältere** Folgen (z. B. vom Abonnieren) erst, wenn Auto-Download sie lädt. Umbenannt →
  Name wird nachgeführt; gelöscht → beim nächsten Auto-Download unter dem gespeicherten Namen neu angelegt
  (`DownloadService._targetPlaylist`) – **einmal**, auch wenn mehrere Podcasts darauf zeigten: Alle Podcasts mit der alten
  ID zeigen danach auf die neue; gibt es schon eine Playlist mit genau dem Namen, wird sie wiederverwendet. Aufrufe laufen
  nacheinander (`_playlistLock`), damit zwei gleichzeitige nicht doppelt anlegen.
  **Von Hand** (GitHub-Issue 32, 2026-12-21): „Herunterladen" im Folgen-Menü hängt die Folge ebenfalls an die
  Ziel-Playlist (`DownloadService.downloadByHand`), egal ob Auto-Download an oder aus ist; die Themen-Auswahl gilt.
  Nicht bei „Erneut herunterladen", im Menü innerhalb einer Playlist, bei „Alles herunterladen" und beim Download-Tipp des Players.
- **Neue Folgen sofort in die Playlist** (Benutzerwunsch 2026-10-10 für Auto-Download **Aus**; seit 2026-12-26 in jedem
  Modus): Der Refresh hängt die neu hinzugekommenen Folgen (`addedAt` = Abruf, Status `neu`) **einmalig** ans Ende der
  Playlist – ohne Download, ohne Budget (`PodcastRepository._playlistNewEpisodes` → `DownloadService.addNewToPlaylist`,
  älteste zuerst). Die Anzahl N und das Speicherlimit begrenzen nur die Downloads; vorher fehlte bei N = 3 die vierte
  Folge in der Playlist. Noch nicht geladene Folgen werden gestreamt, auch bei „Nur WLAN" (also evtl. über Mobilfunk).
  Der Themen-Filter gilt auch hier (leere Auswahl = nichts); der Erst-Import beim Abonnieren, verschobene Feeds und
  Folgen, die „Neue als gespielt markieren" schon erfasst hat, zählen nicht. Von Hand entfernte Folgen kommen nicht
  wieder (kein Auffüllen auf N). Ältere Folgen: langes Drücken auf den Podcast bzw. das Thema („… in Playlist").
  Lädt Auto-Download ältere, noch nicht eingereihte Folgen, kommen auch die als Gruppe **älteste zuerst** hinein.
  `episodes.playlistOffered` (v33) merkt sich, dass eine Folge schon eingereiht war: Wird sie später automatisch geladen,
  kommt sie nicht noch einmal hinein.
- Manuelle Downloads (langes Drücken → „Herunterladen") laufen über jedes Netz.
- **Vorläufige Podcasts** (`podcasts.provisional`) werden nie heruntergeladen – weder automatisch noch von Hand
  (`DownloadService.download` lehnt ab); erst nach „Abonnieren".
- **„Jetzt über Mobilfunk laden"** (Benutzerwunsch 2026-10-05): Eine Folge, die auf WLAN wartet, lässt sich per Menü
  (langes Drücken) oder Knopf im Downloads-Tab sofort über jedes Netz laden (`DownloadService.downloadNow`). Das Paket kann
  eine wartende Aufgabe nicht ändern, also wird sie abgebrochen und neu eingereiht; das späte „abgebrochen" der alten
  Aufgabe wird einmal ignoriert (`_replacing`), sonst setzte es den schon laufenden neuen Download zurück auf „wartet".

### Wartung (`runMaintenance`)
Reihenfolge: Abgleich → 96-h-Löschung → Speicherlimit → Auto-Download. Läuft beim App-Start (nach dem Refresh), nach jedem
Pull-to-Refresh (alle Feeds oder nur ein Podcast auf seiner Seite), beim **Schließen** der Podcast-Einstellungen (nicht bei jeder Änderung darin – sonst lädt das
Einschalten von Auto-Download sofort mit der alten Anzahl; Bug 2026-09-30), nach Änderung des Limits und über „Jetzt aufräumen" (Downloads-Tab, Optionen).
Bei geschlossener App nur, wenn die Suche im Hintergrund eingeschaltet ist (`background-search.md`); ihre Engine wird
danach beendet, „Letzte Suchen" hält höchstens 40 Einträge (SharedPreferences). Gleichzeitige Aufrufe teilen sich einen Lauf.

### Abgleich (`reconcile`)
- Dateien ohne Eintrag (oder mit `failed`-Eintrag) → löschen (Waisen, Reste).
- `done`-Eintrag ohne Datei → Eintrag entfernen, Folge wird wieder gestreamt.
- `queued`/`running`-Eintrag, aber das Paket kennt die Aufgabe nicht mehr (App wurde beendet):
  Datei da → `done` (Meldung verpasst); sonst → Eintrag entfernen. Folgen, die gerade eingereiht werden (Invariante 7),
  zählen als laufend; vor dem Entfernen wird das Paket ein zweites Mal gefragt.
- **Teildateien des Pakets** (`com.bbflight.background_downloader<Zahl>`, `DownloadTaskRunner.kt`) im App-Cache und im
  App-Ordner (`getApplicationSupportDirectory()`, Eltern-Ordner von `episodes/`; große Downloads legt das Paket dort ab)
  werden gelöscht – **nur wenn kein Download läuft** und keiner eingereiht wird (`_deleteDownloaderTempFiles`). Grund:
  Nach endgültigem Fehlschlag mit Fortsetzungsdaten oder Prozess-Ende bleiben sie sonst für immer liegen. Nur exakter
  Namensanfang, nur Dateien, nie in Unterordner. Die Ordner kommen aus `providers.dart` (aus `episodes/` abgeleitet:
  Android legt `files/` und `cache/` nebeneinander).
- Beim Abspielen: Fehlt die Datei plötzlich, wird der Eintrag entfernt und gestreamt.
- Abo kündigen → laufende Downloads abbrechen, alle Dateien und Einträge des Podcasts löschen, Cover aus dem Cache.

### Caches
- Cover-Bilder: `CoverCacheManager` (`lib/data/storage/cover_cache.dart`) mit fester Obergrenze: 300 Objekte, 30 Tage. ✅
  Zusätzlich **max. 150 MB** (`CoverCacheManager.maxBytes`, Bug 2026-12-01): Feed-Cover sind oft 1–5 MB, 300 davon wären
  bis zu ~1 GB. Beim App-Start (`trimToSize`) fliegen die am längsten nicht benutzten, bis die Grenze eingehalten ist. ✅
  Dekodiert wird nur in Anzeigegröße (`CoverImage`, `memCacheWidth`). ✅
  Beim Abo-Kündigen werden Podcast- und Folgen-Cover aus dem Cache entfernt. ✅
- **Kapitelbilder** (aus MP3-Tags): Dateien in `chapter_images/` (`ChapterImageStore`), insgesamt max. 60 MB; beim
  App-Start werden die Bilder nicht mehr vorhandener Folgen gelöscht, danach die ältesten Folgen, bis das Limit
  eingehalten ist. Dekodiert wird nur in Anzeigegröße (`cacheWidth`). Web-Adressen (JSON-`img`) laufen über den
  `CoverCacheManager`. ✅
- **Personenfotos** (`podcast:person`, `PeopleRow`): über den `CoverCacheManager` (keine eigene Ablage), dekodiert in
  Anzeigegröße (48 pt × Pixeldichte, `memCacheWidth`); geladen nur, solange die Beschreibung offen ist. Die Personen
  selbst liest `episodePeopleProvider` (autoDispose) nur beim Anzeigen. ✅
- HTTP-Antworten werden mit Größenlimit gelesen (30 MB), Feed-XML nach dem Parsen verworfen. ✅
- Temporäre Dateien (Backup-ZIP, OPML-Export) nach dem Teilen löschen.
- Kopien des Datei-Pickers (OPML-Import, Backup-Wiederherstellung) werden direkt nach dem Einlesen gelöscht. ✅
- Backup-Schnappschüsse und entpackte Sicherungen (App-Cache `aapodcastguru/`) werden im `finally` gelöscht. ✅
- Export/Backup werden direkt über den Speichern-Dialog geschrieben – keine liegenbleibenden Dateien. ✅

### Sichtbarkeit
Downloads-Tab: „x von y belegt" + Balken, jede Datei mit Größe, 🧹 „Jetzt aufräumen". Optionen: Limit + „Jetzt aufräumen".

## Arbeitsspeicher
- Jede `StreamSubscription`, jeder `Timer`, `AnimationController`, `TextEditingController`, `ScrollController`
  wird in `dispose()` bzw. `ref.onDispose` freigegeben.
- Genau eine Player-Instanz (`PodcastAudioHandler`, erstellt in `main()`). Keine Player-Objekte in Widgets anlegen. ✅
- Nach 10 Minuten Pause gibt der Handler den Player (Decoder, Netzwerkpuffer) frei – auch nach einer Pause durch das
  System (Kopfhörer, Bluetooth, andere App; `playback.md`, Bug 2026-12-01). ✅
- `MainActivity` gibt beim Ende der Activity die Handler **aller** eigenen Kanäle frei (`ownChannels`): Die Engine lebt
  für die Hintergrund-Wiedergabe weiter, die Handler hielten sonst die beendete Activity im Speicher (Bug 2026-12-01). ✅
- **Hilfs-Isolates enden mit der App** (Bug 2026-12-26): Android kann die Engine beenden und den Prozess behalten (Suche im
  Hintergrund, App weggewischt). Isolates, die das Haupt-Isolate gestartet hat, laufen dann weiter – und weil alle sich
  einen Heap teilen, blieb der ganze Speicher der App stehen, rund 50 MB je Mal (gemessen: 340 → 800 MB nach zehn Suchen).
  Schuld waren zwei Isolates von `background_downloader`; Drift beendet seines selbst. Abhilfe: angepasste Kopie
  `third_party/background_downloader` (`PATCH.md`). Neue Pakete mit `Isolate.spawn` darauf prüfen. Test:
  `downloader_isolates_test.dart`. ✅
- **Fehlerprotokoll** (`lib/core/error_log.dart`): unbehandelte Fehler (`FlutterError.onError`,
  `PlatformDispatcher.onError`, App-Start-Schritte, Wiederherstellen) landen in `logs/errors.log` im App-Ordner; höchstens
  2 Dateien à 128 KB (volle Datei → `errors.log.1`), je Eintrag max. 1000 Zeichen + 15 Stack-Zeilen, derselbe Fehler
  innerhalb einer Minute nur einmal. Nur auf dem Gerät; Optionen → Info → „Fehlerprotokoll speichern" (Speichern-Dialog). ✅
- Sleep-Timer: ein `Timer` bis 30 s vor Ablauf, dann einer fürs Ausblenden – beide nur während der Wiedergabe,
  in `dispose()` beendet; Stream in `dispose()` geschlossen. ✅
- Sleep-Timer „Bis Ende des Kapitels": **kein** eigener Timer (prüft in `_onPosition`); gemerkt wird nur die
  Kapitel-Start-Liste der aktuellen Folge (eine Liste, beim Folgenwechsel ersetzt). ✅
- Schütteln (`ShakeDetector.kt`): Sensor nur angemeldet, solange `ShakeSensor.shakes` einen Zuhörer hat (nur bei
  Minuten-/Kapitel-Timer während der Wiedergabe), Abo in `dispose()` beendet (Test `dispose switches the sensor off`).
  Das Kotlin-Objekt hält nur den App-Kontext und den Kanal der Engine – **nie die Activity** –, damit es bei
  ausgeschaltetem Bildschirm weiterläuft, ohne sie festzuhalten; ein einziger Engine-Lebenszyklus-Zuhörer meldet den
  Sensor ab, wenn die Engine endet. ✅
- Cover-Farbe fürs Bedienfeld (`coverSeedColor`): eine 24-px-Kopie wird einmal gelesen und sofort wieder aus dem
  Bild-Cache entfernt (`tinyRgba`, wie die Helligkeit des Hintergrunds); das Ergebnis lebt nur, solange der Player offen
  ist (`autoDispose`-Provider), höchstens ein Wert je Cover. ✅
- Auto-Sleep-Timer: **kein** eigener Timer – geprüft wird nur beim Play in der App; gemerkt werden zwei
  Zeitpunkte (Fensterbeginn); der `autoSleepStarts`-Stream wird in `dispose()` geschlossen (Test). ✅
- Hänger-Erkennung: Timer existiert nur während der Wiedergabe; Timer und `problems`-Stream werden in `dispose()`
  beendet (Test `the watchdog only runs while playing`). ✅
- Der Live-Positions-Stream wird nur abonniert, solange Mini-/Vollbild-Player sichtbar sind (`autoDispose`). ✅
- Player-Bedienfeld „Sternenhimmel" (`PanelBackground`, Benutzerwunsch 2026-10-27): ein `Timer.periodic` (60 s), der die Sterne neu
  verteilt – **nur** im Player (die Vorschauen in Optionen bleiben still), **nur** bei diesem Design und **nur** solange die App im
  Vordergrund ist (`WidgetsBindingObserver`; im Hintergrund/bei Bildschirm aus gibt es keinen Timer), in `dispose()` beendet.
  Kosten: ein Neuzeichnen der Karte pro Minute plus 0,9 s Überblendung, keine Animation sonst. Tests: `panel_reshuffle_test.dart`. ✅
- `audio_service` nutzt für Benachrichtigungs-Cover den begrenzten `CoverCacheManager` (kein zweiter Cache). ✅
- Video-Folgen (`playback.md` „Video"): höchstens **eine** Texture (`SurfaceProducer`) für die ganze App, gezählt über
  `acquire`/`release` der Widgets; freigegeben, sobald kein Widget sie zeigt, die App im Hintergrund ist oder der
  Provider endet (`dispose`); im Hintergrund ist die Video-Spur aus (kein Dekodieren). Der Player wird nie verdoppelt.
  Tests: `test/audio/video_output_test.dart`, Widget-Test prüft, dass nach dem Schließen niemand mehr angemeldet ist. ✅
- Android Auto: `CoverProvider` (Kotlin) liest Cover **nur** aus dem `CoverCacheManager`-Ordner, lädt nichts nach und
  legt keine Kopie an; Menülisten sind einmalige DB-Abfragen ohne offene Streams (`CarRepository`). ✅
- Positions-Updates des Players gedrosselt in die DB schreiben (alle 5 s + bei Pause/Seek/Stopp/Folgenwechsel). ✅
- Lange Listen nur mit `ListView.builder`; Bilder mit `memCacheWidth`/`cacheWidth` dekodieren.
- Feed-XML nach dem Parsen verwerfen; Beschreibungen gekürzt speichern.
- Shownotes in eigener Tabelle `episode_notes`: Folgenlisten laden sie nie, nur das geöffnete Sheet bzw. der
  Player-Bereich (`episodeNotesProvider`, autoDispose). Die Tipp-Erkenner der Links (`TapGestureRecognizer`) gehören
  dem State von `NotesText` und werden in `dispose()` bzw. bei neuem Text freigegeben. ✅
- Keine unbegrenzt wachsenden Listen/Maps in Services. Beispiel: `ChapterSkips` merkt höchstens 20 Folgen,
  sein Stream-Controller wird in `PodcastAudioHandler.dispose()` geschlossen. Die Stream-Prüfung im
  `PodcastAudioHandler` (`_streamDurations`, `_streamHints`) merkt höchstens 50 Folgen (älteste fliegt raus). ✅
- Abspielverlauf in der DB auf 100 Einträge begrenzt (`HistoryRepository.addFinished` löscht ältere). ✅

## Tests
- Unit-Tests für alle Regeln oben (mit fake `Clock` und temporärem Verzeichnis).
- `leak_tracker` in Widget-Tests aktiv (`test/flutter_test_config.dart`, Paket `leak_tracker_flutter_testing`,
  nur Dev-Abhängigkeit): Controller/Notifier, die ohne `dispose()` weggeräumt werden, lassen den Testlauf scheitern.
  Bewusst **ohne** `createdByTestHelpers`-Ausnahme – mit ihr blieb ein absichtlich eingebautes Leck unentdeckt. ✅
- Handler und DownloadService: Tests prüfen, dass `dispose()` alle eigenen Streams schließt bzw. abbestellt. ✅
- Soak-Tests (M8), Speicher darf nicht wachsen:
  - **50 Refreshes** von 10 Feeds × 400 Folgen: `flutter test --run-skipped --tags soak test/soak` (misst RSS; wird im
    normalen Lauf und in der CI übersprungen, `dart_test.yaml`). Ergebnis 2026-09-27: 262 → 270 MB, kein Trend. ✅
  - **2 h Wiedergabe auf dem S25:** Folge starten, dann `tool/soak_memory.sh 120 60 > soak.csv` (nur lesend:
    `dumpsys meminfo`, Threads, Wiedergabe-Status je Minute). TOTAL PSS darf keinen steigenden Trend zeigen.
    Ergebnis 2026-09-27 (CRE197, 21:43–23:47): Bildschirm aus ≈ 120 MB (zuletzt 104 MB), Threads konstant ≈ 64,
    kein Wachstum. ✅ Sprünge um ~110 MB sind Grafikspeicher bei eingeschaltetem Bildschirm.
    Um 22:22 wurde der Prozess von außen beendet (`SIGNALED`, Signal 9, kein Absturz, Speicher davor flach) – Ursache offen.
