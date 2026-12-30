import 'package:aapodcastguru/data/db/app_database.dart';
import 'package:aapodcastguru/data/settings_keys.dart';
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../generated_migrations/schema.dart';

// Verifies every schema migration against the snapshots in drift_schemas/.
// Migrations are kept from schema 20 (app 1.3.1) on; v12 (app 1.3.0) stays
// only to test the "start empty" fallback for older databases.
// After changing tables: bump schemaVersion, add the migration step, then run
//   dart run drift_dev schema dump lib/data/db/app_database.dart drift_schemas/
//   dart run drift_dev schema generate drift_schemas/ test/generated_migrations/
// and add a "vN → latest" test case here (see docs/data-model.md).
void main() {
  late SchemaVerifier verifier;

  setUpAll(() => verifier = SchemaVerifier(GeneratedHelper()));

  test('upgrade v20 → latest matches the current schema', () async {
    final connection = await verifier.startAt(20);
    final db = AppDatabase.forTesting(connection);
    await verifier.migrateAndValidate(db, db.schemaVersion);
    await db.close();
  });

  test('upgrade to v21 keeps downloads, with no failures counted', () async {
    final schema = await verifier.schemaAt(20);
    schema.rawDatabase
      ..execute(
        'INSERT INTO podcasts (feed_url, title, subscribed_at) '
        "VALUES ('https://example.com/feed', 'P', 1767225600)",
      )
      ..execute(
        'INSERT INTO episodes (podcast_id, guid, title, audio_url, added_at) '
        "VALUES (1, 'g', 'E', 'https://example.com/e.mp3', 1767225600)",
      )
      ..execute(
        'INSERT INTO downloads (episode_id, relative_path, state, created_at) '
        "VALUES (1, '1.mp3', 'failed', 1767225600)",
      );
    final db = AppDatabase.forTesting(schema.newConnection());
    final download = await db.select(db.downloads).getSingle();
    expect(download.state, DownloadState.failed);
    expect(download.failedAttempts, 0);
    await db.close();
  });

  test('upgrade v21 → latest matches the current schema', () async {
    final connection = await verifier.startAt(21);
    final db = AppDatabase.forTesting(connection);
    await verifier.migrateAndValidate(db, db.schemaVersion);
    await db.close();
  });

  test('upgrade to v22 keeps subscriptions, all unrated', () async {
    final schema = await verifier.schemaAt(21);
    schema.rawDatabase.execute(
      'INSERT INTO podcasts (feed_url, title, subscribed_at) '
      "VALUES ('https://example.com/feed', 'P', 1767225600)",
    );
    final db = AppDatabase.forTesting(schema.newConnection());
    final podcast = await db.select(db.podcasts).getSingle();
    expect(podcast.title, 'P');
    expect(podcast.rating, 0);
    await db.close();
  });

  test('upgrade v22 → latest matches the current schema', () async {
    final connection = await verifier.startAt(22);
    final db = AppDatabase.forTesting(connection);
    await verifier.migrateAndValidate(db, db.schemaVersion);
    await db.close();
  });

  test('upgrade to v23: existing podcasts stay subscribed', () async {
    final schema = await verifier.schemaAt(22);
    schema.rawDatabase.execute(
      'INSERT INTO podcasts (feed_url, title, subscribed_at) '
      "VALUES ('https://example.com/feed', 'P', 1767225600)",
    );
    final db = AppDatabase.forTesting(schema.newConnection());
    expect((await db.select(db.podcasts).getSingle()).provisional, isFalse);
    await db.close();
  });

  test('upgrade v23 → latest matches the current schema', () async {
    final connection = await verifier.startAt(23);
    final db = AppDatabase.forTesting(connection);
    await verifier.migrateAndValidate(db, db.schemaVersion);
    await db.close();
  });

  test('upgrade v24 → latest matches the current schema', () async {
    final connection = await verifier.startAt(24);
    final db = AppDatabase.forTesting(connection);
    await verifier.migrateAndValidate(db, db.schemaVersion);
    await db.close();
  });

  test('upgrade v25 → latest matches the current schema', () async {
    final connection = await verifier.startAt(25);
    final db = AppDatabase.forTesting(connection);
    await verifier.migrateAndValidate(db, db.schemaVersion);
    await db.close();
  });

  test('upgrade to v26: "played to the end" taken from the history', () async {
    final schema = await verifier.schemaAt(25);
    schema.rawDatabase
      ..execute(
        'INSERT INTO podcasts (feed_url, title, subscribed_at) '
        "VALUES ('https://example.com/feed', 'P', 1767225600)",
      )
      ..execute(
        'INSERT INTO episodes (podcast_id, guid, title, audio_url, added_at) '
        "VALUES (1, 'heard', 'A', 'https://example.com/a.mp3', 1767225600),"
        " (1, 'other', 'B', 'https://example.com/b.mp3', 1767225600)",
      )
      ..execute(
        'INSERT INTO play_history (feed_url, guid, episode_title, '
        'podcast_title, played_at) '
        "VALUES ('https://example.com/feed', 'heard', 'A', 'P', 1767225600)",
      );
    final db = AppDatabase.forTesting(schema.newConnection());
    final episodes = {
      for (final e in await db.select(db.episodes).get())
        e.guid: e.finishedListening,
    };
    expect(episodes, {'heard': true, 'other': false});
    await db.close();
  });

  test('upgrade to v27: episodes at 90 % or more count as heard', () async {
    final schema = await verifier.schemaAt(26);
    schema.rawDatabase
      ..execute(
        'INSERT INTO podcasts (feed_url, title, subscribed_at) '
        "VALUES ('https://example.com/feed', 'P', 1767225600)",
      )
      ..execute(
        'INSERT INTO episodes (podcast_id, guid, title, audio_url, added_at, '
        'duration_ms, position_ms) VALUES '
        "(1, 'a', 'A', 'https://e.com/a.mp3', 1767225600, 600000, 540000),"
        "(1, 'b', 'B', 'https://e.com/b.mp3', 1767225600, 600000, 530000),"
        "(1, 'c', 'C', 'https://e.com/c.mp3', 1767225600, NULL, 530000)",
      );
    final db = AppDatabase.forTesting(schema.newConnection());
    expect(
      {
        for (final e in await db.select(db.episodes).get())
          e.guid: e.finishedListening,
      },
      {'a': true, 'b': false, 'c': false},
    );
    await db.close();
  });

  test('upgrade v26 → latest matches the current schema', () async {
    final connection = await verifier.startAt(26);
    final db = AppDatabase.forTesting(connection);
    await verifier.migrateAndValidate(db, db.schemaVersion);
    await db.close();
  });

  test(
    'upgrade to v28: stored chapters are read again with pictures',
    () async {
      final schema = await verifier.schemaAt(27);
      schema.rawDatabase
        ..execute(
          'INSERT INTO podcasts (feed_url, title, subscribed_at) '
          "VALUES ('https://example.com/feed', 'P', 1767225600)",
        )
        ..execute(
          'INSERT INTO episodes (podcast_id, guid, title, audio_url, added_at) '
          "VALUES (1, 'a', 'A', 'https://e.com/a.mp3', 1767225600)",
        )
        ..execute(
          'INSERT INTO chapters (episode_id, start_ms, title) '
          "VALUES (1, 0, 'Eins'), (1, 60000, 'Zwei')",
        );
      final db = AppDatabase.forTesting(schema.newConnection());
      expect(await db.select(db.chapters).get(), isEmpty);
      expect(await db.select(db.episodes).get(), hasLength(1)); // untouched
      await db.close();
    },
  );

  test('upgrade v27 → latest matches the current schema', () async {
    final connection = await verifier.startAt(27);
    final db = AppDatabase.forTesting(connection);
    await verifier.migrateAndValidate(db, db.schemaVersion);
    await db.close();
  });

  test('upgrade to v29: podcasts get an empty own speed', () async {
    final schema = await verifier.schemaAt(28);
    schema.rawDatabase.execute(
      'INSERT INTO podcasts (feed_url, title, subscribed_at) '
      "VALUES ('https://example.com/feed', 'P', 1767225600)",
    );
    final db = AppDatabase.forTesting(schema.newConnection());
    expect((await db.select(db.podcasts).getSingle()).speed, isNull);
    await db.close();
  });

  test('upgrade v28 → latest matches the current schema', () async {
    final connection = await verifier.startAt(28);
    final db = AppDatabase.forTesting(connection);
    await verifier.migrateAndValidate(db, db.schemaVersion);
    await db.close();
  });

  test('upgrade to v30: video catch-up marker, feeds read in full', () async {
    final schema = await verifier.schemaAt(29);
    schema.rawDatabase.execute(
      'INSERT INTO podcasts (feed_url, title, subscribed_at, etag, '
      'last_modified) VALUES '
      "('https://example.com/feed', 'P', 1767225600, '\"x\"', 'Mon')",
    );
    final before = DateTime.now();
    final db = AppDatabase.forTesting(schema.newConnection());
    final podcast = await db.select(db.podcasts).getSingle();
    expect((podcast.etag, podcast.lastModified), (null, null));
    final marker = await (db.select(
      db.settings,
    )..where((s) => s.key.equals(SettingsKeys.videoSince))).getSingle();
    expect(
      int.parse(marker.value),
      greaterThanOrEqualTo(before.millisecondsSinceEpoch),
    );
    await db.close();
  });

  test('upgrade v29 → latest matches the current schema', () async {
    final connection = await verifier.startAt(29);
    final db = AppDatabase.forTesting(connection);
    await verifier.migrateAndValidate(db, db.schemaVersion);
    await db.close();
  });

  test('upgrade to v31: no intro or outro skipped yet', () async {
    final schema = await verifier.schemaAt(30);
    schema.rawDatabase.execute(
      'INSERT INTO podcasts (feed_url, title, subscribed_at) '
      "VALUES ('https://example.com/feed', 'P', 1767225600)",
    );
    final db = AppDatabase.forTesting(schema.newConnection());
    final podcast = await db.select(db.podcasts).getSingle();
    expect((podcast.skipIntroSeconds, podcast.skipOutroSeconds), (0, 0));
    await db.close();
  });

  test('upgrade v30 → latest matches the current schema', () async {
    final connection = await verifier.startAt(30);
    final db = AppDatabase.forTesting(connection);
    await verifier.migrateAndValidate(db, db.schemaVersion);
    await db.close();
  });

  test('upgrade to v32: no people yet, feeds read in full', () async {
    final schema = await verifier.schemaAt(31);
    schema.rawDatabase.execute(
      'INSERT INTO podcasts (feed_url, title, subscribed_at, etag, '
      'last_modified) VALUES '
      "('https://example.com/feed', 'P', 1767225600, '\"x\"', 'Mon')",
    );
    final db = AppDatabase.forTesting(schema.newConnection());
    final podcast = await db.select(db.podcasts).getSingle();
    expect(podcast.title, 'P');
    expect((podcast.etag, podcast.lastModified), (null, null));
    expect(await db.select(db.people).get(), isEmpty);
    await db.close();
  });

  test('upgrade v31 → latest matches the current schema', () async {
    final connection = await verifier.startAt(31);
    final db = AppDatabase.forTesting(connection);
    await verifier.migrateAndValidate(db, db.schemaVersion);
    await db.close();
  });

  test(
    'upgrade to v33: episodes stay, none was offered to a playlist yet',
    () async {
      final schema = await verifier.schemaAt(32);
      schema.rawDatabase
        ..execute(
          'INSERT INTO podcasts (feed_url, title, subscribed_at) '
          "VALUES ('https://example.com/feed', 'P', 1767225600)",
        )
        ..execute(
          'INSERT INTO episodes (podcast_id, guid, title, audio_url, added_at) '
          "VALUES (1, 'g', 'E', 'https://example.com/e.mp3', 1767225600)",
        );
      final db = AppDatabase.forTesting(schema.newConnection());
      final episode = await db.select(db.episodes).getSingle();
      expect((episode.title, episode.playlistOffered), ('E', false));
      await db.close();
    },
  );

  test('upgrade v32 → latest matches the current schema', () async {
    final connection = await verifier.startAt(32);
    final db = AppDatabase.forTesting(connection);
    await verifier.migrateAndValidate(db, db.schemaVersion);
    await db.close();
  });

  test(
    'upgrade to v34: episodes keep their length, nothing declined',
    () async {
      final schema = await verifier.schemaAt(33);
      schema.rawDatabase
        ..execute(
          'INSERT INTO podcasts (feed_url, title, subscribed_at) '
          "VALUES ('https://example.com/feed', 'P', 1767225600)",
        )
        ..execute(
          'INSERT INTO episodes '
          '(podcast_id, guid, title, audio_url, duration_ms, added_at) '
          "VALUES (1, 'g', 'E', 'https://example.com/e.mp3', 5000, 1767225600)",
        );
      final db = AppDatabase.forTesting(schema.newConnection());
      final e = await db.select(db.episodes).getSingle();
      expect(e.durationMs, 5000);
      expect((e.downloadDeclined, e.feedDurationMissing), (false, false));
      await db.close();
    },
  );

  test('upgrade v33 → latest matches the current schema', () async {
    final connection = await verifier.startAt(33);
    final db = AppDatabase.forTesting(connection);
    await verifier.migrateAndValidate(db, db.schemaVersion);
    await db.close();
  });

  test(
    'upgrade to v35: every podcast takes part in the notification',
    () async {
      final schema = await verifier.schemaAt(34);
      schema.rawDatabase.execute(
        'INSERT INTO podcasts (feed_url, title, subscribed_at) '
        "VALUES ('https://example.com/feed', 'P', 1767225600)",
      );
      final db = AppDatabase.forTesting(schema.newConnection());
      final podcast = await db.select(db.podcasts).getSingle();
      expect((podcast.title, podcast.notifyNew), ('P', true));
      await db.close();
    },
  );

  test('upgrade v34 → latest matches the current schema', () async {
    final connection = await verifier.startAt(34);
    final db = AppDatabase.forTesting(connection);
    await verifier.migrateAndValidate(db, db.schemaVersion);
    await db.close();
  });

  test('upgrade to v36: no tags, every podcast is refreshed', () async {
    final schema = await verifier.schemaAt(35);
    schema.rawDatabase.execute(
      'INSERT INTO podcasts (feed_url, title, subscribed_at) '
      "VALUES ('https://example.com/feed', 'P', 1767225600)",
    );
    final db = AppDatabase.forTesting(schema.newConnection());
    final podcast = await db.select(db.podcasts).getSingle();
    expect((podcast.title, podcast.refreshEveryDays), ('P', null));
    expect(await db.select(db.podcastTags).get(), isEmpty);
    await db.close();
  });

  test('upgrade v35 → latest matches the current schema', () async {
    final connection = await verifier.startAt(35);
    final db = AppDatabase.forTesting(connection);
    await verifier.migrateAndValidate(db, db.schemaVersion);
    await db.close();
  });

  test('a new database has no video catch-up marker', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    expect(await db.select(db.settings).get(), isEmpty);
    await db.close();
  });

  test(
    'a database older than 1.3.1 starts empty instead of crashing',
    () async {
      expect(AppDatabase.oldestMigratedSchema, 20);
      final schema = await verifier.schemaAt(12);
      schema.rawDatabase
        ..execute(
          'INSERT INTO podcasts (feed_url, title, subscribed_at) '
          "VALUES ('https://example.com/feed', 'Alt', 1767225600)",
        )
        ..execute(
          'INSERT INTO episodes (podcast_id, guid, title, audio_url, added_at) '
          "VALUES (1, 'g', 'E', 'https://example.com/e.mp3', 1767225600)",
        );
      final db = AppDatabase.forTesting(schema.newConnection());
      expect(await db.select(db.podcasts).get(), isEmpty);
      expect(await db.select(db.episodes).get(), isEmpty);
      // Like a fresh install: the default playlist exists.
      final playlists = await db.select(db.playlists).get();
      expect(playlists.single.name, AppDatabase.defaultPlaylistName);
      await db.close();

      // And the resulting schema is exactly the current one.
      final connection = await verifier.startAt(12);
      final migrated = AppDatabase.forTesting(connection);
      await verifier.migrateAndValidate(migrated, migrated.schemaVersion);
      await migrated.close();
    },
  );
}
