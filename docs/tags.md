# Tags für Podcasts

Idee aus GitHub-Issue 32 (Bria), Ausgestaltung vom Benutzer (2026-12-30). Ein Podcast kann beliebig viele Tags haben.
Es gibt zwei Arten (`sealed class PodcastTag` in `lib/data/podcast_tags.dart`):

| Art | Beispiel | Wirkung |
|-----|----------|---------|
| Eigener Tag (`UserTag`) | „Wissenschaft" | nur zum Filtern, Text frei, höchstens 30 Zeichen |
| Tag mit Funktion (`RefreshEveryTag`) | „Alle 50 Tage aktualisieren" | fest eingebaut, mit Symbol; dazu ebenfalls zum Filtern |

- **Je Funktion höchstens ein Tag pro Podcast** – so gibt es keine Widersprüche („alle 20" und „alle 50 Tage"). Darum liegt
  der Wert als Spalte am Podcast (`podcasts.refreshEveryDays`), eigene Tags dagegen in der Tabelle `podcast_tags` (v36).
- **Weitere Funktionen** (Idee: „nicht in der Benachrichtigung zeigen"): neue Unterklasse + Spalte; der Compiler zeigt alle
  Stellen, die sie behandeln müssen (`switch` ohne `default`).
- Eigene Tags gibt es, solange ein Podcast sie hat: keine Liste zum Pflegen, nichts bleibt liegen. Groß-/Kleinschreibung legt
  keinen zweiten an („news" → vorhandenes „News").
- Unabhängig von den **Sternen** (Sortierung), die bleiben.

## Vergeben
Podcast-Einstellungen, oberster Abschnitt „Tags" (`PodcastTagsSection`): alle vorhandenen eigenen Tags zum An- und Abwählen,
„Neuer Tag…", „Nur alle … Tage aktualisieren" (1 bis 365). Vorläufige Podcasts haben keine Einstellungen, also keine Tags.

## Filtern
Knopf (Etikett) oben rechts im Abos-Tab → Liste aller Tags mit Kästchen, Abos dahinter folgen sofort (`tag_filter.dart`).
- Gezeigt werden Abos mit **mindestens einem** der angehakten Tags (Vorgabe des Benutzers: oder, nicht und).
- Solange gefiltert wird: Punkt am Knopf und Zeile „3 von 40 Abos · Alle zeigen". Der Filter gilt bis zum Beenden der App
  und wird nicht gespeichert, damit ein vergessener Filter nicht tagelang Abos versteckt.
- Die Lupe im Abos-Tab durchsucht weiterhin alle Abos.

## „Alle n Tage aktualisieren"
- Gilt für **alle Sammel-Aktualisierungen**: App-Start, Herunterziehen (Start, Abos ohne Filter), Suche im Hintergrund
  (`PodcastRepository.refreshAll` → `isRefreshDue`).
- **Sofort** aktualisieren: auf der Podcast-Seite herunterziehen oder im gefilterten Abos-Tab – dort werden genau die
  gezeigten Podcasts geladen, fällig oder nicht (`refreshOnly`). Danach zählt der Abstand neu.
- Gezählt werden Kalendertage, nicht Stunden. Ein Fehlschlag zählt nicht: Beim nächsten Mal wird es wieder versucht.
- `refreshAll` und `refreshOnly` laufen nie gleichzeitig, sondern nacheinander.
- Die Benachrichtigung meldet bei solchen Podcasts auch ältere Folgen (7 Tage + Abstand, `background-search.md`).
- Grenze: Nennt ein Feed nur die neuesten Folgen, fehlen bei großem Abstand die dazwischen.

Tests: `test/data/podcast_tags_test.dart`, `test/widget_test.dart` („tags: …").
