# Suche nach neuen Folgen im Hintergrund

Optionen → Abos → **Suche im Hintergrund** (Benutzerwunsch 2026-12-26). **Standard: aus** – ohne den Schalter ändert sich
nichts (kein Verbrauch, kein geplanter Auftrag). Darauf baut die Benachrichtigung bei neuen Folgen auf (unten).

## Verhalten
- Abstand 3, **6** oder 12 Stunden; **nur im WLAN** (Standard) oder auch über mobile Daten. Bei fast leerem Akku wartet
  Android. Gespeichert als JSON in `feeds.backgroundSearch` (`BackgroundSearch`), im Backup enthalten.
- Eine Suche ist ein normaler App-Start ohne Bildschirm: Feeds holen, neue Folgen in die Ziel-Playlists, aufräumen,
  Auto-Download (mit der WLAN-Regel des Podcasts).
- **Den Zeitpunkt bestimmt Android.** Je seltener die App benutzt wird, desto seltener darf sie im Hintergrund laufen;
  Samsung legt lange unbenutzte Apps ganz schlafen. Deshalb zeigt die Seite „Letzte Suchen" (höchstens 40) und bei aktiver
  Akku-Optimierung einen Hinweis mit Weg zur App-Einstellung. Eine misslungene Suche wird nicht wiederholt, die nächste
  reguläre ist der zweite Versuch.

## Benachrichtigung bei neuen Folgen
Schalter **„Neue Folgen melden"** auf derselben Seite, **Standard: aus**, nur sichtbar, wenn die Suche an ist
(`BackgroundSearch.notify`). Code: `lib/data/new_episode_notifier.dart` (was gemeldet wird),
`NewEpisodesNotification.kt` (Anzeige).
- **Eine Sammelmeldung** „n neue Folgen", die nächste ersetzt sie. Aufgeklappt bis zu 5 Zeilen „Podcast: Folge" und
  „+ n weitere" (Samsung zeigt das neben dem App-Namen). Tippen öffnet die App; sobald die App zu sehen ist, verschwindet die Meldung.
- **Still** (Kategorie „Neue Folgen", `IMPORTANCE_LOW`), weil auch nachts gesucht wird. Ton lässt sich in Android einschalten.
- **Berechtigung** `POST_NOTIFICATIONS` (Android 13+) fragt die App erst beim Einschalten ab. Abgelehnt → Schalter bleibt
  aus, Infobox mit Weg zu den Einstellungen. Später in Android gesperrt → Hinweiszeile auf der Seite.
- **Auswahl je Podcast** („Podcasts mit Benachrichtigung", `podcasts.notifyNew`, v35): anfangs alle, auch neue Abos.
- **Gemeldet** werden Folgen, die seit dem letzten Mal gefunden wurden, als die App zu sehen war
  (`feeds.newEpisodesSeenAt`). **Nicht** gemeldet:
  - alte Folgen eines neuen Abos (`addedAt` ≤ `subscribedAt`) und nur angesehene Podcasts (`provisional`)
  - Themen, die für Auto-Download und Playlist abgewählt sind
  - schon gespielte oder angefangene Folgen
  - Folgen, die mehr als 7 Tage vor dem letzten Öffnen der App erschienen (Feed hat alten Folgen neue Kennungen gegeben);
    bei „Alle n Tage aktualisieren" (`tags.md`) kommen diese n Tage dazu
- Wischt der Benutzer die Meldung weg, sind ihre Folgen erledigt (`feeds.newEpisodesPostedAt`). Steht sie noch da, zählt
  die nächste sie mit. Findet eine Suche nichts Neues, bleibt alles, wie es ist.
- Nur die Suche im Hintergrund meldet etwas, nie ein normaler App-Start. Ohne Bildschirm hat Dart keinen Kanal zur
  Activity: Android fragt mit `search` (und ob die alte Meldung noch steht), Dart antwortet mit Ergebnis und Meldungstext.

## Technik
- Android: `BackgroundSearch.kt` – `JobScheduler` von Android direkt (`BackgroundSearchService`), ein Lauf je Abstand,
  jeweils in dessen zweiter Hälfte.
- **Nicht WorkManager** (Bug, gemessen 2026-12-26 bis 29): Es hat neben dem Android-Auftrag einen eigenen Timer in der App
  (`GreedyScheduler`). Lebte der Prozess noch, startete der die Suche auf die Minute pünktlich, aber ohne Androids
  Erlaubnis – im Ruhezustand (Doze) ist dann das Netz gesperrt. 12 von 23 Läufen schlugen so fehl. Abschalten lässt er
  sich nicht. `JobScheduler` startet nur, wenn Android das Netz für die App freigibt.
- **Nur eine Engine:** Der Dienst nimmt die gemeinsame Engine von `audio_service` (`AudioServicePlugin.getFlutterEngine`),
  genau wie Android Auto. Läuft die App schon, sucht diese Instanz; sonst startet `main()` ohne Oberfläche. Nie eine zweite
  Engine starten: zwei Instanzen schrieben gleichzeitig in die Datenbank, und offene Listen bekämen Änderungen nicht mit.
- Kanal `aurallisten/background`: Android → Dart `search`, `inUse` (`BackgroundSearchRunner`); Dart → Android `schedule`,
  `cancel`, `runs` (nur mit Activity). Startete Android die App für die Suche, wartet `search` auf den App-Start, der
  ohnehin aktualisiert – sonst liefe alles doppelt.
- **Danach wird die Engine wieder beendet**, wenn der Dienst sie gestartet hat und niemand sie benutzt (Bildschirm, Player
  geladen, Auto verbunden). Sonst bliebe sie im Speicher, und beim Öffnen Stunden später fehlte die Aktualisierung vom
  App-Start.
- Der Plan wird bei jedem App-Start und jeder Änderung übergeben (`AppShell`); ein unveränderter bleibt stehen, sonst
  begänne der Abstand bei jedem Öffnen von vorn.

## Tests
`test/data/background_search_test.dart`, `test/data/new_episode_notifier_test.dart`, Seite in
`test/widget_test.dart`. Der Android-Teil lässt sich nur am Gerät prüfen:
`adb shell cmd jobscheduler run -f io.github.rainerwingel.aurallisten 2000000001` startet einen Lauf sofort; Speicher mit
`adb shell dumpsys meminfo`, Netzsperren mit `adb shell dumpsys netpolicy`.
**Messen am USB-Kabel:** Beim Laden lockert Android die Regeln; vorher `adb shell dumpsys battery unplug`, danach
`adb shell dumpsys battery reset`. Außerdem prüfen, ob „Adaptiver Akku" an ist
(`settings get global adaptive_battery_management_enabled`): Ist er aus, stuft Android Apps nicht nach Nutzung ein.

**Erste Messung (A05s, 2026-12-26 22:09 bis 2026-12-29 19:34, alle 3 Std., echter Ruhezustand, Adaptiver Akku aus):**
23 Läufe, 11 erfolgreich, 12 fehlgeschlagen (WorkManager-Timer ohne Netz; für die letzten vier im Systemprotokoll belegt,
die übrigen passen im Zeitmuster). Die Läufe, die Android selbst startete, kamen höchstens etwa 1¼ Std. zu spät.

**Zweite Messung (A05s, 2026-12-29 19:51 bis 22:09, mit `JobScheduler`, Testversion alle 15 Min., Adaptiver Akku an):**
- Leichter Ruhezustand, App als „aktiv" eingestuft (bis 20:54): 3 Läufe, alle erfolgreich, alle in Androids Wartungsfenstern.
- Tiefer Ruhezustand (20:54 bis 21:54): kein Lauf und auch kein Fehlschlag, Android wartet.
- Als „selten benutzt" eingestuft (ab 21:03, von Hand gesetzt): kein Lauf, auch nicht nach dem tiefen Ruhezustand. Android
  sperrt solchen Apps das Netz im Hintergrund und erlaubt nur 3 Job-Sitzungen in 24 Std.; die waren durch die Läufe
  desselben Tages schon verbraucht. Wie oft die Suche bei einer wirklich selten benutzten App läuft, ist also nicht gemessen.
- Nicht gemessen: Samsungs Tiefschlaf für lange unbenutzte Apps.

**Erste Nacht im Alltag (A05s, 2026-12-29 23:07 bis 2026-12-30 13:16, alle 3 Std., nur WLAN, Akku „Nicht eingeschränkt",
Adaptiver Akku aus):** 5 Läufe (00:37, 03:37, 06:40, 09:47, 12:45), alle erfolgreich, je etwa 30 Sek. Der Lauf um 09:47 lag
im tiefen Ruhezustand (09:35 bis 10:35): Mit der Akku-Ausnahme lässt Android die Suche auch dort zu. Am Mittag stand
eine Meldung „7 neue Folgen" da. Speicher danach bei 5 weiteren Suchen im selben, 14 Std. alten
Prozess: jeweils wieder 68 bis 75 MB, kein Anstieg. Nicht gemessen: eine ganze Nacht ohne die Akku-Ausnahme.

**Benachrichtigung geprüft (A05s, 2026-12-29)** mit einem eigenen Feed vom Mac (`adb reverse tcp:8099 tcp:8099`, Adresse
`http://127.0.0.1:8099/feed.xml`; `localhost` lehnt die App ab) und erzwungenen Läufen: nichts Neues → keine Meldung;
2 neue, dann 1 weitere → „3 neue Folgen"; weggewischt → nur noch danach gefundene; App offen → keine; Antippen öffnet die
App. Speicher nach 8 Läufen im selben Prozess mit je einer Meldung: zwischen den Läufen wieder 66 MB.
