# Suche nach neuen Folgen im Hintergrund

Optionen → Abos → **Suche im Hintergrund** (Benutzerwunsch 2026-12-26). **Standard: aus** – ohne den Schalter ändert sich
nichts (kein Verbrauch, kein geplanter Auftrag). Stufe 1 des Vorhabens „Benachrichtigung bei neuen Folgen" (`roadmap.md`).

## Verhalten
- Abstand 3, **6** oder 12 Stunden; **nur im WLAN** (Standard) oder auch über mobile Daten. Bei fast leerem Akku wartet
  Android. Gespeichert als JSON in `feeds.backgroundSearch` (`BackgroundSearch`), im Backup enthalten.
- Eine Suche ist ein normaler App-Start ohne Bildschirm: Feeds holen, neue Folgen in die Ziel-Playlists, aufräumen,
  Auto-Download (mit der WLAN-Regel des Podcasts).
- **Den Zeitpunkt bestimmt Android.** Je seltener die App benutzt wird, desto seltener darf sie im Hintergrund laufen;
  Samsung legt lange unbenutzte Apps ganz schlafen. Deshalb zeigt die Seite „Letzte Suchen" (höchstens 40) und bei aktiver
  Akku-Optimierung einen Hinweis mit Weg zur App-Einstellung. Eine misslungene Suche wird nicht wiederholt, die nächste
  reguläre ist der zweite Versuch.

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
`test/data/background_search_test.dart`, Seite in `test/widget_test.dart`. Der Android-Teil lässt sich nur am Gerät prüfen:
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
- Nicht gemessen: ganze Nächte mit der Korrektur, Samsungs Tiefschlaf für lange unbenutzte Apps.
