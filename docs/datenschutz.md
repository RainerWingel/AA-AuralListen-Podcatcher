---
title: Datenschutzerklärung – AA-AuralListen Podcatcher
permalink: /datenschutz/
---

# Datenschutzerklärung

[English version](../privacy/)

**App:** AA-AuralListen Podcatcher (Android, Paketname `io.github.rainerwingel.aurallisten`)
**Entwickler:** Artem A. · Kontakt: über die
[Issues des GitHub-Projekts](https://github.com/RainerWingel/AA-AuralListen-Podcatcher/issues)
**Stand:** 30. Dezember 2026

## Kurz gesagt

Die App sammelt **keine** personenbezogenen Daten. Es gibt kein Benutzerkonto, keine Werbung, kein Tracking,
keine Analyse- oder Absturzberichte und keinen Server des Entwicklers. Alles, was du in der App anlegst, bleibt auf
deinem Gerät.

## Was die App auf deinem Gerät speichert

- Abonnierte Podcasts und deine Tags dazu, Folgenlisten, Hörpositionen, Playlists, Lesezeichen, der Abspielverlauf (die letzten 100 zu
  Ende gehörten Folgen, in den Optionen löschbar) und Einstellungen – in einer Datenbank
  im privaten Speicher der App.
- Heruntergeladene Folgen und zwischengespeicherte Cover-Bilder – ebenfalls im privaten Speicher der App.
- Namen, Rollen, Foto- und Web-Adressen der Moderatoren und Gäste, wenn der Podcast sie in seinem Feed nennt
  (Podcasting-2.0-Angabe `podcast:person`) – sie stammen vom Podcast-Anbieter, nicht von dir, und liegen in derselben
  Datenbank; ihre Fotos im Cover-Zwischenspeicher.
- Zeitpunkt, Dauer und Ergebnis der letzten 40 Suchen im Hintergrund, falls du sie eingeschaltet hast.
- Ein kleines Fehlerprotokoll (höchstens 256 KB) mit technischen Fehlermeldungen der App, z. B. wenn ein Feed nicht
  geladen werden konnte – auch darin können Adressen von Feeds stehen. Es wird nie automatisch übertragen.

Die App nimmt nicht an der automatischen Android-/Google-Sicherung teil. Diese Daten verlassen das Gerät nur, wenn
**du** es auslöst: beim Umzug auf ein neues Handy (Übertragung per Kabel oder WLAN, z. B. Samsung Smart Switch) werden
die Datenbank und die heruntergeladenen Folgen direkt auf das neue Gerät kopiert, nicht über einen Cloud-Dienst; beim Erstellen eines Backups oder eines OPML-Exports
oder beim Speichern des Fehlerprotokolls (Optionen → Info) speicherst du die Datei an einem Ort deiner Wahl (z. B. im Download-Ordner oder in einem Cloud-Speicher). Beim
Deinstallieren der App oder über „Daten löschen" in den Android-Einstellungen wird alles entfernt.

## Welche Internetverbindungen die App aufbaut

Die App verbindet sich **direkt** mit folgenden Stellen – nie über einen Server des Entwicklers:

- **Server der Podcast-Anbieter**, um Feeds, Folgen, Cover-Bilder und Kapitel zu laden. Welche Server das sind,
  bestimmst du durch deine Abos. Die Feeds werden beim Öffnen der App abgerufen; schaltest du in den Optionen die „Suche im
  Hintergrund“ ein (Standard: aus), auch in regelmäßigen Abständen bei geschlossener App.
- **Server mit Personenfotos:** Nennt ein Podcast Moderatoren oder Gäste mit Foto, lädt die App diese Fotos, sobald du
  die Beschreibung einer Folge öffnest. Sie liegen oft auf anderen Servern als der Feed (z. B. einer Webseite der
  Person); welche das sind, bestimmt der Podcast-Anbieter. Tippst du auf eine Person, öffnet der Browser deren Seite.
- **Apple iTunes Search API** und **fyyd.de**, wenn du nach Podcasts suchst. Dabei wird dein Suchbegriff übertragen.
- **Apple** (Chart der beliebten Podcasts, `rss.applemarketingtools.com` und iTunes-„lookup“) und **fyyd.de** (neu aufgenommene
  Podcasts), wenn du in der Suche auf „Beliebt“ bzw. „Neuheiten“ tippst. Dabei wird kein Suchbegriff und nichts über dich
  übertragen, nur die Anfrage nach der Liste.

Wie bei jedem Abruf im Internet sehen diese Server dabei technisch notwendige Angaben, insbesondere deine
**IP-Adresse**, den Zeitpunkt und die Kennung der App (User-Agent „AA-AuralListen/Version"). Für die Verarbeitung
dort sind die jeweiligen Betreiber verantwortlich; es gelten deren Datenschutzerklärungen, z. B.
[Apple](https://www.apple.com/de/legal/privacy/) und [fyyd](https://fyyd.de/datenschutz).

Die Links auf der Info-Seite der App (Datenschutzerklärung, Quellcode auf GitHub) öffnen nur deinen Browser; die
App selbst überträgt dabei nichts. Auf GitHub gelten die Datenschutzbestimmungen von GitHub.

Manche Podcast-Anbieter liefern Dateien noch über unverschlüsseltes `http://` aus. Die App lädt sie trotzdem, damit
diese Podcasts funktionieren; solche Übertragungen sind dann nicht verschlüsselt.

Die App-Farbe „Wie Hintergrundbild" liest die Farben deines Hintergrundbilds aus dem Android-System. Das geschieht nur
auf dem Gerät; übertragen wird dabei nichts.

Mit **Android Auto** gibt die App Titel, Podcast-Namen, Hörstand und zwischengespeicherte Cover-Bilder deiner Folgen,
Playlists und Abos an die Android-Auto-App auf deinem Handy weiter, damit sie im Auto angezeigt werden. Das geschieht
auf dem Gerät; die App selbst überträgt dabei nichts ins Internet. Sprachbefehle („Hey Google, spiele …") erkennt
Google; die App erhält nur den erkannten Text und sucht damit auf dem Gerät in deinen Playlists und Abos. Für Android
Auto und die Spracherkennung ist Google verantwortlich; es gilt die
[Datenschutzerklärung von Google](https://policies.google.com/privacy?hl=de).

## Berechtigungen

- **Internet / Netzwerkstatus** – Feeds und Folgen laden; „nur über WLAN" für Downloads prüfen.
- **Vordergrunddienst für Medienwiedergabe, Wake-Lock** – Wiedergabe im Hintergrund und bei ausgeschaltetem
  Bildschirm.
- **Start nach dem Neustart** – angefangene Downloads und, falls eingeschaltet, die Suche im Hintergrund nach einem
  Neustart des Geräts fortsetzen.
- **Benachrichtigungen** – nur, wenn du „Neue Folgen melden" einschaltest (standardmäßig aus); erst dann fragt die App
  danach. Die Meldung mit Podcast- und Folgentiteln entsteht auf dem Gerät, ohne einen Push-Dienst.

Ohne eigene Berechtigung fragt die App beim Abspielen ab, ob das Handy gerade mit Android Auto verbunden ist – nur
damit der Auto-Sleep-Timer im Auto nicht startet. Diese Information wird weder gespeichert noch weitergegeben.

Ebenfalls ohne eigene Berechtigung liest die App den Bewegungssensor (Beschleunigung) – nur solange ein Sleep-Timer
läuft und eine Folge spielt –, um Schütteln zu erkennen, das den Timer verlängert. Abschaltbar in den Optionen. Die
Messwerte werden sofort ausgewertet und weder gespeichert noch weitergegeben.

Die App liest keine Kontakte, keinen Standort, keine Fotos und keine anderen Dateien. Dateien (Backup, OPML) werden
nur geöffnet oder gespeichert, wenn du sie selbst im Android-Dateidialog auswählst.

## Kinder

Die App richtet sich nicht speziell an Kinder und erhebt auch von ihnen keine Daten.

## Deine Rechte

Da der Entwickler keine personenbezogenen Daten von dir erhält, speichert oder verarbeitet, gibt es bei ihm nichts
zu beauskunften, zu berichtigen oder zu löschen. Deine Rechte nach der DSGVO gegenüber den oben genannten Betreibern
(Podcast-Anbieter, Apple, fyyd) richten sich nach deren Datenschutzerklärungen.

## Änderungen

Ändert sich das Verhalten der App beim Datenschutz, wird diese Seite angepasst; das Datum oben zeigt den Stand.
