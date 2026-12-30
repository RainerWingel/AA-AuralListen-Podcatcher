# Entscheidungslog

Format: Datum · Entscheidung · Begründung. Neue Einträge unten anhängen.

- 2026-09-27 · **Flutter statt Lynx** · ausgereifte Pakete für Hintergrund-Audio und Downloads; Lynx-Ökosystem dafür noch dünn.
- 2026-09-27 · **Android-first, Sideload per APK, kein Store** · iOS-Sideload ohne bezahlten Developer-Account nur 7 Tage gültig. Code bleibt plattformneutral, iOS-Ordner existiert.
- 2026-09-27 · **Nur lokale Daten, kein Sync** · Anforderung des Benutzers.
- 2026-09-27 · **Kein Hintergrund-Feed-Update** · Refresh nur beim App-Start und per Pull-to-Refresh. *(Ersetzt am
  2026-12-26: auf Wunsch einschaltbar, Standard aus.)*
- 2026-09-27 · **Nur Deutsch** · UI-Texte trotzdem über gen-l10n (ARB), damit sie zentral liegen.
- 2026-09-27 · **AGENTS.md + Themen-Doku unter docs/** · Claude und ChatGPT arbeiten abwechselnd; AGENTS.md bleibt kurz, Agenten lesen/schreiben nur relevante Themen. CLAUDE.md enthält nur `@AGENTS.md`.
- 2026-09-27 · **applicationId `io.github.rainerwingel.aapodcastguru`** · Vorgabe des Benutzers; unveränderlich.
- 2026-09-27 · **„Gespielt" = ≥ 98 %; Auto-Löschen 96 h nach Gespielt** · Vorgabe des Benutzers. Unter 98 % wird nie automatisch gelöscht.
- 2026-09-27 · **Playlists: gespielte Folge verschwindet, nächste startet, dynamisch aus DB** · Vorgabe des Benutzers (Castbox-Verhalten).
- 2026-09-27 · **Nur interner app-spezifischer Speicher** · Galaxy S25 hat keinen SD-Slot; keine Speicher-Berechtigung nötig.
- 2026-09-27 · **Eigener RSS-Parser auf `xml`** · volle Kontrolle über Podcasting-2.0-/Podlove-Namespaces.
- 2026-09-27 · **Überspringen ≠ gespielt; gespielte Folge verlässt alle Playlists** · Vorgabe des Benutzers.
- 2026-09-27 · **Anonyme Commit-Identität (GitHub-noreply)** · öffentliches Repo; keine Verknüpfung mit echtem Namen.
- 2026-09-27 · **Kein Podcast Index** · Registrierung verlangt Nicht-Freemail-Adresse; Arbeitsadresse soll nicht genutzt werden. iTunes + fyyd reichen.
- 2026-09-27 · **Generierte l10n-Dateien werden committet** · Agenten ohne Flutter-SDK sehen so die fertigen Getter.
- 2026-09-27 · **CI pinnt die Flutter-Version** · reproduzierbare Builds; bei Upgrade Workflow anpassen.
- 2026-09-27 · **Generierter Code (`*.g.dart`) wird committet** · wie bei l10n: Agenten ohne Flutter-SDK sehen alle Typen; CI prüft trotzdem.
- 2026-09-27 · **Show-Notes als Klartext, max. 4000 Zeichen** · hält die DB klein (Eviction); formatierte Show-Notes ggf. später.
- 2026-09-27 · **Folgen, die aus dem Feed verschwinden, bleiben erhalten** · Hörposition/Lesezeichen gehen nicht verloren.
- 2026-09-27 · **Pakete M1: drift, drift_flutter, http, xml, path_provider, cached_network_image, flutter_cache_manager** · wie in `architecture.md` geplant.
- 2026-09-27 · **Paket `file_picker` für OPML-Import** · Systemdialog zur Dateiauswahl, keine Speicher-Berechtigung nötig.
- 2026-09-27 · **Suchergebnisse abwechselnd zusammenführen** · beide Rankings bleiben erhalten; Dubletten per URL-Schlüssel oder Titel+Autor.
- 2026-09-27 · **PRs merged der Agent selbst, sobald CI grün** · Vorgabe des Benutzers. GitHub-Auto-Merge ist im Repo deaktiviert → `gh pr merge <n> --merge --delete-branch`.
- 2026-09-27 · **Pakete M3: just_audio, audio_service, audio_session** · wie geplant; Boost über `AndroidLoudnessEnhancer`.
- 2026-09-27 · **`PlayerEngine`-Interface um just_audio** · Wiedergabe-Logik ohne echtes Audio testbar (Fake-Engine).
- 2026-09-27 · **Dienst bleibt in der Pause im Vordergrund, Selbst-Stopp nach 10 Min.** · Android 12+ verbietet sonst ggf. den Neustart aus dem Hintergrund (Samsung).
- 2026-09-27 · **Nach kurzer Unterbrechung (Anruf) automatisch weiterspielen** · Standardverhalten von just_audio; ersetzt die ursprüngliche Notiz „nicht automatisch weiterspielen".
- 2026-09-27 · **Gespielte Folge erneut abspielen = wieder „angefangen" ab 0** · verhindert, dass eine Folge während des erneuten Hörens nach 96 h gelöscht wird.
- 2026-09-27 · **`player_state`-Tabelle entfällt, stattdessen `settings`** · ein Key/Value-Speicher reicht für letzte Folge, Boost und später aktive Playlist.
- 2026-09-27 · **Drift-Schema-Schnappschüsse + generierte Migrationstests** · jede künftige Migration (auch von ChatGPT) wird gegen die alten Schemata geprüft.
- 2026-09-27 · **Paket background_downloader ohne dessen Task-Datenbank** · Downloads laufen im Hintergrund weiter (WorkManager); unsere `downloads`-Tabelle bleibt die einzige Buchführung.
- 2026-09-27 · **Speicherlimit löscht nur gespielte Downloads** · Benutzerregel „unter 98 % nie automatisch löschen" hat Vorrang; bei vollem Speicher stoppt nur der Auto-Download (ersetzt die frühere Notiz „dann älteste ungespielte löschen").
- 2026-09-27 · **Tab „Optionen" statt „Einstellungen"** · 5 Tabs + große Systemschrift auf dem S25 → Umbruch.
- 2026-09-27 · **Gespielt-Regel „aus allen Playlists" zentral in `markPlayed`** · gilt für 98 %, Dateiende und manuelles Markieren gleich.
- 2026-09-27 · **Nächste Folge = kleinste Position größer als die der laufenden** · dynamisch gelesen; Position wird vor dem Entfernen aktualisiert (Umsortieren während der Wiedergabe).
- 2026-09-27 · **„Rückgängig" beim Entfernen fügt am Ende ein** · alte Position wiederherzustellen lohnt den Aufwand nicht.
- 2026-09-27 · **Infoboxen max. 7 s, zentraler Helfer** · Vorgabe des Benutzers; Flutter-Standard ließ Boxen mit Knopf unbegrenzt stehen.
- 2026-09-27 · **Merge nur mit expliziter CI-Prüfung** · PR #9 wurde versehentlich bei laufender CI gemergt (die CI war danach grün bzw. wird geprüft).
- 2026-09-27 · **Themen über den Folgen-Link statt über das Bild** · im WRINT-Feed hat jede Folge eine eigene Bild-URL; der Link enthält die Sendereihe zuverlässig.
- 2026-09-27 · **Themen-Filter als Positivliste; alle angehakt = null** · neue Themen kommen nicht ungefragt dazu; „alle" bleibt offen für Folgen ohne erkanntes Thema.
- 2026-09-27 · **ID3-Kapitel per HTTP-Range statt ganzer Datei** · WRINT hat nur so Kapitel (JSON-Links liefern 404); der Tag ist 0,1–1 MB, die Folge oft 50+ MB.
- 2026-09-27 · **Kapitel-Reihenfolge Feed → JSON → ID3, Ergebnis in der DB** · schnellste/zuverlässigste Quelle zuerst, Netzwerk nur einmal pro Folge.
- 2026-09-27 · **Migration v6 erzwingt erneut einen Voll-Refresh** · damit Podlove-Kapitel vorhandener Folgen gespeichert werden.
- 2026-09-27 · **Paket `archive` für Backup-ZIPs** · wie geplant.
- 2026-09-27 · **Speichern über den Android-Speichern-Dialog (file_picker.saveFile)** · Benutzer wählt Ort (Downloads, Drive); kein Teilen-Paket nötig, keine Temp-Dateien.
- 2026-09-27 · **Wiederherstellung per ATTACH + Tabellenkopie statt Datei-Austausch** · kein App-Neustart nötig (audio_service hält den Prozess am Leben, ein Neustart wäre unzuverlässig); alte Backups werden vorher migriert.
- 2026-09-27 · **Downloads gehören nicht ins Backup** · Audiodateien sind groß und jederzeit neu ladbar.
- 2026-09-27 · **App-Symbol per eigenem Python-Skript statt `flutter_launcher_icons`** · kein zusätzliches Paket; Freistellen des Motivs und Statusleisten-Silhouette braucht das Paket ohnehin nicht zu können.
- 2026-09-27 · **Klartext-HTTP erlaubt (network_security_config)** · Podcast-Audio ist öffentlich; ohne das scheitern Downloads/Streams von Feeds mit `http://`-Links (CRE). Wie AntennaPod.
- 2026-09-27 · **Dev-Paket `leak_tracker_flutter_testing`** (Benutzer zugestimmt) · automatische Erkennung nicht freigegebener Controller in Widget-Tests; kommt nicht in die App.
- 2026-09-28 · **Akku-Ausnahme per eigenem MethodChannel statt `permission_handler`** · zwei Android-Aufrufe rechtfertigen kein Paket; System-Dialog nur einmal automatisch, danach nur auf Wunsch.
- 2026-09-28 · **Sleep-Timer doch umgesetzt** (Benutzerwunsch, hebt „bewusst nicht" auf) · Minuten zählen nur Spielzeit; „Bis Ende der Folge" stoppt ohne Playlist-Weiterspielen; nur im Arbeitsspeicher.
- 2026-09-28 · **just_audio ohne lokalen Proxy** (`useProxyForRequestHeaders: false`) · User-Agent nativ über ExoPlayer; Proxy verursachte Timeouts/unbehandelte Fehler offline und kostet Ressourcen.
- 2026-09-28 · **Nur noch direkt auf `main` committen** (Benutzerwunsch) · keine Feature-Branches/PRs mehr; lokale Prüfungen (format, analyze, test) vor jedem Push, CI auf `main` als Nachkontrolle.
- 2026-09-28 · **Pushen nur auf Ansage des Benutzers** · committen jederzeit auf `main`; CI läuft beim Push.
- 2026-09-29 · **Umbenennung in „AA-AuralListen Podcatcher"** (markenrechtlich, Benutzer) · Launcher „AuralListen", applicationId `io.github.rainerwingel.aurallisten` (neue App, Neustart ohne Datenübernahme – alte Backups werden nicht angenommen); Keystore, Dart-Paket- und DB-Dateiname bleiben.
- 2026-09-29 · **Kein Akku-Ausnahme-Dialog mehr** · nur Status + Knopf zu den App-Einstellungen; das Recht `REQUEST_IGNORE_BATTERY_OPTIMIZATIONS` ist für den Play Store heikel.
- 2026-09-29 · **Play Store geplant** (hebt „nur Sideload" auf; *überholt 2026-10-05: verworfen*) · Datenschutzerklärung nötig, Klartext-HTTP im Datensicherheits-Formular angeben.
- 2026-09-29 · **Weitere Sprachen geplant** (hebt „Nur Deutsch" auf, Benutzer) · vorerst weiter nur `app_de.arb`; die gen-l10n-Struktur ist dafür schon vorbereitet. README weist darauf hin.
- 2026-10-01 · **F-Droid-Vorbereitung** (Benutzer) · Lizenz **GPL-3.0-only**. SQLite wird aus der offiziellen Quelle
  (`third_party/sqlite`, 3.53.4) kompiliert statt vom `sqlite3`-Hook heruntergeladen – F-Droid verlangt Bau komplett aus
  Quellcode; eigene Builds sind damit identisch. Release-APK ohne `key.properties` ist unsigniert (F-Droid signiert
  selbst; Play Store später mit eigenem Upload-Schlüssel unberührt). Erste F-Droid-Version: 1.3.0 (Build 5). Screenshots
  macht der Benutzer. Details: `f-droid.md`.
- 2026-09-30 · **Wählbare App-Farbe + Paket `dynamic_color`** (Benutzer) · 8 feste Farben (Orange, Rot, Pink, Lila, Blau,
  Petrol, Grün, Braun) + „Wie Hintergrundbild" (Material You, Android 12+) – **Standard** (Benutzer); ohne Wallpaper-Farben
  (Android ≤ 11) Orange. Feste Auswahl statt Farbrad,
  damit Kontraste in Hell/Dunkel immer stimmen. `dynamic_color` (Google Material, Apache-2.0, F-Droid-tauglich) liefert
  nur die Hintergrundbild-Farbe; die Palette baut immer `ColorScheme.fromSeed` (vollständige M3-Rollen).
- 2026-09-30 · **Titelschrift Fredoka** (Benutzer, aus 6 Vorschlägen; ersetzt das kurz genutzte Playfair Display) ·
  nur AppBar-Titel; als Asset gebündelt
  statt Paket `google_fonts` (kein neues Paket, kein Nachladen aus dem Netz → Datenschutz). Lizenz SIL OFL 1.1,
  mit GPL-3.0 verträglich.
- 2026-09-29 · **Englisch als zweite Sprache** (Benutzer) · `app_en.arb`; Abfrage beim ersten Start, gespeichert in
  `settings['ui.language']`, änderbar unter Optionen. Vor der Wahl: Gerätesprache Deutsch → Deutsch, sonst Englisch.
  Datumsformate und Dezimaltrenner folgen der gewählten Sprache. Sprachnamen stehen in jeder ARB-Datei in der
  eigenen Sprache („Deutsch", „English").
- 2026-09-29 · **Kein Trinkgeld in der App** (Benutzer) · weder Google Play Billing noch externer Zahlungslink; die Info-Seite verlinkt nur GitHub, dort steht der PayPal-Link (README, `.github/FUNDING.yml`). Keine Play-Richtlinienprobleme, keine Händler-Pflichtangaben.
- 2026-10-01 · **Shownotes ohne HTML-Paket, eigene Tabelle** (Benutzer, Eviction wichtig) · Statt `flutter_html` o. Ä.
  (Folgepakete, Bilder aus dem Netz → Datenschutz, ~3× Speicher) behält der Parser nur Absätze, Aufzählungen und
  http/https-Links in einem schlanken Eigenformat; Links öffnet der vorhandene `openUrl`-Kanal. Shownotes liegen in
  `episode_notes` statt in `episodes`, damit Listen sie nicht laden (`data-model.md`).
- 2026-10-03 · **Anderswo gestartete Folge: Playlist nur anbieten** (Benutzer) · Ersetzt die Regel vom 2026-09-30
  (Folge in genau einer Playlist galt automatisch als aus ihr gespielt → am Ende startete ungewollt die nächste).
  Jetzt halbtransparente Zeile „Aus Playlist …", aktiv erst nach Antippen; sonst stoppt die Wiedergabe am Ende.
- 2026-10-03 · **„Gespielt" erst am Dateiende, 98-%-Regel abgeschafft** (Benutzer) · Ersetzt „Gespielt = ≥ 98 %"
  (2026-09-27). Die Sonderfälle der 98-%-Regel (Folge verließ die Playlists vor dem Ende, Beobachter-Ausnahme,
  Positions-Nachlesen) entfallen; am Ende: nächste lesen → markieren → stoppen → weiter. Auto-Löschen bleibt 96 h nach
  „gespielt"; nicht gespielte Folgen werden nie automatisch gelöscht.
- 2026-10-03 · **Zu Ende gehört → nur aus der aktiven Playlist** (Benutzer) · Ersetzt für das Wiedergabe-Ende die Regel
  „Gespielt → aus allen Playlists" (2026-09-27); manuelles Markieren entfernt weiter aus allen. Ohne aktive Playlist
  (auch nur angeboten) bleibt die Folge überall. Folge: gespielte Folgen in Playlists sind vor dem Auto-Löschen geschützt.
- 2026-10-03 · **Staffeln & Serien, eigene Zählung dort aus** (Benutzer) · `itunes:season` → „S2·5" am Cover, Staffel-
  Chips (Filter + Abspielmenü), `itunes:type` serial → Hörreihenfolge in Liste, „Alle spielen" und Auto-Download. Die
  eigene Zählung samt Versatz ist bei Staffel-Podcasts deaktiviert (nur Feed-Nummern), weil sie Staffeln vermischen würde.
- 2026-10-03 · **Staffel-Podcast erst ab 2 Staffeln** (Benutzer) · Feeds mit vereinzelt gesetztem `itunes:season`
  (z. B. „Hi Freaks") bekamen sonst nutzlose Chips und verloren ihre eigene Zählung; eine einzige Staffel filtert ohnehin nichts.
- 2026-10-05 · **versionCode = Build-Nummer × 10 + ABI** (F-Droid-Prüfer) · Ersetzt Flutters 1000/2000/4000 + Build-
  Nummer, weil F-Droid die ABI-Ziffer an letzter Stelle braucht (neue Versionen müssen für jede ABI höhere Codes haben).
  Build-Nummer sprang einmalig von 6 auf 500, damit 5001–5003 über den bisherigen 1006–4006 liegen und GitHub-APKs
  weiter als Update installierbar sind.
- 2026-10-05 · **Play Store verworfen** (Benutzer) · Neue private Entwicklerkonten brauchen vor der Veröffentlichung
  einen geschlossenen Test mit ≥ 12 Testern über 14 Tage am Stück – nicht machbar. Vertrieb über F-Droid + GitHub-Releases.
  Play-spezifische Vorsichtsmaßnahmen (z. B. kein Akku-Ausnahme-Recht) bleiben trotzdem bestehen.
- 2026-10-05 · **Datenbank-Migrationen erst ab Schema 20 (App 1.3.1)** (Benutzer) · Schritte v1–v19 samt Schnappschüssen
  und Tests gelöscht: keine älteren Installationen bekannt, F-Droid startet mit 1.3.2. Ältere DB → leer neu anlegen statt
  Absturz. Backups vor 1.3.1 sind damit nicht mehr einspielbar (Benutzer hat vorher ein neues Backup gemacht; keine
  eigene Fehlermeldung dafür, Benutzer).
- 2026-10-05 · **Vorläufige Podcasts** (Benutzer) · Per „+" oder Katalog hinzugefügte Podcasts sind erst vorläufig
  (`podcasts.provisional`, v23): nur streamen, grau oben im Abos-Tab, „Abonnieren" im Abos-Menü oder auf der
  Podcast-Seite. OPML-Import abonniert direkt (Umzug vorhandener Abos). Vorläufige stehen nicht auf „Start" und nicht
  im OPML-Export. Abspielen vorläufiger speichert nichts (Position, Status, Verlauf, Lesezeichen, Boost).
  „Abo kündigen" heißt jetzt „Deabonnieren" (Knopf auf der Podcast-Seite statt ⋮) und löscht wie bisher ganz
  (Benutzerentscheidung, nicht zurück zu „vorläufig").
- 2026-10-06 · **„Fertige Folgen aus Playlist entfernen": Sofort / Nach 10 Minuten / Nie** (Benutzer) · Ergänzt „Zu
  Ende gehört → nur aus der aktiven Playlist" (2026-10-03). **Standard: „Nach 10 Minuten"** (Benutzer). Nur für zu
  Ende gehörte Folgen,
  manuelles Markieren entfernt weiter sofort aus allen. Behaltene fertige Einträge schützen ihren Download nicht.
- 2026-10-07 · **F-Droid-Anti-Feature NonFreeNet bleibt** (Benutzer) · Wegen der Suche über Apples iTunes Search API.
  Die Apple-Suche abzuschalten (nur fyyd.de) würde das Etikett entfernen, kostet aber viele Treffer – verworfen.
- 2026-10-07 · **Reproduzierbare Builds, eigene Signatur bei F-Droid** (Benutzer, auf Wunsch des F-Droid-Prüfers) ·
  Ersetzt „F-Droid signiert selbst". Release-APKs entstehen im F-Droid-Image (`tool/fdroid_release_build.sh`, OrbStack),
  F-Droid veröffentlicht nach Vergleich unsere signierten APKs. Folge: überall eine Signatur (GitHub ↔ F-Droid
  updatefähig); der Keystore ist unersetzlich.
- 2026-10-08 · **🔥 auf Start aus eigenem Merker statt nur aus dem Abspielverlauf** (Benutzer) · Der Verlauf (100 Folgen
  über alle Podcasts, ohne Ausgelassene, ohne Unterschied „gehört"/„abgehakt") reicht nicht; neue Spalte
  `episodes.finishedListening` (nur echtes Zu-Ende-Hören), einmalig aus dem Verlauf vorbefüllt. Regel: 10 neueste Folgen
  älter als 7 Tage, ≥ 80 % gehört, min. 5; auch je Thema. Nur auf Start (nicht Podcast-Seite/Abos-Suche, Benutzer).
- 2026-10-09 · **🔥-Merker „gehört" schon ab 90 % der Länge** (Benutzer) · Viele hören regelmäßig, aber ohne Outro.
  Nur der Merker `finishedListening` (Flamme); „gespielt" bleibt beim echten Ende (keine Rückkehr der 98-%-Regel).
- 2026-10-10 · **Ziel-Playlist ohne Auto-Download = nur streamen, einmalig bei Ankunft** (Benutzer) · Neue Folgen sollen
  in die Playlist, ohne geladen zu werden. Kein neuer Schalter (keine DB-Änderung): Auto-Download „Aus" + gewählte
  Ziel-Playlist reicht. Nur beim Refresh neu hinzugekommene Folgen, einmalig – von Hand entfernte kommen nicht wieder
  (verworfen: Auffüllen auf N wie beim Download, das entfernte Folgen nachrückte).
- 2026-10-10 · **Manuelles „Als gespielt" einer Folge folgt der Einstellung „Fertige Folgen aus Playlist entfernen"**
  (Benutzer) · Sofort / nach 10 Min. / nie wie beim Dateiende, aber in allen Playlists der Folge. Sammel-Markierungen
  („Alle", „bis …") bleiben beim sofortigen Entfernen. Dazu: Kapitel-Liste scrollt zum laufenden Kapitel, Lesezeichen
  löschen fragt nach.
- 2026-10-10 · **„Fertige Folgen entfernen": Standard „Nach 5 Minuten" statt 10; auch „Alle"/„bis …" folgen der
  Einstellung** (Benutzer) · Enum-Wert `after10Minutes` → `after5Minutes`; ein gespeicherter alter Wert fällt auf den
  Standard zurück (kein Migrationsschritt nötig).
- 2026-10-11 · **Kapitelbilder im Vollbild-Player** (Benutzer, Vorbild Konkurrenz-App) · Bilder aus ID3-`APIC` (eingebettet)
  und JSON-`img`; eingebettete als Dateien in `chapter_images/` statt in der DB (bis ~1 MB je Bild), max. 60 MB, kein
  neues Paket. Anzeige nur nach Play und im Kapitel mit Bild, 2 Minuten nach Pause wieder das Folgen-Cover.
  Schema v28 (nur Daten: Kapitel einmal neu lesen). Nicht im Mini-Player/Benachrichtigung (Entscheidung offen).
- 2026-10-15 · **Player-Dauer schlägt veralteten Feed (VBR-Erkennung verfeinert)** (Benutzermeldung Sternenkraft) · Nach dem
  exakten Laden zählt die gemeldete Dauer; ohne Dauer wird normal neu geladen. Vorher blieb die Anzeige bei der
  Feed-Dauer hängen, wenn die Datei unter alter Adresse ersetzt wurde.
- 2026-10-16 · **Player: Bedienelemente fest unten, nur der Rest scrollt** (Benutzer) · Slider, −15/Play/+30 und die vier
  Knöpfe (Lesezeichen, Sleep-Timer, Boost, Tempo) in einer Reihe sind angeheftet; die Reihe zeigt je nach Breite Text,
  Symbole mit Wert oder nur Symbole. „Lesezeichen (n)" entfällt (Langdruck auf „Lesezeichen setzen"), die Beschreibung
  steht unter dem Kapitel-Knopf im scrollbaren Teil. Slider in eigener Semantik-Gruppe (Flutter-Assertion sonst).
- 2026-10-16 · **Player im Querformat am Handy: Info links, Bedienelemente rechts** (Benutzer) · Angeheftet unten bliebe
  nur ca. 100 dp für das Scrollende. Regel: breiter als hoch und unter 500 dp hoch.
- 2026-10-17 · **Player: geblurrter Bildhintergrund mit angepasster Schriftfarbe, Bedienfeld mit Schatten** (Benutzer) · Hintergrund =
  aktuelles Bild (Kapitelbild/Cover), Schrift hell/dunkel nach gemessener Bildhelligkeit (Schwelle 0,2 =
  gleicher Kontrast für Schwarz und Weiß), kein neues Paket (eigene 16-px-Messung). Kosten: ein kleines
  Bild wird zusätzlich dekodiert und einmal geblurrt (Repaint-Boundary); AppBar bleibt außerhalb.
- 2026-10-17 · **Player: Bild auch hinter der Titelleiste, Bedienfeld als eingerückte Karte mit Rundum-Schatten** (Benutzer) ·
  Scaffold transparent über dem Hintergrund; das Bedienfeld behält das normale Theme.
- 2026-10-19 · **Podcast-Beschreibung aufklappbar** (Benutzer) · 4 Zeilen, „Weiterlesen"/„Weniger anzeigen" nur bei längerem Text.
- 2026-10-16 · **Keine Chromecast-Unterstützung** (Benutzer) · Google Cast braucht das Cast-Framework mit Google-Play-Diensten –
  das verbietet die F-Droid-Regel (`f-droid.md`: keine Google-Dienste). Nicht umgesetzt; nur mit Rückfrage neu aufrollen.
- 2026-10-20 · **Skip-Knöpfe: Gedrückt halten = Suchlauf** (Benutzer) · Alle 100 ms 15 s; das Audio wird dabei entladen statt
  ständig zu springen (kein Streaming-Verkehr, kein Gestotter), erst beim Loslassen einmal gesetzt und ggf. weitergespielt.
- 2026-10-20 · **Kein Samsung Galaxy Store** (Benutzer) · Registrierung als kostenloser (privater) Seller im Seller Portal
  getestet: Samsung verlangt für Android-Inhalte den Status „Corporate Commercial Distribution Seller" (Unternehmen, DUNS
  oder Gewerbeunterlagen) – auch für kostenlose Apps; sonst werden Android-Inhalte eingestellt bzw. lassen sich nicht
  registrieren. Für ein Hobby-Projekt nicht sinnvoll. Verteilung bleibt F-Droid + GitHub-Releases (README: Obtainium).
  Nur neu aufrollen, wenn Samsung die Regel lockert oder ein Unternehmen ohnehin besteht. Gleiche Lage wie beim Play Store
  (geschlossener Test 12 Tester × 14 Tage, abgebrochen).
- 2026-10-20 · **Tempo „Nur für diesen Podcast"** (Benutzer) · Analog zum Boost: eigene Spalte `podcasts.speed` (Schema v29,
  nur eine neue Spalte), gleiche Regeln und Beschriftung; Restzeit-Anzeige nutzt das wirksame Tempo.
- 2026-10-21 · **Suche: „Beliebt“ und „Neuheiten“** (Benutzer) · Beliebt = Apples Top-Chart für Deutschland (kein Key, Feed-Adressen
  per Lookup), Neuheiten = fyyd „latest“ (deutsch, mit Folgen). Für fyyd habe ich keinen funktionierenden „hot“-Endpunkt gefunden,
  Apple bietet keine „Neu“-Liste. Neue Netzwerkziele nur auf Tipp, keine Suchbegriffe; `datenschutz.md`/`privacy.md` ergänzt.
- 2026-10-21 · **„Neuheiten“ folgt der App-Sprache** (Benutzer) · fyyd `latest?language=de|en` aus den Einstellungen; „Beliebt“ bleibt
  Apples Chart für Deutschland (andere Länder wären möglich).
- 2026-10-21 · **„Beliebt“ folgt ebenfalls der App-Sprache** (Benutzer) · Deutsch → Apple-Chart Deutschland, Englisch → USA (Lookup mit
  passendem `country`). Weitere Sprachen später: Land je `AppLanguage` ergänzen.
- 2026-10-18 · **Sleep-Timer verfällt nach 1 Stunde Stillstand** (Benutzer) · Ein gesetzter, aber nicht abgelaufener Timer
  (z. B. Wiedergabe vorher von Hand gestoppt) schlug am nächsten Tag bei der ersten Folge zu. Jetzt: 1 Stunde ohne
  Wiedergabe → Timer „Aus". Faul geprüft (kein zusätzlicher Timer, `DateTime.now()`), siehe `playback.md`.
- 2026-10-19 · **`audio_service` als angepasste Kopie im Repo** (Benutzer) · Ein Bluetooth-Kopfhörer mit Multipoint (Shokz OpenRun
  Pro 2) schickt bei einem Anruf auf dem zweiten Handy „Pause" (AVRCP), teils zweimal. Das Plugin behandelte die Tasten
  „Pause"/„Play" als Umschalter (`AudioService.java`, `onMediaButtonEvent`) – das zweite „Pause" startete einen schon
  pausierten Podcast, der ins Leere spielte. Per `adb logcat` auf dem S25 nachgewiesen (Pause-Taste bei pausierter App →
  „Spielt" nach 8 ms). Jetzt: Pause pausiert nur, Play spielt nur. Kopie 0.18.19 (MIT) in `third_party/audio_service`, nur
  diese eine Stelle geändert (`PATCH.md`), Pfad-Abhängigkeit statt pub.dev; F-Droid baut weiter komplett aus dem Repo.
  Beim Plugin-Update die Änderung wiederholen. Nicht gelöst: ein „Play" vom Kopfhörer.
- 2026-10-21 · **`background_downloader` bleibt auf 9.5.9** (Benutzer wollte 9.6.4 versuchen) · Bei Netzverlust (WLAN aus) stoppt Android
  den Download-Arbeiter (`Job was cancelled`) und plant ihn mit den ursprünglichen Daten neu ein: **Neustart von Byte 0**, die
  Teildatei geht verloren (`DownloadTaskRunner.kt`: „Partially downloaded file not available, resume not possible"). Nur das
  plugin-eigene Wiederaufnehmen nach einem Verbindungsabbruch setzt fort. Mit einem gedrosselten lokalen Test-Server nachgestellt
  (A05s, 100 MB, 8 WLAN-Unterbrechungen: Abrufe ohne `Range`, 8 + 2 + 6 MB verworfen). Außerdem im Fehlerbericht vom 2026-10-20
  (S25, NSFW098): drei Einreihungen derselben Aufgabe, zeitweise zwei Arbeiter gleichzeitig (springende Fortschrittsanzeige,
  Datei am Ende heil). Version 9.6.4 behebt das laut Änderungsprotokoll nicht und **lässt sich nicht bauen** (das Plugin legt
  das Kotlin-Serialisierungs-Plugin auf 2.3.20 fest, das Projekt nutzt Kotlin 2.4.0; zusätzlich neue indirekte Pakete
  `connectivity_plus` und `nm`). Offen: Wiederaufnahme per `transfers`-Schnittstelle (ab 9.6.0) oder Plugin-Kopie – nur bei Bedarf.
- 2026-10-21 · **„Abgebrochen" vom Download-Paket löscht keinen Eintrag mehr** (Benutzer) · Das Plugin meldet `canceled` auch, wenn Android den
  Arbeiter bei Netzverlust stoppt. Die App hielt das für einen Abbruch des Benutzers und löschte Zeile und Datei; die Folge
  stand wieder als „nicht geladen" da, ein neuer Tipp reihte einen weiteren Arbeiter ein (Fehlerbericht S25 vom 2026-10-21: drei
  Arbeiter für `episode-85`, alle drei am Ende „erfolgreich"). Jetzt: `canceled` setzt `running` auf `queued`; eigene Abbrüche
  entfernen die Zeile selbst. Der Neustart von Byte 0 nach Netzverlust bleibt (Plugin).
- 2026-10-26 · **Wählbare Hintergründe für das Bedienfeld im Player + Untermenü „Design"** (Benutzer) · Das Bedienfeld war schlicht
  einfarbig. Neu: Optionen → Design mit System/Hell/Dunkel und App-Farbe (von der Hauptseite verschoben) und der Auswahl
  Schlicht / Sternenhimmel / Nordlicht / Wellen / Kristall / Camouflage (letzteres auf Zuruf nachgereicht; der erste Entwurf mit kleinen eckigen Flecken in App-Farben gefiel nicht, die Vorlage war das klassische Duck-Hunter-Muster → feste Palette, einzige Ausnahme von „folgt der App-Farbe"). **Im Code gemalt** (`CustomPainter`), kein Bildmaterial: keine PNGs im
  Repo (Regel), keine neuen Pakete, kein Speicher zu verwalten; die Farben kommen aus dem Farbschema und folgen Hell/Dunkel und
  App-Farbe. **Statisch** (keine Animation) wegen schwacher Handys und Akku. **Standard bleibt „Schlicht"**, damit sich für
  Bestandsnutzer nichts ändert. Lesbarkeit per Test abgesichert (≥ 6:1 für Haupttext, ≥ 4,5:1 für Nebentext, alle Designs, beide
  Modi, 7 Farben). Keine Schemaänderung (Einstellung `ui.panelDesign`).
- 2026-10-30 · **Android Auto wird unterstützt (geplant)** (Benutzer) · Ersetzt „CarPlay/Android Auto: bewusst nicht" (`features.md`; CarPlay
  bleibt draußen). Bleibt Flutter: Im Auto zeichnet Android Auto die Oberfläche aus Menübaum und Player-Zustand, die App liefert
  nur Daten über den vorhandenen `MediaBrowserService` von `audio_service`; ein Wechsel zu Kotlin brächte dafür nichts. Kein neues
  Paket, keine Google-Bibliothek (F-Droid). Cover über einen kleinen eigenen Kotlin-`ContentProvider` aus dem vorhandenen Cache.
  Entwurf in `playback.md`, Umsetzung erst nach Freigabe der Menü-Struktur.
- 2026-10-30 · **Android Auto: Cover über eigenen, exportierten `CoverProvider`, Abos bis 200** · Android Auto lädt Bilder nur
  über `content://`. Der Provider ist ohne Berechtigung exportiert (die Android-Auto-App läuft in einem anderen Prozess,
  `grantUriPermission` je Bild wäre aufwendig), liefert aber nur Dateien direkt aus dem Cover-Cache (reine Dateinamen,
  nur lesen) – öffentliche Feed-Bilder, nichts Persönliches. Nichts wird fürs Auto nachgeladen. Abweichend vom Entwurf
  („Listen max. 50") zeigt der Reiter „Abos" bis zu 200 Podcasts, weil alphabetisch abgeschnittene Abos sonst
  stillschweigend fehlen würden; Folgenlisten bleiben bei 50.
- 2026-10-31 · **Keine automatische Android-/Google-Sicherung (`android:allowBackup="false"`)** · Im Speicher-Soak mit
  Android Auto (A05s, 2026-10-30) beendete Android die App mitten in der Wiedergabe: Die automatische Cloud-Sicherung
  band den Backup-Agenten, scheiterte am 25-MB-Limit („Transport quota exceeded", Downloads liegen im App-Speicher) und
  beendete danach den Prozess (`SIGNALED 9`, „crashed service"); ~18 s Stille, bis der Dienst neu startete. Läuft, wenn
  das Handy lädt, im WLAN ist und der Bildschirm aus ist – also gerade beim Hören am Ladekabel oder im Auto mit Hotspot.
  Außerdem hätte eine kleinere Sicherung die Datenbank zu Google Drive kopiert, entgegen der Datenschutzerklärung. Die
  App hat ein eigenes Backup (`backup.md`). Geräteumzug per Kabel/Smart Switch (Android 12+) bleibt möglich.
- 2026-11-08 · **Französisch als dritte Sprache** (Benutzer) · `app_fr.arb` mit allen Texten (Sie-Form, französische
  Typografie), `AppLanguage.fr`; französisches Gerät → Sprachwähler auf Französisch. „Beliebt" = Apple-Chart Frankreich,
  „Neuheiten" = fyyd `language=fr`, Größen in „Go/Mo", Datenschutz-Link führt bei allen Sprachen außer Deutsch zur
  englischen Fassung (keine französische Datenschutzerklärung, die deutsche bleibt maßgeblich). F-Droid-Texte in
  `fastlane/metadata/android/fr-FR/`, aber **keine französischen Screenshots** (Benutzer) – F-Droid nimmt dann die
  englischen. Keine neuen Pakete, keine neuen Netzwerkziele.
- 2026-11-08 · **Spanisch und Portugiesisch als vierte und fünfte Sprache** (Benutzer) · `app_es.arb` (neutrales
  Spanisch, Du-Form „tú") und `app_pt.arb` als **brasilianisches** Portugiesisch (Benutzer: mehr Sprecher und Podcasts;
  Portugiesen verstehen es). „Beliebt" = Apple-Chart **Spanien** (Benutzer) bzw. **Brasilien**, „Neuheiten" = fyyd
  `language=es|pt`. Sprachcode bleibt `pt` (ein Portugal-Handy bekommt ebenfalls diese Fassung). F-Droid-Texte in
  `es-ES/` und `pt-BR/`, wie bei Französisch ohne eigene Screenshots. Keine neuen Pakete, keine neuen Netzwerkziele.
- 2026-11-08 · **Russisch als sechste Sprache** (Benutzer, hat die Texte durchgesehen) · `app_ru.arb` mit den
  drei russischen Mehrzahl-Formen, Größen „ГБ/МБ", „Beliebt" = Apple-Chart Russland, „Neuheiten" = fyyd `language=ru`
  (beide liefern Daten, geprüft 2026-11-08). F-Droid-Texte `ru-RU/` ohne Screenshots. Italienisch als siebte Sprache
  vorgeschlagen, noch nicht entschieden.
- 2026-11-08 · **Neue Sprache nach dem Update einmal anbieten** (Benutzer) · Ein Russe, der 1.3.5 auf Englisch nutzte,
  soll nach 1.3.6 erfahren, dass es Russisch gibt. Dialog in der neuen Sprache, einmalig, nur für Sprachen, die der
  Benutzer noch nicht in der Liste gesehen hat (`ui.knownLanguages`, fehlt = `de,en`). Kein erneutes Fragen nach
  „Nicht jetzt"; bewusst gewählte, damals vorhandene Sprachen bleiben unangetastet.
- 2026-11-08 · **Italienisch als siebte Sprache** (Benutzer) · `app_it.arb` (Du-Form), „Beliebt" = Apple-Chart Italien,
  „Neuheiten" = fyyd `language=it` (beide liefern Daten, geprüft 2026-11-08). F-Droid-Texte `it-IT/` ohne Screenshots.
  Danach Release 1.3.6.
- 2026-11-12 · **Auto-Sleep-Timer** (Benutzerwunsch; WLAN/Bluetooth abschalten nach dem Sleep-Timer ist für normale
  Apps seit Android 10/13 nicht mehr erlaubt) · Play in der App im Nacht-Zeitfenster startet den Sleep-Timer.
  Standard **Ein, 22:00–04:00, 30 Minuten**. **Nie im Auto:** nur Starts aus der App zählen (nicht Benachrichtigung,
  Sperrbildschirm, Bluetooth-Tasten, Android Auto – dort nicht unterscheidbar), zusätzlich Abfrage „mit Android Auto
  verbunden" über den System-Provider ohne neue Bibliothek. Nacht gehört zum Starttag; „Aus" gilt für die ganze Nacht;
  ein laufender Timer wird nie überschrieben. Details `playback.md`.
  Nachbesserung (Benutzer): Überschneidungen benachbarter Wochentage werden abgelehnt; alte überlappende Daten gelten
  als eine Nacht; die Länge jedes Fensters wird angezeigt.
- 2026-11-12 · **Video-Podcasts über denselben Player, `just_audio` als angepasste Kopie** (Benutzer: „nach Best Practices",
  Stufe 1 freigegeben) · „Video" stand bisher unter „bewusst nicht" (`features.md`) – auf Wunsch des Benutzers aufgehoben.
  ExoPlayer in `just_audio` kann Video schon, es fehlte nur eine Bildfläche: Die Kopie (`third_party/just_audio`, 0.10.6,
  MIT, `PATCH.md`) hängt bei Bedarf eine Flutter-Texture an **denselben** ExoPlayer und schaltet die Video-Spur sonst ab.
  So bleiben Hintergrund, Benachrichtigung, Hörposition, Timer, Playlists und Android Auto ohne Sonderfälle (wie bei
  AntennaPod). Verworfen: das Paket `video_player` – ein zweiter ExoPlayer mit Übergabe der Position, Benachrichtigung
  und Auto müssten zwei Player kennen, widerspricht „genau eine Player-Instanz". Kein neues Paket, nur Quellcode
  (F-Droid). Stufe 1: Video-Folgen abspielen, Vollbild, Hintergrund = nur Ton, 🎥 in Listen, Auto-Download von Video nur
  über WLAN, alte Video-Folgen kommen nach dem Update als gespielt (Schema v30). Stufe 2 (Audio-/Video-Varianten,
  Einstellungen) und Stufe 3 (Bild im Bild) offen.
- 2026-12-01 · **Stabilitäts-Durchsicht: Paket A + B umgesetzt** (Benutzer) · Wiedergabe: Anfragen während des Ladens
  (Folgenwechsel, Pause, Sprung, Stopp) gewinnen, System-Pause gibt den Player nach 10 Min. frei, Kaltstart per Taste
  spielt (`playback.md`). Downloads: Abgleich/Einreihen ohne Wettlauf, Teildateien des Pakets werden gelöscht, gelöschte
  Ziel-Playlist nur einmal neu (`eviction.md`). Netzwerk: echte Abbrüche, OPML-Import hängt nie (`feeds-and-directories.md`).
  **Cover-Cache zusätzlich max. 150 MB.** **Lokales Fehlerprotokoll** (max. 2 × 128 KB, nur auf dem Gerät, Speichern
  über Optionen → Info) statt Absturzberichten – kein Paket, nichts wird gesendet (`datenschutz.md`/`privacy.md`
  ergänzt). Lint `discarded_futures` eingeschaltet. **Nicht** umgesetzt (offen, nur auf Wunsch): ETag-loses Fortsetzen
  von Downloads bei Werbe-Servern (bleibt dokumentiertes Restrisiko), Gerät-zu-Gerät-Übertragung ausschließen,
  Feed-Parsing im Hintergrund-Isolate, WLAN-Sperre beim Streamen, nativer Teil des Kaltstarts (`startForeground`).
- 2026-12-01 · **Downloads ohne ETag weiter fortsetzen, auch bei Podcasts mit wechselnder Werbung** (Benutzer, Option 1) ·
  `background_downloader` setzt nach Unterbrechung per `Range` fort und prüft den `ETag`; fehlt er auf beiden Seiten,
  setzt es trotzdem fort. Bei dynamisch eingefügter Werbung (podcaster.de, AdsWizz) könnte eine Datei theoretisch aus
  zwei Fassungen bestehen. Hingenommen: Fortsetzen spart Daten und Zeit (große Videos, Mobilfunk), der Fehlerfall wurde
  nie beobachtet; verworfen wurde eine Plugin-Kopie, die bei `streamVaries` ohne ETag neu startet (große Downloads
  kämen bei jeder Unterbrechung nie ans Ziel). Nur neu aufrollen, wenn kaputte Dateien gemeldet werden (`eviction.md`).
- 2026-12-01 · **Gerät-zu-Gerät-Übertragung erlaubt, Regeln dafür** (Benutzer) · Ergänzt „Keine automatische
  Android-/Google-Sicherung" (2026-10-31): Cloud bleibt aus, aber beim Handywechsel (Kabel/WLAN, Smart Switch) dürfen
  Datenbank und Downloads mit. `data_extraction_rules.xml` lässt Nachladbares und Gerätespezifisches weg (Kapitelbilder,
  Cover-Index, Fehlerprotokoll, Zustand des Download-Pakets), damit die App auf dem neuen Handy sauber startet
  (`backup.md` „Handywechsel"). Kein Code in der App nötig: die normale Wartung räumt beim ersten Start auf.
- 2026-12-01 · **Paket-Updates „Gruppe 1"** (Benutzer) · Nur kleine, kompatible Updates: drift 2.35.4 (+ drift_dev 2.35.3,
  neu erzeugte `app_database.g.dart`, Schema unverändert), flutter_riverpod 3.5.0, go_router 18.1.5, file_picker 13.4.1,
  archive 4.7.1, xml 7.1.0, cached_network_image 4.0.7, flutter_cache_manager 3.5.0 (nur `pubspec.lock`). **Bewusst
  nicht:** `sqlite3` (3.5.2 → 3.9.2 könnte den F-Droid-Bau von SQLite aus `third_party/sqlite` ändern – nur zusammen mit
  einem reproduzierbaren F-Droid-Testbau), `background_downloader` (bleibt 9.5.9, Eintrag 2026-10-21; 9.6.8 legt das
  Kotlin-Serialisierungs-Plugin weiter auf 2.3.20 fest und bringt `connectivity_plus`), `cupertino_icons` 2.0.0 (nicht
  gebraucht). `just_audio`/`audio_service`-Kopien entsprechen den neuesten Versionen (0.10.6 / 0.18.19).
- 2026-12-02 · **Kapitel aus Zeitstempeln der Shownotes nur im Arbeitsspeicher** (Benutzerwahl I1 aus der Ideen-Recherche) ·
  Gespeichert in `chapters` würden sie echte Kapitel verdrängen, die nur wegen eines Offline-Versuchs fehlten (gespeicherte
  Kapitel werden nicht neu gesucht). Berechnet beim Anzeigen aus `episode_notes` (kurz, eine Abfrage). Mindestens 3
  Zeilen, streng aufsteigend, damit verstreute Zeiten im Fließtext keine Kapitel werden. Uhrzeiten („20:15 Uhr“) und
  Zeiten hinter dem Ende werden nicht antippbar.
- 2026-12-02 · **Schütteln ohne Paket und ohne Berechtigung** (Benutzerwahl I2) · Beschleunigungssensor direkt in
  Kotlin (`ShakeDetector.kt`) statt `sensors_plus`/`shake`-Paket; Bestätigung per System-Haptik (`HapticFeedback`) statt
  `Vibrator` – Letzteres bräuchte die Berechtigung `VIBRATE`, der Bericht versprach „keine Berechtigung". Nachteil: Bei
  ausgeschalteter „Berührungsvibration" im System fehlt das Ruckeln; die Lautstärke springt aber hörbar auf 100 %.
  Sensor nur bei laufendem Minuten-/Kapitel-Timer während der Wiedergabe.
- 2026-12-02 · **Outro nur bei verlässlicher Länge** (Benutzerwahl I4) · Das Outro endet die Folge bei `Länge − Outro`.
  Bei gestreamten MP3 ist die Länge des Players oft nur geschätzt (VBR, Bug „Sternenkraft"); dann griffe es Minuten zu
  früh. Deshalb nur bei exakt geladenen MP3, anderen Formaten oder Übereinstimmung mit der Feed-Länge auf 5 s. Intro und
  Outro nicht bei Folgen, die kaum länger sind als beides zusammen (+ 60 s).
- 2026-12-02 · **Cover-Farbe selbst bestimmen statt `ColorScheme.fromImageProvider`** (Benutzerwahl D2) · Flutters
  Funktion fällt bei grauen Covern stillschweigend auf Google-Blau zurück – nicht unterscheidbar von einem blauen Cover.
  Eigene kleine Auswertung (`seedFromRgba`, kein Paket) erkennt blasse Cover und lässt dann die App-Farbe; das Schema
  entsteht wie bei der App-Farbe mit `ColorScheme.fromSeed`. Standard zuerst „App-Farbe", auf Benutzerwunsch
  (2026-12-02, nach dem Praxistest) „Aus dem Cover"; gespeichert wird nur die Abweichung `app`.
- 2026-12-02 · **Personen (`podcast:person`) als eigene Tabelle, Fotos ohne Rückfrage** (Benutzerwahl I11) · Eigene
  Tabelle `people` statt JSON-Spalte in `episodes`, damit Folgenlisten die Personen nicht in den Arbeitsspeicher laden
  (wie `episode_notes`). Personen einer Folge ersetzen die des Podcasts (Spezifikation). Fotos kommen wie Cover und
  Kapitelbilder ohne eigenen Schalter über den Cover-Cache, aber erst beim Öffnen der Beschreibung; die
  Datenschutzerklärung (DE/EN) nennt die zusätzlichen Server. Rollen werden nur für Moderation/Co-Moderation/Gast
  übersetzt, andere ohne Rollenzeile – kein englisches Feed-Wort in der Oberfläche.
- 2026-12-21 · **Eigene Tempi statt fester 3,5x/4x, höchstens 5** (Benutzer, GitHub-Issue 32) · Feste Stufen gehen nur
  bis 3,0x, alles andere (0,5–5,0) gibt man ein. Fünf, weil feste Stufen, eigene Werte und der Eingabe-Knopf so auf dem
  A05s genau drei Reihen füllen; beim sechsten fällt das zuerst eingegebene weg. Ein Segment-Knopf fasst das nicht,
  deshalb Chips. Obergrenze 5,0, obwohl der Player 8 könnte: darüber ist Sprache nicht mehr verständlich.
- 2026-12-21 · **Von Hand Heruntergeladenes auch in die Ziel-Playlist** (Benutzer, GitHub-Issue 32) · Kein neuer Schalter:
  Wer eine Ziel-Playlist einstellt, erwartet dort auch selbst geladene Folgen (ersetzt „Manuelle Downloads betrifft das
  nicht"). Ausgenommen sind Downloads aus einer Playlist heraus, sonst lägen die Folgen ungewollt in zwei.
- 2026-12-26 · **Neue Folgen immer sofort in die Ziel-Playlist, die Anzahl begrenzt nur Downloads** (Benutzer) · Bisher
  kam mit Auto-Download nur in die Playlist, was geladen wurde; bei Anzahl 3 fehlte die vierte Folge und landete später
  sogar hinter der fünften. Bewusst in Kauf genommen: Nicht geladene Folgen werden gestreamt, auch bei „Nur WLAN".
  Merker je Folge (`episodes.playlistOffered`, v33) statt eines Zeitstempels am Podcast: Er bleibt auch nach Umzug des
  Feeds oder geänderter Themen-Auswahl richtig.
- 2026-12-26 · **Mit Ziel-Playlist lädt Auto-Download in Playlist-Reihenfolge** (Benutzer) · Folge der Entscheidung
  darüber: Die Playlist spielt die älteste zuerst, geladen wurde die neueste. Spart mobile Daten. Podcasts ohne
  Ziel-Playlist und Folgen außerhalb der Playlist: wie bisher die neuesten (Serien: Hörreihenfolge).
- 2026-12-26 · **14 Logikfehler nach Durchsicht der ganzen App behoben** (Benutzer: „alle 14") · Regeln stehen in den
  Themen-Dateien („Bug 2026-12-26"). Zwei Merker an der Folge (v34) statt abgeleiteter Regeln: Ob ein fehlender
  Download gelöscht oder nie geladen wurde und ob eine Länge vom Feed stammt, lässt sich später nicht mehr erkennen.
  „Als Nächstes spielen" macht Gespieltes wieder neu statt eines Sonderfalls je Playlist-Eintrag. Drei Fälle, die
  damals so gewollt waren, hat der Benutzer danach geändert (nächster Eintrag).
- 2026-12-26 · **Folgen der vollen Ziel-Playlist** (Benutzer: „alle drei") · Seit jede neue Folge sofort in der Playlist
  liegt, passten drei alte Regeln nicht mehr: (1) Ohne aktive Playlist zu Ende gehört → verlässt alle Playlists
  (ändert den Eintrag vom 2026-10-03; aus einer Playlist gehört bleibt sie weiter in den **anderen**). (2) Lädt beim
  Weiterspielen die nächste Folge nicht, kommt die nächste heruntergeladene – mit Infobox, damit nichts unbemerkt
  übersprungen wird. (3) Auto-Download lädt auch angefangene Folgen, aber nur aus der Ziel-Playlist: Woanders
  Angespieltes will man oft gar nicht zu Ende hören. Altbestand (früher woanders gehört, noch in der Playlist) wird
  nicht nachträglich markiert, weil er sich nicht von absichtlich Hinzugefügtem unterscheiden lässt.
- 2026-12-26 · **Suche im Hintergrund, Standard aus** (Benutzer) · Ersetzt „Kein Hintergrund-Feed-Update" (2026-09-27) für
  alle, die es einschalten; Voraussetzung für Benachrichtigungen bei neuen Folgen (Stufe 2, erst nach einer Messung, wie
  zuverlässig Samsung die Suche ausführt). WorkManager direkt statt der Pakete `workmanager` /
  `flutter_local_notifications`: Die Bibliothek steckt über den Downloader schon in der App, und nur so läuft die Suche in
  der gemeinsamen Engine statt in einer zweiten, die gleichzeitig in die Datenbank schriebe. Kein Push über Google
  (F-Droid, Datenschutz).
- 2026-12-26 · **`background_downloader` als angepasste Kopie** · Zwei Hilfs-Isolates des Pakets überlebten das Ende der
  Engine und hielten je Mal rund 50 MB fest (`eviction.md`). Auch 9.8.1 hat den Fehler; ein Update brächte zudem eine
  neue Datenhaltung mit. Kopie 9.5.9 (BSD-3) mit einer kleinen Änderung, wie bei `audio_service` und `just_audio`.
- 2026-12-29 · **Suche im Hintergrund über `JobScheduler` statt WorkManager** · Ersetzt den technischen Weg vom 2026-12-26.
  Die Messung zeigte 12 von 23 Läufen ohne Netz, weil WorkManagers eigener Timer die Suche im Ruhezustand ohne Androids
  Freigabe startete (`background-search.md`). `JobScheduler` gehört zu Android, die Bibliothek entfällt.
- 2026-12-29 · **Benachrichtigung bei neuen Folgen** (Benutzer: „Ja, Stufe 2 bauen") · Standard aus, eine Sammelmeldung statt
  einer je Folge, Auswahl je Podcast. Direkt mit Androids `NotificationManager` statt `flutter_local_notifications`: Es ist
  eine einzige einfache Meldung, und sie entsteht dort, wo Android die Suche startet. Still, weil auch nachts gesucht wird.
- 2026-12-30 · **Feste Tempo-Stufen nur 1,0x/1,2x/1,5x/2,0x** (Benutzer) · 2,5x und 3,0x (seit 2026-12-21, nie
  veröffentlicht) entfallen wieder: Schnelleres gibt man selbst ein. Weiterhin höchstens 5 eigene Werte.
- 2026-12-30 · **Tags für Podcasts, Sterne bleiben** (Benutzer, Idee aus GitHub-Issue 32) · Eigene Tags nur zum Filtern, dazu fest
  eingebaute Tags mit Funktion, zuerst „Alle n Tage aktualisieren". Je Funktion höchstens einer pro Podcast, damit sich nichts
  widerspricht. Verworfen: Auto-Download von frei vergebenen Tags abhängig machen (mehrere Tags, mehrere Regeln). Die Sterne
  sortieren weiter die Abos.
