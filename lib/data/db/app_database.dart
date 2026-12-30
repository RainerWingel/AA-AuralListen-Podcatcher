import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:path_provider/path_provider.dart';

import '../settings_keys.dart';
import 'tables.dart';

export 'tables.dart';

part 'app_database.g.dart';

/// An episode together with its podcast, for lists across all subscriptions.
typedef EpisodeWithPodcast = ({Episode episode, Podcast podcast});

/// The single SQLite database of the app (think: EF Core DbContext).
@DriftDatabase(
  tables: [
    Podcasts,
    Episodes,
    Settings,
    Downloads,
    Playlists,
    PlaylistItems,
    Chapters,
    Bookmarks,
    EpisodeNotes,
    PlayHistory,
    People,
    PodcastTags,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase()
    : super(
        driftDatabase(
          name: 'aapodcastguru',
          native: const DriftNativeOptions(
            databaseDirectory: getApplicationSupportDirectory,
          ),
        ),
      );

  /// For tests: pass e.g. `NativeDatabase.memory()`.
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 36;

  /// Oldest schema that is still migrated (app 1.3.1); see [migration].
  static const oldestMigratedSchema = 20;

  /// Name of the playlist that exists from the first start on (German-only app).
  static const defaultPlaylistName = 'Wiedergabeliste';

  Future<void> _createDefaultPlaylist() => into(playlists).insert(
    PlaylistsCompanion.insert(
      name: defaultPlaylistName,
      createdAt: DateTime.now(),
    ),
  );

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      await m.createAll();
      await _createDefaultPlaylist();
    },
    onUpgrade: (m, from, to) async {
      // Migrations are kept from schema 20 (app 1.3.1, first F-Droid
      // submission) on; older steps were removed (user decision 2026-10-05,
      // no installs older than that are known). An older database starts
      // empty instead of crashing. Each step is covered by
      // test/data/db/migration_test.dart.
      if (from < oldestMigratedSchema) {
        for (final table in allTables.toList().reversed) {
          await m.deleteTable(table.actualTableName);
        }
        await m.createAll();
        await _createDefaultPlaylist();
        return;
      }
      if (from < 21) {
        await m.addColumn(downloads, downloads.failedAttempts);
      }
      if (from < 22) {
        await m.addColumn(podcasts, podcasts.rating);
      }
      if (from < 23) {
        await m.addColumn(podcasts, podcasts.provisional);
      }
      if (from < 24) {
        await m.addColumn(playlistItems, playlistItems.finishedAt);
      }
      if (from < 25) {
        await m.addColumn(podcasts, podcasts.autoPlayedThemes);
      }
      if (from < 26) {
        await m.addColumn(episodes, episodes.finishedListening);
        // Start from what the history knows was played to the end.
        await customStatement(
          'UPDATE episodes SET finished_listening = 1 WHERE EXISTS ('
          'SELECT 1 FROM play_history h JOIN podcasts p '
          'ON p.feed_url = h.feed_url '
          'WHERE p.id = episodes.podcast_id AND h.guid = episodes.guid)',
        );
      }
      if (from < 27) {
        // Data only: "heard" from 90 % on (🔥 on Start) – episodes standing
        // there now count already.
        await customStatement(
          'UPDATE episodes SET finished_listening = 1 '
          'WHERE duration_ms > 0 AND position_ms * 10 >= duration_ms * 9',
        );
      }
      if (from < 28) {
        // Data only: chapter pictures. Stored chapters lack them, so they
        // are read again (feed at the next refresh, JSON/ID3 when the
        // chapters are opened) – this time with their pictures.
        await customStatement('DELETE FROM chapters');
      }
      if (from < 29) {
        await m.addColumn(podcasts, podcasts.speed);
      }
      if (from < 30) {
        // Data only: video episodes. Until now the parser skipped them, so
        // the next refresh of every podcast would bring all the old ones as
        // new. Remember when video came (PodcastRepository marks the old ones
        // as played) and drop the validators, so that refresh really
        // reads the feed instead of getting "304 Not Modified".
        await customStatement(
          'INSERT OR REPLACE INTO settings (key, value) VALUES (?, ?)',
          [SettingsKeys.videoSince, '${DateTime.now().millisecondsSinceEpoch}'],
        );
        await customStatement(
          'UPDATE podcasts SET etag = NULL, last_modified = NULL',
        );
      }
      if (from < 31) {
        await m.addColumn(podcasts, podcasts.skipIntroSeconds);
        await m.addColumn(podcasts, podcasts.skipOutroSeconds);
      }
      if (from < 32) {
        await m.createTable(people);
        await m.createIndex(peopleEpisode);
        await m.createIndex(peoplePodcast);
        // Data only: drop the validators, so the next refresh really reads
        // every feed (instead of "304 Not Modified") and finds its people.
        await customStatement(
          'UPDATE podcasts SET etag = NULL, last_modified = NULL',
        );
      }
      if (from < 33) {
        await m.addColumn(episodes, episodes.playlistOffered);
      }
      if (from < 34) {
        await m.addColumn(episodes, episodes.downloadDeclined);
        await m.addColumn(episodes, episodes.feedDurationMissing);
      }
      if (from < 35) {
        await m.addColumn(podcasts, podcasts.notifyNew);
      }
      if (from < 36) {
        await m.addColumn(podcasts, podcasts.refreshEveryDays);
        await m.createTable(podcastTags);
      }
    },
    beforeOpen: (details) async {
      // SQLite ignores foreign keys (and ON DELETE CASCADE) unless enabled per connection.
      await customStatement('PRAGMA foreign_keys = ON');
    },
  );
}
