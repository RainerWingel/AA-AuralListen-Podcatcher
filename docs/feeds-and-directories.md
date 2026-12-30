# Feeds, Verzeichnisse, OPML

## Verzeichnis-Suche
| Dienst | Key nötig | Zweck |
|--------|-----------|-------|
| Apple Podcasts (iTunes Search API) | nein | große internationale Abdeckung; `country=DE`, max. 25 Treffer |
| fyyd.de (`/0.2/search/podcast?term=`, `/0.2/podcast/latest`) | nein | deutsches Verzeichnis, gute Abdeckung deutschsprachiger Podcasts; max. 25 Treffer; liefert auch die „Neuheiten“ |

Code: `lib/data/directory/directory_search.dart`, UI: `lib/features/search/search_screen.dart`.
- Beide Dienste werden parallel gefragt (Timeout 15 s). Ergebnisse werden **abwechselnd** zusammengeführt
  (Platz 1 iTunes, Platz 1 fyyd, Platz 2 iTunes …), damit das Ranking beider Dienste erhalten bleibt.
- Dubletten fliegen raus: gleiche Feed-URL (Vergleich über `feedUrlKey`: ohne Schema, `www.`, Groß/Klein, End-Slash)
  **oder** gleicher Titel + Autor. Das erste Vorkommen gewinnt.
- Fällt ein Dienst aus, werden die anderen trotzdem angezeigt (Hinweis-Banner „… nicht erreichbar").
- **„Beliebt“ und „Neuheiten“** (Benutzerwunsch 2026-10-21): Zwei Knöpfe unter „Durchsucht Apple Podcasts und fyyd.de“ im leeren
  Suchbildschirm. **Beliebt** = Apples Chart der Top-Podcasts (Benutzerwunsch 2026-10-21: nach App-Sprache – Deutsch → Deutschland `de`,
  Englisch → USA `us`, Französisch → Frankreich `fr`, Spanisch → Spanien `es`, Portugiesisch → Brasilien `br`, Russisch → Russland `ru`, Italienisch → Italien `it` (`AppLanguage.chartCountry`); `rss.applemarketingtools.com/api/v2/<Land>/podcasts/top/50/podcasts.json`, Rang 1 zuerst); die Charts enthalten nur Id und
  Name, die Feed-Adressen kommen mit **einem** iTunes-„lookup“ (`id=1,2,…` für alle 50), Podcasts ohne Feed-Adresse
  (Apple-exklusiv) fallen heraus. **Neuheiten** = fyyd `/0.2/podcast/latest?language=<App-Sprache>` (Benutzerwunsch 2026-10-21: Sprache aus
  den Einstellungen, `de`, `en`, `fr`, `es`, `pt`, `ru` oder `it`; neu aufgenommene Podcasts, neueste zuerst, nur mit mindestens einer Folge). Anzeige wie Suchergebnisse (⊕ → vorläufig hinzufügen); oben zwei Auswahl-Chips
  zum Wechseln, eine neue Suche beendet die Liste. Eine Liste wird bei einem Fehler **einmal** nach 0,5 s neu
  versucht (auf dem A05s schlug die allererste Anfrage einmal fehl); ist die Quelle dann nicht erreichbar: „Suche
  fehlgeschlagen“ statt leerer Liste. Code: `TopCharts.top`, `NewPodcasts.latest`, `DirectorySearch.top/latest`.
- iTunes-Treffer ohne `feedUrl` (Apple-exklusive Podcasts) werden übersprungen.
- Suche startet 600 ms nach dem Tippen (ab 3 Zeichen) oder sofort per Enter/Lupe.
- Bereits abonnierte Treffer zeigen ein Häkchen (Vergleich per `feedUrlKey`, Tooltip „Schon in deinen Abos").
- ⊕ „Hinzufügen" legt den Podcast **vorläufig** an (wie „+" mit RSS-URL); abonniert wird erst im Abos-Tab bzw. auf der
  Podcast-Seite (`ui-ux.md` „Vorläufige Podcasts").
- **Podcast Index wird nicht genutzt** (siehe `decisions.md`). Falls später doch: Key nie im Code (Repo ist öffentlich),
  sondern in `config/secrets.json` (gitignored) und per `--dart-define-from-file` einbauen.

## RSS
Code: `lib/data/feed/` (`rss_parser.dart`, `feed_fetcher.dart`, `feed_dates.dart`), Ablauf in `lib/data/podcast_repository.dart`.
- Eigener Parser auf Basis von `xml`: RSS 2.0 + `itunes:` + `content:` + `podcast:` (Podcasting 2.0); `psc:` (Podlove Chapters) folgt in M6.
- Namespaced Elemente werden über die Namespace-URI gefunden; fehlt die Deklaration im Feed, über den Präfix
  (sonst würde ein undeklariertes `itunes:image` mit `<image>` verwechselt).
- Items ohne `enclosure` werden übersprungen. **Video-Enclosures** (`video/*`) sind seit 2026-11-12 Folgen wie alle anderen
  (bis dahin übersprungen – reine Video-Feeds wie „tagesschau" hatten 0 Folgen); Wiedergabe → `playback.md` „Video".
  Es zählt das **erste** `enclosure` eines Items (Audio-/Video-Varianten und `podcast:alternateEnclosure`: Stufe 2).
- **Alte Video-Folgen nach dem Update** (Schema v30, `PodcastRepository._markOldVideoEpisodes`): Die Migration merkt
  sich den Zeitpunkt (`settings` `feeds.videoSince`) und löscht ETag/Last-Modified aller Abos, damit der nächste Refresh
  den Feed wirklich liest. Beim **ersten** Refresh eines Podcasts danach (`lastRefreshAt` vor dem Zeitpunkt) kommen neu
  gefundene Video-Folgen, die **vor dem vorigen Refresh** erschienen sind (oder kein Datum haben), als **gespielt** an –
  kein Punkt, kein Zähler, kein Auto-Download, keine Ziel-Playlist. Später erschienene zählen normal als neu. Neue
  Installationen haben keinen Zeitpunkt, dort gilt die Regel nie. Tests: `podcast_repository_test.dart`
  „old video episodes after the update".
- Doppelte guids im Feed: erstes Vorkommen gewinnt.
- `pubDate`: RFC 822 inkl. üblicher Abweichungen (Zonennamen, 2-stellige Jahre, ohne Sekunden) + ISO 8601.
- `itunes:duration`: Sekunden, `MM:SS`, `HH:MM:SS`.
- Show-Notes werden zu Klartext (max. 4000 Zeichen).
- `itunes:episode` (ganze Zahl ≥ 0) → `episodes.episodeNumber` für die Folgennummer am Cover (`ui-ux.md`).
- `itunes:season` (ganze Zahl ≥ 1) → `episodes.season`; Kanal-`itunes:type` = `serial` → `podcasts.serial`
  (Staffel-Chips, Hörreihenfolge – `ui-ux.md` „Staffeln und Serien").
- Kanal-`<link>` → `podcasts.websiteUrl`, erstes `podcast:funding` (`url` + Text) → `podcasts.fundingUrl`/`fundingLabel`
  (v17). Nur http/https-Adressen werden übernommen (`isWebUrl`); angezeigt als Links im Podcast-Detail (`ui-ux.md`).
- **`podcast:person`** (Benutzerwahl 2026-12-02, Recherche „I11") → Tabelle `people` (v32, `data-model.md`): im Kanal
  die festen Personen des Podcasts (`episodeId` null), im `<item>` die der Folge. Laut Podcasting-2.0-Spezifikation
  **ersetzen** die Personen einer Folge die des Podcasts (kein Zusammenführen; `PodcastRepository.episodePeople`).
  Name = Text (bereinigt, max. 100 Zeichen, ohne Namen übersprungen), `role` klein geschrieben (fehlt = `host`), `img`
  und `href` nur http/https; max. 20 je Podcast bzw. Folge, exakte Doppel einmal. `group` wird nicht gelesen.
  Beim Refresh wird nur umgeschrieben, was sich geändert hat (`_storePeople`); Folgen, die aus dem Feed verschwinden,
  behalten ihre Personen. Migration v32 löscht ETag/Last-Modified aller Abos, damit der nächste Refresh die Feeds
  wirklich liest und die Personen findet.
- Der `podcast:`-Namensraum wird an `podcastindex.org/namespace` **oder** an der alten GitHub-Adresse
  (`github.com/Podcastindex-org/podcast-namespace/…`, z. B. der Feed von „Podcasting 2.0" selbst) erkannt; fehlt die
  Deklaration, zählt das Präfix `podcast:` (gilt für alle `podcast:`-Tags, 2026-12-02).
- HTML-Entities (`decodeHtmlEntities`): alle Latin-1-Namen plus typografische (`&rsquo;`, `&ldquo;`, `&laquo;`,
  `&euro;` …) und numerische. **Doppelt kodierte** wie `&amp;Uuml;` (Podlove/Freak Show in Linktiteln, Bug 2026-10-04)
  werden um eine Ebene zusammengefasst, wenn der innere Name bekannt ist; Unbekanntes bleibt Text.
- Titel (Podcast, Folge): HTML-Entities wie `&nbsp;`, `&#8211;` werden dekodiert, Leerraum zusammengefasst (`cleanTitle`),
  Tags bleiben stehen. Bleibt nichts übrig, gilt die Audio-Adresse als Titel. Bestehende Folgen: beim nächsten Refresh.
- Folgen-Identität: `guid`, Fallback `enclosure url`.
- Conditional GET mit `ETag` / `If-Modified-Since`; 304 → nur `lastRefreshAt` setzen.
- Redirects werden manuell verfolgt (max. 5). Nur wenn **alle** permanent sind (301/308), wird die gespeicherte `feedUrl` ersetzt.
  Umzüge insgesamt: siehe „Podcast-Umzug" unten.
- Schutz: Timeout 30 s bis zur Antwort und je Datenstück, **60 s für den ganzen Feed** (inkl. Redirects), max. 30 MB
  pro Feed. Zeichensatz aus `Content-Type` bzw. XML-Deklaration (UTF-8, ISO-8859-1), BOM wird entfernt.
- **Jeder** Fehler eines Feed-Abrufs (Verbindung bricht mitten im Feed ab, kaputte/ungültige Redirect-Adresse, Timeout)
  kommt als `FeedFetchException` heraus; Redirect-, 304- und Fehler-Antworten werden nicht gelesen, sondern die
  Verbindung sofort geschlossen.
- **Timeouts brechen die Anfrage wirklich ab** (`http.AbortableRequest` mit `abortTrigger`, http ≥ 1.5): Feeds,
  Verzeichnisse, Kapitel (JSON und ID3), Download-Adresse (`resolveProtocolSwitches`), Stream-Prüfung. Der App-Client
  (`httpClientProvider`) ist ein `IOClient` mit 15 s Verbindungs-Timeout.
- Kapitel-JSON (`chaptersUrl`): gestreamt gelesen, über 1 MB wird abgebrochen, 15 s insgesamt; App-User-Agent.
- User-Agent: `AA-AuralListen/<version> (+Repo-URL)` – eine Konstante `appUserAgent` in `lib/core/app_info.dart` für
  Feeds, Verzeichnisse, Downloads und Streaming.
- Unverschlüsseltes `http://` ist erlaubt (`res/xml/network_security_config.xml`): viele Feeds verlinken Audio noch
  per http (z. B. CRE-mp3-Feed, der dann auf https umleitet). Android blockiert das sonst – Downloads schlugen fehl.
- **Downloads mit Protokollwechsel** (Bug 2026-09-29, CRE195/192/151 „Download fehlgeschlagen"): Der Downloader
  (Android `HttpURLConnection`) folgt nie einem Redirect http ↔ https und scheitert am 301. Vor dem Einreihen folgt
  `resolveProtocolSwitches` (`lib/data/storage/download_url.dart`) deshalb **nur** solchen Wechseln (GET mit
  `Range: bytes=0-0`, max. 5) und übergibt z. B. `https://cre.fm/…`; Redirects im selben Protokoll (oft kurzlebige
  Tracking-Adressen) macht der Downloader selbst. Ohne Netz bleibt die Original-Adresse. Streaming betrifft das nicht.
- Eingabe-URLs werden normalisiert: `https://` wird ergänzt, `feed://`/`itpc://`/`pcast://` → `https://`.
- Aktualisierung beim App-Start (`main.dart`), per Pull-to-Refresh und, wenn eingeschaltet, im Hintergrund
  (`background-search.md`); max. 4 Feeds parallel. Podcasts mit dem Tag „Alle n Tage aktualisieren" nur, wenn sie fällig
  sind (`tags.md`).
- **Statuszeilen** (Benutzerwunsch 2026-10-10, ab 2026-10-15 eine Zeile **je laufendem Podcast**): Solange „alle
  aktualisieren" läuft (Start und Pull-to-Refresh), stehen unten über dem Mini-Player so viele Zeilen „2 von 11 ·
  Freak Show" wie Podcasts gerade geladen werden (bis zu 4 parallel, ältester oben), darüber ein schmaler
  Fortschrittsbalken (nach dem ältesten laufenden). Die Nummer ist die Startreihenfolge; ein fertiger Podcast
  verschwindet, ein neuer erscheint (die Zeile „11 von 11" gäbe es sonst sofort, weil alle binnen Momenten starten –
  Benutzerbericht 2026-10-10). Die Leiste schwebt über dem Inhalt (Listen springen nicht) und verschwindet am Ende.
  `PodcastRepository.watchRefreshProgress` → `refreshProgressProvider` → `AppShell`.
  Gleichzeitige Aufrufe teilen sich einen Lauf.
- Fehlerhafte Feeds brechen den Refresh der anderen nicht ab – auch nicht bei Programmfehlern (`Error`); Fehler
  landen in `podcasts.lastError` und werden im Raster (rotes Symbol) und im Podcast-Detail angezeigt. `refreshAll`
  wirft nie (danach läuft beim App-Start die Download-Pflege).
- `refreshPodcast` liest die Podcast-Zeile **neu** (`refreshAll` hat alle am Anfang gelesen). Gelöscht → übersprungen.
  Hat sich die Feed-Adresse während des Ladens geändert („Feed-Adresse ändern“), wird nichts gespeichert; die
  Adresse wird nur bei einem echten Umzug geschrieben – eine neuere Adresse wird nie zurückgedreht.

## Podcast-Umzug (neue Feed-Adresse)
Wechselt ein Podcast den Hoster, gibt es drei Wege; in allen Fällen bleiben Hörstand, Playlists, Lesezeichen und Downloads
erhalten, weil Folgen über ihre `guid` wiedererkannt werden (Hoster übernehmen die guids beim Umzug).
1. **HTTP 301/308** auf die neue Adresse → wird beim Refresh übernommen (siehe RSS).
2. **`<itunes:new-feed-url>`** im alten Feed (Apple-Standard, auch von Podigee, Libsyn usw. gesetzt):
   Der Refresh lädt die neue Adresse; lädt und parst sie, wird sie gespeichert, ETag/Last-Modified kommen vom neuen Feed.
   - Neue Adresse kaputt oder (noch) kein Feed → alter Feed wird normal verwendet, **kein** Fehler; nächster Refresh versucht es erneut.
   - Neue Adresse gehört schon zu einem anderen Abo → kein Umzug (nie zwei Abos zusammenlegen).
   - Neuer Feed zeigt per `new-feed-url` zurück → kein Umzug (sonst Ping-Pong).
   - Pro Refresh nur ein Sprung; eine Kette A → B → C wird über mehrere Refreshes verfolgt.
   - Beim Abonnieren einer alten Adresse wird direkt die neue gespeichert.
3. **Manuell** (Umzug ohne Redirect/Ankündigung, alte Adresse tot): Podcast-Einstellungen → „Feed-Adresse ändern".
   Die neue Adresse muss laden und ein Feed sein und darf nicht zu einem anderen Abo gehören (`changeFeedUrl`).

`refreshAll` liefert die Titel umgezogener Podcasts (`RefreshSummary.moved`); Pull-to-Refresh meldet sie per Infobox mit
Namen (`ui-ux.md`). Beim App-Start passiert es still. Die alte Adresse wird nicht aufbewahrt (kein Umzugsprotokoll).
Nicht unterstützt: `<podcast:guid>`-basierte Umzugssuche über Podcast Index (kein Podcast Index, siehe `decisions.md`).
Ändern sich beim Umzug die guids, entstehen die Folgen neu (alte bleiben mit Hörstand stehen).

## Smoke-Test gegen echte Feeds
```bash
dart run tool/smoke_feeds.dart "Lage der Nation" "Hotel Matze"
```
Sucht über iTunes, lädt und parst die Feeds und zeigt Anzahl Folgen / Datum / Dauer. Nach Parser-Änderungen ausführen.

## Themen in Netzwerk-Feeds (z. B. WRINT)
Manche Feeds bündeln mehrere Sendereihen („Die Wrintheit", „Zum Thema" …) mit eigenem Bild.
- Das Bild taugt **nicht** zur Erkennung: Jede Folge hat eine eigene Bild-URL, auch wenn die Bilder gleich aussehen.
- Erkannt wird das Thema am **Folgen-Link**: `…/podcast/85079-zum-thema/173-…` → Schlüssel `zum-thema`
  (`episodeThemeFromLink`, Podigee-Netzwerke). Anzeigename per `themeDisplayName` („Zum Thema"; Umlaute fehlen,
  weil der Link keine enthält, z. B. „Realitatsabgleich").
- Gespeichert in `episodes.theme` (Schema v5). Feeds ohne solche Links haben kein Thema; die Themen-Auswahl erscheint
  erst ab 2 Themen.
- Beim Update auf v5 werden ETag/Last-Modified gelöscht, damit der nächste Refresh alle Folgen neu liest und das Thema nachträgt.
- **„Neue automatisch als gespielt markieren"** (Benutzerwunsch 2026-10-06): 5. Eintrag (abhakbar) im Menü beim
  langen Drücken auf ein Thema in den Podcast-Einstellungen; sofort gespeichert in `podcasts.autoPlayedThemes` (v25,
  JSON-Liste). Beim Abruf neu hinzugekommene Folgen dieses Themas (`addedAt` = jetzt) werden direkt **gespielt**
  (`_markNewOfAutoPlayedThemes`): kein Punkt, keine ungespielt-Zahl, kein Auto-Download. Schon bekannte Folgen bleiben
  unberührt.

## OPML
Code: `lib/data/feed/opml.dart` (Parser), `lib/data/opml_importer.dart` (Import), `lib/features/settings/opml_import_flow.dart` (UI).
- Import: Einstellungen → „OPML-Datei importieren" (auch im leeren Abos-Tab). Datei auswählen
  (Castbox → Einstellungen → OPML exportieren), bestätigen, Fortschritt „x von n", Ergebnis „Neu / Bereits vorhanden / Fehlgeschlagen" + Namen.
- Alle `outline`-Elemente mit `xmlUrl` werden gelesen, auch verschachtelte (Castbox legt einen Ordner „feeds" an). Doppelte URLs werden entfernt.
- 4 Feeds werden parallel abonniert. Vorhandene Abos werden übersprungen. Ein nur **vorläufig** hinzugefügter Podcast
  wird dabei abonniert und zählt als „Neu" (Bug 2026-12-26: blieb vorläufig, `confirmIfProvisional`).
- **Doppelte Adressen:** Enden zwei Einträge beim selben Feed (http/https, Redirect auf eine andere Adresse der Liste),
  kommen beide parallel an der Prüfung vorbei; die UNIQUE-Regel auf `feedUrl` stoppt den zweiten, `subscribe` meldet
  das als „Bereits vorhanden“ (`alreadySubscribed`), nicht als Fehler. Gilt auch für „+“ und „Feed-Adresse ändern“.
- Jeder andere Fehler eines Feeds zählt nur diesen als „Fehlgeschlagen“; der Import läuft weiter. Der Fortschritts-Dialog
  wird **immer** geschlossen; scheitert der Import als Ganzes: Hinweis „Der Import ist fehlgeschlagen“.
- Der „+“-Dialog (RSS-Adresse) wird bei jedem Fehler wieder bedienbar; Unerwartetes zeigt den Netzwerk-Fehlertext.
- Dateiauswahl mit `FileType.any` (Android kennt keinen MIME-Typ für `.opml`); max. 5 MB.
- Nach dem Einlesen wird die temporäre Kopie des Datei-Pickers gelöscht (`FilePicker.clearTemporaryFiles`).
- Export (M7): OPML 2.0, über Teilen-Dialog.
