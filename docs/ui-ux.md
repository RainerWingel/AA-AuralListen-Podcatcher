# UI / UX

Vorbild: **Castbox**. Material 3, sieben Sprachen (de, en, fr, es, pt, ru, it), Hell/Dunkel (Dunkel ab M7).
Schrift: **Bildschirmtitel (AppBar) in Fredoka** halbfett (600) (Benutzerwahl 2026-09-30, zuerst Playfair Display,
dann gewechselt; `AppTheme.titleFontFamily`, über `appBarTheme.titleTextStyle`); alles andere inkl. Tab-Beschriftungen
in der Systemschrift. Die Schrift liegt als variable TTF in `assets/fonts/` (Gewicht über die `wght`-Achse), Lizenz
SIL OFL 1.1 (`OFL-Fredoka.txt`).
**Start-Bildschirm-Hintergrund** (Benutzerwunsch 2026-09-30): drei ineinanderliegende Bögen oben, außen am kräftigsten,
nach innen in die normale Fläche auslaufend (`lib/core/widgets/arch_background.dart`, `CustomPainter`, Vektor).
Geometrie exakt symmetrisch: drei konzentrische Halbellipsen um einen gemeinsamen Mittelpunkt auf der senkrechten
Bildschirmmitte (Maße in Bildschirmbreiten, Schrittweite je Bogen gleich).
Töne = Primärfarbe mit 7–19 % über der Oberfläche (hell/dunkel automatisch), feine helle Kante zwischen den Bögen.
Liegt hinter dem ganzen Bildschirm inkl. transparenter AppBar; die Liste bleibt unter der AppBar.
**Downloads-Hintergrund** (Benutzerwunsch 2026-09-30, `lib/core/widgets/squares_background.dart`): Raster aus Quadraten,
das ein Dreieck in der oberen linken Ecke füllt. „Schritt" = Spalte + Zeile (0 in der Ecke, max. 11): pro Schritt
Quadrat × 0,92 kleiner, Farbe × 0,88 schwächer; Spalten-/Zeilenbreite pro Index × 1,07 → Abstände wachsen. Keine
Zufallswerte, Maße in Bildschirmbreiten. Beide Hintergründe über `BackgroundScaffold` (transparente AppBar). Weil Flutter eine
transparente AppBar als „dunkel" wertet, setzt `BackgroundScaffold` die Statusleisten-Symbole selbst (hell: dunkle
Symbole, dunkel: helle) – sonst waren sie im hellen Modus weiß (Bug 2026-09-30).

## Navigation (untere Leiste)
1. **Start** – neueste Folgen aller Abos, Pull-to-Refresh. **🔥 „Beliebt"** (Benutzerwunsch 2026-10-08, nur hier):
   rechts bei noch nicht angefangenen Folgen eines Podcasts **oder Themas**, das du fast nie auslässt – knapp über dem
   96-h-Punkt bzw. allein (`_NewMarks`, `Icons.local_fire_department`). Regel (`HotSources`): von den **10 neuesten**
   Folgen, die **älter als 7 Tage** sind und nicht älter als die älteste je gehörte, sind **≥ 80 %** gehört
   (`episodes.finishedListening` – gesetzt ab **90 % der Länge**, viele überspringen das Outro, Benutzerwunsch
   2026-10-09; ändert „gespielt" nicht – oder angefangen); mindestens 5 solcher Folgen. „Als gespielt markieren" zählt
   als ausgelassen. Eine kleine beobachtete Abfrage (5 Spalten) wird im Speicher ausgewertet; die Oberfläche hört nur
   von geändertem Ergebnis (`distinct`). Kein nachgeschobenes `asyncMap`-Query – das hing in Widget-Tests.
2. **Abos** – Raster mit Covern; Tippen → Podcast-Detail mit Folgenliste und Podcast-Einstellungen. Im Kopf des
   Podcast-Details steht die Beschreibung (falls im Feed) auf **4 Zeilen gekürzt**; ist sie länger, klappt „Weiterlesen" sie
   ganz auf, „Weniger anzeigen" faltet sie wieder (Benutzerwunsch 2026-10-19, `_ExpandableDescription`). Darunter
   (falls im Feed) antippbare Links: 🌐 Website (angezeigt als Host ohne „www.",
   z. B. „freakshow.fm") und ♡ Unterstützen (Text aus `podcast:funding`, sonst „Unterstützen"); öffnen im Browser
   (Benutzerwunsch 2026-10-03). **Langes Drücken auf „XY Folgen"** zeigt als Tooltip die durchschnittliche Folgenlänge
   („Ø 1 Std. 5 Min. pro Folge"; Benutzerwunsch 2026-10-08) – aus den gespeicherten Feed-Daten, ohne Netzzugriff,
   aus den **70 neuesten** Folgen (nach Erscheinungsdatum, `averageOf`), davon nur die mit bekannter Länge
   (`averageEpisodeLength`); sonst „Durchschnittliche Länge unbekannt".
   Rotes Zahlen-Abzeichen oben rechts = ungespielte Folgen (neu + angefangen), ab 100 „99+", bei 0 keins
   (`watchUnplayedCounts`: eine gruppierte Abfrage für alle Abos). Feed-Fehler: rotes Symbol oben links.
   **Bewertung & Reihenfolge** (Benutzerwunsch 2026-10-05): Im Menü beim langen Drücken auf eine Kachel stehen unter dem
   Titel fünf antippbare Sterne (`_RatingStars`, gespeichert in `podcasts.rating`, sofort; denselben Stern nochmal
   tippen = Bewertung entfernen). Die Abos sind **nach Sternen absteigend, dann nach Name** sortiert
   (`PodcastRepository.watchPodcasts`; unbewertet = 0 Sterne, also am Ende). Auf dem Cover unten links ein kleines
   „★4" auf dunkler Pille (`_RatingBadge`), bei unbewerteten nichts. Das Menü ist dafür kompakter (dichte
   Einträge, `ListTileTheme.merge`) – gilt auch für die gleichen Menüs auf Podcast-Seite, Staffeln und Themen; Sterne
   gibt es nur im Abos-Tab.
3. **Playlists** – Liste der Playlists → Inhalt mit Drag & Drop
4. **Downloads** – laufende und fertige Downloads
5. **Optionen** (Bildschirmtitel „Einstellungen") – Sprünge, Boost-Standard, Speicher, OPML, Backup, Info

Tab-Beschriftungen höchstens 9 Zeichen (Länge von „Downloads"): Bei 5 Tabs und großer Systemschrift brechen längere
Wörter auf dem S25 um (Test: „layout fits a Galaxy S25 with enlarged font").

Suche (Verzeichnisse, neue Podcasts): Lupe oben rechts auf **Start** → Suchbildschirm (`/abos/suche`) mit Eingabefeld und – solange nichts gesucht wird – den Knöpfen **„Beliebt“** und **„Neuheiten“** (`feeds-and-directories.md`)
in der AppBar.
Treffer: Cover, Titel, „Autor · N Folgen", rechts ⊕ (abonnieren) bzw. ✓ (abonniert). Nach dem Abonnieren
Snackbar „„X" abonniert" mit Aktion „Öffnen".
Abos-Tab: Etikett (nach Tags filtern, `tags.md`), Lupe + „+" (RSS-URL). Die **Lupe im Abos-Tab sucht nur in den Abos** (Benutzerwunsch 2026-09-30, lokal,
ohne Internet): AppBar wird zum Eingabefeld „In Abos suchen" (← bzw. Android-Zurück schließt, ✕ leert). Treffer
während des Tippens: Abschnitt „Podcasts" (Name oder Autor, ohne Groß/Klein und Umlaute, `foldForSearch`), darunter
„Folgen" (Titel oder Show-Notes, `PodcastRepository.searchEpisodes`: Titel-Treffer zuerst, dann neueste, max. 50;
SQLite-LIKE ignoriert Groß/Klein nur bei ASCII). Nichts gefunden → Hinweis auf die Suche auf „Start". Langes Drücken auf eine Kachel → „Alle neuen / seit … / alle ungespielten Episoden spielen" (→ `playlists.md`). Leerer Abos-Tab bietet: Suchen · Per RSS-URL hinzufügen · OPML-Datei importieren.
Einstellungen: Abschnitt „Abos" → „OPML-Datei importieren".

## Player
- **Mini-Player** (`lib/features/player/mini_player.dart`) über der Navigationsleiste, sobald etwas gespielt wurde:
  dünner Fortschrittsbalken, Cover, Titel, Podcast, Play/Pause (Kreisel beim Puffern). Tippen → Vollbild-Player.
- **Vollbild-Player im Dunkel-Modus: Knöpfe auf hellerem Grund** (Benutzerwunsch 2026-10-09,
  `lib/core/perceived_brightness.dart`): Text- und Symbolknöpfe (−15/+30, Lesezeichen, Sleep-Timer, Boost, Tempo,
  Playlist-Zeile, Schließen) und der Beschreibungs-Bereich (abgerundete Fläche) bekommen einen Hintergrund mit der
  **3-fachen Leuchtdichte** des Seitenhintergrunds. Nach Weber–Fechner wird Helligkeit logarithmisch empfunden – vor fast
  Schwarz ist dieser kleine absolute Schritt deutlich sichtbar. Symbole/Texte behalten ihre Farbe; der Play-Knopf setzt
  seine Farben explizit (sonst überstimmte ihn das Theme). Heller Modus unverändert. (Ein erster Versuch hellte den
  Vordergrund auf – verworfen.) Der Beschreibungs-Bereich und die Knöpfe −15/+30 haben zusätzlich eine **dünne Randlinie** (1 dp) mit der
**5-fachen Leuchtdichte** seines Hintergrunds (Benutzerwunsch 2026-10-09; 1 physisches Pixel mit 2-facher Leuchtdichte
war viel zu dünn und zu dunkel). **Abstände:** Play-Zeile → Knopfreihe 1 → Knopfreihe 2 → Beschreibung jeweils **16**
  sichtbar (`_controlGap` = 12 + 4 unsichtbarer Tipp-Rand der Textknöpfe; zwischen den Reihen 8 + 4 + 4), ein
  Widget-Test misst es nach.
- **Seitliche Ränder** (Benutzerwunsch 2026-10-16): Im Querformat liegen die Android-Tasten (oder ein Display-Ausschnitt) am
  Rand; die ganze App bleibt daneben statt darunter (`SafeArea` links/rechts im `MaterialApp.builder`, `app.dart`).
  Oben/unten kümmern sich die Seiten selbst (AppBar, Navigationsleiste, Player).
- **Vollbild-Player** (`/player`, fährt von unten ein, verdeckt die Navigation), **zwei Bereiche** (Benutzerwunsch 2026-10-16):
  - **Oben, scrollbar:** großes Cover (nie höher als der sichtbare Bereich) – bei **Video-Folgen** stattdessen das Video
    (so breit wie möglich, ⛶ unten rechts, Tippen → Vollbild quer; `playback.md` „Video"), Titel, Podcast (davor ✓-Download-Symbol
    „Heruntergeladen", wenn die Datei komplett auf dem Gerät ist; **Antippen des Podcast-Namens** schließt den Player und
    zeigt die Podcast-Seite im Abos-Tab, Benutzerwunsch 2026-12-02), Playlist-Zeile, darunter „Kapitel x/n: Titel" (bzw.
    „Kapitel (n)" vor dem ersten Kapitel; tippen → Kapitel-Liste) und **eine Stufe darunter** der aufklappbare Bereich
    „Beschreibung" (Shownotes mit Links, zugeklappt; Benutzerwunsch 2026-10-01). Aufgeklappt steht oben „Folge 105 ·
    26. September 2025" – Nummer wie am Cover (eigene Zählung/Versatz/Staffel „S2·5" beachtet), Erscheinungsdatum aus
    `mediaItem.extras['pubDateMs']` (Benutzerwunsch 2026-10-04); der Bereich erscheint auch ohne Shownotes, wenn es
    Nummer, Datum oder Personen gibt. Darunter **Personen** (`podcast:person`, Benutzerwahl 2026-12-02, Recherche
    „I11"; `PeopleRow` in `lib/features/episodes/people_row.dart`): Reihe runder Fotos (48 pt) mit Name (max. 2 Zeilen)
    und Rolle – übersetzt nur Moderation / Co-Moderation / Gast, andere Rollen ohne Zeile (sonst stünde ein englisches
    Wort in der Oberfläche); ohne Foto die Initialen; viele Personen scrollen seitlich; Antippen öffnet die Seite der
    Person (`href`) im Browser, langes Drücken zeigt „Name · Rolle". Dieselbe Reihe steht im Beschreibungs-Blatt der
    Folgenlisten unter dem Titel. **Zeitstempel** in den Shownotes („12:34“) sind wie Links dargestellt und springen in der
    Folge dorthin; im Beschreibungs-Blatt der Folgenlisten spielen sie die Folge ab dieser Stelle (`playback.md`
    „Zeitstempel in den Shownotes“, Benutzerwahl 2026-12-02).
  - **Unten, fest angeheftet** (`bottomNavigationBar` des Scaffolds, scrollt nicht mit; Infoboxen schweben darüber):
    Slider mit „verstrichen" / „-verbleibend" (Tippen auf die rechte Zeit wechselt zur Gesamtlänge und zurück, gemerkt
    in `settings['player.showTotalTime']`, Benutzerwunsch 2026-10-03; bei Tempo ≠ 1 zusätzlich „(-tatsächliche
    Restzeit)"). **Kapitel im Slider** (Benutzerwahl 2026-12-02, Recherche „D1", `chapter_track_shape.dart`): Hat die
    Folge Kapitel (auch aus den Shownotes), ist die Leiste in **eckige** Stücke je Kapitel geteilt (Benutzerwunsch 2026-12-02: nicht gerundet) – 2 px Lücke (nicht bei Stücken
    unter 6 px), das laufende Kapitel 2 px dicker, „Skip"-Kapitel blass (35 %). Beim Ziehen zeigt eine Blase „Zeit ·
    Kapitel" (gekürzt auf 40 Zeichen, `RectangularSliderValueIndicatorShape`, bleibt am Rand im Bild). Ohne Kapitel
    die normale Leiste ohne Blase. Gilt auch im Vollbild-Video. Darunter −15 s / Play / +30 s (**gedrückt halten spult** alle 100 ms um 15 s, `playback.md`) und darunter **eine Reihe mit vier Knöpfen** (`PlayerActionBar`):
    Lesezeichen setzen, Sleep-Timer, Boost, Tempo. Anzeige je nach Breite (gemessen mit echter Schrift und
    Schriftgröße): **breit** (z. B. Querformat) ausgeschrieben („Lesezeichen setzen", „Sleep-Timer"/„noch mm:ss",
    „Boost: +6 dB", „Tempo: 1,5x"); **Hochformat** nur Symbole, Boost zusätzlich mit dB-Wert, Tempo mit Faktor; **sehr
    schmal oder riesige Schrift** nur Symbole (Beschriftung als Tooltip/Screenreader-Text). Den Knopf „Lesezeichen (n)"
    gibt es nicht mehr: **Langes Drücken auf „Lesezeichen setzen"** öffnet die Liste der Lesezeichen dieser Folge
    (Tooltip nennt die Anzahl). **Langes Drücken auf „Sleep-Timer"** (Benutzerwunsch 2026-11-13) zeigt eine Infobox
    mit der Restzeit in aufgerundeten Minuten („Sleep-Timer: noch 25 Minuten", „… bis Ende der Folge", „… bis Ende des Kapitels", „Sleep-Timer
    ist aus") – im Hochformat zeigt der Knopf keinen Countdown. Boost/Tempo öffnen je eine Auswahl (`playback.md`). Pfeil nach unten schließt.
  - **Geblurrter Hintergrund** (Benutzerwunsch 2026-10-17, `player_backdrop.dart`): Hinter dem scrollbaren Bereich liegt das
    gerade gezeigte Bild (Kapitelbild oder Folgen-Cover) stark geblurrt (kleine Dekodierung, hochskaliert, Blur σ 24,
    eigene Repaint-Boundary, 0,4 s Überblendung beim Bildwechsel) mit Schleier (dunkles Bild 50 % schwarz darüber, helles 46 % weiß – Benutzerwunsch 2026-10-18: mittlere Farben
    sollen nicht dazwischenfunken). Die **Vordergrundfarben dieses
    Bereichs passen sich der Bildhelligkeit an** (mittlere Leuchtdichte eines 16-px-Abbilds, `averageLuminance`): über
    0,2 dunkle Schrift (#14141A), sonst helle (#F5F5F7) – Texte, Symbole, Textknöpfe (Kapitel-Knopf mit
    durchscheinender Fläche), Beschreibung als durchscheinende Platte mit Haarlinie (ersetzt die Dunkel-Modus-Fläche
    des 2026-10-09 an dieser Stelle). Die Platte ist **immer heller als das Bild** (Benutzerwunsch 2026-10-26): bei dunkler Schrift (helles Bild) Weiß mit
    30 % Deckkraft (`descriptionPlateLightAlpha`), bei heller Schrift (dunkles Bild) die Schriftfarbe mit 12 %. Vorher war es bei hellen Bildern dunkle Tinte – eine zu dunkle Platte. Ohne Bild – oder wenn es sich nicht laden lässt (Cover-Adresse tot, defekte Datei; dann auch **kein** Schleier, sonst
    wirkte die Fläche grau, S25 2026-10-16) – bleibt die normale Fläche und das normale Theme. Das **Bedienfeld** (Slider, Play-Reihe, vier
    Knöpfe) hat die Flächenfarbe des Themes und wirft einen **Schatten** auf den Bildbereich (nach oben bzw. im
    Querformat nach links), wirkt also darüber liegend (eigenes `Material`, damit schlichter `Text` wie die Zeitmarken die
    Themefarbe behält und nicht die Bildfarbe – Fehler 2026-10-17: weiß auf weiß im hellen Design bei dunklem Bild). **Ab 2026-10-17 reicht das Bild auch hinter die Titelleiste**
    (transparente AppBar, `extendBodyBehindAppBar`; Titel, Pfeil und Statusleisten-Symbole folgen der Bildhelligkeit).
    **Hochformat:** Das Bedienfeld ist eine **Karte**, rundherum 12 dp nach innen eingerückt (Ecken 24), mit **Schatten
    an allen vier Kanten** (kräftiger: 50 %/35 % schwarz); Querformat: Fläche rechts mit Schatten nach links (55 %).
  - **Links in den Shownotes** sind **blau** und in demselben Blau unterstrichen (Benutzerwunsch 2026-10-18; vorher Akzent-/
    Schriftfarbe, im Player weiß): hellblau `#8AB4F8` auf dunklem Grund, dunkelblau `#0B57D0` auf hellem (`link_color.dart`,
    `LinkColor` als Theme-Erweiterung; auf dem Bild-Hintergrund nach dessen Helligkeit) – gilt auch im Beschreibungs-Blatt.
  - **Querformat am Handy** (Bildschirm breiter als hoch und unter 500 dp hoch; Benutzerwunsch 2026-10-16): **links** die
    Info (scrollbar, Cover höchstens so hoch wie der sichtbare Bereich), **rechts** Slider, −15/Play/+30 und die vier
    Knöpfe untereinander, senkrecht zentriert – unten angeheftet wäre dort zu eng. Die Knopfreihe misst auch hier ihre
    Breite (in der halben Breite meist Symbole mit Wert). Tablets und große Querformat-Fenster behalten die Leiste unten.
  Kapitel-Liste: Titel, darunter Startzeit, rechts Chip „Skip" (übersprungen = durchgestrichen) → `playback.md`.
  Die Kapitel-Liste (und die Lesezeichen-Liste) ist ein normales Sheet und folgt der **App-Einstellung** Hell/Dunkel,
  nicht der Bildhelligkeit: Der Kapitel-Knopf liegt im bildangepassten Bereich, ein Sheet erbt sonst dessen Theme
  (weiße Schrift auf hellem Sheet, Fehler 2026-10-19). Deshalb setzt `_onAppTheme` (`chapters_and_bookmarks.dart`) das
  App-Theme im Sheet zurück. Neue Sheets, die aus dem scrollbaren Bereich geöffnet werden, brauchen dasselbe.
  **Kapitelbilder:** Das große Cover wird beim Abspielen durch das Bild des laufenden Kapitels ersetzt, 2 Minuten nach
  Pause kommt das Folgen-Cover zurück (`playback.md`).
- **Boost-Auswahl** (Bottom-Sheet): Aus / +3 / +6 / +9 / +12 dB, Schalter „Nur für diesen Podcast".

## Folgen-Elemente
Cover, Titel (max. 2 Zeilen), auf der Startseite der Podcast-Name in eigener Zeile, darunter **Datum · Dauer**
(eigene Zeile, damit lange Podcast-Namen sie nie verdrängen), Fortschritt (Balken, nur bei `angefangen` und ab 15 s Position; immer gleich breit – rechts steht stets ein 24 pt breiter Platz, auch ohne Symbol, Benutzerwunsch 2026-10-04), Status-Icon (Punkt = **frisch** – ungespielt und von einem Refresh vor < 96 h geholt, gleiche Regel wie
„Alle neuen Episoden spielen" (`isFreshEpisode`); ältere ungespielte Folgen ohne Punkt · Haken = gespielt · Equalizer = läuft gerade;
laufende Folge hervorgehoben; **Video-Folgen** tragen vor dem Datum eine kleine Kamera 🎥 (`VideoMark`, Tooltip „Video-Folge", auch im Downloads-Tab; Benutzerwunsch 2026-11-12); eine **gespielte** Folge gilt nur als laufend, solange sie wirklich noch spielt –
nach dem Ende zeigt sie den Haken, auch wenn der Mini-Player sie noch anzeigt). Gespielte Folgen: Bild, Titel und Untertitel mit 50 % Deckkraft wie bei Castbox
(`EpisodeTile.playedOpacity`), Haken bleibt voll sichtbar, die gerade laufende Folge wird nie abgeblendet. **Tippen = abspielen.** **Langes Drücken** = Menü: Abspielen, Als gespielt / ungespielt markieren.
Menü außerdem: Herunterladen / Download abbrechen / Download löschen / Erneut herunterladen (je nach Zustand); wartet
der Download auf WLAN, zusätzlich „Jetzt über Mobilfunk laden" (`eviction.md`).
**Folgennummer am Cover** (Benutzerwunsch 2026-09-30, `lib/data/episode_numbers.dart`, `_NumberedCover` in
`episode_tile.dart`): schmaler schwarzer Streifen am linken Cover-Rand, zu 75 % transparent (Benutzerwunsch 2026-10-01), Zahl weiß mit
leichtem Schatten, von unten nach oben
gelesen, in allen Folgenlisten (nicht im Player). Regeln: Hat der Feed eigene Nummern (`itunes:episode`), werden die
gezeigt – Folgen ohne Nummer bekommen dann keine (keine Kollision mit Bonusfolgen). Sonst zählt die App über den ganzen
Feed nach Veröffentlichungsdatum (älteste = 1, bei gleichem Datum der ältere DB-Eintrag zuerst) plus Versatz; Folgen
ohne Datum bekommen keine Nummer. Podcast-Einstellungen (Reihenfolge: Auto-Download, Themen, **„Intro und Outro
überspringen"** – zwei Zeilen „Intro überspringen"/„Outro überspringen" mit Wert als Untertitel, Tippen öffnet die
Auswahl Aus/10…120 Sekunden/„Eigene Zeit…" (1–900 s), Benutzerwahl 2026-12-02, `playback.md` –, Zählung, Feed-Adresse):
Schalter „Folgennummer am Cover" (Standard an); bei Feeds
mit eigenen Nummern Auswahl **„Nummerierung: Feed-Nummern | Eigene Zählung"** (Standard Feed-Nummern; fast alle
Podcasts liefern `itunes:episode`, Benutzerwunsch 2026-10-01); „Versatz der Zählung" als − [Feld] + (−9999…9999,
Eingabe mit „Fertig" oder beim Verlassen übernommen) gilt **nur für die eigene Zählung** – bei Feed-Nummern
ausgegraut mit Hinweis. „Eigene Zählung" nummeriert auch Folgen ohne Feed-Nummer. Themen-Feeds zählen über den ganzen Feed.

**Staffeln und Serien** (Benutzerwunsch 2026-10-03, `itunes:season`, `itunes:type`):
- Als Staffel-Podcast gilt er erst ab **zwei verschiedenen Staffeln** (`PodcastRepository.minSeasons`): manche Feeds
  markieren nur vereinzelte Folgen mit Staffel 1 („Hi Freaks": 2 von 105 Folgen, Fehler des Podcasters, 2026-10-03) –
  bei nur einer Staffel werden die Angaben ignoriert (keine Chips, kein „S1·", eigene Zählung möglich).
- Hat ein Podcast Staffeln, zeigt der Cover-Streifen **„S2·5"** (Staffel·Feed-Nummer), „S2" für ungezählte Folgen
  einer Staffel (Trailer, Bonus), nur die Nummer für Folgen ohne Staffel. **Eigene Zählung und Versatz sind dann aus**
  (Podcast-Einstellungen: Hinweis statt Auswahl) – sie würden die Staffeln durcheinanderbringen.
- Podcast-Detail: unter dem Kopf Chips **„Alle · Staffel 1 · Staffel 2 …"** (seitlich scrollbar); Tippen filtert die
  Liste, **langes Drücken** öffnet das Abspielmenü nur für diese Staffel (neue / seit … / alle ungespielten spielen,
  alle als (un)gespielt markieren) – wie die Themen in den Podcast-Einstellungen. Die Auswahl gilt nur, solange die
  Seite offen ist.
- **Serien-Podcasts** (`itunes:type` = `serial`, z. B. Hörspiele, Doku-Reihen) erscheinen in **Hörreihenfolge**:
  Staffel, dann Folgennummer, dann Datum (ohne Staffel/Nummer jeweils dahinter) – in der Podcast-Liste, bei „Alle
  ungespielten spielen" und beim Auto-Download (die nächsten statt der neuesten, `eviction.md`). Normale Podcasts
  (`episodic`, Standard) bleiben neueste zuerst. Code: `PodcastRepository.serialOrder`.
**Lange Folgentitel** – solche, die **nicht in zwei Zeilen passen** (gemessen mit `TextPainter` bei aktueller Breite und
Schriftgröße; zuerst galt „ab 60 Zeichen") – stehen in **Listen** bei 65 % der normalen Schriftgröße (Benutzerwunsch
2026-10-09, `EpisodeTitle`/`textOverflows` in `lib/core/widgets/episode_title.dart`): Folgenzeilen (Start, Podcast-Seite,
Playlists, Abos-Suche), Downloads-Tab, Abspielverlauf, Lesezeichen-Liste. **Nicht** im Player, Mini-Player oder in
Menüs/Detail-Fenstern.
Vor dem Datum ein kleines Download-Symbol: ✓ heruntergeladen, 🕓 wartet (`Icons.schedule`, Tooltip „Wartet auf WLAN …"
bzw. „Wartet …" – Benutzerwunsch 2026-10-05, vorher leere Lücke), Fortschrittskreis (mit blasser Spur, damit er auch bei
0 % sichtbar ist; ohne Wert dreht er), ⚠ fehlgeschlagen. Daneben
Playlist-Symbol (`playlist_add_check`, Tooltip „In einer Playlist"), solange die Folge in mindestens einer Playlist
steht – live aus der DB (`episodesInPlaylistsProvider`), verschwindet beim Entfernen aus der letzten Playlist; in der
Playlist-Ansicht selbst nicht angezeigt (Benutzerwunsch 2026-10-01).
Langes Drücken → Menü mit „Beschreibung" (Sheet mit Titel und Shownotes, markierbar, Links antippbar → Browser;
ohne Shownotes „Für diese Folge gibt es keine Beschreibung."; `lib/features/episodes/episode_description.dart`).
Shownotes = Text mit Absätzen, Aufzählungen (•) und Links, kein HTML (`data-model.md` → `episode_notes`); auch nackte
Adressen im Text werden zu Links. Außerdem „Zu Playlist hinzufügen…".

## Playlists
- **Playlists-Tab:** Liste mit Name und „N Folgen · Dauer", Griff ≡ zum Sortieren, ⋮ (Fortsetzen, Alles downloaden,
  Umbenennen, Farbe…, Löschen – `playlists.md`), farbige Playlists mit Farbverlauf im Hintergrund,
  AppBar „Neue Playlist". Tippen öffnet die Playlist.
- **Playlist:** Folgen in Reihenfolge (mit Podcast-Name), Griff ≡ zum Verschieben, nach links wischen = entfernen
  (Snackbar mit „Rückgängig"). Tippen spielt ab und macht die Playlist aktiv. AppBar: ▶ „Fortsetzen" (zuletzt gespielte Folge, sonst oben), ⋮ mit
  Sortieren.
- **Vollbild-Player:** Bei aktiver Playlist Zeile „Aus Playlist „X"" mit ⏭ „Nächste Folge"; nur angeboten (Folge
  anderswo gestartet) halbtransparent, Antippen aktiviert sie (`playlists.md`) – unter dem
  Podcast-Namen, über dem Positionsregler.

## Downloads-Tab
Oben „x von y belegt" mit Balken, darunter alle Downloads (neueste zuerst): Cover, Titel, Podcast, Größe bzw. „42 %"
mit Balken (nur solange wirklich übertragen wird) / „Wartet auf WLAN …" bzw. „Wartet …" / „Download fehlgeschlagen"; rechts „Zu Playlist hinzufügen…" (bei mehreren Playlists die bekannte
Auswahl) und Löschen / Abbrechen / Erneut; bei „Wartet auf WLAN …" zusätzlich 📶 „Jetzt über Mobilfunk laden".
**Löschen fragt nach** („„Titel" vom Gerät löschen? Die Folge bleibt …", Benutzerwunsch 2026-10-05).
**Langes Drücken** = Details-Sheet (`download_details_sheet.dart`, Benutzerwunsch 2026-10-05): Cover, voller Titel und
Podcast (markierbar), dann Autor, Folge (Nummer wie am Cover), Erschienen, Länge, Download-Zustand (live), Größe und
„Heruntergeladen" (Datum + Uhrzeit, nur fertige), Hörstand (Neu / Angefangen bei 12:34 / Gespielt am …); Knopf
„Beschreibung" öffnet die Shownotes. Tippen spielt ab. AppBar: 🧹 Jetzt aufräumen.

## Vorläufige Podcasts (Benutzerwunsch 2026-10-05)
- Per **„+"** (RSS-URL, Knopf „Hinzufügen") oder aus dem **Katalog** (Suche, ⊕ „Hinzufügen", Infobox „… vorläufig
  hinzugefügt") geladene Podcasts sind erst **vorläufig** (`podcasts.provisional`). OPML-Import und Backup abonnieren
  direkt bzw. übernehmen den Zustand.
- **Abos-Tab:** vorläufige oben unter „Vorläufig", darunter ein Balken und „Abonniert" mit den übrigen (ohne vorläufige
  nur das Raster wie bisher). Cover vorläufiger **schwarz-weiß und blasser** (`ColorFiltered` + `Opacity` 0,55), ohne
  rotes „ungespielt"-Abzeichen (dort ist ja alles ungespielt).
- **Abonnieren** an zwei gleichwertigen Stellen: Menü beim langen Drücken (Knopf rechts neben dem Namen; sonst nichts im
  Menü – keine Sterne, keine Playlists) und Podcast-Seite (Knopf unter „XY Folgen"). → `confirmSubscription`, Infobox
  „… abonniert".
- Vorläufig heißt: **nur streamen**. Kein Download (auch `DownloadService.download` lehnt ab, kein Auto-Download, kein
  „Herunterladen" im Streaming-Hinweis), keine Playlists, keine Podcast-Einstellungen, nicht auf „Start", nicht im
  OPML-Export. ⋮ auf der Podcast-Seite hat nur **„Entfernen"** (löscht wie „Abo kündigen"), Folgen-Menü nur
  „Abspielen" und „Beschreibung", Staffel-Chips ohne Abspielmenü.
- **Beim Abspielen wird nichts gespeichert** (Benutzerwunsch 2026-10-05): keine Hörposition, kein Status (neu/
  angefangen/gespielt), keine Dauer-Korrektur, kein Abspielverlauf, nicht „zuletzt gespielt" (`player.lastEpisodeId`),
  kein „wechselnde Werbung"-Merker. Im Player fehlen Lesezeichen- und Boost-Knopf (Boost gilt nur, wie er gerade ist).
  Der Handler prüft das bei jedem Schreiben (`PlaybackRepository.isProvisional`), „Abonnieren" während der Wiedergabe
  wirkt also sofort.
  Die Stelle lebt solange **nur im Arbeitsspeicher** (`_idlePosition` im Handler): Nach Spulen (Skip gedrückt halten),
  Sprung im entladenen Zustand, Netz-Wiederaufnahme oder 10-Minuten-Pause geht es dort weiter, nicht ab der
  gespeicherten Position (Fehler 2026-11-12: Spulen sprang bei vorläufigen Podcasts auf 0:00 – fiel bei gestreamten
  Video-Folgen auf, weil die meist vorläufig hinzugefügt waren).
- **Abonnierte Podcasts:** „Abo kündigen" steht nicht mehr im ⋮, sondern als Knopf **„Deabonnieren"** an derselben
  Stelle wie „Abonnieren" (unter „XY Folgen"); löscht nach Rückfrage „Deabonnieren?" Podcast und Folgen.

## Podcast-Menü (⋮ im Podcast-Detail)
Podcast-Einstellungen · Alle neuen Episoden abspielen · Ungespielte Episoden seit … abspielen · Alle ungespielten
Episoden abspielen (Benutzerwunsch 2026-10-03, `playlists.md`) · Als gespielt markieren bis … · Als ungespielt markieren
seit … (je Kalender → Rückfrage mit Anzahl → Infobox). Kündigen über den Knopf „Deabonnieren" im Kopf (2026-10-05).
Langes Drücken auf einen Podcast im Abos-Tab packt
dagegen nur in eine Playlist (ohne Abspielen).

## Podcast-Einstellungen
Podcast-Detail → ⋮ → „Podcast-Einstellungen" (Bottom-Sheet): Automatisch herunterladen (Aus / Nur WLAN / Immer),
„Anzahl ungespielter Folgen auf dem Gerät" (1/2/3/5/10, auch bei „Aus" wählbar; Hinweis: lädt nach, löscht nichts;
wirksam erst beim Schließen des Blatts), darunter „Neue Folgen zur Playlist hinzufügen" → Dialog Keine / Playlists
(mit Farbverlauf) und Hinweis zum sofortigen Einreihen, Streamen und zur Neuanlage (`eviction.md`), Schalter „Gespielte Folgen löschen" (96 h nach „gespielt" = bis zum Ende gehört).
Bei Netzwerk-Feeds mit ≥ 2 Themen darunter „Themen für Auto-Download und Playlist": je Thema Checkbox, Bild der neuesten Folge,
Name, „N Folgen · zuletzt …"; Knöpfe „Alle" / „Keine". Die Liste ist auch bei ausgeschaltetem Auto-Download bedienbar
(erst Themen wählen, dann einschalten – sonst startet sofort alles). Das Blatt scrollt.
Ganz unten „Feed-Adresse ändern" mit der aktuellen Adresse → Dialog (Hinweis, Textfeld mit alter Adresse, „Übernehmen");
Fehler erscheinen im Textfeld, Erfolg als Infobox „Feed-Adresse geändert.".
Beim Aktualisieren aller Podcasts (App-Start, Pull-to-Refresh) zeigt unten je laufendem Podcast eine Statuszeile „2 von 11 · Name"
(`feeds-and-directories.md`).
Hat ein Pull-to-Refresh Umzüge erkannt, meldet eine Infobox mit Namen (Benutzerwunsch 2026-10-30): „Podcast „XY“ ist umgezogen – die Adresse wurde aktualisiert." bzw. „N Podcasts sind umgezogen (A, B, C, …) – …" (höchstens 3 Namen, alter Titel vor dem Refresh)

## Optionen
Abschnitt „Darstellung": „Sprache" → Dialog Deutsch / English / Français / Español / Português / Русский / Italiano (`settings['ui.language']`, die App wechselt sofort) und
**„Design"** → eigene Seite (`design_screen.dart`, Benutzerwunsch 2026-10-26; Route `/einstellungen/design`):
- **System / Hell / Dunkel** (`settings['ui.themeMode']`, Dark Mode aus derselben Grundfarbe) und
- **„App-Farbe"** → Dialog mit 8 Farbkreisen + „Wie Hintergrundbild" (nur wenn das Handy Wallpaper-Farben liefert,
  Android 12+; `settings['ui.appColor']`, `AppColor`, `lib/features/settings/app_color_picker.dart`). Alles – Knöpfe,
  Balken, Tabs, Punkte und die Hintergründe von Start und Downloads – folgt der Farbe; Cover, rotes Ungespielt-Abzeichen,
  Playlist-Farben und Fehlerrot nicht. **Standard = „Wie Hintergrundbild"**; ohne Wallpaper-Farben Orange (die Zeile
  zeigt dann „Orange"). Die Hintergrundbild-Farbe wird in `main.dart` vor dem ersten Bild gelesen (kein Orange-Aufblitzen).
- **„Bedienfeld im Player"**: Auswahl des Hintergrunds hinter Zeitleiste und Knöpfen im Vollbild-Player
  (`settings['ui.panelDesign']`, `PanelDesign`, `lib/core/panel_design.dart`): **Schlicht** (Standard, wie bisher),
  **Sternenhimmel** (im Player werden die Sterne **alle 60 s zufällig neu verteilt**, mit kurzer Überblendung; Benutzerwunsch 2026-10-27, Timer-Regeln in `eviction.md`; die Vorschau bleibt still), **Nordlicht**, **Wellen**, **Kristall**, **Camouflage** (Benutzerwunsch 2026-10-26 nachträglich, nach Vorlage des klassischen „Duck-Hunter"-Tarnmusters: sandfarbener Grund, schlanke fließende Flecken in Oliv/Braun/Anthrazit mit schmalem Sandrand; aus überlappenden Kreisen mit wechselndem Radius gemalt). **Einzige Ausnahme von „folgt der App-Farbe"**: Die Palette ist fest (das ist der Look), aber im hellen Modus ausgewaschen und im dunklen abgedunkelt. Jede Auswahl zeigt eine kleine Vorschau mit Mini-Zeitleiste
  und Knöpfen, gemalt mit den aktuellen Farben. Die Hintergründe sind **im Code gemalt** (`panel_background.dart`,
  `CustomPainter`, feste Zufallszahlen → immer dasselbe Bild; keine Bilddateien, keine Animation, nichts zum Aufräumen),
  aus dem Farbschema des Players – sie folgen **Hell/Dunkel und App-Farbe** von selbst. Sie gelten im Hochformat (Karte)
  und im Querformat (rechte Hälfte). Lesbarkeit ist getestet: Für jedes Design, beide Modi, 7 App-Farben und 7 extreme
Cover-Farben (grell, sehr dunkel, sehr blass) hält
  die Textfarbe auf jedem 12-px-Bereich mindestens 6:1 Kontrast (`panel_background_test.dart`, WCAG AA wäre 4,5:1).
  Neue Designs: in `PanelDesign` und `PanelDesignPainter` ergänzen, Namen in beiden ARB-Dateien, Test läuft automatisch.
- **„Farbe des Bedienfelds"** (Benutzerwahl 2026-12-02, Recherche „D2"; unter den Bedienfeld-Designs): **App-Farbe**
  (`settings['ui.panelColor']` = `app`) / **Aus dem Cover** (Standard seit Benutzerwunsch 2026-12-02, Schlüssel fehlt). Mit „Aus dem Cover" bekommt das Bedienfeld im
  Vollbild-Player (Play-Knopf, Regler mit Kapitel-Stücken, Kapitel-Zeile, Knopfreihe, Muster des Designs) ein Farbschema
  aus der Hauptfarbe des **Folgen-Covers** (`ColorScheme.fromSeed`, wie die App-Farbe – also dieselben Kontrast-Regeln);
  der Rest des Players (Titel, Beschreibung, geblurrter Hintergrund) bleibt wie er ist. Farbwechsel beim Folgenwechsel
  weich (`AnimatedTheme`); bis das neue Cover vermessen ist, bleibt die alte Farbe. Hauptfarbe (`lib/core/cover_color.dart`,
  `seedFromRgba`): 24-px-Kopie, Pixel unter 25 % Sättigung oder fast schwarz/weiß zählen nicht, der Farbton-Bereich (15°)
  mit dem meisten Sättigungsgewicht gewinnt; **unter 8 % farbige Pixel → App-Farbe** (graue, schwarz-weiße Cover).
  Kapitel-Bilder ändern die Farbe nicht. Provider: `panelSeedProvider` → `coverSeedProvider` (`player_backdrop.dart`).
Abschnitt „Info" (ganz unten): „Über die App" → Info-Seite (`info_screen.dart`): App-Symbol, Name, **Version + Build
automatisch von Android** (Kanal `aurallisten/app`, kommt beim Bauen aus `pubspec.yaml`), „Entwickelt von Artem A.",
Links Datenschutzerklärung und „Quellcode auf GitHub" (öffnen den Browser; die App öffnet überall nur
`http`/`https`/`mailto`-Links, `isOpenableUrl` in `app_platform.dart` und `MainActivity.kt` – Adressen aus Feeds können
sonst z. B. `tel:` oder `intent:` starten), darunter **„Fehlerprotokoll speichern"**
(Speichern-Dialog mit `AA-AuralListen-Fehlerprotokoll-JJJJ-MM-TT.txt`; leer → Infobox „Bisher wurden keine Fehler
aufgezeichnet.", `eviction.md`). **Kein Zahlungslink in der App** –
freiwillige Unterstützung (PayPal) steht auf GitHub (README „Unterstützen", Sponsor-Knopf via `.github/FUNDING.yml`). Abschnitt „Hören": Lesezeichen (alle), **„Abspielverlauf"** (`playback.md`), **„Auto-Sleep-Timer"** (eigene Seite,
siehe unten), **„Schütteln verlängert den Sleep-Timer"** (Schalter, Standard an; Infobox „Sleep-Timer verlängert"), „Hintergrund-Wiedergabe" (Akku-Status, → `playback.md`). Abschnitt „Abos": OPML-Import. Abschnitt „Downloads": Speicherlimit (1–20 GB), „Jetzt aufräumen".
Abschnitt „Sicherung": Abos als OPML exportieren, Backup erstellen, Backup wiederherstellen (`backup.md`).

### Bild bei Video-Folgen (Benutzerwunsch 2026-11-12)
Optionen → Hören, nach „Fertige Folgen aus Playlist entfernen": Schalter mit Kamera-Symbol und Hinweis
„Aus: nur Ton, spart Akku. Beim Streamen wird das Bild trotzdem mitgeladen." Standard an (`playback.md` „Video").
Darunter **„Bild im Bild"** (Schalter, Standard an, ausgegraut wenn „Bild bei Video-Folgen" aus ist): „Beim Verlassen
der App läuft das Video in einem kleinen Fenster weiter."

### Suche im Hintergrund
Optionen → Abos → „Suche im Hintergrund" (Untertitel: „Aus: …" bzw. „Alle 6 Std. · Nur im WLAN") → eigene Seite mit
Schalter, Abstand (3/6/12 Std.), „Nur im WLAN", Akku-Hinweis, „Neue Folgen melden" (Standard aus; darunter „Podcasts mit
Benachrichtigung" → eigene Seite mit Schalter je Podcast und „Alle Podcasts") und „Letzte Suchen". Regeln:
`background-search.md`.

### Auto-Sleep-Timer (Benutzerwunsch 2026-11-12)
Optionen → Hören → „Auto-Sleep-Timer" (Untertitel: Modus und Dauer, z. B. „Ein · 30 Minuten") → eigene Seite
(`auto_sleep_screen.dart`, Route `/einstellungen/auto-sleep-timer`). Verhalten: `playback.md`.
- Oben Segment-Knöpfe **Aus / Ein / Nach Wochentag**, darunter ein kurzer Erklärtext.
- Ab „Ein": Zeile **„Dauer des Timers"** (Dialog wie beim Sleep-Timer, ohne „Aus"), dann **„Von 22:00" / „Bis 04:00"**
  (Flutters Uhrzeit-Dialog mit Ziffernblatt; Tastatur über das Symbol – deren Layout bricht bei kleiner Schrift, daher
  nicht als Start). Daneben die **Länge** des Fensters („Länge 6 Std., endet am nächsten Tag" bzw. „Länge 2 Std.") –
  so fallen vertauschte Zeiten (04:00–22:00 = 18 Std. am Tag) auf.
- „Nach Wochentag": sieben Zeilen Montag–Sonntag (Namen über `intl` in der App-Sprache), je **Schalter** und – wenn an –
  Zeitblock plus **„Auf alle Tage übernehmen"** (kopiert die Zeiten, lässt die Schalter). Beim ersten Wechsel bekommen
  alle Tage das Fenster aus „Ein". Alle Tage aus → roter Hinweis „… startet nie".
- **Ungültige Eingaben werden abgelehnt:** Beginn = Ende → rote Meldung direkt unter dem Zeitblock („… wäre 0 Minuten
  lang. Die Änderung wurde nicht übernommen."), der alte Wert bleibt. Ebenso eine **Überschneidung mit dem Vor- oder
  Folgetag** („Überschneidet sich mit Montag (22:00–05:30). …"); schaltet man einen Tag ein, der sich überschneiden
  würde, bleibt der Schalter aus und dieselbe Meldung kommt als Infobox. „Auf alle Tage übernehmen" kann keine
  Überschneidung erzeugen (gleiche Zeiten jeden Tag). Eigene Dauer nur 1–3600 Minuten (Knopf sonst
  grau). Jede gültige Änderung wird sofort gespeichert (kein Speichern-Knopf, wie die übrigen Optionen).
- Unter allem der Hinweis, dass eine Nacht zum Tag ihres Beginns gehört.
- Der Uhrzeit-Dialog kommt über `timePickerProvider` (Tests ersetzen ihn).

## Infoboxen (SnackBars)
- **Nur** über `showInfoSnackBar` (`lib/core/widgets/info_snack_bar.dart`) – nie `showSnackBar` direkt.
- Regel des Benutzers: **höchstens 7 Sekunden** sichtbar. Ohne Knopf 4 s, mit Knopf (z. B. „Rückgängig") 6 s.
- Eine neue Meldung ersetzt die aktuelle sofort (keine Warteschlange).
- Hintergrund: Flutter lässt SnackBars **mit** Knopf standardmäßig stehen, bis man sie wegwischt (`persist`); der Helfer
  setzt `persist: false`. Test: `test/core/info_snack_bar_test.dart`.

## Sprache und Texte
- Alle Texte in `lib/l10n/app_de.arb` (Vorlage), `app_en.arb`, `app_fr.arb`, `app_es.arb`, `app_pt.arb`, `app_ru.arb`, `app_it.arb` – **jeder neue
  Schlüssel in alle**
  (Test `test/l10n_test.dart` prüft das). Deutsch in Du-Form, Englisch im gleichen lockeren Ton; kurz.
- **Französisch** (seit 2026-11-08) in der **Sie-Form** („vous", in französischen Apps üblich). Typografie: geschütztes
  Leerzeichen (U+00A0) vor `?`, `!`, `:`, `;`, `%` und innen in Guillemets « … »; Apostroph `’`. Größen in Oktett-Einheiten
  („1,2 Go", „350 Mo", `formatBytes`). Tab „Downloads" heißt „Téléchargés" (5 Tabs müssen passen).
  Texte in **Segment-Knöpfen** (Boost, Auto-Download; Tempo bis 2026-12-21, seitdem Chips) kurz halten – Französisch bricht sonst mitten im Wort um
  (am A05s gesehen, 2026-11-08): Boost aus = „Aucun", Auto-Download = „Wi-Fi seul"; Tempo „Normale (1,0x)" bricht
  sauber zweizeilig um.
- **Spanisch** und **Portugiesisch** (seit 2026-11-08): Spanisch neutral in der Du-Form („tú", wie Deutsch), mit ¿…? und
  Anführungszeichen “…”; Portugiesisch **brasilianisch** (Benutzer) in der „você"-Form, „baixar"/„excluir"/„celular".
  Größen in GB/MB. Segment-Knöpfe gleich kurz: Boost aus „No"/„Não" („Ninguno" brach am A05s um), Auto-Download „Solo wifi"/„Só Wi-Fi",
  Tempo „Normal (1,0x)". Ausgeschrieben (breiter Player) heißt Tempo 1,0 „Velocidad: normal" (`speedNormal`, nicht
  `boostOff` – das ergab „Velocidad: No"). Tabs: „Inicio · Suscritos · Playlists · Descargas · Ajustes" /
  „Início · Inscrições · Playlists · Downloads · Ajustes".
- **Russisch** (seit 2026-11-08, Texte vom Benutzer durchgesehen): „Вы"-Form, „выпуск" für Folge,
  Anführungszeichen «…», Gedankenstrich —, Größen „ГБ/МБ" (`formatBytes`). **Drei Mehrzahl-Formen** über
  `one`/`few`/`many`/`other` (1/21 выпуск, 2/22 выпуска, 5/11 выпусков; Test in `l10n_test.dart`). Achtung: Flutter
  wertet `=1` und `one` gleich aus (der Generator warnt) – darum in `app_ru.arb` nie beide in einer Nachricht, und
  `one`-Texte müssen auch für 21, 31 … passen. Segment-Knöpfe: Boost aus „Нет", Auto-Download „Выкл. / По Wi-Fi /
  Всегда", Tempo „Обычная (1,0x)". Tabs: „Главная · Подписки · Плейлисты · Загрузки · Настройки".
- **Italienisch** (seit 2026-11-08): Du-Form („tu"), Anführungszeichen “…”, „Playlist" bleibt im Plural unverändert.
  Tab „Opzioni" (kurz, wie „Optionen"), Seitentitel „Impostazioni". Segment-Knöpfe: Boost aus „No", Auto-Download
  „Disattivato / Solo Wi-Fi / Sempre", Tempo „Normale (1,0x)".
- Neue Sprache: ARB-Datei anlegen, Wert in `AppLanguage` (`lib/core/app_language.dart`, mit Chart-Land), Name in
  `languageName` und als `language<Sprache>` in allen ARB-Dateien, ggf. Füllwörter für Sprachbefehle
  (`car_browser.dart`), F-Droid-Ordner `fastlane/metadata/android/<xx-XX>/` (`f-droid.md`).
- **Erster Start:** Ist `ui.language` nicht gesetzt, zeigt `AuralListenApp` (über `MaterialApp.builder`) statt der App
  den Sprachwähler (`lib/features/settings/language_picker.dart`: oben „Willkommen beim Podcatcher
  „AA-AuralListen“" / „Welcome to the Podcatcher …", App-Symbol, „Sprache wählen", Knöpfe Deutsch /
  English / Français / Español / Português / Русский / Italiano). Er erscheint in der Gerätesprache, wenn die App sie hat (jedes Land:
  `pt-PT` → Portugiesisch, `es-MX` → Spanisch), sonst Englisch. Ein Tipp speichert die
  Wahl, danach erscheint die App.
- **Neue Sprache nach einem Update anbieten** (Benutzerwunsch 2026-11-08, `new_language_offer.dart`, unsichtbar in der
  `AppShell`): Ist die Handysprache eine Sprache, die der Benutzer in der Liste noch nicht gesehen hat, und läuft die
  App in einer anderen, fragt beim Start **einmal** ein Dialog **in der Handysprache** („Теперь и на русском" …
  „Переключить" / „Не сейчас"). Gesehen = `settings['ui.knownLanguages']`; fehlt der Schlüssel (Update von 1.3.5 oder
  älter), gelten nur Deutsch und Englisch als gesehen. Jede Wahl im Sprachwähler/Optionen und jede Antwort (auch
  Wegtippen) speichert alle Sprachen als gesehen. Wer früher bewusst eine damals vorhandene Sprache gewählt hat (z. B.
  Englisch auf deutschem Handy), wird nicht gefragt; kommt später eine weitere Sprache dazu, greift es von selbst.
- Datum und Größen formatieren mit `AppLocalizations.localeName` (nie fest `'de'`). In **Listen** kurzer Monat
  (`formatEpisodeDate`, Benutzerwunsch 2026-09-29): „27. Feb." / „Feb 27", mit Jahr „15. März 2025" / „Mar 15, 2025";
  in Dialogen und Meldungen ausgeschrieben („10. Juni 2025"),
  „1,2 GB" / „1.2 GB" / „1,2 Go".
- Der Name des Benachrichtigungskanals (Android-Einstellungen) wird in `main.dart` beim Start aus der gespeicherten
  Sprache gesetzt.
- Fehlermeldungen verständlich, ohne Stacktraces („Feed konnte nicht geladen werden").

## Datumsauswahl
Kalender („Als gespielt markieren bis …", „Als ungespielt markieren seit …", „Ungespielte Episoden seit …"): Im Texteingabe-Modus (Stift) wird die
**normale Tastatur** angefordert (`keyboardType: TextInputType.text`) – Samsungs Datums-Tastatur hat keinen Punkt,
„tt.mm.jjjj" ließ sich sonst nicht eintippen.
