# Build & Release

## Zielgerät
- **Testhandy: Samsung Galaxy A05s** – frei nutzbar zum Installieren, Durchtippen, Test-Feeds, Screenshots.
  Zwei Wege (Stand 2026-10-19), Reihenfolge der Wahl: **USB**, sonst WLAN.
  - **USB-Kabel (bevorzugt, ohne Einschalten am Handy):** „USB-Debugging" in den Entwickleroptionen ist an, der Mac ist
    mit „Immer zulassen" vertraut. Das Gerät erscheint in `adb devices` als `R7AX103QAYX` (`usb:…`); Ziel immer mit
    `adb -s R7AX103QAYX …` angeben. Kein Port, keine Kopplung. Braucht ein **Datenkabel** (reine Ladekabel zeigen es
    nicht) und den USB-Modus „Dateiübertragung".
  - **WLAN-Debugging** per `adb connect <IP>:<Port>` (Port wechselt; steht unter „Wireless Debugging" auf dem Handy).
    Ist es noch an, steht das A05s zusätzlich als `adb-R7AX103QAYX-…` in der Liste – deshalb immer mit `-s` arbeiten.
  - Es ist **kein** Dauerkabel nötig: ist es gesteckt, nehmen wir USB; sonst WLAN wie unten. **Shizuku** ersetzt das
    WLAN-Debugging nicht (es nutzt es selbst) und hilft hier nicht.
- Mit **zwei** Geräten gleichzeitig (A05s + S25) meldet `adb` ohne Ziel „more than one device/emulator": immer
  `adb -s <Kennung>` bzw. `flutter run -d <ID>` benutzen.
- **Samsung Galaxy S25 (SM-S931B) = Produktiv-Handy des Benutzers**, Android 16 / API 36, keine SD-Karte. **Nie zum
  Testen benutzen**; nur auf ausdrückliche Ansage installieren (ein Neustart beim Installieren beendet laufende Aktionen,
  z. B. ein Backup).
- Verbindung per **WLAN-Debugging** (Kopplung einmalig mit `adb pair`). Nach Handy-Neustart oder WLAN-Wechsel
  „USB-Debugging über WLAN" wieder einschalten; `adb` findet das Gerät per mDNS. Prüfen: `adb devices`.
  Fehlt ein Gerät trotz eingeschaltetem WLAN-Debugging: `adb kill-server && adb start-server`, dann `adb connect`.
  Meldet `adb pair <IP>:<Koppel-Port> <Code>` „protocol fault (couldn't read status message)": erst
  `adb kill-server && adb start-server`, dann erneut koppeln (2026-12-02, half sofort). Danach liefert
  `adb mdns services` den `_adb-tls-connect`-Dienst mit dem Verbindungs-Port für `adb connect`.
- Per USB meldet das S25 kein ADB, solange die Samsung-Funktion „Automatische Blockierung" aktiv ist.
- Samsung-Akkuoptimierung kann Hintergrund-Wiedergabe beenden: App unter
  Einstellungen → Akku → Hintergrundnutzungsgrenzen als „Nie im Standby" eintragen.

## App-Identität
- Name (2026-09-29, markenrechtlich umbenannt): **„AA-AuralListen Podcatcher"** (App-Info, Einstellungen, Store,
  `appName` in `lib/core/app_info.dart`); unter dem Launcher-Symbol kurz **„AuralListen"** (Activity-Label, sonst
  abgeschnitten). Früher „AA-PodcastGuru".
- applicationId / namespace: `io.github.rainerwingel.aurallisten` (Doppel-L) – **nie mehr ändern**, spätestens ab
  Play-Store-Veröffentlichung unveränderlich. Bis 2026-09-29 `io.github.rainerwingel.aapodcastguru`: für Android eine
  andere App, Neustart mit leeren Daten (Backups der alten App werden bewusst nicht angenommen, `backup.md`).
- Bewusst unverändert (unsichtbar): Dart-Paketname `aapodcastguru`, DB-Datei `aapodcastguru.sqlite`, Keystore
  (Alias `aapodcastguru`, Zertifikat `CN=AA-PodcastGuru`) – ein neuer Schlüssel würde Updates verhindern.

## App-Symbol
Vorlage vom Benutzer: `tool/icon/source.webp` (Kopfhörer + „AA" + Mikrofon auf Navy). Erzeugt mit
`tool/icon/make_icons.py` (Aufruf steht im Skript; braucht Pillow + numpy in einem Wegwerf-venv, **kein** App-Paket):
- **Adaptives Symbol** (Android 8+, `mipmap-anydpi-v26/ic_launcher.xml`): Hintergrund = Verlauf
  `drawable/ic_launcher_background.xml`, Vordergrund = Motiv freigestellt (transparent, über den Blau-Kanal),
  innerhalb der 66-dp-Schutzzone, damit Kreis-, Squircle- und Samsung-Masken nichts abschneiden.
- **Monochrom-Ebene** für Android-13-„Designsymbole".
- **Legacy** `mipmap-*/ic_launcher.png`: Originalbild mit transparenten Ecken.
- **Statusleiste** `drawable-*/ic_stat_podcast.png`: weiße Silhouette, in `main.dart` als
  `androidNotificationIcon` gesetzt und in `res/raw/keep.xml` vor dem Ressourcen-Schrumpfen geschützt.
Neues Motiv: `source.webp` ersetzen, Skript laufen lassen, Vorschau-PNG prüfen, Farben im Hintergrund-XML anpassen.

## Signatur
- Release-APKs werden mit einem eigenen Keystore signiert. Updates lassen sich nur mit **demselben** Keystore
  über die bestehende Installation spielen – bei Verlust: Neuinstallation + Datenverlust (Backup vorher!).
- Keystore: `~/keys/aapodcastguru-release.jks` (außerhalb des Repos, Alias `aapodcastguru`), Zugangsdaten in
  `android/key.properties` (gitignored). Ohne diese Datei bleibt die Release-APK unsigniert (für F-Droid, `f-droid.md`); Debug-Builds (CI) sind nicht betroffen.
- Keystore + Passwort zusätzlich sicher sichern (Passwortmanager / externes Medium).

## Secrets
Aktuell keine (Podcast Index entfällt). Falls künftig nötig: `config/secrets.json` (gitignored) + `--dart-define-from-file`.

## Installation
```bash
flutter run                                  # Debug auf dem Gerät
flutter build apk --release --split-per-abi  # nur passende CPU-Architektur → deutlich kleiner
adb install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```

## GitHub Pages (Datenschutzerklärung)
- Quelle: `main`, Ordner `/docs`. `docs/_config.yml` veröffentlicht **nur** `index.md` und `datenschutz.md`
  (interne Doku bleibt draußen).
- Adresse: https://rainerwingel.github.io/AA-AuralListen-Podcatcher/datenschutz/ – verlinkt in README und Store-Texten.
- Ändert sich, welche Server die App abruft, welche Berechtigungen sie hat oder was sie speichert: `datenschutz.md`
  im selben Commit anpassen (Stand-Datum!).
- Kontakt ist bewusst pseudonym (GitHub-Issues). Falls der Play Store doch noch kommt (derzeit verworfen, siehe
  `decisions.md` 2026-10-05): Entwicklername muss zur Play Console passen.

## GitHub-Release
Nur auf ausdrücklichen Wunsch des Benutzers (Repo ist öffentlich → APK für jeden herunterladbar).
**Seit v1.3.3 reproduzierbar** (F-Droid veröffentlicht unsere signierten APKs, `f-droid.md`) – Release-APKs nie
mehr mit `flutter build` auf dem Mac, sondern im F-Droid-Container:
1. `version:` in `pubspec.yaml` erhöhen (Name + Build-Nummer) **und** `appVersion` in `lib/core/app_info.dart`
   (User-Agent; ein Test vergleicht beide); F-Droid-Changelogs für die drei Codes in allen Sprachen (de-DE, en-US, fr-FR, es-ES, pt-BR, ru-RU, it-IT); committen, pushen.
2. Im Rezept `fdroid/<appid>.yml` die drei Build-Blöcke auf die neue Version setzen (versionName, versionCode =
   Build-Nummer × 10 + 1/2/3, `commit:` = volle SHA des Release-Commits) und committen – das Skript baut daraus.
3. `tool/fdroid_release_build.sh <out> --sign` (Docker/OrbStack, ~40 min für 3 ABIs): baut wie F-Droid, signiert mit
   `--alignment-preserved` und prüft jede APK mit `apksigcopier compare`. Nur weiter, wenn alle drei „verified" sind.
4. Die drei APKs aus `<out>/signed` als `AA-AuralListen-<version>-armeabi-v7a.apk`, `…-arm64-v8a.apk`,
   `…-x86_64.apk` hochladen – genau diese Namen stehen als `binary:` im Rezept:
   `gh release create v<version> <apks> --target <volle SHA> --title … --notes-file …` (kurze SHA lehnt GitHub ab).
   Notizen auf Deutsch, mit SHA-256 aller drei APKs.
5. Nach der Aufnahme bei F-Droid erkennt dessen Bot neue Tags selbst und übernimmt `binary:` aus dem letzten Block.
Bis v1.3.2 (Mac-Build, nur arm64): `flutter build apk --release --split-per-abi`, Datei
`AA-AuralListen-<version>-arm64-v8a.apk` (bis v1.1.0: `AA-PodcastGuru-…`).
- v1.0.0 (2026-09-27): https://github.com/RainerWingel/AA-AuralListen-Podcatcher/releases/tag/v1.0.0
- v1.1.0 (2026-09-29): https://github.com/RainerWingel/AA-AuralListen-Podcatcher/releases/tag/v1.1.0
- v1.2.0 (2026-09-29): https://github.com/RainerWingel/AA-AuralListen-Podcatcher/releases/tag/v1.2.0 – erster
  Release unter dem neuen Namen und Paketnamen (`io.github.rainerwingel.aurallisten`)
- v1.3.0 (2026-10-01): https://github.com/RainerWingel/AA-AuralListen-Podcatcher/releases/tag/v1.3.0 – erste Version
  für F-Droid (`f-droid.md`); App-Farbe, Hintergründe, Playlist-Funktionen, Folgennummern, SQLite aus Quellcode
- v1.3.1 (2026-10-04): https://github.com/RainerWingel/AA-AuralListen-Podcatcher/releases/tag/v1.3.1 – Shownotes,
  Tempo, Staffeln/Serien, Abspielverlauf, „Als Nächstes spielen", „gespielt" erst am Ende, VBR-MP3-Fix, Sonderzeichen;
  Version für die F-Droid-Einreichung (Tag auf `7906fd48…`, neue Screenshots)
- v1.3.2 (2026-10-05): https://github.com/RainerWingel/AA-AuralListen-Podcatcher/releases/tag/v1.3.2 – nur neues
  Versionscode-Schema für F-Droid (+500, Codes 5001/5002/5003; Tag auf `05f780f6…`)
- v1.3.3 (2026-10-07): https://github.com/RainerWingel/AA-AuralListen-Podcatcher/releases/tag/v1.3.3 – vorläufige
  Podcasts, Sterne, ⏮ ⏭ + Bluetooth-Zurück, fertige Folgen nach 10 Min., Kapitel-Fortschritt, Themen „als gespielt",
  Download-Verbesserungen (+501, Codes 5011/5012/5013; Tag auf `72294e4b…`, DB v20 → v25)
- v1.3.4 (2026-10-16): https://github.com/RainerWingel/AA-AuralListen-Podcatcher/releases/tag/v1.3.4 – Player mit festen Bedienelementen,
  geblurrtem Bildhintergrund, Querformat, Kapitelbilder, Streaming-Playlists, Statuszeilen beim Aktualisieren, Dauer-Korrektur
  (+502, Codes 5021/5022/5023; Tag auf `febca26e…`, DB v25 → v28). Erstes Release nach der F-Droid-Aufnahme.
- v1.3.5 (2026-10-27): https://github.com/RainerWingel/AA-AuralListen-Podcatcher/releases/tag/v1.3.5 – Untermenü Design mit
  sechs Hintergründen fürs Bedienfeld, Skip-Knopf halten = spulen, Tempo je Podcast, Suche „Beliebt"/„Neuheiten", Korrekturen
  (Bluetooth-„Pause", Downloads bei Netzverlust, Sleep-Timer, Kapitelliste); acht neue Screenshots je Sprache
  (+503, Codes 5031/5032/5033; Tag auf `beac6f70…`, DB v28 → v29). Lehre: Zum Warten auf den Build **nicht**
  `pgrep -f <Skriptname>` in einer Schleife nutzen – die Suche findet den eigenen Befehl und endet nie.
- v1.3.6 (2026-11-08): https://github.com/RainerWingel/AA-AuralListen-Podcatcher/releases/tag/v1.3.6 – Android Auto
  (Menüs, Sprachbefehle, Fehler im Auto), fünf neue Sprachen (fr, es, pt, ru, it) mit einmaligem Angebot der
  Handysprache, keine Google-Auto-Sicherung mehr, MP3-Längen-Fix (+504, Codes 5041/5042/5043; Tag auf `38f9bfae…`,
  DB unverändert v29). Changelogs erstmals in sieben Sprachen (21 Dateien).
- v1.4.0 (2026-12-02): https://github.com/RainerWingel/AA-AuralListen-Podcatcher/releases/tag/v1.4.0 – Video-Podcasts
  (Bild im Bild), Auto-Sleep-Timer, Schütteln verlängert, Sleep bis Kapitelende, Intro/Outro je Podcast, Zeitstempel
  antippbar, Kapitel in der Suchleiste, Moderatoren/Gäste, Player-Farbe aus dem Cover, Lesezeichen-Taste im Auto,
  Stabilitäts-Durchsicht (+505, Codes 5051/5052/5053; Tag auf `f4ed1de1…`, DB v29 → v32). Minor-Sprung statt 1.3.7
  wegen des Umfangs (Benutzer). Erster Container-Lauf brach bei 5052 mit „Unexpected EINTR errno“ (Dart-VM unter der
  x86-Emulation) ab; der zweite Lauf baute alle drei, „verified“. Bei so einem Abbruch einfach neu starten.
- v1.4.1 (2026-12-30): https://github.com/RainerWingel/AA-AuralListen-Podcatcher/releases/tag/v1.4.1 – Suche im
  Hintergrund mit Benachrichtigung, Tags mit Filter und „Alle n Tage aktualisieren", eigenes Tempo, Playlists und
  Auto-Download überarbeitet, 14 Logikfehler und ein Speicherleck behoben (+506, Codes 5061/5062/5063; Tag auf
  `20f42a09…`, DB v32 → v36). Lehren zum Container-Build: **immer nur ein Build gleichzeitig** (zwei brauchten 14,5 von
  15,7 GB in Docker); neben „Unexpected EINTR errno" kann der Build auch **still hängen** (Container unter 5 % CPU, Log
  wächst nicht) → nach etwa 3 Minuten Stillstand Container beenden und neu starten. Je Architektur sind es rund 12 Minuten.
- v1.2.1 (2026-09-30): https://github.com/RainerWingel/AA-AuralListen-Podcatcher/releases/tag/v1.2.1 – Englisch,
  Playlist-Fortsetzen und -Farben, Abos-Suche, 15-s-Regel, Download-Fix (http → https)

## CI (GitHub Actions)
Bei jedem Push/PR: `flutter pub get` → `dart format --set-exit-if-changed` → `flutter analyze` → `flutter test`
→ Debug-APK bauen (als Artefakt 7 Tage herunterladbar). Keine Secrets in der CI.
- Workflow: `.github/workflows/ci.yml`, Flutter-Version dort fest eingetragen – bei Flutter-Upgrade mit anpassen.

## Bekannte Stolpersteine
- **Immer mit `--split-per-abi` bauen.** Erst dann wird der `versionCode` zu Build-Nummer × 10 + ABI (arm64 = 2, seit
  1.3.2, siehe `f-droid.md`). Eine APK ohne diesen Schalter hätte nur die Build-Nummer als `versionCode` und ließe sich
  nicht mehr über die installierte App spielen (Downgrade).
- `Execution failed for task ':app:compileFlutterBuildRelease' … problem occurred starting process 'flutter'`:
  hängender Gradle-Daemon → `cd android && ./gradlew --stop`, dann erneut bauen.
- Fehlen im Release-Build Benachrichtigungs-Symbole („You must specify an icon resource id to build a CustomAction" im Log):
  `res/raw/keep.xml` prüfen – der Resource-Shrinker entfernt sonst die `audio_service_*`-Drawables.
- Die Internet-Berechtigung steht in `android/app/src/main/AndroidManifest.xml` (Flutter legt sie standardmäßig nur für Debug an).
- WLAN-Debugging reißt ab, wenn das Handy in den Standby geht – Bildschirm beim Installieren anlassen.
