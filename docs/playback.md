# Wiedergabe

## Aufbau (M3 ✅)
```
UI (Mini-/Vollbild-Player, EpisodeTile)      Benachrichtigung / Sperrbildschirm / Bluetooth
                 \                                   /
                  PodcastAudioHandler  (lib/audio/podcast_audio_handler.dart)
                  – eine Instanz, erstellt in main() via AudioService.init
                  – Regeln: Position, Gespielt am Ende, Fortsetzen, Boost, Pause-Timeout
                 /                                   \
   PlayerEngine (Interface)                   PlaybackRepository / SettingsRepository (DB)
   └─ JustAudioEngine (just_audio/ExoPlayer)
   └─ FakePlayerEngine (Tests, test/support/)
```
- `audio_service` stellt Hintergrund-Dienst, Medien-Benachrichtigung, Sperrbildschirm und Kopfhörer-/Bluetooth-Tasten bereit
  und ruft dieselben Methoden auf wie die UI (`play`, `pause`, `seek`, `rewind`, `fastForward`, `stop`).
- `PlayerEngine` kapselt `just_audio`, damit die Logik ohne echtes Audio testbar ist (`test/audio/podcast_audio_handler_test.dart`).
- In `main()` wird die Datenbank **vor** dem Handler erzeugt und per Override in Riverpod eingespeist
  (`databaseProvider`, `audioHandlerProvider`). UI-Streams: `mediaItemProvider`, `playbackStateProvider`, `positionProvider`.
- Quelle: Streaming der `audioUrl`. Ab M4: lokale Datei, falls heruntergeladen.
- Keine Geschwindigkeitsregelung, kein Stille-Kürzen (bewusst weggelassen). Sleep-Timer: seit 2026-09-28 (siehe unten).

### Zustandsmeldungen (Stolperfalle)
`just_audio` meldet **keinen** neuen Zustand, wenn es beim Folgenwechsel schon spielte (`playing` bleibt `true`, `play()`
ändert nichts). Der Handler ruft deshalb nach dem Laden sowie nach `play()`/`pause()` selbst `_broadcastState()` auf –
sonst bleibt der Play-Button auf „Play" stehen. Die `FakePlayerEngine` bildet dieses Verhalten bewusst nach;
Regressionstest: „switching episodes while playing reports "playing"".

### Anfragen während des Ladens (Bug 2026-12-01)
Ein Stream braucht auf dem A05s oft Sekunden zum Laden. Was in dieser Zeit passiert, gewinnt – der Handler prüft nach
jedem `await` erneut (C#: wie ein Task, der nach dem `await` seinen CancellationToken prüft):
- **Andere Folge:** Das Laden der alten wird abgebrochen (`_engine.stop()`, just_audio meldet „Loading interrupted"),
  dann wird die neue geladen. Es laufen nie zwei Ladevorgänge gleichzeitig (`_loadEpisode`, `_loadInFlight` mit
  Folgen-ID). Früher spielte die alte Folge unter dem Titel der neuen und schrieb ihre Position in die neue.
- **Pause/Stopp:** `_playIntent` zählt Play-, Pause- und Stopp-Anfragen; ein Play, das auf sein Laden wartete, startet
  nur, wenn nichts Neueres kam. Früher spielte die Folge trotzdem los und stoppte 10 Minuten später mitten im Hören.
- **Sprung (±15/30 s, Slider):** wird nach dem Laden nachgeholt (`_seekAfterLoad`).
- **Abgebrochenes Laden ist kein Fehler** (`EngineErrorKind.interrupted`): Früher hielt die Fehlerbehandlung die
  heruntergeladene Datei dann für kaputt und löschte sie.
- **Kaltstart** (Bluetooth-/Auto-Taste startet die beendete App): `play()` holt erst die letzte Folge
  (`restoreLastEpisode`, gemeinsamer Lauf mit dem App-Start) und spielt sie dann – früher tat „Play" nichts.
Tests: Gruppe „requests during a slow load (bug 2026-12-01)" in `test/audio/podcast_audio_handler_test.dart`
(`FakePlayerEngine.holdLoads`).

## Android-Besonderheiten
- Manifest: Service `AudioService` (Typ `mediaPlayback`), `MediaButtonReceiver`, Rechte `WAKE_LOCK`, `FOREGROUND_SERVICE`,
  `FOREGROUND_SERVICE_MEDIA_PLAYBACK`. `MainActivity` erbt von `AudioServiceActivity`.
- `androidStopForegroundOnPause: false`: Der Dienst bleibt in der Pause im Vordergrund, weil Android 12+ (Samsung besonders)
  einen Neustart aus dem Hintergrund verbieten kann. Dafür beendet der Handler nach **10 Minuten Pause** selbst
  (`stop()`): Player wird freigegeben, Benachrichtigung verschwindet, Position ist gespeichert. Das gilt auch für eine
  Pause **durch das System** (Kopfhörer ab, Bluetooth weg, andere App, siehe „Audio-Fokus"): just_audio pausiert dann
  selbst, am Handler vorbei; `_onEngineState` erkennt den Wechsel „spielt → pausiert" und macht dasselbe wie `pause()`
  (Position mit der zuletzt gemeldeten Stelle speichern, 10-Minuten-Timer). Bis 2026-12-01 blieben Player und
  Benachrichtigung danach bis zum Prozessende. Spielt es von selbst weiter (nach einem Anruf), endet der Timer.
- App im Task-Switcher weggewischt: läuft weiter, wenn gerade gespielt wird, sonst `stop()`.
- Benachrichtigungs-Symbole: `android/app/src/main/res/raw/keep.xml` verhindert, dass der Release-Build sie entfernt.
- Cover in der Benachrichtigung kommen aus dem begrenzten `CoverCacheManager` und werden auf 512 px verkleinert.

### Sleep-Timer (Benutzerwunsch 2026-09-28)
Code: `lib/audio/sleep_timer.dart` (Einstellung), `PodcastAudioHandler` (Abschnitt „sleep timer"),
Knopf in der festen Knopfreihe des Vollbild-Players (`PlayerActionBar`, `ui-ux.md`; Auswahl: `SleepTimerButton.choose`).
- Auswahl: Aus · 5 · 15 · 30 · 60 Minuten · **Eigene Zeit…** (Zahlenfeld, ganze Minuten 1–3600, „Starten" nur bei
  gültigem Wert; gesetzt steht dort „Eigene Zeit: n Minuten") · **Bis Ende des Kapitels** (nur im Player, nur bei Folgen
  mit Kapiteln) · Bis Ende der Folge. Nur im Arbeitsspeicher.
- Auch der schon gewählte Eintrag reagiert auf Tippen (`toggleable`): „Eigene Zeit" lässt sich so ändern, eine feste
  Zeit startet neu.
- **Minuten = Spielzeit:** Eine `Stopwatch` läuft nur während der Wiedergabe; in der Pause steht der Countdown.
  Dazu genau ein `Timer` bis zum Ablauf, nur während der Wiedergabe (kein Sekunden-Takt; die Anzeige „noch mm:ss"
  rechnet beim Neuzeichnen, das der Positions-Stream ohnehin auslöst). **Langes Drücken** auf den Knopf zeigt die
  Restzeit als Infobox in aufgerundeten Minuten (`SleepTimerButton.showRemaining`, `ui-ux.md`).
- **Ausblenden** (Benutzerwunsch, zuerst 10 s, dann 30 s): die letzten 30 s (`sleepFadeDuration`) senkt ein zweiter
  Timer die Lautstärke in 100 Schritten (alle 0,3 s) auf 0 (`PlayerEngine.setVolume`, unabhängig vom Boost).
  **Kurve kubisch** (`sleepFadeVolume`: Anteil³ ≈ gleiche dB-Schritte: nach der Hälfte −18 dB, bei einem Viertel Restzeit −36 dB). Linear klang
  es wegen des logarithmischen Gehörs, als würde nur in den letzten ~5 s ausgeblendet (Benutzer-Rückmeldung).
  Dieser Timer entsteht erst 30 s vor Ablauf und nur während der Wiedergabe.
- Die Kurve erreicht **1 s vor Ablauf** 0 % (1/30 der Ausblendzeit) – die letzte Sekunde läuft stumm. Dann `pause()`.
  **Die Lautstärke bleibt danach unten** und kommt erst **unmittelbar vor dem nächsten Play** zurück (`_volumeBeforePlay`):
  Android spielt nach „Pause" noch den Audiopuffer aus, ein Hochsetzen direkt danach war als kurzes lautes Aufblitzen
  hörbar (Benutzer-Rückmeldung). Pausieren während des Ausblendens lässt die Lautstärke ebenfalls unten; Play setzt
  direkt auf den passenden Ausblend-Wert und blendet weiter aus. „Aus" während der Wiedergabe → sofort 100 %.
  Der 10-Minuten-Pause-Stopp gilt wie sonst; der Timer steht nach Ablauf auf „Aus"
- **Bis Ende der Folge:** Die Folge endet regulär (gespielt, raus aus Playlists), aber die nächste Playlist-Folge startet
  **nicht**; danach „Aus". Gilt auch, wenn das Ende durch ein übersprungenes letztes Kapitel kommt.
- **Bis Ende des Kapitels** (Benutzerwahl 2026-12-02, Recherche „I3", `SleepTimerAtChapterEnd`): pausiert, wo das
  laufende Kapitel endet (Start des nächsten), danach „Aus". Kapitel-Starts liefert `ChapterService.chapterStarts`
  (gleiche Quelle wie die Liste, also auch Kapitel aus den Shownotes); der Handler hält nur die Liste der aktuellen Folge
  (`_sleepStarts`) und liest sie beim Setzen des Timers und bei Folgenwechsel neu. **Positionsbasiert, ohne eigenen
  Timer:** `_onPosition` prüft vor dem Kapitel-Überspringen (ein übersprungenes nächstes Kapitel beendet das laufende
  trotzdem – Pause vor dem Sprung). Ausblenden wie oben in den letzten 30 s **Spielzeit** (Restposition ÷ Tempo), nur
  bei echten Stufen (≥ 0,5 %) wird `setVolume` gerufen; am Ende ggf. noch hart 0 %, dann Pause. Spulen/Kapitel antippen
  (`seek`) → der Timer gilt für das Kapitel an der neuen Stelle. Restzeit (`sleepTimerState.remaining`) bis
  Kapitelende ÷ Tempo – der Knopf zeigt „noch mm:ss", vor dem Laden der Kapitel „Bis Kapitelende". Im **letzten Kapitel**
  endet er mit der Folge wie „Bis Ende der Folge" (keine nächste Playlist-Folge). Nicht beim Auto-Sleep-Timer wählbar.
- **Schütteln verlängert** (Benutzerwahl 2026-12-02, Recherche „I2"; Schalter Optionen → Hören, Standard an,
  `settings['player.sleepShake']`): Bei laufendem Minuten- oder Kapitel-Timer startet kurzes Schütteln die Minuten neu
  (volle Dauer, Auto-Timer bleibt automatisch) bzw. wartet ein Kapitel länger (im letzten Kapitel: nichts mehr zu
  verlängern). Die Lautstärke geht sofort auf 100 % – mitten im Ausblenden ist das selbst die hörbare Bestätigung. Dazu
  ein kurzes **System-Haptik-Signal** (`HapticFeedback`, keine Berechtigung; wirkt nur, wenn „Berührungsvibration" im
  System an ist) und die Infobox „Sleep-Timer verlängert" (`sleepExtensions`-Stream → `app_shell.dart`).
  „Bis Ende der Folge" lässt sich nicht verlängern. **Sensor nur bei Bedarf:** `ShakeDetector.kt` (Beschleunigungssensor,
  `SENSOR_DELAY_GAME`) läuft nur, solange der Handler `ShakeSensor.shakes` abonniert – also nur bei Minuten-/Kapitel-Timer
  **und** laufender Wiedergabe **und** Schalter an (`_updateShakeListening`); Pause, „Aus", Ablauf oder `dispose` melden
  ihn ab. Erkennung wie Squares „seismic": ≥ 3/4 der Messwerte der letzten 0,5 s über 13 m/s² (Ruhe ≈ 9,8), danach 2 s
  Sperre. Funktioniert bei ausgeschaltetem Bildschirm (Vordergrunddienst der Wiedergabe). Kein Paket, keine Berechtigung.
- Folgenwechsel lässt den Timer weiterlaufen. „Aus" bricht ihn ab.
- **Verfällt nach 1 Stunde Stillstand** (Benutzerwunsch 2026-10-18): Wurde die Wiedergabe gestoppt und lief danach eine Stunde
  lang nichts (`sleepIdleExpiry`), gilt der Timer als abgelaufen – egal ob Minuten oder „Bis Ende der Folge". Sonst
  schlüge er am nächsten Tag bei der ersten Folge zu. Geprüft wird **faul** (ohne Timer): `sleepTimerState` zeigt dann
  „Aus", und das nächste Play (`_tryPlay`) setzt ihn wirklich zurück. Gemessen mit Wanduhrzeit (`DateTime.now()`), damit
  auch Handy-Schlaf zählt. Ein in der Pause neu gesetzter Timer beginnt die Stunde neu.

### Auto-Sleep-Timer (Benutzerwunsch 2026-11-12)
Code: `lib/audio/auto_sleep_timer.dart` (Einstellung + Zeitfenster-Logik, reine Funktionen), `PodcastAudioHandler`
(Abschnitt „auto sleep timer"), Seite `lib/features/settings/auto_sleep_screen.dart` (`ui-ux.md`), Infobox in `AppShell`.
Tests: `test/audio/auto_sleep_timer_test.dart`, Gruppe „auto sleep timer" in `podcast_audio_handler_test.dart`,
zwei Tests „Auto-Sleep-Timer: …" in `widget_test.dart`.
- **Modus** Aus · **Ein** (ein Zeitfenster für jeden Tag) · **Nach Wochentag** (sieben Fenster, jeder Tag einzeln
  abschaltbar). **Standard (frische App und Update): Ein, 22:00–04:00, 30 Minuten** (Benutzerwunsch).
  Gespeichert als JSON in `settings['player.autoSleep']` (`AutoSleepSchedule.encode/decode`; fehlt/kaputt = Standard).
- **Zeitfenster:** Wanduhrzeit des Handys, Beginn gehört dazu, Ende nicht. Ende ≤ Beginn = über Mitternacht; die Nacht
  **gehört zum Tag, an dem sie beginnt** („Freitag 22–04" gilt Freitagabend bis Samstag 04:00, auch wenn Samstag aus
  ist). Gebaut aus Datum + Uhrzeit (`DateTime(j, m, t + 1, h, min)`), nie durch Addieren von Stunden – so endet das
  Fenster auch in der Nacht der Zeitumstellung um 04:00. `nightAt(now)` liefert die **Nacht** (Beginn und Ende), in der
  `now` liegt.
- **Überschneidungen benachbarter Tage** (z. B. Montag 20–06 und Dienstag 00–05) lehnt die Seite ab
  (`overlappingDay`, Nachbesserung 2026-11-12). Kommen sie trotzdem vor (altes Backup, kaputte Daten), führt `nightAt`
  sie zu **einer** Nacht zusammen (auch Ketten über mehrere Tage, eine Woche zurück) – sonst wechselte der Beginn
  mitten in der Nacht und „Abbrechen" hielte nicht.
- **Dauer:** dieselbe Auswahl wie beim Sleep-Timer ohne „Aus" (`SleepTimerButton.pick`), eine Dauer für alle Tage.
  Der Auto-Timer ist danach ein ganz normaler Sleep-Timer (Spielzeit, Ausblenden, Verfall nach 1 Stunde Stillstand).
- **Auslöser nur Play in der App:** `play(fromApp: true)` bzw. `playEpisode(…, fromApp: true)` – Play-Knopf
  (Mini-/Vollbild-Player), Tippen auf Folgen, Playlist-/Podcast-„Abspielen", Lesezeichen, Verlauf, Downloads.
  **Nie** über Android Auto, Benachrichtigung, Sperrbildschirm oder Bluetooth-Tasten: audio_service ruft dort `play()`
  ohne `fromApp` auf (die Wege sind dort nicht unterscheidbar, Auto-Radio = Kopfhörer). Zusätzlich fragt der Handler
  vor dem Start, ob das Handy mit **Android Auto verbunden** ist (`CarConnection`, Kanal `aurallisten/car` in
  `MainActivity.kt`: Content-Provider `androidx.car.app.connection`, Spalte `CarConnectionState` ≠ 0 – dasselbe, was
  die androidx-Bibliothek liest, ohne sie einzubinden; `<queries>`-Eintrag im Manifest). Unbekannt = nicht verbunden.
  Automatisches Weiterspielen in der Playlist ist kein neues Play.
- **Kein Überschreiben:** Läuft schon ein Timer (manuell oder automatisch), passiert nichts.
- **Abbrechen gilt für die Nacht:** Schaltet der Benutzer einen automatisch gesetzten Timer auf „Aus" (Player-Knopf
  oder „Abbrechen" in der Infobox), merkt sich der Handler das **Ende** dieser Nacht (`_autoSleepCancelledUntil`, ein
  Wert) und startet vorher keinen neuen. Ist der Timer dagegen **abgelaufen**, startet das nächste Play im Fenster
  wieder einen. Intern gesetzte „Aus" (Ablauf, Folgenende, Verfall) gehen über `_applySleepTimer` und zählen nicht als
  Abbruch.
- **Infobox:** „Sleep-Timer automatisch gestartet: 30 Minuten" mit „Abbrechen" (`autoSleepStarts`-Stream →
  `autoSleepStartsProvider`). „Abbrechen" wirkt nur, solange noch der automatische Timer läuft.
- Kein zusätzlicher Timer: geprüft wird nur beim Play. Der Stream wird in `dispose()` geschlossen (`eviction.md`).

### Hänger-Erkennung (Benutzerwunsch, sparsam)
Code: `PodcastAudioHandler` (Abschnitt „hang detection"), Infobox in `AppShell`.
- **Nur während der Wiedergabe** läuft ein Timer (alle 10 s, `stallCheckInterval`); bei Pause/Stopp gibt es keinen.
  Kosten: ein Vergleich alle 10 s – der Player meldet die Position ohnehin mehrmals pro Sekunde.
- **Hänger** = spielt laut Player, aber die Position steht 3 Prüfungen (≈ 30 s) still (Puffern ohne Ende, Player nach
  Netzfehler stehen geblieben).
- **Korrektur:** Position speichern, Folge an **genau** dieser Stelle neu laden und weiterspielen. Scheitert das Laden
  (kein Netz), neuer Versuch nach 15 s. Höchstens 3 Versuche (`maxRecoveries`), dann sauber anhalten
  (Position bleibt) und Infobox „Die Wiedergabe hing und wurde angehalten …".
- **Kein Hänger und kein Ende:** Position steht **genau auf der gemeldeten Länge**, der Player spielt aber weiter
  (`ready`). Dann war die Länge zu kurz geschätzt (just_audio hält die Position dort fest, der Ton läuft) – die App wartet
  auf das echte Dateiende des Players (`_cappedAtLength`, Bug 2026-11-08). Eine Pause **hinter** der Länge (just_audio
  meldet beim Pausieren die echte Stelle) ist eine normale Pause, kein „Ende in den letzten 3 s".
- Bewegt sich die Position wieder, beginnt die Zählung neu. Pause, Stopp oder eine andere Folge beenden laufende Versuche.
- **Laden scheitert beim Antippen** (kein Netz, Serverfehler): kein Absturz/keine stille Nicht-Reaktion mehr, sondern
  Infobox „Die Folge konnte nicht geladen werden …" (`PlaybackProblem.loadFailed`).
- **Player-Fehler** (ExoPlayer „Playback error", z. B. kein Netz nach einem Sprung): just_audio schaltet dann seinen
  nativen Player ab und pausiert. Früher hielt die App die Folge weiter für geladen; ein späteres Play weckte den halb
  toten Player – Ton lief, Zeitanzeige blieb stehen (Bug 2026-09-28). Jetzt (`_onEngineError`): Position sichern,
  Player freigeben, **frisch** laden – sofort mit den Wiederholungen oben, wenn gespielt wurde, sonst beim nächsten Play.
- **Die eigentliche Ursache der eingefrorenen Zeitanzeige** war der Schieberegler: Er hielt den Finger-Wert fest, bis der
  Sprung bestätigt war – offline bestätigt just_audio ihn nie. Jetzt wird der Finger-Wert beim Loslassen sofort
  freigegeben; `seek` fängt Player-Fehler ab. (Gefunden mit einer Diagnose-Version auf dem S25: Player und Handler
  meldeten laufende Positionen, nur die Anzeige stand.)
- **Fehlerarten** (`_handleFailure`/`_classify`, Benutzerwunsch 2026-09-28). just_audio meldet nur ExoPlayers Typ
  (0 Quelle, 1 Decoder), keinen HTTP-Code – die App ordnet selbst ein:
  - **Lokale Datei** scheitert → **kaputter Download**: Download löschen (`DownloadService.delete`), sofort streamen,
    Infobox „Der Download war beschädigt …". Kein Netz-Check nötig.
  - Decoder-Fehler → **Format nicht abspielbar**, keine Wiederholung.
  - Sonst fragt `checkStream` (`lib/audio/stream_check.dart`) den Server – **nur im Fehlerfall**, nur 1 Byte (`Range`):
    404/410/403 → **„beim Anbieter nicht mehr verfügbar"**, keine Wiederholung · kein Netz/5xx/408/429 → Netzwerk:
    Wiederholungen wie oben · Server antwortet normal → mitten in der Wiedergabe ein Aussetzer (wiederholen); beim
    Laden noch ein Versuch, scheitert der auch → **Format nicht abspielbar** (z. B. Server liefert Text statt Audio –
    ExoPlayer meldet das als Quellen-, nicht als Decoder-Fehler).
  - Antippen ohne Netz → Infobox „nicht geladen werden …", keine automatischen Wiederholungen. Wollte dagegen die
    Playlist selbst weiterspielen, kommt ihre nächste heruntergeladene Folge (`playlists.md`).
  - Geprüft im Emulator mit einem lokalen Test-Feed (404-Folge, Text-statt-Audio-Folge).
- Infoboxen: Jede Meldung ist ein eigenes Objekt (`PlaybackProblemNotice`), sonst zeigte ein Provider die gleiche
  Meldung beim zweiten Mal nicht mehr an.
- **Position bei Fehlern = letzte gemeldete Position** (`_knownPosition` aus dem Positions-Strom), nicht
  just_audios `position`: Nach einem Fehler rechnet just_audio vom letzten *Zustandswechsel* – im Hintergrund kann das
  Minuten oder den ganzen Folgenanfang zurückliegen (Bug 2026-09-28: Neustart von vorn). Nachgestellt im Emulator mit
  `cmd connectivity airplane-mode enable` (hartes Trennen; `svc wifi disable` lässt offene Streams weiterlaufen).
- Nie zwei Ladevorgänge gleichzeitig: Play während eines laufenden Neu-Ladens wartet auf dasselbe Laden (`_loadInFlight`).
- **Kein just_audio-Proxy** (`useProxyForRequestHeaders: false`): Der User-Agent geht direkt über ExoPlayer. Mit Proxy lief
  jeder Stream über einen HTTP-Server in der App (Mehraufwand, unbehandelte Fehler offline, Timeouts gegen den Proxy).
- Nachgestellt im Emulator (`Medium_Phone_API_36.0`, `svc wifi/data disable`, Sprünge per
  `cmd media_session dispatch fast-forward`): kurzer Ausfall → spielt von selbst weiter; langer Ausfall → Infobox,
  Position bleibt, Play nach Netzrückkehr läuft mit laufender Anzeige.
- Gegen das Beenden des ganzen Prozesses durch Android hilft kein Wächter (er stürbe mit) – dafür „Nicht eingeschränkt" unten.

### Akku-Optimierung („Nicht eingeschränkt")
Im Dauertest (2026-09-27) hat Samsung die App bei „Optimiert" nach ~40 min Wiedergabe mit ausgeschaltetem Bildschirm
beendet (Signal 9, trotz Vordergrund-Dienst). Mit „Nicht eingeschränkt" darf das nicht passieren.
- Apps dürfen das **nicht selbst umschalten**. Den System-Dialog (`REQUEST_IGNORE_BATTERY_OPTIMIZATIONS`) gab es bis
  2026-09-29 – **entfernt** (Benutzerwunsch, Play-Store-Richtlinie erlaubt das Recht nur wenigen App-Arten; ein Test
  sichert, dass es nicht im Manifest steht). Samsungs Listen („Nie in Standby" usw.) kann keine App ändern.
- Brücke: `MainActivity.kt` (MethodChannel `aurallisten/battery`: `isExempt`, `openAppSettings`), Dart-Seite
  `lib/audio/battery_optimization.dart` (Interface, im Test ein Fake). Kein zusätzliches Paket.
- **Optionen → Hören → „Hintergrund-Wiedergabe"** zeigt den Status (wird beim Zurückkehren in die App neu geprüft);
  Tippen öffnet **immer die App-Einstellungen** – dort Akku → „Nicht eingeschränkt". Kein automatisches Nachfragen.
- Samsung zeigt Apps in „Grenzen der Hintergrundnutzung" nur, wenn sie kürzlich liefen – dass die App dort zeitweise
  fehlt, ist normal.

## Video (Benutzerwunsch 2026-11-12, Stufen 1–3 ✅)
Video-Folgen laufen über **denselben Player** wie Audio (`decisions.md` 2026-11-12) – Hintergrund, Benachrichtigung,
Hörposition, Sprünge, Kapitel, Sleep-/Auto-Sleep-Timer, Playlists und Android Auto gelten unverändert.
```
PlayerPicture / VideoFullscreenScreen (lib/features/player/video_picture.dart)
        │ acquire()/release(), Texture(textureId)
VideoOutput (lib/audio/video_output.dart, videoOutputProvider)  ← App-Lebenszyklus (AppLifecycleListener)
        │ MethodChannel com.ryanheise.just_audio.video
VideoOutput.java (third_party/just_audio, PATCH.md) → SurfaceProducer → derselbe ExoPlayer wie der Ton
```
- **Ob ein Bild da ist, entscheidet die Datei**, nicht der MIME-Typ: ExoPlayer meldet beim Laden die Spuren
  (`videoFormat` mit Breite, Höhe, Pixel-Seitenverhältnis; `null` = nur Ton). Ein `.mp4` ohne Bild zeigt also das Cover,
  eingebettete Cover-Bilder (JPEG/PNG-Spur) zählen nicht. Drehung im Container wird nicht ausgewertet (bei Podcasts selten).
- **Bildfläche nur, solange sie zu sehen ist:** Widgets, die das Video zeigen, melden sich an (`acquire`, gezählt –
  Player und Vollbild teilen **eine** Texture). Erst dann und nur bei sichtbarer App (`resumed`/`inactive`) hängt
  `VideoOutput` eine Texture an und schaltet die **Video-Spur ein**. Andere App, Bildschirm aus, Player geschlossen →
  Texture freigegeben, **Video-Spur aus** (`TrackSelectionParameters.setTrackTypeDisabled`): nur Ton, im Hintergrund
  wird nichts dekodiert (ohne Abschalten würde ExoPlayer in eine Platzhalter-Fläche weiterdekodieren). Beim Einschalten
  springt ExoPlayer an die aktuelle Stelle (vom letzten Schlüsselbild) – kurzer Ruck im Ton möglich, dafür sofort Bild.
- Bis das erste Bild auf der Texture liegt (`firstFrame`), zeigt der Player das Cover auf schwarzem Grund.
- **Player:** statt des quadratischen Covers das Video, so breit wie möglich und nie höher als das Cover wäre
  (`PlayerPicture`), unten rechts ⛶. **Tippen → Vollbild** (`VideoFullscreenScreen`, eigene Route auf dem Root-Navigator):
  schwarz, `immersiveSticky`, quer bei breitem Bild (hochkant bei hohem); Tippen zeigt/versteckt Schließen, −15/Play/+30
  und Slider, beim Spielen verschwinden sie nach 3 s (`videoControlsHideDelay`). Verlassen → 2 s hochkant (`videoPortraitHold`, sonst bliebe ein flach
  liegendes Handy quer), dann Ausrichtung wieder frei, `edgeToEdge`. Hat die nächste Folge kein Bild (oder stoppt der Player), schließt sich das Vollbild selbst.
- **Android Auto:** nur Ton und Cover (Video im Auto ist verboten; die App ist dann im Hintergrund).
- **Grenzen:** Eine MP4-Datei wird beim Streamen samt Bild geladen, auch wenn nur der Ton läuft (nur HLS könnte auf
  eine Ton-Spur wechseln). Downloads: `eviction.md` (Auto-Download von Video nur über WLAN).
- **Stufe 2 ✅ (Benutzer: nur 2a + 2b):** Optionen → Hören → **„Bild bei Video-Folgen"** (Schalter, Standard an,
  `settings` `player.videoPicture` = `false` für aus, `videoPictureOnProvider`): aus → der Player zeigt immer das Cover,
  `PlayerPicture` meldet keine Texture an, die Video-Spur bleibt aus (nur Ton, spart Akku; gestreamt wird die Datei
  trotzdem ganz geladen – steht als Hinweis unter dem Schalter). **Download-Rückfrage** für Video-Folgen: `eviction.md`.
  **Geparkt (2c):** Audio-/Video-Fassung derselben Folge (`podcast:alternateEnclosure`, mehrere `enclosure`) – selten,
  die Sender aus dem Test haben getrennte Audio- und Video-Feeds.
- **Stufe 3 ✅ Bild im Bild (PiP):** Läuft ein Video sichtbar (Player oder Vollbild, Texture zeigt ein Bild) und spielt,
  wechselt die App beim Verlassen (Home, App-Wechsel) in ein kleines Fenster. Android 12+: `setAutoEnterEnabled`,
  älter: `onUserLeaveHint` → `enterPictureInPictureMode` (`MainActivity.kt`, Kanal `aurallisten/pip`,
  `android:supportsPictureInPicture` im Manifest). Dart: `PictureInPictureHost` um die ganze App
  (`MaterialApp.builder`) meldet per `update` (dedupliziert), ob gewünscht, Seitenverhältnis (Android erlaubt 1:2,39 …
  2,39:1) und Tastennamen; im Fenster zeigt er nur das Video, die App bleibt offstage erhalten.
  - Tasten im Fenster: −15 s / Play-Pause / +30 s als `RemoteAction` → Medientasten an den `MediaButtonReceiver` von
    `audio_service` (derselbe Weg wie Bluetooth-Tasten). Play-Pause wechselt mit dem Zustand.
  - Pausiert oder kein Video im Bild → kein Fenster (Home bleibt Home). Fenster geschlossen (×) → App im Hintergrund,
    Texture frei, Ton läuft weiter. Vergrößern → zurück in den Player.
  - Lebenszyklus: Im Fenster ist die Activity pausiert (`inactive`), daher bleibt die Texture angemeldet.
  - Optionen → Hören → **„Bild im Bild"** (Standard an, `player.videoPip` = `false` für aus; nur wählbar, wenn
    „Bild bei Video-Folgen" an ist).
  - Auf dem A05s geprüft (2026-11-12): Fenster erscheint, Tasten wirken, nach × spielt der Ton bis zum Folgenende.
  - Tests: Widget-Test „video episode: picture-in-picture only while a playing video is shown" (`FakePictureInPicture`).
- **Vollbild schließt sich** erst, wenn das Bild **1 s** fehlt und weder ein Suchlauf noch ein Laden/eine Erholung läuft
  (`videoCloseCheckDelay`, `handler.isScanning`/`isLoading`) – also bei einer Audio-Folge oder gestopptem Player, nicht
  beim gedrückt gehaltenen Skip-Knopf oder nach einem Netz-Aussetzer (Bug 2026-12-01).
- Tests: `test/audio/video_output_test.dart` (Anmelden, Hintergrund, Freigabe), Widget-Test „video episode: camera in
  the list, picture in the player, full screen" (`test/widget_test.dart`, mit `FakeVideoOutput`).

## Audio-Fokus & Kopfhörer
Übernimmt `just_audio` (Standard `handleInterruptions: true`):
- Anruf / andere App mit Audio → Pause; nach einer **kurzen** Unterbrechung (z. B. Anruf) geht es automatisch weiter.
- Navigationsansage → leiser (Ducking).
- Kopfhörer abgezogen / Bluetooth getrennt → Pause.
- **Medientasten (Bluetooth/Kabel), Stand 2026-10-19:** „Pause" pausiert **nur**, „Play" spielt **nur**; erst die echten
  Umschalter (Play/Pause, Kopfhörer-Taste) schalten um. Hintergrund: Ein Kopfhörer mit Multipoint (Shokz OpenRun Pro 2)
  schickt bei einem Anruf auf dem anderen Handy „Pause" an alle Geräte, teils mehrfach. `audio_service` machte daraus
  einen Umschalter – das zweite „Pause" startete einen schon pausierten Podcast, der dann ins Leere spielte. Behoben in
  der angepassten Plugin-Kopie `third_party/audio_service` (`PATCH.md`). Nicht abgedeckt: ein „Play" vom Kopfhörer
  (z. B. „Anruf beendet") startet weiterhin – es ist von einem echten Tastendruck nicht zu unterscheiden.

## Sprünge
−15 s / +30 s im Vollbild-Player und in der Benachrichtigung (Grenzen: 0 und Dauer).
- **Gedrückt halten = Suchlauf** (Benutzerwunsch 2026-10-20, nur die Knöpfe im Player): Solange ein Skip-Knopf gehalten
  wird (langes Drücken), läuft die **angezeigte Position** alle 100 ms um 15 s vor bzw. zurück (`startScan`/`stopScan`,
  `scanTick`/`scanStep`). Das Audio wird dabei **gestoppt und entladen** (wie nach dem Pause-Timeout) – es wird nichts
  gelesen, gespielt oder gestreamt, auch keine Seeks. Die Position steht nur im Anzeige-Strom (`_setIdlePosition`), nicht in
  der DB und nicht im Benachrichtigungs-Zustand. Grenzen: 0:00 und **1 s vor dem Ende** (ein Suchlauf beendet die Folge nie).
  Loslassen: Position wird **einmal** gespeichert (vorläufige Podcasts nichts) und, **wenn vorher Wiedergabe lief**, spielt
  sie exakt dort weiter (`_exactStart`); war sie pausiert, bleibt sie pausiert. Play/neue Folge während des Suchlaufs beenden
  ihn zuerst (`_finishScan`). Der Tooltip der Knöpfe löst nicht mehr per Langdruck aus (sonst gewänne er die Geste).
  Wird der Knopf losgelassen, während das Audio noch gestoppt wird, endet der Suchlauf sofort (`_scanRequested`; bis
  2026-12-01 lief er dann endlos weiter).

## Hörposition
- Gespeichert: alle **5 s** während der Wiedergabe, bei Pause, Seek, Stopp und Folgenwechsel.
- **Vorläufige Podcasts** (`ui-ux.md`): nichts wird gespeichert – weder Position noch Status, Dauer, Verlauf,
  „zuletzt gespielt" oder Boost (`PlaybackRepository.isProvisional`, bei jedem Schreiben geprüft).
- Fortsetzen: **3 s** vor der gespeicherten Position – aber unter **15 s** gespeicherter Position ab **0:00**
  (`PodcastAudioHandler.resumeStart`; der Mini-Player zeigt dann 0:00). Ausnahme: nach einer Unterbrechung
  (Netzfehler, Hänger) oder einem Sprung ohne geladenes Audio geht es exakt an der Stelle weiter.
- Erst ab **15 s** gilt eine Folge als `angefangen` – neu wie erneut abgespielt (`data-model.md` → Episoden-Status).
- **Erst das Ende der Datei** macht eine Folge `gespielt` (`playedAt` = jetzt, Position = 0), Player wird gestoppt, ggf.
  nächste Playlist-Folge (`playlists.md`). Die Anzeige bleibt danach **am Ende** stehen (Gesamtlänge statt 0:00, auch
  nach App-Neustart für die letzte Folge; Benutzerwunsch 2026-10-04); Play startet die Folge trotzdem von vorn. Die frühere **98-%-Regel ist abgeschafft** (Benutzerwunsch 2026-10-03): bis
  zur letzten Sekunde wird die Position normal gespeichert, die Folge bleibt in ihren Playlists.
- Eine gespielte Folge erneut abspielen → startet bei 0; ab 15 s ist sie wieder `angefangen` (`playedAt` gelöscht → keine
  Löschung nach 96 h), darunter bleibt sie `gespielt`.
- Die vom Player gemeldete Dauer wird in `episodes.durationMs` übernommen (genauer als die Feed-Angabe) – **außer** sie
  sieht nach einer VBR-Schätzung aus (siehe unten), dann bleibt die Feed-Dauer. Nennt der Feed keine Dauer, bleibt sie
  auch beim Aktualisieren stehen (Bug 2026-12-26: Jeder Abruf löschte sie).
- Letzte Folge: `settings['player.lastEpisodeId']`; nach App-Start zeigt der Mini-Player sie an, **ohne** Audio zu laden
  (kein Netzverkehr, bis Play gedrückt wird).
- **Ruheposition:** Solange kein Audio geladen ist (nach App-Start, nach Stopp/Pause-Timeout), zeigen Mini-/Vollbild-Player
  die gespeicherte Position (`handler.position` / `positionStream` liefern sie). Slider und −15/+30 s verschieben dann nur die
  gespeicherte Position (sofort in der DB); Play startet danach **exakt** dort (ohne 3-s-Rückblick).
  Regressionstests: Gruppe „before audio is loaded" in `test/audio/podcast_audio_handler_test.dart`.

### VBR-MP3 ohne Sprungtabelle (Bug 2026-10-03, Benutzermeldung „Sternenkraft")
- Symptom: Nach Pause/Play (Kopfhörer) ging es an einer anderen Stelle weiter, die Zeitanzeige stimmte aber.
  Ursache: MP3 mit variabler Bitrate, deren Xing-Kopf **keine TOC** hat. Media3 1.4.1 (in just_audio 0.10.6) hält die Datei
  dann für nicht springbar und fällt (just_audio-Standard `constantBitrateSeekingEnabled`) auf eine **feste Bitrate des
  ersten Frames** zurück – dort oft Stille mit 32 kbit/s. Folge: 13:17 lange Datei wurde als ~46 min gemeldet, jeder
  Sprung (Fortsetzen, Neuladen nach Pause > 10 min oder Netzfehler, Slider) landete z. B. bei 2:50 statt 10:00.
  Neuere Media3-Versionen mitteln über die Xing-Angaben; just_audio liefert sie noch nicht.
- Lösung (`PodcastAudioHandler._durationLooksEstimated`): Nach dem Laden die gemeldete Dauer mit der **Feed-Dauer**
  vergleichen (nur MP3 bzw. MIME unbekannt). Abweichung > max(1 min, 10 %) → sofort erneut laden mit
  `exactMp3Seeking` (`AndroidExtractorOptions.flagMp3EnableIndexSeeking`): Dauer aus dem Xing-Kopf, Sprünge exakt.
  Kosten: Ein Sprung nach vorn liest (streamt) die Datei bis zum Ziel – deshalb nur für solche Dateien.
- **Veralteter Feed (Fall 2026-10-15, Sternenkraft):** Die Podcasterin ersetzte die Datei einer Folge (jetzt 83 min) unter
  derselben Adresse, der Feed nannte weiter 13:17. Gemessen auf dem A05s: normales Laden meldet 1:23:45 (CBR-Schätzung,
  stimmt), das exakte Laden (Index-Seeking) meldet **gar keine Dauer** (Datei ohne Xing-Kopf). Früher galt 1:23:45 als
  „geschätzt" und wurde verworfen, die Anzeige hing bei 13:17, das Audio lief weiter. Jetzt: Nach dem exakten Laden zählt
  der Wert des Players (`_durationDecided`) – auch wenn er vom Feed abweicht (dann ist der Feed veraltet); meldet das
  exakte Laden nichts, wird **normal neu geladen** (CBR-Springen ist dort exakt) und dessen Dauer gespeichert. Jeder
  Feed-Abruf schreibt die Feed-Dauer wieder in die DB; beim nächsten Abspielen wiederholt sich das (ein Laden mehr).
- Die geschätzte Dauer wird weder gespeichert noch angezeigt (sonst fehlt beim nächsten Mal der Vergleichswert).
  Migration v15 liest alle Feeds einmal neu und repariert so schon überschriebene Dauern.
- **Downloads (Fall 2026-11-08, Sternenkraft):** Eine Folge **ohne** Feed-Dauer (nichts zum Vergleichen) wurde auf 11:18
  geschätzt, die Datei ist rund 16 min lang. just_audio hält die Position bei der gemeldeten Länge fest (Anzeige „-0:00"),
  der Ton läuft weiter – die Hänger-Erkennung hielt das für das Ende und sprang mitten im Gespräch zur nächsten
  Playlist-Folge. Jetzt: **heruntergeladene MP3s werden immer gleich exakt geladen** (Dauer aus dem Xing-Kopf; Sprünge
  lesen nur die lokale Datei, kostet praktisch nichts). Meldet das exakte Laden keine Dauer (kein Xing-Kopf = feste
  Bitrate), wird normal neu geladen. Die Hänger-Regel siehe „Hänger-Erkennung".
- Grenzen: **Streams** ohne Feed-Dauer werden nicht erkannt (exaktes Laden würde bei jedem Sprung nach vorn alles bis
  dorthin herunterladen) – dort schützt nur die Hänger-Regel vor dem Abschneiden, Anzeige und Sprünge bleiben ungenau.
  Kleine Abweichungen (eingefügte Werbung) bleiben beim normalen Laden.
- Regressionstests: Gruppe „VBR MP3 whose length the player only estimates" in `test/audio/podcast_audio_handler_test.dart`.

### Streams mit wechselnder Werbung (Benutzerwunsch 2026-10-03)
- Manche Server bauen die Datei **bei jeder Anfrage neu** zusammen (dynamisch eingefügte Werbung; gesehen: gleiche Folge
  11,12 / 11,63 / 11,66 MB je nach Anfrage). Lädt die App neu (Pause > 10 min, Netzfehler), zeigt die gespeicherte Zeit
  in der neuen Datei woandershin – Versatz etwa um den Längenunterschied der Werbung.
- **Erkennen** (`PodcastAudioHandler._checkStreamVaries`, nur Streams): Dauer des ersten Ladens je Folge in dieser
  App-Sitzung merken (höchstens 50 Folgen). Weicht ein späteres Laden um > **2 s** ab → `podcasts.streamVaries = true`
  und Hinweis `PlaybackProblem.streamChanged` („Die Folge kam beim Neuladen anders an … Heruntergeladen passiert das
  nicht.") mit Knopf **„Herunterladen"**.
- **Umgehen:** Wird eine Folge eines markierten Podcasts gestreamt, einmal je Folge und Sitzung der Tipp
  `PlaybackProblem.streamVaries` („… Tipp: Folge herunterladen.") mit Knopf „Herunterladen". Heruntergeladene Dateien
  sind fest – kein Versatz, keine Prüfung.
- Grenze: Liefert der Server **innerhalb** einer Wiedergabe (ExoPlayer setzt die Verbindung mit einer Range-Anfrage fort)
  eine andere Variante, merkt das weder ExoPlayer noch die App. Die Markierung bleibt dauerhaft (kein Zurücksetzen nötig:
  ein falscher Tipp kostet nur einen Hinweis).
- Regressionstests: Gruppe „stream the server builds anew per request" in `test/audio/podcast_audio_handler_test.dart`.

## Abspielgeschwindigkeit (Benutzerwunsch 2026-10-03)
- Knopf „Tempo: …" rechts neben „Boost: …" im Vollbild-Player → Auswahl **Aus (1,0x) · 1,2x · 1,5x · 2,0x ·
  2,5x · 3,0x** als Chips, die auf schmalen Bildschirmen umbrechen (`lib/features/player/speed_sheet.dart`,
  `PodcastAudioHandler.speeds`).
- **„Eigenes Tempo…"** (Benutzerwunsch 2026-12-21, GitHub-Issue 32): Eingabe von **0,5 bis 5,0**, Komma oder Punkt, bis
  zwei Nachkommastellen; anderes lässt sich nicht speichern. Gilt sofort (wie eine Stufe, auch „Nur für diesen Podcast")
  und steht danach für alle Podcasts zur Auswahl. Gemerkt werden die **letzten 5** (`settings['player.customSpeeds']`,
  `CustomSpeeds`); das sechste verdrängt das zuerst eingegebene. Erneut eingegebene Werte und die festen Stufen zählen
  nicht neu. Ein verdrängtes Tempo, das noch benutzt wird (z. B. bei einem Podcast), bleibt dort wirksam und sichtbar.
  Am A05s geprüft: Video-Folge mit 4,3x und 4,75x. Der Player selbst könnte 0,1–8 (`DefaultAudioSink`).
- Gilt für **alle** Podcasts (außer einem mit eigenem Tempo, s. u.), gespeichert in `settings['player.speed']` (fehlt = 1,0), bei jedem Laden neu gesetzt
  (`_load`); Tonhöhe bleibt (ExoPlayer). `PlaybackState.speed` wird mitgemeldet, damit der Fortschritt in der
  Benachrichtigung richtig läuft; `setSpeed` ist auch die audio_service-Aktion.
- Zeitanzeigen laufen in Audio-Zeit (also schneller). Bei Restzeit-Anzeige und Tempo ≠ 1 steht dahinter in Klammern
  die **tatsächliche** Restzeit: „-1:05:00 (-43:20)" = Rest ÷ Tempo. Zu breit (schmaler Bildschirm, große Schrift) →
  die rechte Zeit wird verkleinert statt abgeschnitten. Sleep-Timer und Hänger-Erkennung zählen echte Zeit.
- **„Nur für diesen Podcast"** (Benutzerwunsch 2026-10-20, wie beim Boost): Der Tempo-Dialog hat einen Schalter. **An:** der
  gezeigte Wert wird sofort als `podcasts.speed` des laufenden Podcasts gespeichert (v29), das globale Tempo
  (`settings['player.speed']`) bleibt. Stufe wählen bei **eingeschaltetem** Schalter: nur dieser Podcast; bei
  **ausgeschaltetem**: globales Tempo, ein eigener Wert wird gelöscht. **Aus:** eigener Wert gelöscht, das globale gilt
  wieder (`PodcastAudioHandler.setSpeedChoice` / `clearPodcastSpeed`). Beim Laden zählt `podcast.speed ?? global`.
  Das System (Benachrichtigung/Bluetooth `setSpeed`) ändert das Tempo des Podcasts, wenn er ein eigenes hat, sonst das
  globale. Anzeige (Knopf, Restzeit „(-…)") nutzt das wirksame Tempo (`speedSettingProvider`). Vorläufige Podcasts: kein
  Schalter, nie ein eigener Wert. Reihenfolge-Tipp: erst global einstellen (Schalter aus), dann Schalter an und den
  Sonderwert wählen – sonst löscht das Ausschalten den Sonderwert.

## Lautstärke-Boost
- Android `LoudnessEnhancer` über `just_audio` (`AndroidLoudnessEnhancer`), Zielverstärkung in dB; 0 = aus.
- Stufen: Aus / +3 / +6 / +9 / +12 dB (Auswahl im Vollbild-Player → „Boost: …").
- Globaler Standard `settings['player.boostDb']`; pro Podcast optional `podcasts.boostDb` (Schalter „Nur für diesen Podcast").
  Eigener Podcast-Wert gewinnt. Ändert man den globalen Wert, wird der Podcast-Wert des aktuellen Podcasts entfernt.
- iOS: nicht verfügbar (die Engine ignoriert den Wert).

## Kapitel (M6 ✅)
Code: `lib/data/chapters/` (Parser, `ChapterService`, `remote_id3.dart`), UI: `lib/features/player/chapters_and_bookmarks.dart`.
Quellen in dieser Reihenfolge – die erste, die Kapitel liefert, gewinnt; Ergebnis wird in `chapters` gespeichert
(ohne Ergebnis zuletzt: Zeitstempel in den Shownotes, nur im Arbeitsspeicher – siehe „Zeitstempel in den Shownotes“):
1. **Podlove Simple Chapters** (`<psc:chapters>`) im Feed – beim Refresh gespeichert (nur wenn die Folge noch keine
   Kapitel hat, damit Refreshes nichts umschreiben). Zeitformat `HH:MM:SS.mmm`, `MM:SS` oder Sekunden.
2. **Podcasting 2.0 JSON** (`<podcast:chapters url=…>`; Podigee schreibt `href=…`, beides wird gelesen).
   `"toc": false`-Einträge werden übersprungen. Bei WRINT liefern diese Links **404** (HTML-Seite) → nächste Quelle.
3. **ID3-CHAP im MP3** (v2.3/v2.4, Titel aus `TIT2`, Link aus `WXXX`, **Bild aus `APIC`**): heruntergeladene Datei lokal lesen, sonst per
   HTTP-Range nur den Tag holen (erst 10 Byte Header, dann genau die Tag-Länge, max. 4 MB) – nie die Audiodaten.
   Ignoriert der Server die Range, wird nach der Tag-Länge abgebrochen. Kaputte Tags → keine Kapitel, nie ein Fehler.
   (M4A/AAC-Kapitel werden nicht gelesen.)
- **Kapitelbilder** (Benutzerwunsch 2026-10-11, Beispiel WRINT „Brügge sehen und Toby": CHAP-Frames mit eingebettetem
  JPEG, bis knapp 1 MB je Bild, Tag insgesamt ~1,2 MB): Bild aus dem `APIC`-Frame des Kapitels (Dateityp wird an den
  Bytes erkannt, nicht am MIME-Typ; MIME `-->` = Link). JSON-Kapitel liefern `img` als Web-Adresse.
  - Eingebettete Bilder liegen als **Dateien** in `<AppSupport>/chapter_images/<Folge>/<startMs>.<ext>`
    (`ChapterImageStore`), **nicht** in der DB; `chapters.imageUrl` hält `chapter:<Folge>/<startMs>.<ext>`
    (Web-Adressen bleiben Web-Adressen). Fehlt eine Datei (aufgeräumt), liest `ensureLoaded` die Kapitel erneut und
    stellt sie wieder her; offline bleiben die Kapitel stehen.
  - **Anzeige im Vollbild-Player** (`PlayerCover`, `chapter_cover.dart`): Anstelle des Folgen-Covers, **sobald
    Play gedrückt wurde** und die Position in einem Kapitel **mit Bild** liegt (letztes begonnenes Kapitel;
    ohne Bild → Folgen-Cover). Pause: das Bild bleibt **2 Minuten**, dann kommt das Folgen-Cover zurück
    (`chapterPicturePauseDelay`); Play schaltet die Kapitelbilder wieder ein. Ganzes Bild (`BoxFit.contain` im
    quadratischen Rahmen), weicher Wechsel (250 ms). Auch in der Kapitel-Liste als Vorschau (40 px).
    Dasselbe Bild liegt geblurrt als Hintergrund des scrollbaren Bereichs (`ui-ux.md`); Zustand „Kapitelbilder an" in
    `chapterPicturesOnProvider` (von Cover und Hintergrund geteilt).
    Mini-Player und Benachrichtigung zeigen weiter das Folgen-Cover.
  - Speicher: dekodiert nur in Anzeigegröße; Dateien insgesamt max. **60 MB** (älteste Folge zuerst), Bilder
    verschwundener Folgen werden beim App-Start gelöscht (`ChapterService.cleanUpImages`).
  - Schema **v28** (nur Daten): `DELETE FROM chapters` – bis dahin gespeicherte Kapitel hatten keine Bilder; sie werden
    neu gelesen (Feed beim nächsten Refresh, JSON/ID3 beim Öffnen).
- **Vor dem ersten Kapitel** (z. B. WRINT „Brügge sehen und Toby": erstes Kapitel bei 18:00) zeigt der Knopf unter dem
  Schieber „Kapitel (n)" und öffnet die Liste trotzdem (Benutzerhinweis 2026-10-11); ab dem ersten Kapitel wie gewohnt
  „Kapitel x/n: Titel".
- Geladen wird erst, wenn der Vollbild-Player die Folge zeigt (`chaptersProvider` → `ensureLoaded`), pro App-Sitzung
  höchstens ein Versuch pro Folge (auch ohne Ergebnis).
- Anzeige: unter dem Slider „Kapitel 3/7: Titel" (einziger Zugang, tippen → Liste mit Startzeit,
  aktuelles Kapitel hervorgehoben, Tippen springt dorthin). Ein eigener Knopf „Kapitel (n)" wurde entfernt (doppelt).
- Das **laufende Kapitel** zeigt in der Liste rechts „42 %" (gehörter Anteil des Kapitels) und darunter einen dicken
  Fortschrittsbalken über die ganze Textbreite bis vor den Skip-Chip (Benutzerwunsch 2026-10-06). Beides hängt am
  selben `positionProvider` wie der Slider im Player, aktualisiert sich also genauso oft. Ende des letzten Kapitels =
  Länge der Folge.
- **Die Kapitel-Liste scrollt von selbst zum laufenden Kapitel** (Benutzerwunsch 2026-10-10): beim Öffnen sofort, danach
  weich (300 ms), sobald das nächste Kapitel beginnt (`_ChaptersSheetState._scrollToCurrent`, `Scrollable.ensureVisible`
  auf den Eintrag des laufenden Kapitels, mittig). Alle Zeilen werden gebaut (`scrollCacheExtent` groß, Kapitellisten sind kurz),
  damit der Eintrag immer einen Context hat. Wer selbst scrollt, wird beim nächsten Kapitelwechsel wieder zurückgeholt.
- Kapitel-Liste und Lesezeichen-Liste der Folge **schließen sich beim Folgenwechsel** (Folgenende, ⏭, ⏮ …;
  Benutzerwunsch 2026-10-06, `_closeOnEpisodeChange`), statt die Einträge der vorigen Folge weiter zu zeigen.
- Werkzeug: `dart run tool/smoke_chapters.dart <Feed-URL>` prüft ID3-Kapitel echter Folgen.

### Zeitstempel in den Shownotes (Benutzerwahl 2026-12-02, Recherche „I1“)
Viele Podcasts schreiben Kapitel nur als Text in die Beschreibung („00:00 Intro · 12:34 Interview“). Vorbild: Spotify
(Kapitel aus Zeitstempeln), Pocket Casts/Overcast (antippbare Zeitstempel).
- **Antippbar:** `parseNotes(…, timestamps: true)` (`lib/core/text_utils.dart`) erkennt `m:ss`, `mm:ss`, `mmm:ss` und
  `h:mm:ss` im Fließtext (nicht in Link-Texten, nicht als Teil längerer Zahlen wie „1.12:30“). **Uhrzeiten** („20:15 Uhr“,
  „8:30 h“, „7:15 pm“) und Zeiten **hinter dem Ende** der Folge (Länge bekannt) bleiben Text. Darstellung wie Links.
  - Im **Player** (Bereich „Beschreibung“): Tippen springt in der laufenden Folge dorthin (`seek`, wie ein Kapitel in
    der Liste; Wiedergabe-Zustand bleibt).
  - Im **Beschreibungs-Blatt** aus Folgenlisten/Downloads: Blatt schließt, die Folge spielt **ab genau dieser Stelle**
    (`playEpisode(startAt:)`, wie ein Lesezeichen).
- **Kapitel daraus:** Hat eine Folge **keine** gespeicherten Kapitel (Feed, JSON, ID3), macht `ChapterService.watch` aus
  Zeilen, die **mit einer Zeit beginnen** („00:00 Intro“, „• 12:34 – Thema“, „[1:02:03] Ende“, „(12:34) Fragen“), Kapitel
  (`chaptersFromNotes`): mindestens **3** Zeilen, streng aufsteigend, alle vor dem Ende – sonst keine. Link-Texte zählen
  als Titel. Diese Kapitel stehen **nur im Arbeitsspeicher**, nie in `chapters`: Echte Kapitel, die später gefunden
  werden (auch nach einem Offline-Versuch), ersetzen sie sofort. Liste, „Skip“, Kapitel-Zeitstrahl und Sleep-Timer
  „Bis Ende des Kapitels“ funktionieren damit genauso; Kapitelbilder gibt es dafür nicht.
- Kein Netz, kein Paket, keine Schemaänderung. Tests: Gruppe „show notes“ in `test/core/text_utils_test.dart`, Gruppe
  „chapters from times in the show notes“ in `test/data/chapters/chapter_service_test.dart`.

### Intro/Outro überspringen (Benutzerwahl 2026-12-02, Recherche „I4")
Je Podcast in den Podcast-Einstellungen (`ui-ux.md`): „Intro überspringen" / „Outro überspringen", Auswahl Aus · 10 ·
15 · 20 · 30 · 45 · 60 · 90 · 120 Sekunden · Eigene Zeit (1–900 s). Gespeichert in `podcasts.skipIntroSeconds` /
`skipOutroSeconds` (v31, 0 = aus, im Backup). Geändert über `PodcastAudioHandler.setPodcastSkips` – gilt **sofort** auch für
die geladene Folge. Vorläufige Podcasts haben keine Einstellungen, also nichts davon.
- **Intro:** Startet eine Folge **von Anfang an** (gespeicherte Stelle unter 15 s, neu, oder erneutes Hören einer
  gespielten Folge), lädt `_load` sie gleich hinter dem Intro (`_behindIntro`). Eine gespeicherte Stelle, Lesezeichen,
  Zeitstempel, Spulen im Pausenzustand („genau hier", `_exactStart`) bleiben unverändert – auch ein Sprung auf 0:00.
  Die 15 s bis „angefangen" zählen dann **ab dem Intro-Ende** (`_introStart`, Bug 2026-12-26: Bei Intro ≥ 15 s galt
  eine Folge schon nach kurzem Antippen als angefangen, eine gespielte nicht mehr als gespielt).
- **Outro:** Erreicht die Wiedergabe `Länge − Outro`, endet die Folge dort wie bei einem übersprungenen letzten Kapitel
  (`_skipTo` → `_complete`: gespielt, raus aus Playlists, nächste Playlist-Folge; Sleep-Timer „Bis Ende der Folge/des
  Kapitels" stoppen dort). Positionsbasiert in `_onPosition`, nur während der Wiedergabe – Spulen ins Outro beendet die
  Folge also, sobald sie spielt.
- **Nur bei verlässlicher Länge** (`_lengthTrusted`): genau geladene MP3 (Download, oder Stream nach dem exakten
  Neuladen, „VBR-MP3"), andere Formate, oder ein MP3-Stream, dessen Länge auf 5 s zur Feed-Länge passt (nennt der Feed
  keine, zählt die gespeicherte des Players nicht: `episodes.feedDurationMissing`, v34). Sonst greift
  das Outro nicht – eine geschätzte Länge könnte Minuten zu früh abschneiden.
- **Kurze Folgen:** beides nur, wenn die Folge mehr als Intro + Outro + 60 s lang ist (`skipMinRest`; Länge unbekannt =
  gilt). Nachrichten-Kurzfolgen und Trailer bleiben so ganz.

### Kapitel überspringen („Skip", Benutzerwunsch)
- In der Kapitel-Liste hat jedes Kapitel einen Umschalt-Chip **„Skip"**; übersprungene Kapitel sind durchgestrichen.
- Nur im Arbeitsspeicher (`lib/audio/chapter_skips.dart`, gehört dem `PodcastAudioHandler`), **nicht** in der DB,
  nicht im Backup; nach einem App-Neustart ist alles wieder normal. Höchstens 20 Folgen werden gemerkt (älteste fliegt).
- Die Logik steckt im Handler (nicht in der UI), damit sie auch bei ausgeschaltetem Bildschirm greift:
  Landet eine Positionsmeldung in einem übersprungenen Kapitel `[Start, nächster Start)`, springt der Player ans Ende;
  mehrere übersprungene Kapitel hintereinander in einem Sprung.
- Wird das **aktuelle** Kapitel auf Skip gesetzt, springt der Player sofort weiter.
- Ist das **letzte** Kapitel übersprungen, endet die Folge dort wie regulär: „gespielt", raus aus allen Playlists,
  nächste Playlist-Folge startet.
- Tippen auf ein übersprungenes Kapitel in der Liste hebt Skip auf und springt dorthin („doch hören").
- Auch −15 s aus dem Folgekapitel in ein übersprungenes Kapitel hinein wird wieder nach vorn gesprungen (gewollt).

## Lesezeichen (M6 ✅)
- Vollbild-Player → „Lesezeichen setzen": merkt die Position **beim Tippen** (Wiedergabe läuft weiter), optional Notiz.
- Langes Drücken auf „Lesezeichen setzen" im Player: Liste der Folge (kein eigener Knopf mehr, 2026-10-16), Tippen springt. Optionen → „Lesezeichen": alle, neueste zuerst;
  Tippen spielt die Folge **genau** ab dieser Stelle (`playEpisode(startAt:)`, auch wenn sie schon gespielt war).
- Langes Drücken bearbeitet die Notiz, Papierkorb löscht – **nach Rückfrage** „Lesezeichen löschen? „Notiz/Zeit“ wirklich
  löschen?" (Benutzerwunsch 2026-10-10), danach Infobox. Gilt in der Folgen- und der globalen Liste (`BookmarkTile`).
- Im **Android Auto** setzt eine eigene Taste ein Lesezeichen ohne Rückfrage, Notiz = Datum und Uhrzeit (siehe
  „Android Auto").
- Lesezeichen bleiben erhalten, wenn die Audiodatei per Eviction gelöscht wurde (dann wird gestreamt); beim Abo-Kündigen
  werden sie mit den Folgen gelöscht.

## Abspielverlauf (Benutzerwunsch 2026-10-03)
- Optionen → „Abspielverlauf" (`/einstellungen/verlauf`, `lib/features/history/history_screen.dart`): alle Folgen, die
  **bis zum Ende** gelaufen sind (Dateiende bzw. letztes Kapitel übersprungen – nicht manuelles „Als gespielt
  markieren"), neueste zuerst: Cover, Titel, Podcast (immer **einzeilig**, sonst verdrängte ein langer Name das Datum;
  2026-10-09), Datum + Uhrzeit.
- Höchstens die **100** neuesten (`HistoryRepository.maxEntries`); dieselbe Folge erneut zu Ende gehört → ihr Eintrag
  rutscht nach oben (Schlüssel Feed-Adresse + guid), kein Duplikat.
- Eigene Tabelle `play_history` mit einer **Kopie** der Anzeigedaten, ohne Fremdschlüssel: **Abo kündigen löscht nichts**
  daraus. Tippen spielt die Folge, solange sie (noch oder wieder) abonniert ist, sonst Infobox „Diese Folge ist nicht
  mehr in deinen Abos.". Papierkorb oben → „Verlauf löschen" mit Rückfrage.
- Eingetragen vom Player über den Rückruf `onFinished` (`main.dart` → `HistoryRepository.addFinished`).

## Android Auto (Benutzerwunsch 2026-10-30, Menü vom Benutzer abgesegnet)
Die App zeichnet im Auto **nichts selbst**: Sie liefert über den `MediaBrowserService` von `audio_service` nur einen
Menübaum und den Player-Zustand; Android Auto baut daraus die Oberfläche. Kein neues Paket, keine Google-Bibliothek
(nur `meta-data` im Manifest + `res/xml/automotive_app_desc.xml`) → F-Droid-tauglich.

**Code:** `CarBrowser` (`lib/audio/car_browser.dart`, Baum + Media-IDs), `CarRepository` (`lib/data/car_repository.dart`,
Abfragen), im `PodcastAudioHandler` `getChildren` / `getMediaItem` / `playFromMediaId` / `playFromSearch`. Tests: `test/audio/car_browser_test.dart`,
Gruppe „Android Auto" in `podcast_audio_handler_test.dart`.

**Menübaum (4 Reiter mit weißen Symbolen `res/drawable/ic_car_*`, nur lesen):**
| Reiter | Inhalt | Tippen auf eine Folge |
|--------|--------|-----------------------|
| Playlists | alle Playlists in eigener Reihenfolge → Folgen der Playlist (max. 50; hat sie mehr, nur die ungespielten) | spielt sie, Playlist wird **aktiv** (wie in der Playlist-Ansicht) |
| Neu | neueste **ungespielte** Folgen aller Abos (max. 50, ohne vorläufige Podcasts) | wie ein Tippen auf „Start“ (`playlists.md`: Folge außerhalb einer Playlist – Playlist nur angeboten, also nicht aktiv) |
| Downloads | fertig heruntergeladene Folgen, zuletzt geladene zuerst (max. 50) | wie Neu |
| Abos | Podcasts **alphabetisch** als Raster mit Cover (max. 200, damit keiner stillschweigend fehlt) → Folgen, neueste zuerst bzw. Serien in Hörreihenfolge (max. 50; hat eine Serie mehr, nur die ungespielten – sonst sähe man nur gehörte) | wie Neu |

- **Media-IDs:** Reiter `tab:…`, Ordner `playlist:<id>` / `podcast:<id>`, Folgen `<episodeId>` (gleiche ID wie das laufende
  `MediaItem`, so markiert das Auto die laufende Folge) bzw. `<episodeId>@<playlistId>` in einer Playlist.
- Folgen zeigen ihren Hörstand (neu / angefangen / gespielt, `android.media.extra.PLAYBACK_STATUS`).
- **„Weiterhören"** beim Einsteigen: `recentRootId` liefert die zuletzt gespielte Folge; Play setzt an der gemerkten Stelle fort.
- **Tasten im Auto:** Play/Pause, −15 s, +30 s, mit aktiver Playlist zusätzlich ⏮ ⏭. −15/+30 macht `audio_service`
  ab Android 13 selbst zu „Custom Actions" – genau die zeigt Android Auto. `MediaAction.skipToNext` wird nur mit aktiver
  Playlist gemeldet (vorher immer): ohne Playlist tat ⏭ nichts, stand aber im Auto und in den System-Mediensteuerungen.
- **Lesezeichen-Taste im Auto** (Benutzerwunsch 2026-12-02): eigene Taste (`MediaControl.custom`, Name `bookmark`,
  Symbol `drawable/ic_car_bookmark`, über `res/raw/keep.xml` im Release-Build behalten), sobald eine Folge geladen ist.
  Tippen setzt sofort ein Lesezeichen an der aktuellen Stelle, **Notiz = Datum und Uhrzeit in der App-Sprache**
  (`DateFormat.yMd().add_jm()`, z. B. „2.12.2026 21:40" bzw. „12/2/2026 9:40 PM"; tippen kann man beim Fahren nicht),
  `CarBrowser.addBookmark`. Bestätigung „Lesezeichen bei 12:34 gesetzt" als Meldung im Auto (nicht-fatale
  Fehlermeldung der Mediensitzung, Wiedergabe läuft weiter), nach 4 s wieder entfernt. Die Beschriftung folgt der
  App-Sprache (aktualisiert, sobald das Auto Texte liest). Wo Android Auto die Taste zeigt (Leiste oder Überlauf „…"),
  entscheidet es selbst nach Platz. Als Custom Action erscheint sie ab Android 13 auch in den Mediensteuerungen des
  Handys (Benachrichtigung, Sperrbildschirm); auf älterem Android nicht.
- **Texte** der Reiter folgen der App-Sprache, auch nach einem Wechsel ohne Neustart (`l10n` wird je Abruf gelesen).
- **Bewusst nicht im Auto:** Downloads starten/löschen, als gespielt markieren, Einstellungen, Suche nach neuen Podcasts.
- **Cover:** Android Auto lädt Bilder nur über `content://`. `CoverProvider` (Kotlin) liefert Dateien **nur** aus dem
  Cover-Cache (`cacheDir/coverCache`, nur reine Dateinamen, nur lesen); `CoverCacheManager.carCoverUri` fragt den Cache.
  Eigenes Folgenbild nicht im Cache (in der App noch nie angezeigt) → das Podcast-Cover (Benutzermeldung 2026-10-30:
  „#4 … Dirk Bach" ohne Bild); auch das nicht im Cache → kein Bild. Im Auto wird nichts nachgeladen, kein zweiter Cache. Das laufende Cover kommt wie bisher
  als Bild über die Mediensitzung.
- **Speicher:** Menülisten sind einmalige DB-Abfragen (`get`, kein `watch`), keine offenen Streams pro Auto-Bildschirm.
  Das Auto fragt beim Öffnen einer Liste neu; Änderungen in der App erscheinen also beim nächsten Öffnen.
- **Sprachbefehle** (`playFromSearch`, Benutzerwunsch 2026-10-30): ohne Worte („Hey Google, spiele AA-AuralListen")
  → die laufende bzw. zuletzt gespielte Folge geht weiter; noch nie etwas gehört → Meldung im Auto. Mit Namen →
  zuerst eine **Playlist** (geht weiter wie „Fortsetzen", wird aktiv), sonst ein **Podcast** (nächste ungespielte Folge:
  bei Serien die nächste in Hörreihenfolge, sonst die neueste; alles gespielt → die erste dieser Reihenfolge). Der Name muss alle
  gesprochenen Wörter enthalten (Groß/Klein egal); Füllwörter („spiele", „die", „Playlist", „in", „AA-AuralListen" …)
  und Anführungszeichen fallen weg – „Spiele die Playlist 'Wiedergabeliste' in AA-AuralListen" findet „Wiedergabeliste".
  Französische Füllwörter (seit 2026-11-08: „joue", „lance", „la", „le", „l'", „de", „du", „sur", „émission" …) ebenso –
  „Joue la playlist « Trajet » sur AA-AuralListen" findet „Trajet". Spanisch/Portugiesisch genauso („pon", „reproduce",
  „el", „en", „toca", „o", „a", „do", „no" …) und Russisch („включи", „поставь", „подкаст", „плейлист",
  „в", „на" …) und Italienisch („riproduci", „metti", „il", „di", „su" …). Bei Russisch findet die Suche gebeugte
  Namen nicht („Утреннюю" statt „Утренняя"). Die Füllwörter gelten unabhängig von der App-Sprache
  (Google kann eine andere Sprache als die App sprechen).
  Nichts gefunden → Meldung „Nichts gefunden für …" im Auto. Folgentitel werden nicht durchsucht.
- **Fehler im Auto:** Probleme, nach denen die Wiedergabe steht (Laden fehlgeschlagen, Hänger aufgegeben, Folge beim
  Anbieter weg, Format), meldet der Handler zusätzlich zur Infobox als **nicht fatalen Fehler** in der Mediensitzung
  (`errorCode`/`errorMessage`, gleicher Text wie die Infobox); Android Auto zeigt ihn als Hinweis. Gelöscht beim
  nächsten Play. Hinweise, bei denen es weiterläuft (kaputter Download → Stream, wechselnde Werbung), nicht im Auto.
- **Nutzer außerhalb des Play Stores** (F-Droid, GitHub): Android Auto zeigt solche Apps nur mit „Unbekannte Quellen"
  (Android-Auto-Einstellungen → „Version" zehnmal antippen → ⋮ → Entwicklereinstellungen). Hinweis im README.
- **Getestet 2026-10-30** mit der DHU am A05s (Android 15, Android Auto 17.9): Reiter mit Symbolen, Cover (auch im
  Abo-Raster), Hörstand-Punkte, Abspielen aus Neu und Playlist, −15/+30, Pause, ⏮ ⏭ nur mit Playlist. Mit „Musik
  automatisch starten" (Android-Auto-Einstellung) setzt das Auto beim Verbinden die letzte Folge fort. Im App-Raster von
  Android Auto heißt die App „AA-AuralL…" (System-Name der App, gekürzt).
- **Zuverlässigkeitstest 2026-10-30** (DHU, A05s): **Kaltstart** (App per `am force-stop` beendet → Android Auto
  startet sie selbst, setzt die letzte Folge mit aktiver Playlist fort, Menü da) ✓ · **Verbindungsabbruch** beim
  Spielen → App pausiert sofort, kein Weiterspielen über den Handy-Lautsprecher ✓ · **Lenkradtasten** ⏭/⏮
  (`keycode media_next/previous`) springen in der Playlist, Hörstände bleiben ✓ · **Folgenende** in einer Playlist →
  nächste startet, das Auto zeigt sie ✓ · **Sprachbefehle** nicht im Emulator testbar (die DHU nimmt nur das echte
  Mac-Mikrofon, das macOS sperrt) → Unit-Tests + Praxistest · **Ohne Netz** nicht testbar über WLAN-ADB (Flugmodus
  trennt ADB) → Unit-Tests + Praxistest.
- **Speicher-Soak mit Android Auto 2026-10-30** (`tool/soak_memory.sh 61 60`, Bildschirm aus, Menüs 103 Runden lang
  wiederholt geöffnet): Speicher **flach** (erster Prozess 132–143 MB, nach dem Neustart 192–204 MB, jeweils ohne
  Anstieg) → kein Leck. **Fund:** Um 23:42 beendete Android die App – automatische Google-Sicherung (siehe
  `decisions.md` 2026-10-31), behoben mit `allowBackup="false"`; `bmgr backupnow` meldet seitdem „Backup is not allowed".
- **Testen ohne Auto:** Desktop Head Unit (SDK-Paket `extras;google;auto`, `~/Library/Android/sdk/extras/google/auto/desktop-head-unit`).
  Auf dem A05s in Android Auto den Entwicklermodus einschalten, ⋮ → „Server für Infotainmentsystem starten" (Android Auto 17.9),
  dann `adb -s <A05s> forward tcp:5277 tcp:5277` und `./desktop-head-unit` starten (Handy entsperrt).

### Praxistest im echten Auto (Checkliste)
Vorher: App-Version mit Android Auto installiert; ohne Play Store in Android Auto „Unbekannte Quellen" an (siehe oben).
1. **Verbinden** per Kabel (und, falls das Auto es kann, kabellos): AuralListen erscheint im App-Raster, Menü öffnet sich.
2. **Weiterhören:** Beim Einsteigen läuft die letzte Folge an der richtigen Stelle weiter (oder Play-Taste).
3. **Ton** kommt aus den Fahrzeuglautsprechern; Lautstärke über das Auto regelbar.
4. **Lenkradtasten:** Play/Pause, weiter/zurück (mit aktiver Playlist nächste/vorige Folge).
5. **Sprache:** „Hey Google, spiele AA-AuralListen" (geht weiter) und „Hey Google, spiele die Playlist
   Wiedergabeliste in AA-AuralListen" (startet die Playlist); ein unbekannter Name → Meldung „Nichts gefunden".
6. **Navigation:** Ansage von Google Maps senkt den Podcast kurz ab, danach normal weiter.
7. **Anruf** über das Auto: Podcast pausiert, nach dem Auflegen geht es weiter.
8. **Funkloch / Tunnel** beim Streamen: kurzer Aussetzer → es geht an gleicher Stelle weiter; länger → Meldung im Auto.
   Heruntergeladene Folgen spielen ohne Netz.
9. **Auto aus** (Zündung aus / Kabel ziehen) während der Wiedergabe: Handy spielt **nicht** über den eigenen
   Lautsprecher weiter; beim nächsten Start geht es an der Stelle weiter.
10. **Lange Fahrt** (≥ 1 h): keine Aussetzer, App nicht beendet (Akku-Einstellung „Nicht eingeschränkt").
