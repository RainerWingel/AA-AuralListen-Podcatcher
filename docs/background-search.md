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
- Android: `BackgroundSearch.kt` – WorkManager (`PeriodicWorkRequest`; Bibliothek war über `background_downloader` schon in
  der App, gleiche Version in `android/app/build.gradle.kts` eintragen, wenn sie dort steigt).
- **Nur eine Engine:** Der Worker nimmt die gemeinsame Engine von `audio_service` (`AudioServicePlugin.getFlutterEngine`),
  genau wie Android Auto. Läuft die App schon, sucht diese Instanz; sonst startet `main()` ohne Oberfläche. Nie eine zweite
  Engine starten: zwei Instanzen schrieben gleichzeitig in die Datenbank, und offene Listen bekämen Änderungen nicht mit.
- Kanal `aurallisten/background`: Android → Dart `search`, `inUse` (`BackgroundSearchRunner`); Dart → Android `schedule`,
  `cancel`, `runs` (nur mit Activity). Startete Android die App für die Suche, wartet `search` auf den App-Start, der
  ohnehin aktualisiert – sonst liefe alles doppelt.
- **Danach wird die Engine wieder beendet**, wenn der Worker sie gestartet hat und niemand sie benutzt (Bildschirm, Player
  geladen, Auto verbunden). Sonst bliebe sie im Speicher, und beim Öffnen Stunden später fehlte die Aktualisierung vom
  App-Start.
- Der Plan wird bei jedem App-Start und jeder Änderung neu übergeben (`AppShell`), `UPDATE` behält dabei den laufenden
  Abstand.

## Tests
`test/data/background_search_test.dart`, Seite in `test/widget_test.dart`. Der Android-Teil lässt sich nur am Gerät prüfen:
Eine Testversion mit einmaligen Aufträgen im Minutentakt zeigt Ablauf und Speicher (`adb shell dumpsys meminfo`).
**Messen am USB-Kabel:** Beim Laden lockert Android die Regeln; vorher `adb shell dumpsys battery unplug`, danach
`adb shell dumpsys battery reset`.
