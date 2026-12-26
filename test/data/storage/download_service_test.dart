import 'dart:async';
import 'dart:io';

import 'package:aapodcastguru/data/db/app_database.dart';
import 'package:aapodcastguru/data/playback_repository.dart';
import 'package:aapodcastguru/data/playlist_repository.dart';
import 'package:aapodcastguru/data/settings_keys.dart';
import 'package:aapodcastguru/data/storage/download_engine.dart';
import 'package:aapodcastguru/data/storage/download_service.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_download_engine.dart';

void main() {
  late AppDatabase db;
  late Directory dir;
  late Directory cacheDir;
  late Directory supportDir;
  late FakeDownloadEngine engine;
  late DownloadService service;
  late DateTime now;
  int? currentEpisode;
  late int podcastId;

  File fileOf(int episodeId) => File('${dir.path}/$episodeId.mp3');

  Future<Download?> row(int episodeId) => (db.select(
    db.downloads,
  )..where((d) => d.episodeId.equals(episodeId))).getSingleOrNull();

  Future<int> addEpisode(
    String guid, {
    EpisodeStatus status = EpisodeStatus.newEpisode,
    DateTime? playedAt,
    DateTime? pubDate,
    int? podcast,
    String mimeType = 'audio/mpeg',
    int? sizeBytes,
  }) => db
      .into(db.episodes)
      .insert(
        EpisodesCompanion.insert(
          podcastId: podcast ?? podcastId,
          guid: guid,
          title: 'Folge $guid',
          audioUrl: 'https://example.com/$guid.mp3',
          audioMimeType: Value(mimeType),
          audioSizeBytes: Value(sizeBytes),
          status: Value(status),
          playedAt: Value(playedAt),
          pubDate: Value(pubDate),
          addedAt: now,
        ),
      );

  Future<void> setPodcast(PodcastsCompanion changes) => (db.update(
    db.podcasts,
  )..where((p) => p.id.equals(podcastId))).write(changes);

  /// Downloads [episodeId] completely (file on disk + row "done").
  Future<void> downloaded(int episodeId, {int bytes = 1000}) async {
    await service.download(episodeId);
    await engine.finish(episodeId, bytes: bytes);
  }

  /// Like [downloaded], but long ago: before the episode was played.
  Future<void> downloadedEarlier(int episodeId, {int bytes = 1000}) async {
    final today = now;
    now = now.subtract(const Duration(days: 60));
    await downloaded(episodeId, bytes: bytes);
    now = today;
  }

  Future<void> setLimit(int bytes) => db
      .into(db.settings)
      .insertOnConflictUpdate(
        SettingsCompanion.insert(
          key: SettingsKeys.downloadLimitBytes,
          value: '$bytes',
        ),
      );

  setUp(() async {
    now = DateTime.utc(2026, 9, 27, 12);
    currentEpisode = null;
    db = AppDatabase.forTesting(NativeDatabase.memory());
    dir = Directory.systemTemp.createTempSync('episodes_test_');
    cacheDir = Directory.systemTemp.createTempSync('cache_test_');
    supportDir = Directory.systemTemp.createTempSync('support_test_');
    engine = FakeDownloadEngine(dir);
    service = DownloadService(
      db: db,
      engine: engine,
      clock: () => now,
      episodesDirectory: () async => dir,
      downloaderTempDirectories: () async => [cacheDir, supportDir],
      currentEpisodeId: () => currentEpisode,
      playlists: PlaylistRepository(db, () => now),
    );
    await service.start();
    podcastId = await db
        .into(db.podcasts)
        .insert(
          PodcastsCompanion.insert(
            feedUrl: 'https://example.com/feed',
            title: 'Testpodcast',
            subscribedAt: now,
          ),
        );
  });

  tearDown(() async {
    await service.dispose();
    await engine.dispose();
    await db.close();
    for (final d in [dir, cacheDir, supportDir]) {
      if (d.existsSync()) d.deleteSync(recursive: true);
    }
  });

  test(
    'dispose releases the engine subscription and progress stream',
    () async {
      var progressDone = false;
      final sub = service.progress.listen(
        null,
        onDone: () => progressDone = true,
      );
      await pumpEventQueue();
      expect(engine.hasListener, isTrue);

      await service.dispose();
      await pumpEventQueue();
      expect(engine.hasListener, isFalse);
      expect(progressDone, isTrue);
      await sub.cancel();
    },
  );

  group('download', () {
    test('queues, completes and provides the local file', () async {
      final id = await addEpisode('1');
      await service.download(id);
      expect((await row(id))!.state, DownloadState.queued);
      expect(engine.active[id]!.fileName, '$id.mp3');

      await engine.finish(id, bytes: 1234);
      final done = (await row(id))!;
      expect(done.state, DownloadState.done);
      expect(done.sizeBytes, 1234);
      expect((await service.localFile(id))!.path, fileOf(id).path);
      expect(await service.totalBytes(), 1234);
    });

    test('failure is recorded and can be retried', () async {
      final id = await addEpisode('1');
      await service.download(id);
      await engine.fail(id);
      expect((await row(id))!.state, DownloadState.failed);
      expect(await service.localFile(id), isNull);

      await service.download(id); // retry
      expect(engine.active, contains(id));
    });

    test('waiting (e.g. for Wi-Fi) is "queued" without progress', () async {
      final id = await addEpisode('1');
      await service.download(id, wifiOnly: true);
      final progress = <Map<int, double>>[];
      final sub = service.progress.listen(progress.add);

      engine
        ..emit(DownloadWaiting(id)) // enqueued, no Wi-Fi yet
        ..emit(DownloadStarted(id))
        ..emit(DownloadProgress(id, 0.4));
      await pumpEventQueue();
      expect((await row(id))!.state, DownloadState.running);
      expect(progress.last, {id: 0.4});

      // Connection lost, retry pending: back to waiting, old progress gone.
      engine.emit(DownloadWaiting(id));
      await pumpEventQueue();
      final waiting = (await row(id))!;
      expect(waiting.state, DownloadState.queued);
      expect(waiting.wifiOnly, isTrue);
      expect(progress.last, isEmpty);
      await sub.cancel();
    });

    test('a late "waiting" event does not touch done or failed rows', () async {
      final done = await addEpisode('1');
      await downloaded(done);
      final failed = await addEpisode('2');
      await service.download(failed);
      await engine.fail(failed);

      engine
        ..emit(DownloadWaiting(done))
        ..emit(DownloadWaiting(failed));
      await pumpEventQueue();
      expect((await row(done))!.state, DownloadState.done);
      expect((await row(failed))!.state, DownloadState.failed);
    });

    test('"download now" restarts a Wi-Fi download over any network', () async {
      final id = await addEpisode('1');
      await service.download(id, wifiOnly: true);

      await service.downloadNow(id);
      expect(engine.canceled, [id]);
      expect(engine.active[id]!.wifiOnly, isFalse);
      final row1 = (await row(id))!;
      expect(row1.state, DownloadState.queued);
      expect(row1.wifiOnly, isFalse);

      // The old task's late "canceled" must not delete the new download.
      engine.emit(DownloadCanceled(id));
      await pumpEventQueue();
      expect(await row(id), isNotNull);
      await engine.finish(id);
      expect((await row(id))!.state, DownloadState.done);

      // Our own cancel leaves nothing behind, a late event brings nothing back.
      final other = await addEpisode('2');
      await service.download(other);
      await service.cancel(other);
      engine.emit(DownloadCanceled(other));
      await pumpEventQueue();
      expect(await row(other), isNull);
    });

    test('a "canceled" we did not ask for (Android stopped the worker, e.g. no '
        'network) keeps the download waiting', () async {
      final id = await addEpisode('1');
      await service.download(id);
      final progress = <Map<int, double>>[];
      final sub = service.progress.listen(progress.add);
      engine
        ..emit(DownloadStarted(id))
        ..emit(DownloadProgress(id, 0.4));
      await pumpEventQueue();
      expect((await row(id))!.state, DownloadState.running);

      engine.emit(DownloadCanceled(id));
      await pumpEventQueue();
      // WorkManager starts the task again later: the row stays, waiting.
      expect((await row(id))!.state, DownloadState.queued);
      expect(progress.last, isEmpty);

      // The task finishes after all.
      await engine.finish(id);
      expect((await row(id))!.state, DownloadState.done);
      await sub.cancel();
    });

    test('a late "canceled" does not touch done or failed rows', () async {
      final done = await addEpisode('1');
      await downloaded(done);
      final failed = await addEpisode('2');
      await service.download(failed);
      await engine.fail(failed);

      engine
        ..emit(DownloadCanceled(done))
        ..emit(DownloadCanceled(failed));
      await pumpEventQueue();
      expect((await row(done))!.state, DownloadState.done);
      expect(fileOf(done).existsSync(), isTrue);
      expect((await row(failed))!.state, DownloadState.failed);
    });

    test(
      '"download now" only applies to downloads waiting for Wi-Fi',
      () async {
        final any = await addEpisode('1');
        await service.download(any);
        await service.downloadNow(any);
        final running = await addEpisode('2');
        await service.download(running, wifiOnly: true);
        engine.emit(DownloadStarted(running));
        await pumpEventQueue();
        await service.downloadNow(running);
        expect(engine.canceled, isEmpty);
      },
    );

    test('failures are counted', () async {
      final id = await addEpisode('1');
      await service.download(id);
      await engine.fail(id);
      expect((await row(id))!.failedAttempts, 1);
      await service.download(id);
      await engine.fail(id);
      expect((await row(id))!.failedAttempts, 2);
    });

    test('cancel stops the engine and leaves nothing behind', () async {
      final id = await addEpisode('1');
      await service.download(id);
      await service.cancel(id);
      expect(engine.canceled, [id]);
      expect(await row(id), isNull);
      expect(fileOf(id).existsSync(), isFalse);
    });

    test('delete removes file and row', () async {
      final id = await addEpisode('1');
      await downloaded(id);
      await service.delete(id);
      expect(fileOf(id).existsSync(), isFalse);
      expect(await row(id), isNull);
    });

    test('a vanished file is noticed and the episode streams again', () async {
      final id = await addEpisode('1');
      await downloaded(id);
      fileOf(id).deleteSync();
      expect(await service.localFile(id), isNull);
      expect(await row(id), isNull);
    });

    test('file extension follows the MIME type', () async {
      final id = await db
          .into(db.episodes)
          .insert(
            EpisodesCompanion.insert(
              podcastId: podcastId,
              guid: 'm4a',
              title: 'M4A',
              audioUrl: 'https://example.com/x?y=1',
              audioMimeType: const Value('audio/x-m4a'),
              addedAt: now,
            ),
          );
      await service.download(id);
      expect(engine.active[id]!.fileName, '$id.m4a');

      final video = await addEpisode('v', mimeType: 'video/mp4');
      await service.download(video);
      expect(engine.active[video]!.fileName, '$video.mp4');
    });
  });

  group('eviction of played episodes (96 h)', () {
    test('deletes 96 h after playing, not earlier, never unplayed', () async {
      final oldPlayed = await addEpisode(
        'old',
        status: EpisodeStatus.played,
        playedAt: now.subtract(const Duration(hours: 97)),
      );
      final freshPlayed = await addEpisode(
        'fresh',
        status: EpisodeStatus.played,
        playedAt: now.subtract(const Duration(hours: 95)),
      );
      final inProgress = await addEpisode(
        'half',
        status: EpisodeStatus.inProgress,
      );
      final unplayed = await addEpisode('new');
      for (final id in [oldPlayed, freshPlayed, inProgress, unplayed]) {
        await downloadedEarlier(id);
      }

      final freed = await service.evictPlayed();

      expect(freed, 1000);
      expect(fileOf(oldPlayed).existsSync(), isFalse);
      expect(await row(oldPlayed), isNull);
      for (final id in [freshPlayed, inProgress, unplayed]) {
        expect(fileOf(id).existsSync(), isTrue);
      }
    });

    test('respects the per-podcast switch', () async {
      await setPodcast(const PodcastsCompanion(autoDeletePlayed: Value(false)));
      final id = await addEpisode(
        'old',
        status: EpisodeStatus.played,
        playedAt: now.subtract(const Duration(days: 30)),
      );
      await downloadedEarlier(id);
      await service.evictPlayed();
      expect(fileOf(id).existsSync(), isTrue);
    });

    test('keeps played episodes that are still in a playlist', () async {
      final id = await addEpisode(
        'old',
        status: EpisodeStatus.played,
        playedAt: now.subtract(const Duration(days: 30)),
      );
      await downloadedEarlier(id);
      final list = (await db.select(db.playlists).get()).first.id;
      await PlaylistRepository(db, () => now).add(list, id);
      await service.evictPlayed();
      expect(fileOf(id).existsSync(), isTrue);
    });

    test('a finished item kept in a playlist does not protect', () async {
      final playlist = (await PlaylistRepository(
        db,
        () => now,
      ).playlists()).single.id;
      final id = await addEpisode('1');
      await downloadedEarlier(id);
      await PlaylistRepository(db, () => now).add(playlist, id);
      await PlaybackRepository(
        db,
        () => now,
      ).markFinished(id, playlistId: playlist, keepInPlaylist: true);
      now = now.add(DownloadService.deletePlayedAfter);
      await service.evictPlayed();
      expect(await row(id), isNull);
    });

    test('downloaded again by hand: 96 h from the download', () async {
      final id = await addEpisode(
        'old',
        status: EpisodeStatus.played,
        playedAt: now.subtract(const Duration(days: 30)),
      );
      await service.downloadByHand(id);
      await engine.finish(id);
      await setLimit(1);
      await service.runMaintenance();
      expect(fileOf(id).existsSync(), isTrue);

      now = now.add(DownloadService.deletePlayedAfter);
      await service.evictPlayed();
      expect(fileOf(id).existsSync(), isFalse);
    });

    test('never deletes the episode in the player', () async {
      final id = await addEpisode(
        'old',
        status: EpisodeStatus.played,
        playedAt: now.subtract(const Duration(days: 30)),
      );
      await downloadedEarlier(id);
      currentEpisode = id;
      await service.evictPlayed();
      expect(fileOf(id).existsSync(), isTrue);
    });
  });

  group('storage limit', () {
    test('deletes played downloads oldest first, never unplayed', () async {
      await db
          .into(db.settings)
          .insert(
            SettingsCompanion.insert(
              key: SettingsKeys.downloadLimitBytes,
              value: '2500',
            ),
          );
      final older = await addEpisode(
        'a',
        status: EpisodeStatus.played,
        playedAt: now.subtract(const Duration(hours: 2)),
      );
      final newer = await addEpisode(
        'b',
        status: EpisodeStatus.played,
        playedAt: now.subtract(const Duration(hours: 1)),
      );
      final unplayed1 = await addEpisode('c');
      final unplayed2 = await addEpisode('d');
      for (final id in [older, newer, unplayed1, unplayed2]) {
        await downloadedEarlier(id);
      }

      await service.enforceLimit(); // 4000 bytes, limit 2500

      expect(fileOf(older).existsSync(), isFalse);
      expect(fileOf(newer).existsSync(), isFalse);
      expect(fileOf(unplayed1).existsSync(), isTrue);
      expect(fileOf(unplayed2).existsSync(), isTrue);
    });

    test('keeps played episodes that are still in a playlist', () async {
      await db
          .into(db.settings)
          .insert(
            SettingsCompanion.insert(
              key: SettingsKeys.downloadLimitBytes,
              value: '500',
            ),
          );
      final id = await addEpisode(
        'a',
        status: EpisodeStatus.played,
        playedAt: now.subtract(const Duration(hours: 2)),
      );
      await downloadedEarlier(id);
      final list = (await db.select(db.playlists).get()).first.id;
      await PlaylistRepository(db, () => now).add(list, id);
      await service.enforceLimit();
      expect(fileOf(id).existsSync(), isTrue);
    });
  });

  test('storage limit: also played ones without a date can go', () async {
    await setLimit(500);
    final id = await addEpisode('a', status: EpisodeStatus.played);
    await downloadedEarlier(id);
    await service.enforceLimit();
    expect(fileOf(id).existsSync(), isFalse);
  });

  group('auto-download', () {
    /// Podcast with auto-download "always" of [max] episodes.
    Future<int> autoPodcast(String name, {int max = 1}) => db
        .into(db.podcasts)
        .insert(
          PodcastsCompanion.insert(
            feedUrl: 'https://example.com/$name',
            title: name,
            subscribedAt: now,
            autoDownloadMode: const Value(AutoDownloadMode.always),
            autoDownloadMaxEpisodes: Value(max),
          ),
        );

    test('an episode too large for the limit does not stop others', () async {
      await setLimit(1000);
      final a = await autoPodcast('a', max: 2);
      final b = await autoPodcast('b');
      await addEpisode(
        'big',
        podcast: a,
        pubDate: DateTime(2026, 9, 2),
        sizeBytes: 5000,
      );
      final small = await addEpisode(
        'small',
        podcast: a,
        pubDate: DateTime(2026, 9, 1),
        sizeBytes: 100,
      );
      final other = await addEpisode('other', podcast: b, sizeBytes: 100);
      expect(await service.autoDownload(), 2);
      expect(engine.active.keys, [small, other]);
    });

    test('waiting downloads count against the limit', () async {
      await setLimit(1000);
      final first = await addEpisode(
        '1',
        podcast: await autoPodcast('a'),
        sizeBytes: 700,
      );
      final second = await addEpisode(
        '2',
        podcast: await autoPodcast('b'),
        sizeBytes: 700,
      );
      await service.runMaintenance();
      await service.runMaintenance();
      expect(engine.active.keys, [first]);

      // Smaller than announced: now there is room for the second.
      await engine.finish(first, bytes: 200);
      await service.runMaintenance();
      expect(engine.active.keys, [second]);
    });

    test('removed by hand: comes back only by hand', () async {
      final id = await addEpisode('1', podcast: await autoPodcast('a'));
      await service.runMaintenance();
      await engine.finish(id);
      await service.removeByHand(id);
      expect(fileOf(id).existsSync(), isFalse);
      expect(await service.autoDownload(), 0);

      // By hand it is wanted again, also after a failure.
      await service.download(id);
      await engine.fail(id);
      expect(await service.autoDownload(), 1);

      // Canceled while waiting: the same.
      await service.removeByHand(id);
      expect(engine.canceled, [id]);
      expect(await row(id), isNull);
      expect(await service.autoDownload(), 0);
    });

    test('deleting a played one says nothing about hearing it anew', () async {
      final id = await addEpisode('1', podcast: await autoPodcast('a'));
      await downloaded(id);
      final playback = PlaybackRepository(db, () => now);
      await playback.markPlayed(id);
      await service.removeByHand(id);
      await playback.markUnplayed(id);
      expect(await service.autoDownload(), 1);
    });

    test('a started episode only if it waits in the target playlist', () async {
      final playlists = PlaylistRepository(db, () => now);
      final target = await playlists.create('Morgens');
      final podcast = await autoPodcast('a');
      final started = await addEpisode(
        '1',
        podcast: podcast,
        status: EpisodeStatus.inProgress,
      );
      expect(await service.autoDownload(), 0);
      // In another playlist: no.
      await playlists.add(await playlists.create('Andere'), started);
      await (db.update(db.podcasts)..where((p) => p.id.equals(podcast))).write(
        PodcastsCompanion(
          autoPlaylistId: Value(target),
          autoPlaylistName: const Value('Morgens'),
        ),
      );
      expect(await service.autoDownload(), 0);

      await playlists.add(target, started);
      expect(await service.autoDownload(), 1);
      expect(engine.active.keys, [started]);
    });

    test('heard outside its playlist: the download goes after 96 h', () async {
      final playlists = PlaylistRepository(db, () => now);
      final list = await playlists.create('Morgens');
      final id = await addEpisode('1');
      await playlists.add(list, id);
      await downloaded(id);
      await PlaybackRepository(
        db,
        () => now,
      ).markFinished(id, keepInPlaylist: true);
      now = now.add(DownloadService.deletePlayedAfter);
      await service.runMaintenance();
      expect(await row(id), isNull);
    });

    test('first downloads join the target playlist oldest first', () async {
      final playlists = PlaylistRepository(db, () => now);
      final target = await playlists.create('Morgens');
      final podcast = await autoPodcast('a', max: 3);
      await (db.update(db.podcasts)..where((p) => p.id.equals(podcast))).write(
        PodcastsCompanion(
          autoPlaylistId: Value(target),
          autoPlaylistName: const Value('Morgens'),
        ),
      );
      final ids = [
        for (var day = 1; day <= 5; day++)
          await addEpisode(
            '$day',
            podcast: podcast,
            pubDate: DateTime(2026, 9, day),
          ),
      ];
      expect(await service.autoDownload(), 3);
      expect([
        for (final e in await playlists.entries(target)) e.episode.id,
      ], ids.sublist(2));
    });

    test('provisional podcasts: no downloads, no auto-download', () async {
      await setPodcast(
        const PodcastsCompanion(
          provisional: Value(true),
          autoDownloadMode: Value(AutoDownloadMode.always),
        ),
      );
      final id = await addEpisode('1');
      expect(await service.autoDownload(), 0);
      await service.download(id);
      expect(engine.active, isEmpty);
      expect(await row(id), isNull);

      await setPodcast(const PodcastsCompanion(provisional: Value(false)));
      expect(await service.autoDownload(), 1);
    });

    test('off by default', () async {
      await addEpisode('1');
      expect(await service.autoDownload(), 0);
      expect(engine.active, isEmpty);
    });

    test('queues the newest unplayed episodes up to the maximum', () async {
      await setPodcast(
        const PodcastsCompanion(
          autoDownloadMode: Value(AutoDownloadMode.wifiOnly),
          autoDownloadMaxEpisodes: Value(2),
        ),
      );
      final oldest = await addEpisode('1', pubDate: DateTime(2026, 9, 1));
      final middle = await addEpisode('2', pubDate: DateTime(2026, 9, 2));
      final newest = await addEpisode('3', pubDate: DateTime(2026, 9, 3));
      await addEpisode(
        'played',
        status: EpisodeStatus.played,
        pubDate: DateTime(2026, 9, 4),
      );

      expect(await service.autoDownload(), 2);
      expect(engine.active.keys, unorderedEquals([newest, middle]));
      expect(engine.active[newest]!.wifiOnly, isTrue);
      expect(engine.active, isNot(contains(oldest)));

      // Already at the maximum → nothing more.
      expect(await service.autoDownload(), 0);
    });

    test('video episodes only over Wi-Fi, also with "always"', () async {
      await setPodcast(
        const PodcastsCompanion(
          autoDownloadMode: Value(AutoDownloadMode.always),
        ),
      );
      final audio = await addEpisode('a', pubDate: DateTime(2026, 9, 1));
      final video = await addEpisode(
        'v',
        pubDate: DateTime(2026, 9, 2),
        mimeType: 'video/mp4',
      );

      expect(await service.autoDownload(), 2);
      expect(engine.active[audio]!.wifiOnly, isFalse);
      expect(engine.active[video]!.wifiOnly, isTrue);
    });

    test('retries a failed episode, gives up after 3 failures', () async {
      await setPodcast(
        const PodcastsCompanion(
          autoDownloadMode: Value(AutoDownloadMode.always),
          autoDownloadMaxEpisodes: Value(1),
        ),
      );
      final older = await addEpisode('1', pubDate: DateTime(2026, 9, 1));
      final newest = await addEpisode('2', pubDate: DateTime(2026, 9, 2));

      expect(await service.autoDownload(), 1);
      for (
        var attempt = 1;
        attempt < DownloadService.maxAutoAttempts;
        attempt++
      ) {
        await engine.fail(newest);
        // Next maintenance: the newest episode again, not the older one.
        expect(await service.autoDownload(), 1);
        expect(engine.active.keys, [newest]);
      }
      await engine.fail(newest);
      expect(
        (await row(newest))!.failedAttempts,
        DownloadService.maxAutoAttempts,
      );

      // Given up (e.g. dead link): the next episode instead; ⚠ stays.
      expect(await service.autoDownload(), 1);
      expect(engine.active.keys, [older]);
      expect((await row(newest))!.state, DownloadState.failed);
    });

    test('serial podcast: the next episodes in listening order', () async {
      await setPodcast(
        const PodcastsCompanion(
          autoDownloadMode: Value(AutoDownloadMode.always),
          autoDownloadMaxEpisodes: Value(1),
          serial: Value(true),
        ),
      );
      await addEpisode('newest', pubDate: DateTime(2026, 9, 3));
      final first = await addEpisode('first', pubDate: DateTime(2026, 9, 1));
      expect(await service.autoDownload(), 1);
      expect(engine.active.keys, [first]);
    });

    test(
      'auto-downloads go into the podcast\'s playlist, even a deleted one',
      () async {
        final playlists = PlaylistRepository(db, () => now);
        final target = await playlists.create('Morgens');
        await setPodcast(
          PodcastsCompanion(
            autoDownloadMode: const Value(AutoDownloadMode.always),
            autoDownloadMaxEpisodes: const Value(1),
            autoPlaylistId: Value(target),
            autoPlaylistName: const Value('Morgens'),
          ),
        );
        Future<List<int>> itemsOf(int id) async => [
          for (final e in await playlists.entries(id)) e.episode.id,
        ];

        final first = await addEpisode('1', pubDate: DateTime(2026, 9, 1));
        await playlists.add(target, first); // already there: not twice
        expect(await service.autoDownload(), 1);
        expect(await itemsOf(target), [first]);

        // Renamed: followed, the stored name is updated.
        await playlists.rename(target, 'Früh');
        await engine.finish(first, bytes: 10);
        await (db.update(db.episodes)..where((e) => e.id.equals(first))).write(
          const EpisodesCompanion(status: Value(EpisodeStatus.played)),
        );
        final second = await addEpisode('2', pubDate: DateTime(2026, 9, 2));
        expect(await service.autoDownload(), 1);
        expect(await itemsOf(target), [first, second]);

        // Deleted: created again under the stored name.
        await playlists.delete(target);
        await engine.finish(second, bytes: 10);
        await (db.update(db.episodes)..where((e) => e.id.equals(second))).write(
          const EpisodesCompanion(status: Value(EpisodeStatus.played)),
        );
        final third = await addEpisode('3', pubDate: DateTime(2026, 9, 3));
        expect(await service.autoDownload(), 1);
        final recreated = (await playlists.playlists()).singleWhere(
          (p) => p.name == 'Früh',
        );
        expect(await itemsOf(recreated.id), [third]);
        final podcast = await (db.select(
          db.podcasts,
        )..where((p) => p.id.equals(podcastId))).getSingle();
        expect(podcast.autoPlaylistId, recreated.id);
      },
    );

    test(
      'a deleted playlist shared by two podcasts is created again once',
      () async {
        final playlists = PlaylistRepository(db, () => now);
        // Besides the default playlist.
        Future<List<Playlist>> morgens() async => [
          for (final p in await playlists.playlists())
            if (p.name == 'Morgens') p,
        ];
        final target = await playlists.create('Morgens');
        final otherPodcast = await db
            .into(db.podcasts)
            .insert(
              PodcastsCompanion.insert(
                feedUrl: 'https://example.com/feed2',
                title: 'Zweiter',
                subscribedAt: now,
              ),
            );
        final settings = PodcastsCompanion(
          autoDownloadMode: const Value(AutoDownloadMode.always),
          autoDownloadMaxEpisodes: const Value(1),
          autoPlaylistId: Value(target),
          autoPlaylistName: const Value('Morgens'),
        );
        await (db.update(db.podcasts)).write(settings); // both podcasts
        final a = await addEpisode('a', pubDate: DateTime(2026, 9, 1));
        final b = await addEpisode(
          'b',
          pubDate: DateTime(2026, 9, 1),
          podcast: otherPodcast,
        );
        await playlists.delete(target);

        expect(await service.autoDownload(), 2);
        final recreated = (await morgens()).single;
        expect(recreated.name, 'Morgens');
        expect([
          for (final e in await playlists.entries(recreated.id)) e.episode.id,
        ], unorderedEquals([a, b]));
        for (final p in await db.select(db.podcasts).get()) {
          expect(p.autoPlaylistId, recreated.id, reason: p.title);
        }

        // Concurrent calls (streaming refreshes) do not create it twice.
        await playlists.delete(recreated.id);
        final podcasts = await db.select(db.podcasts).get();
        final c = await addEpisode('c', pubDate: DateTime(2026, 9, 2));
        await Future.wait([
          for (final p in podcasts) service.addNewToPlaylist(p, [c]),
        ]);
        expect((await morgens()).single.name, 'Morgens');

        // An existing playlist with that name is reused.
        final mine = (await morgens()).single.id;
        await setPodcast(
          const PodcastsCompanion(autoPlaylistId: Value(999999)),
        );
        final podcast = await (db.select(
          db.podcasts,
        )..where((p) => p.id.equals(podcastId))).getSingle();
        await service.addNewToPlaylist(podcast, [a]);
        expect((await morgens()).single.id, mine);
        expect(
          (await (db.select(
            db.podcasts,
          )..where((p) => p.id.equals(podcastId))).getSingle()).autoPlaylistId,
          mine,
        );
      },
    );

    test(
      'streaming: new episodes only go to the playlist, no download',
      () async {
        final playlists = PlaylistRepository(db, () => now);
        final target = await playlists.create('Morgens');
        await setPodcast(
          PodcastsCompanion(
            autoPlaylistId: Value(target),
            autoPlaylistName: const Value('Morgens'),
          ),
        );
        final podcast = await (db.select(
          db.podcasts,
        )..where((p) => p.id.equals(podcastId))).getSingle();
        final a = await addEpisode('a', pubDate: DateTime(2026, 9, 1));
        final b = await addEpisode('b', pubDate: DateTime(2026, 9, 2));

        await service.addNewToPlaylist(podcast, [a, b]);
        await service.addNewToPlaylist(podcast, [a]); // already there
        expect(
          [for (final e in await playlists.entries(target)) e.episode.id],
          [a, b],
        );
        expect(engine.active, isEmpty);
        expect(await row(a), isNull);

        // A deleted playlist is created again under the stored name.
        await playlists.delete(target);
        await service.addNewToPlaylist(podcast, [b]);
        final recreated = (await playlists.playlists()).singleWhere(
          (p) => p.name == 'Morgens',
        );
        expect(
          [for (final e in await playlists.entries(recreated.id)) e.episode.id],
          [b],
        );
      },
    );

    test('downloaded by hand: also into the target playlist', () async {
      final playlists = PlaylistRepository(db, () => now);
      final target = await playlists.create('Morgens');
      Future<List<int>> items() async => [
        for (final e in await playlists.entries(target)) e.episode.id,
      ];
      final a = await addEpisode('a');
      final b = await addEpisode('b');
      final c = await addEpisode('c');

      // No target playlist: just the download.
      await service.downloadByHand(a);
      expect(engine.active.keys, [a]);
      expect(await items(), isEmpty);

      // Auto-download is off (issue 32).
      await setPodcast(
        PodcastsCompanion(
          autoPlaylistId: Value(target),
          autoPlaylistName: const Value('Morgens'),
        ),
      );
      await service.downloadByHand(b);
      await service.downloadByHand(b); // already there
      expect(engine.active.keys, unorderedEquals([a, b]));
      expect(await items(), [b]);

      // A plain download (whole playlist, retry) stays out.
      await service.download(c);
      expect(await items(), [b]);
    });

    test(
      'downloaded by hand: only selected themes join the playlist',
      () async {
        final playlists = PlaylistRepository(db, () => now);
        final target = await playlists.create('Morgens');
        await setPodcast(
          PodcastsCompanion(
            autoPlaylistId: Value(target),
            autoPlaylistName: const Value('Morgens'),
            autoDownloadThemes: const Value('["zum-thema"]'),
          ),
        );
        final wanted = await addEpisode('1');
        final other = await addEpisode('2');
        await (db.update(db.episodes)..where((e) => e.id.equals(wanted))).write(
          const EpisodesCompanion(theme: Value('zum-thema')),
        );

        await service.downloadByHand(wanted);
        await service.downloadByHand(other);
        expect(engine.active.keys, unorderedEquals([wanted, other]));
        expect(
          [for (final e in await playlists.entries(target)) e.episode.id],
          [wanted],
        );
      },
    );

    test('the download limit does not hold back the playlist; removed by hand '
        'stays removed (bug 2026-12-26)', () async {
      final playlists = PlaylistRepository(db, () => now);
      final target = await playlists.create('Morgens');
      await setPodcast(
        PodcastsCompanion(
          autoDownloadMode: const Value(AutoDownloadMode.always),
          autoDownloadMaxEpisodes: const Value(1),
          autoPlaylistId: Value(target),
          autoPlaylistName: const Value('Morgens'),
        ),
      );
      Future<Podcast> podcast() => (db.select(
        db.podcasts,
      )..where((p) => p.id.equals(podcastId))).getSingle();
      Future<List<int>> items() async => [
        for (final e in await playlists.entries(target)) e.episode.id,
      ];
      Future<void> played(int id) =>
          (db.update(db.episodes)..where((e) => e.id.equals(id))).write(
            const EpisodesCompanion(status: Value(EpisodeStatus.played)),
          );

      // Known before the playlist was chosen: joins when it is downloaded.
      final old = await addEpisode('1', pubDate: DateTime(2026, 9, 1));
      expect(await service.autoDownload(), 1);
      await engine.finish(old, bytes: 10);
      expect(await items(), [old]);

      // Two new ones arrive: both at once, although none is downloaded.
      final a = await addEpisode('2', pubDate: DateTime(2026, 9, 2));
      final b = await addEpisode('3', pubDate: DateTime(2026, 9, 3));
      await service.addNewToPlaylist(await podcast(), [a, b]);
      expect(await service.autoDownload(), 0);
      expect(await items(), [old, a, b]);

      // Removed by hand, downloaded later: not back in the playlist.
      await playlists.remove(target, b);
      await played(old);
      await setPodcast(
        const PodcastsCompanion(autoDownloadMaxEpisodes: Value(2)),
      );
      expect(await service.autoDownload(), 2);
      expect(engine.active.keys, unorderedEquals([a, b]));
      expect(await items(), [old, a]);
    });

    test('what comes next in the target playlist is downloaded first '
        '(user wish 2026-12-26)', () async {
      final playlists = PlaylistRepository(db, () => now);
      final target = await playlists.create('Morgens');
      final elsewhere = await playlists.create('Andere');
      await setPodcast(
        PodcastsCompanion(
          autoDownloadMode: const Value(AutoDownloadMode.always),
          autoDownloadMaxEpisodes: const Value(2),
          autoPlaylistId: Value(target),
          autoPlaylistName: const Value('Morgens'),
        ),
      );
      final ids = [
        for (var day = 1; day <= 5; day++)
          await addEpisode('$day', pubDate: DateTime(2026, 9, day)),
      ];
      // Another playlist does not matter; the order in the target one does.
      await playlists.add(elsewhere, ids[0]);
      await playlists.addAll(target, [ids[2], ids[1], ids[3]]);

      expect(await service.autoDownload(), 2);
      expect(engine.active.keys, unorderedEquals([ids[2], ids[1]]));

      // One more, then those outside the playlist: the newest first.
      await setPodcast(
        const PodcastsCompanion(autoDownloadMaxEpisodes: Value(4)),
      );
      expect(await service.autoDownload(), 2);
      expect(engine.active.keys, isNot(contains(ids[0])));
      expect(engine.active.keys, contains(ids[4]));
    });

    test('a deleted target playlist: the newest are downloaded', () async {
      await setPodcast(
        const PodcastsCompanion(
          autoDownloadMode: Value(AutoDownloadMode.always),
          autoDownloadMaxEpisodes: Value(1),
          autoPlaylistId: Value(999),
          autoPlaylistName: Value('Weg'),
        ),
      );
      await addEpisode('1', pubDate: DateTime(2026, 9, 1));
      final newest = await addEpisode('2', pubDate: DateTime(2026, 9, 2));
      expect(await service.autoDownload(), 1);
      expect(engine.active.keys, [newest]);
    });

    test('only selected themes are auto-downloaded', () async {
      await setPodcast(
        const PodcastsCompanion(
          autoDownloadMode: Value(AutoDownloadMode.always),
          autoDownloadMaxEpisodes: Value(2),
          autoDownloadThemes: Value('["zum-thema"]'),
        ),
      );
      Future<int> themed(String guid, String? theme, int day) async {
        final id = await addEpisode(guid, pubDate: DateTime(2026, 9, day));
        await (db.update(db.episodes)..where((e) => e.id.equals(id))).write(
          EpisodesCompanion(theme: Value(theme)),
        );
        return id;
      }

      final wanted1 = await themed('1', 'zum-thema', 1);
      final wanted2 = await themed('2', 'zum-thema', 2);
      final other = await themed('3', 'die-wrintheit', 3);
      final noTheme = await themed('4', null, 4);
      // A manual download of another theme does not count against the limit.
      await downloaded(other);

      expect(await service.autoDownload(), 2);
      expect(engine.active.keys, unorderedEquals([wanted1, wanted2]));
      expect(engine.active, isNot(contains(noTheme)));
    });

    test('an empty theme selection downloads nothing', () async {
      await setPodcast(
        const PodcastsCompanion(
          autoDownloadMode: Value(AutoDownloadMode.always),
          autoDownloadThemes: Value('[]'),
        ),
      );
      await addEpisode('1');
      expect(await service.autoDownload(), 0);
    });

    test('stops at the storage limit', () async {
      await db
          .into(db.settings)
          .insert(
            SettingsCompanion.insert(
              key: SettingsKeys.downloadLimitBytes,
              value: '1500',
            ),
          );
      final existing = await addEpisode('x');
      await downloaded(existing, bytes: 1500);
      await setPodcast(
        const PodcastsCompanion(
          autoDownloadMode: Value(AutoDownloadMode.always),
        ),
      );
      await addEpisode('1');
      expect(await service.autoDownload(), 0);
    });
  });

  group('reconcile', () {
    test('removes orphan files and repairs rows', () async {
      final kept = await addEpisode('kept');
      await downloaded(kept);

      // Orphan file (no row) and leftover of an interrupted download.
      File('${dir.path}/999.mp3').writeAsBytesSync(List.filled(500, 0));
      File('${dir.path}/tmp.part').writeAsBytesSync(List.filled(10, 0));

      // Row "done" whose file is gone.
      final gone = await addEpisode('gone');
      await downloaded(gone);
      fileOf(gone).deleteSync();

      // Row "running" but the engine forgot the task (app was killed).
      final stale = await addEpisode('stale');
      await service.download(stale);
      engine.active.remove(stale);

      // Still running for real → keep.
      final running = await addEpisode('running');
      await service.download(running);

      final freed = await service.reconcile();

      expect(freed, 510);
      expect(dir.listSync().map((f) => f.uri.pathSegments.last), ['$kept.mp3']);
      expect((await row(kept))!.state, DownloadState.done);
      expect(await row(gone), isNull);
      expect(await row(stale), isNull);
      expect((await row(running))!.state, DownloadState.queued);
    });

    test('keeps a row whose task is still being enqueued', () async {
      // The real engine first resolves redirects (network, seconds); the
      // engine does not know the task yet while the row already exists.
      final id = await addEpisode('1');
      engine.enqueueGate = Completer<void>();
      final pending = service.download(id);
      await pumpEventQueue();
      expect((await row(id))!.state, DownloadState.queued);
      expect(engine.active, isEmpty);

      await service.reconcile();
      expect((await row(id))!.state, DownloadState.queued);

      engine.enqueueGate!.complete();
      await pending;
      await engine.finish(id, bytes: 300);
      expect((await row(id))!.state, DownloadState.done);
      expect(fileOf(id).existsSync(), isTrue);
    });

    test('two downloads of the same episode at once enqueue it once', () async {
      final id = await addEpisode('1');
      engine.enqueueGate = Completer<void>();
      final first = service.download(id);
      final second = service.download(id); // e.g. auto-download + "all"
      await pumpEventQueue();
      engine.enqueueGate!.complete();
      await Future.wait([first, second]);
      expect(engine.enqueued, [id]);

      await service.download(id); // queued already: nothing
      expect(engine.enqueued, [id]);
    });

    group('partial files of the download package', () {
      const prefix = DownloadService.downloaderTempPrefix;
      late List<File> partials;
      late List<FileSystemEntity> others;

      setUp(() {
        partials = [
          File('${cacheDir.path}/${prefix}123456')
            ..writeAsBytesSync(List.filled(400, 0)),
          File('${supportDir.path}/$prefix-98765')
            ..writeAsBytesSync(List.filled(600, 0)),
        ];
        others = [
          File('${cacheDir.path}/other.tmp')..writeAsBytesSync([1]),
          File('${supportDir.path}/x$prefix')..writeAsBytesSync([1]),
          // Only plain files directly in the folder, never recursive.
          Directory('${supportDir.path}/${prefix}dir')..createSync(),
          File('${supportDir.path}/sub/${prefix}1')
            ..createSync(recursive: true),
        ];
      });

      test('are deleted when no download runs', () async {
        expect(await service.reconcile(), 1000);
        for (final f in partials) {
          expect(f.existsSync(), isFalse, reason: f.path);
        }
        for (final e in others) {
          expect(e.existsSync(), isTrue, reason: e.path);
        }
      });

      test('are kept while a download runs or is being enqueued', () async {
        final id = await addEpisode('1');
        engine.enqueueGate = Completer<void>();
        final pending = service.download(id);
        await pumpEventQueue();
        expect(await service.reconcile(), 0); // being enqueued

        engine.enqueueGate!.complete();
        await pending;
        expect(engine.active, contains(id));
        expect(await service.reconcile(), 0); // running
        for (final f in partials) {
          expect(f.existsSync(), isTrue, reason: f.path);
        }

        await engine.finish(id);
        expect(await service.reconcile(), 1000);
      });
    });

    test('a completed file whose event was missed becomes "done"', () async {
      final id = await addEpisode('1');
      await service.download(id);
      engine.active.remove(id);
      fileOf(id).writeAsBytesSync(List.filled(700, 0));

      await service.reconcile();
      final done = (await row(id))!;
      expect(done.state, DownloadState.done);
      expect(done.sizeBytes, 700);
    });
  });

  test('cancelAll stops every running download', () async {
    final a = await addEpisode('a');
    final b = await addEpisode('b');
    await service.download(a);
    await service.download(b);
    await service.cancelAll();
    expect(engine.canceled, unorderedEquals([a, b]));
    expect(engine.active, isEmpty);
  });

  test(
    'deleteForPodcast cancels and deletes everything of a podcast',
    () async {
      final done = await addEpisode('done');
      await downloaded(done);
      final running = await addEpisode('running');
      await service.download(running);

      await service.deleteForPodcast(podcastId);

      expect(engine.canceled, [running]);
      expect(await db.select(db.downloads).get(), isEmpty);
      expect(dir.listSync(), isEmpty);
    },
  );

  test('maintenance runs everything and reports freed bytes', () async {
    final played = await addEpisode(
      'p',
      status: EpisodeStatus.played,
      playedAt: now.subtract(const Duration(days: 5)),
    );
    await downloadedEarlier(played, bytes: 3000);
    await setPodcast(
      const PodcastsCompanion(autoDownloadMode: Value(AutoDownloadMode.always)),
    );
    await addEpisode('new');

    final result = await service.runMaintenance();
    expect(result.freedBytes, 3000);
    expect(result.queued, 1);
  });

  test('progress is published while downloading', () async {
    final id = await addEpisode('1');
    await service.download(id);
    final updates = <Map<int, double>>[];
    final sub = service.progress.listen(updates.add);
    await Future<void>.delayed(Duration.zero);
    await engine.finish(id);
    await sub.cancel();
    expect(updates.any((m) => m[id] == 0.5), isTrue);
    expect(updates.last, isEmpty);
  });
}
