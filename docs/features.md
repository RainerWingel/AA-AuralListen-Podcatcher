# Funktionsumfang

Privater, werbefreier Podcatcher im Stil von Castbox – Audio, seit 2026-11-12 auch **Video-Folgen** (F33). Zielgerät: Samsung Galaxy S25 (Android),
APK über GitHub-Releases, F-Droid (Aufnahme läuft); Play Store verworfen (Name „AA-AuralListen Podcatcher"). Deutsch, Englisch, Französisch, Spanisch,
Portugiesisch (Brasilien), Russisch und Italienisch (Abfrage beim ersten Start, änderbar in Optionen), weitere Sprachen möglich. Alle Daten nur lokal.

## Muss (MVP, bis M5)
| # | Funktion | Details / Verweis |
|---|----------|-------------------|
| F1 | Podcast suchen | iTunes, fyyd, Podcast Index → `feeds-and-directories.md` |
| F2 | Abo per RSS-URL | Eingabe + Validierung |
| F3 | OPML-Import | Castbox-Export übernehmen |
| F4 | Feed-Aktualisierung | beim App-Start + Pull-to-Refresh; im Hintergrund nur, wenn eingeschaltet (Standard: aus), auf Wunsch mit Benachrichtigung → `background-search.md` |
| F5 | Folgenliste | pro Podcast und „Neu" über alle Abos |
| F6 | Wiedergabe | Streaming oder lokal, Hintergrund, Benachrichtigung, Sperrbildschirm, Bluetooth → `playback.md` |
| F7 | Sprünge | −15 s / +30 s |
| F8 | Lautstärke-Boost | → `playback.md` |
| F9 | Hörposition merken | → `playback.md` |
| F10 | Downloads | manuell + Auto-Download pro Podcast → `eviction.md` |
| F11 | Eviction | automatisches Löschen, keine Lecks → `eviction.md` |
| F12 | Playlists | mehrere, manuell, Weiterspielen → `playlists.md` |

## Zusatz (nach M5, Wunsch des Benutzers)
| # | Funktion | Details |
|---|----------|---------|
| F19 | Als gespielt markieren bis Datum | pro Abo, Kalender + Rückfrage → `data-model.md` |
| F28 | Playlist-Menü | Fortsetzen (zuletzt gespielte Folge), Farbe (7 Regenbogenfarben), nach Datum ↑/↓ oder Namen sortieren (nur in der Playlist), alles downloaden → `playlists.md` |
| F27 | Als ungespielt markieren seit Datum | pro Abo, nur gespielte Folgen, Kalender + Rückfrage → `data-model.md` |
| F26 | Podcast komplett abspielen | Abos: langes Drücken → alle neuen (96 h) / ungespielte seit Datum / alle ungespielten Folgen in eine Playlist → `playlists.md` |
| F25 | Fehlerarten beim Abspielen | kaputter Download → streamen · Folge gelöscht · Format nicht abspielbar · Netz → `playback.md` |
| F24 | Sleep-Timer | 5/15/30/60 min oder eigene Zeit (1–3600 min) Spielzeit oder bis Kapitel-/Folgenende, Knopf in der Knopfreihe unten im Player; Schütteln verlängert → `playback.md` |
| F24a | Auto-Sleep-Timer | Play in der App im Nacht-Zeitfenster startet den Sleep-Timer; Aus / Ein / Nach Wochentag, Standard Ein 22:00–04:00, 30 min; nie im Auto → `playback.md` |
| F23 | Hänger-Erkennung | Wiedergabe steht 30 s → an gleicher Stelle neu laden, max. 3 Versuche → `playback.md` |
| F22 | Ungespielt-Zähler | rotes Abzeichen je Abo-Kachel, „99+" ab 100 → `ui-ux.md` |
| F21 | Kapitel überspringen | Chip „Skip" je Kapitel, nur im Arbeitsspeicher → `playback.md` |
| F29 | Sprache Deutsch / Englisch / Französisch / Spanisch / Portugiesisch / Russisch / Italienisch | Abfrage beim ersten Start, Optionen → Sprache → `ui-ux.md` |
| F30 | Folgennummer am Cover | Feed-Nummer oder eigene Zählung + Versatz, pro Podcast → `ui-ux.md` |
| F20 | Podcast-Umzug | 301/308, `itunes:new-feed-url`, manuell „Feed-Adresse ändern" → `feeds-and-directories.md` |
| F18 | Auto-Download nach Thema | Netzwerk-Feeds wie WRINT: nur angehakte Themen laden → `feeds-and-directories.md` |
| F32 | Abspielgeschwindigkeit | Aus (1,0x) / 1,2x / 1,5x / 2,0x oder eigenes Tempo 0,5–5,0x (die letzten 5 bleiben), global oder nur für einen Podcast → `playback.md` |
| F39 | Tags | eigene Tags je Podcast, Filter im Abos-Tab; „Alle n Tage aktualisieren" als Tag mit Funktion → `tags.md` |
| F33 | Video-Podcasts | Video-Folgen über denselben Player: Bild im Player und als Vollbild, im Hintergrund/Auto nur Ton, 🎥 in Listen, Auto-Download nur WLAN; Schalter „nur Ton", Download-Rückfrage, Bild im Bild → `playback.md` „Video“ |
| F34 | Zeitstempel in Shownotes | „12:34“ antippen springt dorthin; ohne echte Kapitel werden Zeitstempel-Zeilen zu Kapiteln → `playback.md` „Zeitstempel in den Shownotes“ |
| F38 | Personen (Moderation, Gäste) | `podcast:person` aus dem Feed als Reihe runder Fotos mit Name und Rolle in der Beschreibung; Antippen öffnet die Seite der Person → `ui-ux.md`, `feeds-and-directories.md` |
| F37 | Bedienfeld-Farbe aus dem Cover | Optionen → Design: Aus dem Cover (Standard) / App-Farbe; blasse Cover behalten die App-Farbe → `ui-ux.md` |
| F36 | Kapitel im Slider | Suchleiste in Kapitel-Stücke geteilt, laufendes dicker, „Skip" blass, Blase „Zeit · Kapitel" beim Ziehen → `ui-ux.md` |
| F35 | Intro/Outro überspringen | je Podcast 10–120 s oder eigene Zeit; Start hinter dem Intro, am Outro zu Ende gehört → `playback.md` |
| F31 | Android Auto | Menü Playlists / Neu / Downloads / Abos, Player-Tasten im Auto (auch Lesezeichen, Notiz = Datum + Uhrzeit), Cover aus dem Cache → `playback.md` |

## Soll (M6–M7)
| # | Funktion | Details |
|---|----------|---------|
| F13 | Kapitel | → `playback.md` |
| F14 | Lesezeichen | → `playback.md` |
| F15 | OPML-Export | |
| F16 | Backup / Restore | ZIP mit DB + Einstellungen, ohne Audiodateien |
| F17 | Dark Mode | |

## Bewusst NICHT
Stille kürzen, CarPlay, Sync/Cloud,
Transkripte, KI-Funktionen, Statistiken, SD-Karte (Gerät hat keinen Slot).
