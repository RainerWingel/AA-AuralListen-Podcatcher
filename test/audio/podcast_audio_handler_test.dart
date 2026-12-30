import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:ui' show Locale;

import 'package:aapodcastguru/audio/auto_sleep_timer.dart';
import 'package:aapodcastguru/audio/car_browser.dart';
import 'package:aapodcastguru/audio/player_engine.dart';
import 'package:aapodcastguru/audio/podcast_audio_handler.dart';
import 'package:aapodcastguru/audio/sleep_timer.dart';
import 'package:aapodcastguru/audio/stream_check.dart';
import 'package:aapodcastguru/data/bookmark_repository.dart';
import 'package:aapodcastguru/data/car_repository.dart';
import 'package:aapodcastguru/data/db/app_database.dart';
import 'package:aapodcastguru/data/playback_repository.dart';
import 'package:aapodcastguru/data/playlist_repository.dart';
import 'package:aapodcastguru/data/settings_keys.dart';
import 'package:aapodcastguru/data/settings_repository.dart';
import 'package:aapodcastguru/l10n/app_localizations.dart';
import 'package:audio_service/audio_service.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_player_engine.dart';

void main() {
  late AppDatabase db;
  late FakePlayerEngine engine;
  late SettingsRepository settings;
  late PlaylistRepository playlists;
  late PodcastAudioHandler handler;
  late int podcastId;
  late int episodeId;
  final now = DateTime.utc(2026, 9, 27, 12);

  Future<Episode> episode([int? id]) => (db.select(
    db.episodes,
  )..where((e) => e.id.equals(id ?? episodeId))).getSingle();

  Future<int> addEpisode(String guid, {int positionMs = 0}) => db
      .into(db.episodes)
      .insert(
        EpisodesCompanion.insert(
          podcastId: podcastId,
          guid: guid,
          title: 'Folge $guid',
          audioUrl: 'https://example.com/$guid.mp3',
          positionMs: Value(positionMs),
          status: Value(
            positionMs > 0
                ? EpisodeStatus.inProgress
                : EpisodeStatus.newEpisode,
          ),
          addedAt: now,
        ),
      );

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    engine = FakePlayerEngine();
    settings = SettingsRepository(db);
    playlists = PlaylistRepository(db, () => now);
    handler = PodcastAudioHandler(
      engine: engine,
      playback: PlaybackRepository(db, () => now),
      settings: settings,
      playlists: playlists,
      stopAfterPause: const Duration(milliseconds: 50),
    );
    podcastId = await db
        .into(db.podcasts)
        .insert(
          PodcastsCompanion.insert(
            feedUrl: 'https://example.com/feed',
            title: 'Testpodcast',
            imageUrl: const Value('https://example.com/cover.jpg'),
            subscribedAt: now,
          ),
        );
    episodeId = await addEpisode('1', positionMs: 60000);
  });

  tearDown(() async {
    await handler.dispose();
    await db.close();
  });

  test('plays an episode from its saved position minus 3 s', () async {
    await handler.playEpisode(episodeId);

    expect(engine.loadedUri, Uri.parse('https://example.com/1.mp3'));
    expect(engine.loadedAt, const Duration(seconds: 57));
    expect(engine.calls, containsAllInOrder(['load', 'play']));
    expect(handler.playbackState.value.playing, isTrue);

    final item = handler.mediaItem.value!;
    expect(item.title, 'Folge 1');
    expect(item.album, 'Testpodcast');
    expect(item.artUri, Uri.parse('https://example.com/cover.jpg'));
    expect(await settings.getInt(SettingsKeys.lastEpisodeId), episodeId);
  });

  test('plays the downloaded file instead of streaming', () async {
    await handler.dispose();
    engine = FakePlayerEngine();
    handler = PodcastAudioHandler(
      engine: engine,
      playback: PlaybackRepository(db, () => now),
      settings: settings,
      localAudioFile: (id) async =>
          id == episodeId ? File('/data/episodes/$id.mp3') : null,
    );
    await handler.playEpisode(episodeId);
    expect(engine.loadedUri, Uri.file('/data/episodes/$episodeId.mp3'));
  });

  test('only an episode played to the end goes into the history', () async {
    final finished = <int>[];
    await handler.dispose();
    engine = FakePlayerEngine();
    handler = PodcastAudioHandler(
      engine: engine,
      playback: PlaybackRepository(db, () => now),
      settings: settings,
      onFinished: (id) async => finished.add(id),
    );
    await handler.playEpisode(episodeId);
    await handler.pause();
    expect(finished, isEmpty);
    await handler.play();
    engine.complete();
    await pumpEventQueue();
    expect(finished, [episodeId]);
  });

  test('a provisional podcast stores nothing while playing', () async {
    final finished = <int>[];
    await handler.dispose();
    engine = FakePlayerEngine();
    handler = PodcastAudioHandler(
      engine: engine,
      playback: PlaybackRepository(db, () => now),
      settings: settings,
      onFinished: (id) async => finished.add(id),
    );
    await (db.update(db.podcasts)..where((p) => p.id.equals(podcastId))).write(
      const PodcastsCompanion(provisional: Value(true)),
    );
    final fresh = await addEpisode('2');
    final before = await episode(fresh);

    await handler.playEpisode(fresh);
    engine.emitPosition(const Duration(seconds: 40));
    await handler.pause();
    await handler.setBoost(6, forPodcastOnly: true);
    await handler.setBoost(3, forPodcastOnly: false);
    await handler.play();
    engine.complete();
    await pumpEventQueue();

    final after = await episode(fresh);
    expect(after.positionMs, before.positionMs);
    expect(after.status, EpisodeStatus.newEpisode);
    expect(after.durationMs, before.durationMs);
    expect(finished, isEmpty);
    expect(await settings.get(SettingsKeys.lastEpisodeId), isNull);
    expect(await settings.get(SettingsKeys.boostDb), isNull);
    final podcast = await (db.select(
      db.podcasts,
    )..where((p) => p.id.equals(podcastId))).getSingle();
    expect(podcast.boostDb, isNull);
    // The boost is still applied for now.
    expect(engine.boostDb, 3);
  });

  test('"heard" for the 🔥 from 90 %, still in progress', () async {
    final fresh = await addEpisode('2');
    await handler.playEpisode(fresh);
    engine.emitPosition(const Duration(minutes: 8, seconds: 50));
    await handler.pause();
    expect((await episode(fresh)).finishedListening, isFalse);

    await handler.play();
    engine.emitPosition(const Duration(minutes: 9));
    await handler.pause();
    final e = await episode(fresh);
    expect(e.finishedListening, isTrue);
    expect(e.status, EpisodeStatus.inProgress); // not "played"
  });

  test('stores the duration reported by the player', () async {
    await handler.playEpisode(episodeId);
    expect(
      (await episode()).durationMs,
      const Duration(minutes: 10).inMilliseconds,
    );
  });

  group('VBR MP3 whose length the player only estimates', () {
    Future<void> setFeed(Duration duration, {String? mime}) =>
        (db.update(db.episodes)..where((e) => e.id.equals(episodeId))).write(
          EpisodesCompanion(
            durationMs: Value(duration.inMilliseconds),
            audioMimeType: Value(mime),
          ),
        );

    test('loads again with exact seeking, also after a pause', () async {
      // Real case: 13:17 file, ExoPlayer guesses 46 min from 32 kbit/s
      // silence at the start, so a resume at 10:00 played from ~2:50.
      await setFeed(const Duration(minutes: 13, seconds: 17));
      engine
        ..fakeDuration = const Duration(minutes: 13, seconds: 17)
        ..estimatedDuration = const Duration(minutes: 46, seconds: 19);

      final durations = <Duration?>[];
      final sub = handler.mediaItem.listen((i) => durations.add(i?.duration));
      addTearDown(sub.cancel);
      await handler.playEpisode(episodeId);
      expect(engine.exactLoads, [false, true]);
      expect(engine.loadedAt, const Duration(seconds: 57));
      // The estimate is neither stored nor shown.
      expect(
        (await episode()).durationMs,
        const Duration(minutes: 13, seconds: 17).inMilliseconds,
      );
      expect(
        durations,
        isNot(contains(const Duration(minutes: 46, seconds: 19))),
      );

      // A long pause releases the player; Play loads exactly again.
      engine.emitPosition(const Duration(minutes: 10));
      await handler.pause();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      await handler.play();
      expect(engine.exactLoads, [false, true, false, true]);
      // Resume after a stop: 3 s before the saved place, as always.
      expect(engine.loadedAt, const Duration(minutes: 9, seconds: 57));
    });

    test('feed length out of date (file replaced): the real length counts, '
        'a file without VBR header is loaded normally again', () async {
      // Real case 2026-10-15 (Sternenkraft): the podcaster replaced the file
      // (83 min) but the feed still says 13:17. Normal load: right length;
      // exact load: no length at all.
      await setFeed(const Duration(minutes: 13, seconds: 17));
      engine
        ..estimatedDuration = const Duration(minutes: 83, seconds: 45)
        ..exactLoadsHaveNoDuration = true;
      final durations = <Duration?>[];
      final sub = handler.mediaItem.listen((i) => durations.add(i?.duration));
      addTearDown(sub.cancel);

      await handler.playEpisode(episodeId);
      expect(engine.exactLoads, [false, true, false]);
      expect(
        (await episode()).durationMs,
        const Duration(minutes: 83, seconds: 45).inMilliseconds,
      );
      expect(durations.last, const Duration(minutes: 83, seconds: 45));
      // Position beyond the old feed length is shown as it is.
      engine.emitPosition(const Duration(minutes: 14));
      expect(handler.position, const Duration(minutes: 14));
    });

    test('exact load that differs from the feed: the feed is wrong', () async {
      await setFeed(const Duration(minutes: 13, seconds: 17));
      engine
        ..fakeDuration = const Duration(minutes: 20)
        ..estimatedDuration = const Duration(minutes: 46);
      await handler.playEpisode(episodeId);
      expect(engine.exactLoads, [false, true]);
      expect(
        (await episode()).durationMs,
        const Duration(minutes: 20).inMilliseconds,
      );
    });

    test(
      'small differences (e.g. inserted ads) keep the normal load',
      () async {
        await setFeed(const Duration(minutes: 10));
        engine.estimatedDuration = const Duration(minutes: 10, seconds: 50);
        await handler.playEpisode(episodeId);
        expect(engine.exactLoads, [false]);
      },
    );

    test('only MP3 files are loaded again', () async {
      await setFeed(const Duration(minutes: 13), mime: 'audio/mp4');
      engine.estimatedDuration = const Duration(minutes: 46);
      await handler.playEpisode(episodeId);
      expect(engine.exactLoads, [false]);
    });

    group('downloaded', () {
      setUp(() async {
        await handler.dispose();
        engine = FakePlayerEngine();
        handler = PodcastAudioHandler(
          engine: engine,
          playback: PlaybackRepository(db, () => now),
          settings: settings,
          localAudioFile: (id) async => File('/data/episodes/$id.mp3'),
        );
      });

      test('loaded exactly right away, also without a feed length', () async {
        // Real case 2026-11-08 (Sternenkraft): no length in the feed, the
        // player guessed 11:18 for a file of about 16 minutes.
        engine
          ..fakeDuration = const Duration(minutes: 15, seconds: 33)
          ..estimatedDuration = const Duration(minutes: 11, seconds: 18);
        await handler.playEpisode(episodeId);
        expect(engine.exactLoads, [true]);
        expect(engine.loadedAt, const Duration(seconds: 57));
        expect(
          (await episode()).durationMs,
          const Duration(minutes: 15, seconds: 33).inMilliseconds,
        );
        expect(
          handler.mediaItem.value!.duration,
          const Duration(minutes: 15, seconds: 33),
        );
      });

      test('without VBR header: loaded normally again', () async {
        engine
          ..exactLoadsHaveNoDuration = true
          ..estimatedDuration = const Duration(minutes: 12);
        await handler.playEpisode(episodeId);
        expect(engine.exactLoads, [true, false]);
        expect(
          (await episode()).durationMs,
          const Duration(minutes: 12).inMilliseconds,
        );
      });

      test('other formats load normally', () async {
        await setFeed(const Duration(minutes: 13), mime: 'audio/mp4');
        await handler.playEpisode(episodeId);
        expect(engine.exactLoads, [false]);
      });
    });

    test('a stream without feed length keeps the normal load', () async {
      // Nothing to compare with; seeking ahead would download everything.
      engine.estimatedDuration = const Duration(minutes: 11, seconds: 18);
      await handler.playEpisode(episodeId);
      expect(engine.exactLoads, [false]);
    });
  });

  group('stream the server builds anew per request (inserted ads)', () {
    Future<Podcast> podcast() => (db.select(
      db.podcasts,
    )..where((p) => p.id.equals(podcastId))).getSingle();

    Future<void> reloadAfterLongPause() async {
      await handler.pause();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      await handler.play();
    }

    test('a reload with another length warns and marks the podcast', () async {
      final problems = <PlaybackProblem>[];
      final sub = handler.problems.listen(problems.add);
      addTearDown(sub.cancel);

      await handler.playEpisode(episodeId);
      // Same file again (a few frames do not count).
      engine.fakeDuration = const Duration(minutes: 10, seconds: 1);
      await reloadAfterLongPause();
      expect(problems, isEmpty);
      expect((await podcast()).streamVaries, isFalse);

      // Other ads this time: 30 s longer.
      engine.fakeDuration = const Duration(minutes: 10, seconds: 31);
      await reloadAfterLongPause();
      expect(problems, [PlaybackProblem.streamChanged]);
      expect((await podcast()).streamVaries, isTrue);
    });

    test('marked podcast: one download tip per streamed episode', () async {
      await (db.update(db.podcasts)..where((p) => p.id.equals(podcastId)))
          .write(const PodcastsCompanion(streamVaries: Value(true)));
      final problems = <PlaybackProblem>[];
      final sub = handler.problems.listen(problems.add);
      addTearDown(sub.cancel);

      await handler.playEpisode(episodeId);
      await reloadAfterLongPause();
      expect(problems, [PlaybackProblem.streamVaries]);
    });

    test('downloaded files are not checked', () async {
      await handler.dispose();
      engine = FakePlayerEngine();
      handler = PodcastAudioHandler(
        engine: engine,
        playback: PlaybackRepository(db, () => now),
        settings: settings,
        localAudioFile: (id) async => File('/data/episodes/$id.mp3'),
        stopAfterPause: const Duration(milliseconds: 50),
      );
      await (db.update(db.podcasts)..where((p) => p.id.equals(podcastId)))
          .write(const PodcastsCompanion(streamVaries: Value(true)));
      final problems = <PlaybackProblem>[];
      final sub = handler.problems.listen(problems.add);
      addTearDown(sub.cancel);

      await handler.playEpisode(episodeId);
      engine.fakeDuration = const Duration(minutes: 11);
      await reloadAfterLongPause();
      expect(problems, isEmpty);
    });
  });

  test('playback speed: stored, applied on every load, reported', () async {
    await handler.playEpisode(episodeId);
    expect(engine.speed, 1);

    await handler.setSpeed(1.5);
    expect(engine.speed, 1.5);
    expect(handler.playbackState.value.speed, 1.5);
    expect(await settings.getDouble(SettingsKeys.playbackSpeed), 1.5);

    // A new player (app restart) picks the stored speed up when loading.
    await handler.dispose();
    engine = FakePlayerEngine();
    handler = PodcastAudioHandler(
      engine: engine,
      playback: PlaybackRepository(db, () => now),
      settings: settings,
    );
    await handler.playEpisode(episodeId);
    expect(engine.speed, 1.5);
  });

  test('a custom speed is applied and remembered, an offered one only '
      'applied', () async {
    await handler.playEpisode(episodeId);
    await handler.setCustomSpeed(4.3, forPodcastOnly: false);
    expect(engine.speed, 4.3);
    expect(await settings.getDouble(SettingsKeys.playbackSpeed), 4.3);
    expect(await settings.get(SettingsKeys.customSpeeds), '4.3');

    await handler.setCustomSpeed(1.5, forPodcastOnly: false);
    expect(engine.speed, 1.5);
    expect(await settings.get(SettingsKeys.customSpeeds), '4.3');

    await handler.setCustomSpeed(1.25, forPodcastOnly: false);
    expect(await settings.get(SettingsKeys.customSpeeds), '4.3,1.25');
    // Above 2 nothing is offered, so 3 is kept like any other own value.
    await handler.setCustomSpeed(3, forPodcastOnly: false);
    expect(await settings.get(SettingsKeys.customSpeeds), '4.3,1.25,3.0');
  });

  group('playback speed "only for this podcast"', () {
    Future<Podcast> podcast(int id) =>
        (db.select(db.podcasts)..where((p) => p.id.equals(id))).getSingle();

    /// An episode of a second podcast.
    Future<({int podcastId, int episodeId})> otherPodcast() async {
      final id = await db
          .into(db.podcasts)
          .insert(
            PodcastsCompanion.insert(
              feedUrl: 'https://example.com/other',
              title: 'Anderer',
              subscribedAt: now,
            ),
          );
      final episode = await db
          .into(db.episodes)
          .insert(
            EpisodesCompanion.insert(
              podcastId: id,
              guid: 'o1',
              title: 'Andere Folge',
              audioUrl: 'https://example.com/o1.mp3',
              addedAt: now,
            ),
          );
      return (podcastId: id, episodeId: episode);
    }

    test('stored for the podcast, the global speed stays', () async {
      final other = await otherPodcast();
      await settings.set(SettingsKeys.playbackSpeed, '1.2');
      await handler.playEpisode(episodeId);
      expect(engine.speed, 1.2);

      // Switch on: the shown (global) value becomes the podcast's own.
      await handler.setSpeedChoice(1.2, forPodcastOnly: true);
      expect((await podcast(podcastId)).speed, 1.2);
      // Choosing with the switch on: only this podcast.
      await handler.setSpeedChoice(2, forPodcastOnly: true);
      expect(engine.speed, 2);
      expect(handler.playbackState.value.speed, 2);
      expect((await podcast(podcastId)).speed, 2);
      expect(await settings.getDouble(SettingsKeys.playbackSpeed), 1.2);

      // Another podcast plays at the global speed; coming back: its own.
      await handler.playEpisode(other.episodeId);
      expect(engine.speed, 1.2);
      await handler.playEpisode(episodeId);
      expect(engine.speed, 2);
    });

    test('choosing globally removes the podcast\'s own speed', () async {
      await handler.playEpisode(episodeId);
      await handler.setSpeedChoice(2, forPodcastOnly: true);

      await handler.setSpeedChoice(1.5, forPodcastOnly: false);
      expect((await podcast(podcastId)).speed, isNull);
      expect(await settings.getDouble(SettingsKeys.playbackSpeed), 1.5);
      expect(engine.speed, 1.5);
    });

    test('switch off: back to the global speed', () async {
      await settings.set(SettingsKeys.playbackSpeed, '1.2');
      await handler.playEpisode(episodeId);
      await handler.setSpeedChoice(2, forPodcastOnly: true);
      expect(engine.speed, 2);

      await handler.clearPodcastSpeed();
      expect((await podcast(podcastId)).speed, isNull);
      expect(engine.speed, 1.2);
      expect(handler.speed, 1.2);
    });

    test('the system\'s speed change follows the current setting', () async {
      await handler.playEpisode(episodeId);
      await handler.setSpeedChoice(1.5, forPodcastOnly: true);
      await handler.setSpeed(2); // e.g. from the notification
      expect((await podcast(podcastId)).speed, 2);
      expect(await settings.getDouble(SettingsKeys.playbackSpeed), isNull);

      await handler.clearPodcastSpeed();
      await handler.setSpeed(1.2);
      expect((await podcast(podcastId)).speed, isNull);
      expect(await settings.getDouble(SettingsKeys.playbackSpeed), 1.2);
    });

    test('a provisional podcast never gets its own speed', () async {
      await (db.update(db.podcasts)..where((p) => p.id.equals(podcastId)))
          .write(const PodcastsCompanion(provisional: Value(true)));
      await handler.playEpisode(episodeId);
      await handler.setSpeedChoice(2, forPodcastOnly: true);
      expect((await podcast(podcastId)).speed, isNull);
      expect(engine.speed, 2); // applies for now
    });
  });

  test('saves the position at most every 5 s and on pause', () async {
    final fresh = await addEpisode('2');
    await handler.playEpisode(fresh);

    engine.emitPosition(const Duration(seconds: 3));
    await pumpEventQueue();
    expect((await episode(fresh)).positionMs, 0);

    engine.emitPosition(const Duration(seconds: 6));
    await pumpEventQueue();
    var saved = await episode(fresh);
    expect(saved.positionMs, 6000);
    // Position is kept, but under 15 s the episode is still new.
    expect(saved.status, EpisodeStatus.newEpisode);

    engine.emitPosition(const Duration(seconds: 14));
    await handler.pause();
    saved = await episode(fresh);
    expect((saved.positionMs, saved.status), (14000, EpisodeStatus.newEpisode));

    await handler.play();
    engine.emitPosition(const Duration(seconds: 15));
    await handler.pause();
    expect((await episode(fresh)).status, EpisodeStatus.inProgress);

    // Seeking back to the start does not make it new again.
    await handler.play();
    engine.emitPosition(Duration.zero);
    await handler.pause();
    saved = await episode(fresh);
    expect((saved.positionMs, saved.status), (0, EpisodeStatus.inProgress));
  });

  test('only the end of the file marks as played (no 98 % rule)', () async {
    await handler.playEpisode(episodeId);

    // 98.3 % – but more than the 3 s end tolerance before the end.
    engine.emitPosition(const Duration(minutes: 9, seconds: 50));
    await handler.pause();
    await pumpEventQueue();
    var e = await episode();
    expect(e.status, EpisodeStatus.inProgress);
    expect(
      e.positionMs,
      const Duration(minutes: 9, seconds: 50).inMilliseconds,
    );

    await handler.play();
    engine.complete();
    await pumpEventQueue();
    e = await episode();
    expect(e.status, EpisodeStatus.played);
    expect(e.playedAt!.isAtSameMomentAs(now), isTrue);
    expect(e.positionMs, 0);
  });

  group('marked as played elsewhere while it is the current episode', () {
    late PlaybackRepository playback;
    late DateTime clockNow;
    final finished = <int>[];

    setUp(() async {
      clockNow = now;
      playback = PlaybackRepository(db, () => clockNow);
      finished.clear();
      await handler.dispose();
      engine = FakePlayerEngine();
      handler = PodcastAudioHandler(
        engine: engine,
        playback: playback,
        settings: settings,
        playlists: playlists,
        onFinished: (id) async => finished.add(id),
      );
    });

    test('stops and shows the end; stays played', () async {
      final list = await playlists.create('Liste');
      final next = await addEpisode('2');
      await playlists.add(list, episodeId);
      await playlists.add(list, next);
      await handler.playEpisode(episodeId, playlistId: list);
      engine.emitPosition(const Duration(minutes: 3));
      await pumpEventQueue();

      await playback.markPlayed(episodeId);
      await pumpEventQueue();

      expect(engine.calls.last, 'stop');
      expect(handler.playbackState.value.playing, isFalse);
      expect(handler.position, const Duration(minutes: 10));
      // No later position save turns it back into "in progress".
      engine.emitPosition(const Duration(minutes: 3, seconds: 10));
      await pumpEventQueue();
      final e = await episode();
      expect(e.status, EpisodeStatus.played);
      // Not "played to the end": no history, the playlist does not go on.
      expect(finished, isEmpty);
      expect(handler.currentEpisodeId, episodeId);

      // Play starts it over.
      await handler.play();
      expect(engine.loadedAt, Duration.zero);
    });

    test('also while paused, and for a replay of a played one', () async {
      await handler.playEpisode(episodeId);
      await handler.pause();
      await playback.markPlayed(episodeId);
      await pumpEventQueue();
      expect(handler.position, const Duration(minutes: 10));

      // Replay (still "played" under 15 s), marked again: a new playedAt.
      clockNow = clockNow.add(const Duration(minutes: 1));
      await handler.play();
      engine.emitPosition(const Duration(seconds: 5));
      await pumpEventQueue();
      expect(handler.playbackState.value.playing, isTrue);
      await playback.markPlayed(episodeId);
      await pumpEventQueue();
      expect(handler.playbackState.value.playing, isFalse);
      expect(handler.position, const Duration(minutes: 10));
    });

    test('another episode marked as played changes nothing', () async {
      final other = await addEpisode('2');
      await handler.playEpisode(episodeId);
      await playback.markPlayed(other);
      await pumpEventQueue();
      expect(handler.playbackState.value.playing, isTrue);
    });
  });

  test('completion marks as played and unloads; play again restarts', () async {
    await handler.playEpisode(episodeId);
    engine.complete();
    await pumpEventQueue();

    expect((await episode()).status, EpisodeStatus.played);
    expect(engine.calls.last, 'stop');
    expect(
      handler.playbackState.value.processingState,
      AudioProcessingState.idle,
    );
    // The player keeps showing the end (10 min), not 0:00.
    expect(handler.position, const Duration(minutes: 10));

    await handler.play();
    expect(engine.loadedAt, Duration.zero);
    // Under 15 s a replay does not count: still played.
    engine.emitPosition(const Duration(seconds: 10));
    await handler.pause();
    var e = await episode();
    expect((e.status, e.positionMs), (EpisodeStatus.played, 0));
    expect(e.playedAt, isNotNull);

    engine.emitPosition(const Duration(seconds: 15));
    await handler.pause();
    e = await episode();
    expect((e.status, e.positionMs), (EpisodeStatus.inProgress, 15000));
    expect(e.playedAt, isNull);
  });

  test(
    'a new play under 15 s starts at 0:00, from 15 s on 3 s earlier',
    () async {
      final fresh = await addEpisode('2');
      await handler.playEpisode(fresh);
      engine.emitPosition(const Duration(seconds: 12));
      await handler.stop();
      expect((await episode(fresh)).positionMs, 12000);
      expect(handler.position, const Duration(seconds: 12));

      await handler.playEpisode(episodeId);
      await handler.playEpisode(fresh);
      expect(engine.loadedAt, Duration.zero);

      engine.emitPosition(const Duration(seconds: 20));
      await handler.stop();
      await handler.playEpisode(episodeId);
      await handler.playEpisode(fresh);
      expect(engine.loadedAt, const Duration(seconds: 17));
    },
  );

  test('a replay under 15 s that is interrupted continues exactly', () async {
    await PlaybackRepository(db, () => now).markPlayed(episodeId);
    await handler.playEpisode(episodeId);
    engine.emitPosition(const Duration(seconds: 10));
    await pumpEventQueue();
    engine.emitError();
    await pumpEventQueue();
    expect(engine.loadedAt, const Duration(seconds: 10));
    expect((await episode()).status, EpisodeStatus.played);
  });

  test('skips −15 s / +30 s within bounds', () async {
    await handler.playEpisode(episodeId); // starts at 57 s
    await handler.rewind();
    expect(handler.position, const Duration(seconds: 42));
    await handler.fastForward();
    expect(handler.position, const Duration(seconds: 72));

    engine.emitPosition(const Duration(seconds: 5));
    await handler.rewind();
    expect(handler.position, Duration.zero);

    engine.emitPosition(const Duration(minutes: 9, seconds: 50));
    await handler.fastForward();
    expect(handler.position, const Duration(minutes: 10));
  });

  group('holding a skip button scans the position', () {
    Future<void> wait(int ms) =>
        Future<void>.delayed(Duration(milliseconds: ms));

    test('plays on from exactly there, nothing is loaded meanwhile', () async {
      await handler.playEpisode(episodeId); // 57 s, playing
      final loadsBefore = engine.exactLoads.length;

      await handler.startScan(forward: true);
      expect(handler.isScanning, isTrue);
      expect(engine.calls.last, 'stop'); // unloaded, not just paused
      await wait(370);
      // About every 100 ms 15 s: clearly beyond the +30 s of a tap
      // (57 s + 30 s = 87 s).
      final scanned = handler.position;
      expect(scanned, greaterThan(const Duration(seconds: 95)));
      // No load, seek or play while scanning.
      expect(engine.exactLoads.length, loadsBefore);
      expect(engine.calls.where((c) => c == 'seek'), isEmpty);
      expect(engine.state.playing, isFalse);

      await handler.stopScan();
      expect(handler.isScanning, isFalse);
      // Stored once, then played again from exactly this place.
      final stopped = handler.position;
      expect((await episode()).positionMs, stopped.inMilliseconds);
      expect(engine.loadedAt, stopped);
      expect(engine.state.playing, isTrue);
      expect(stopped, greaterThanOrEqualTo(scanned));
    });

    test('was paused before: stays paused, the place is kept', () async {
      await handler.playEpisode(episodeId);
      await handler.pause();
      engine.emitPosition(const Duration(minutes: 8));
      await handler.startScan(forward: false);
      await wait(250);
      await handler.stopScan();

      expect(engine.state.playing, isFalse);
      final e = await episode();
      expect(e.positionMs, lessThan(const Duration(minutes: 8).inMilliseconds));
      expect(handler.position, Duration(milliseconds: e.positionMs));
      // Play then starts exactly at the scanned place.
      await handler.play();
      expect(engine.loadedAt, handler.position);
    });

    test(
      'stays within the episode: 0:00 … one second before the end',
      () async {
        await handler.playEpisode(episodeId);
        await handler.startScan(forward: false);
        await wait(700);
        expect(handler.position, Duration.zero);
        await handler.stopScan();

        await handler.startScan(forward: true);
        await wait(4500); // 40 steps of 15 s reach the 10-minute end
        expect(handler.position, const Duration(minutes: 9, seconds: 59));
        await handler.stopScan();
        // Does not end the episode.
        expect((await episode()).status, isNot(EpisodeStatus.played));
      },
    );

    test('play during a scan ends it and plays from there', () async {
      await handler.playEpisode(episodeId);
      await handler.startScan(forward: true);
      await wait(250);
      await handler.play();
      expect(handler.isScanning, isFalse);
      expect(engine.state.playing, isTrue);
      expect(engine.loadedAt, isNot(const Duration(seconds: 57)));
    });

    test('a provisional podcast stores nothing, plays on from there', () async {
      await (db.update(db.podcasts)..where((p) => p.id.equals(podcastId)))
          .write(const PodcastsCompanion(provisional: Value(true)));
      final before = await episode();
      await handler.playEpisode(episodeId);
      await handler.startScan(forward: true);
      await wait(250);
      final scanned = handler.position;
      await handler.stopScan();
      expect((await episode()).positionMs, before.positionMs);
      // Bug 2026-11-12: it started over at the stored position (0:00).
      expect(engine.loadedAt, scanned);
      expect(engine.state.playing, isTrue);
    });
  });

  group('provisional podcast: the place lives in memory only', () {
    setUp(
      () => (db.update(db.podcasts)..where((p) => p.id.equals(podcastId)))
          .write(const PodcastsCompanion(provisional: Value(true))),
    );

    test('a seek while unloaded is where play starts', () async {
      await handler.playEpisode(episodeId);
      await handler.stop();
      await handler.seek(const Duration(minutes: 4));
      await handler.play();
      expect(engine.loadedAt, const Duration(minutes: 4));
      expect((await episode()).positionMs, 60000); // untouched
    });

    test('after a long pause it resumes, not from the start', () async {
      await handler.playEpisode(episodeId);
      engine.emitPosition(const Duration(minutes: 3));
      await handler.stop();
      await handler.play();
      expect(
        engine.loadedAt,
        const Duration(minutes: 3) - PodcastAudioHandler.resumeRewind,
      );
    });

    test('a start position is used without being stored', () async {
      await handler.playEpisode(episodeId, startAt: const Duration(minutes: 2));
      expect(engine.loadedAt, const Duration(minutes: 2));
      expect((await episode()).positionMs, 60000);
    });
  });

  test('a long pause stops the player', () async {
    await handler.playEpisode(episodeId);
    await handler.pause();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(engine.calls.last, 'stop');

    // Resuming loads again from the saved position.
    await handler.play();
    expect(engine.calls.where((c) => c == 'load'), hasLength(2));
  });

  group('boost', () {
    test('uses the global default, podcast override wins', () async {
      await settings.set(SettingsKeys.boostDb, '6');
      await handler.playEpisode(episodeId);
      expect(engine.boostDb, 6);

      await handler.setBoost(9, forPodcastOnly: true);
      expect(engine.boostDb, 9);
      final podcast = await db.select(db.podcasts).getSingle();
      expect(podcast.boostDb, 9);
      expect(await settings.getDouble(SettingsKeys.boostDb), 6);
    });

    test('global change removes the podcast override', () async {
      await handler.playEpisode(episodeId);
      await handler.setBoost(9, forPodcastOnly: true);
      await handler.setBoost(3, forPodcastOnly: false);

      expect(engine.boostDb, 3);
      expect((await db.select(db.podcasts).getSingle()).boostDb, isNull);
      expect(await settings.getDouble(SettingsKeys.boostDb), 3);
    });
  });

  test('clearing the podcast boost falls back to the global value', () async {
    await settings.set(SettingsKeys.boostDb, '3');
    await handler.playEpisode(episodeId);
    await handler.setBoost(12, forPodcastOnly: true);
    await handler.clearPodcastBoost();

    expect(engine.boostDb, 3);
    expect((await db.select(db.podcasts).getSingle()).boostDb, isNull);
  });

  test('restores the last episode without loading audio', () async {
    await settings.set(SettingsKeys.lastEpisodeId, '$episodeId');
    await handler.restoreLastEpisode();

    expect(handler.mediaItem.value!.title, 'Folge 1');
    expect(engine.calls, isEmpty);
    expect(handler.playbackState.value.playing, isFalse);
  });

  test('a finished last episode shows its end after an app start', () async {
    await (db.update(db.episodes)..where((e) => e.id.equals(episodeId))).write(
      const EpisodesCompanion(
        status: Value(EpisodeStatus.played),
        positionMs: Value(0),
        durationMs: Value(600000),
      ),
    );
    await settings.set(SettingsKeys.lastEpisodeId, '$episodeId');
    await handler.restoreLastEpisode();
    expect(handler.position, const Duration(minutes: 10));

    // Play starts it over.
    await handler.play();
    expect(engine.loadedAt, Duration.zero);
  });

  // Regression: after a phone restart the player showed 0:00 instead of the
  // saved position until play was pressed.
  group('before audio is loaded (after app start)', () {
    setUp(() async {
      await settings.set(SettingsKeys.lastEpisodeId, '$episodeId');
      await handler.restoreLastEpisode(); // saved position: 60 s
    });

    test('shows the saved position', () async {
      expect(handler.position, const Duration(seconds: 60));
      expect(await handler.positionStream.first, const Duration(seconds: 60));
      expect(
        handler.playbackState.value.updatePosition,
        const Duration(seconds: 60),
      );
    });

    test('skip buttons move and store the position without loading', () async {
      await handler.fastForward();
      expect(handler.position, const Duration(seconds: 90));
      await handler.rewind();
      await handler.rewind();
      expect(handler.position, const Duration(seconds: 60));
      expect(engine.calls, isEmpty);
      expect((await episode()).positionMs, 60000);
    });

    test('after an explicit seek, play starts exactly there', () async {
      await handler.seek(const Duration(seconds: 120));
      await handler.play();
      expect(engine.loadedAt, const Duration(seconds: 120));
    });

    test('without a seek, play resumes 3 s earlier', () async {
      await handler.play();
      expect(engine.loadedAt, const Duration(seconds: 57));
    });
  });

  test('keeps showing the position after the pause timeout', () async {
    await handler.playEpisode(episodeId);
    engine.emitPosition(const Duration(seconds: 200));
    await handler.pause();
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(engine.calls.last, 'stop');
    expect(handler.position, const Duration(seconds: 200));
  });

  // Regression: switching episodes while playing left the play button on
  // "play" (and pressing it did nothing) until the user seeked.
  test('switching episodes while playing reports "playing"', () async {
    final other = await addEpisode('2');
    await handler.playEpisode(episodeId);
    expect(handler.playbackState.value.playing, isTrue);

    await handler.playEpisode(other);
    expect(handler.playbackState.value.playing, isTrue);
    expect(handler.playbackState.value.controls, contains(MediaControl.pause));

    await handler.pause();
    expect(handler.playbackState.value.playing, isFalse);
    await handler.play();
    expect(handler.playbackState.value.playing, isTrue);
  });

  test(
    'startAt (bookmark) starts exactly there, also for played episodes',
    () async {
      await PlaybackRepository(db, () => now).markPlayed(episodeId);
      await handler.playEpisode(
        episodeId,
        startAt: const Duration(seconds: 42),
      );
      expect(engine.loadedAt, const Duration(seconds: 42));
      expect((await episode()).status, EpisodeStatus.inProgress);

      // Same episode already loaded → just seek.
      await handler.playEpisode(
        episodeId,
        startAt: const Duration(seconds: 99),
      );
      expect(handler.position, const Duration(seconds: 99));
      expect(engine.calls.where((c) => c == 'load'), hasLength(1));
    },
  );

  test('resetAfterRestore forgets the current episode and shows the '
      'restored last episode', () async {
    await handler.playEpisode(episodeId);
    final other = await addEpisode('2');
    // As if a backup was restored whose last episode is "other".
    await settings.set(SettingsKeys.lastEpisodeId, '$other');

    await handler.resetAfterRestore();
    expect(handler.currentEpisodeId, other);
    expect(handler.mediaItem.value!.title, 'Folge 2');
    expect(handler.playbackState.value.playing, isFalse);
    expect(engine.calls.last, 'stop');
  });

  test('switching episodes saves the old position first', () async {
    final other = await addEpisode('2');
    await handler.playEpisode(episodeId);
    engine.emitPosition(const Duration(seconds: 100));
    await handler.playEpisode(other);

    expect((await episode()).positionMs, 100000);
    expect(handler.mediaItem.value!.title, 'Folge 2');
  });

  test('dispose ends every stream it owns (no leaks)', () async {
    await handler.playEpisode(episodeId);
    final done = <String>[];
    handler.positionStream.listen(null, onDone: () => done.add('position'));
    handler.chapterSkips
        .watch(episodeId)
        .listen(null, onDone: () => done.add('skips'));
    await pumpEventQueue();

    await handler.dispose();
    await pumpEventQueue();
    expect(done, unorderedEquals(['position', 'skips']));
  });

  group('sleep timer (in memory)', () {
    Future<void> ms(int n) => Future<void>.delayed(Duration(milliseconds: n));

    setUp(() async {
      await handler.dispose();
      engine = FakePlayerEngine();
      handler = PodcastAudioHandler(
        engine: engine,
        playback: PlaybackRepository(db, () => now),
        settings: settings,
        playlists: playlists,
        sleepFadeDuration: const Duration(milliseconds: 40),
      );
    });

    test('fades out, plays the last part silently, pauses', () async {
      await handler.playEpisode(episodeId);
      handler.setSleepTimer(const SleepTimerAfter(Duration(milliseconds: 150)));
      await ms(80);
      expect(engine.volumes, isEmpty, reason: 'no fade before the end');

      await ms(50); // inside the last 40 ms
      expect(engine.volume, lessThan(1));
      expect(handler.playbackState.value.playing, isTrue);

      await ms(80);
      expect(handler.playbackState.value.playing, isFalse);
      // Lower and lower down to 0 – the last part plays silently.
      for (var i = 1; i < engine.volumes.length; i++) {
        expect(engine.volumes[i], lessThanOrEqualTo(engine.volumes[i - 1]));
      }
      expect(engine.volumes.last, 0);
      expect(
        engine.calls.indexOf('volume zero'),
        lessThan(engine.calls.lastIndexOf('pause')),
      );
    });

    test(
      'full volume only returns with the next Play (no loud blip)',
      () async {
        await handler.playEpisode(episodeId);
        handler.setSleepTimer(
          const SleepTimerAfter(Duration(milliseconds: 60)),
        );
        await ms(120);
        expect(handler.playbackState.value.playing, isFalse);
        await ms(50); // after the pause the volume stays down
        // Not exactly 0: the silent tail is only ~2 ms here, so on a busy
        // computer the last fade step can come just before it.
        expect(engine.volume, closeTo(0, 0.001));

        await handler.play();
        expect(engine.volume, 1);
        expect(
          engine.calls.lastIndexOf('volume full'),
          lessThan(engine.calls.lastIndexOf('play')),
          reason: 'raised right before playing, never while paused',
        );
      },
    );

    test('the fade follows hearing, not a straight line', () {
      double db(double v) => 20 * log(v) / ln10;
      const vol = PodcastAudioHandler.sleepFadeVolume;
      expect(vol(1), 1);
      expect(vol(0), 0);
      // Clearly quieter early on: a quarter into the fade already −7 dB …
      expect(db(vol(0.75)), lessThan(-7));
      // … and evenly on towards silence (roughly equal dB steps).
      expect(db(vol(0.5)), closeTo(-18, 0.5));
      expect(db(vol(0.25)), closeTo(-36, 0.5));
      for (var s = 0.0; s < 1; s += 0.05) {
        expect(vol(s), lessThanOrEqualTo(vol(s + 0.05)));
      }
    });

    test(
      'pausing during the fade stays quiet; Play continues the fade',
      () async {
        await handler.playEpisode(episodeId);
        handler.setSleepTimer(
          const SleepTimerAfter(Duration(milliseconds: 60)),
        );
        await ms(35);
        final level = engine.volume;
        expect(level, lessThan(1));
        await handler.pause();
        expect(engine.volume, level);
        expect(handler.sleepTimerState.isActive, isTrue);

        final before = engine.volumes.length;
        await handler.play();
        // Straight back to the fade level, never up to full in between.
        expect(engine.volumes.skip(before), everyElement(lessThan(1)));
        await ms(60);
        expect(handler.playbackState.value.playing, isFalse);
        expect(engine.volume, closeTo(0, 0.001));
      },
    );

    group('stale timer (nothing played for an hour)', () {
      setUp(() async {
        await handler.dispose();
        engine = FakePlayerEngine();
        handler = PodcastAudioHandler(
          engine: engine,
          playback: PlaybackRepository(db, () => now),
          settings: settings,
          playlists: playlists,
          sleepFadeDuration: const Duration(milliseconds: 40),
          sleepIdleExpiry: const Duration(milliseconds: 80),
        );
      });

      test('is dropped when playback stood still too long', () async {
        await handler.playEpisode(episodeId);
        handler.setSleepTimer(const SleepTimerAfter(Duration(minutes: 30)));
        await handler.pause();
        await ms(120);

        // Shown as off at once, and Play really drops it.
        expect(handler.sleepTimerState.isActive, isFalse);
        await handler.play();
        expect(handler.sleepTimerState.isActive, isFalse);
        await ms(60);
        expect(handler.playbackState.value.playing, isTrue);
      });

      test('"until the end of the episode" is dropped as well', () async {
        await handler.playEpisode(episodeId);
        handler.setSleepTimer(const SleepTimerAtEpisodeEnd());
        await handler.pause();
        await ms(120);

        await handler.play();
        expect(handler.sleepTimerState.isActive, isFalse);
      });

      test('a short pause keeps the timer', () async {
        await handler.playEpisode(episodeId);
        handler.setSleepTimer(const SleepTimerAfter(Duration(minutes: 30)));
        await handler.pause();
        await ms(30);

        expect(handler.sleepTimerState.isActive, isTrue);
        await handler.play();
        expect(handler.sleepTimerState.isActive, isTrue);
      });

      test('a timer set while paused gets a fresh idle clock', () async {
        await handler.playEpisode(episodeId);
        await handler.pause();
        await ms(120);
        handler.setSleepTimer(const SleepTimerAfter(Duration(minutes: 30)));

        expect(handler.sleepTimerState.isActive, isTrue);
        await handler.play();
        expect(handler.sleepTimerState.isActive, isTrue);
      });
    });

    test('"Aus" during the fade restores the volume', () async {
      await handler.playEpisode(episodeId);
      handler.setSleepTimer(const SleepTimerAfter(Duration(milliseconds: 60)));
      await ms(35);
      handler.setSleepTimer(const SleepTimerOff());
      expect(engine.volume, 1);
      await ms(60);
      expect(handler.playbackState.value.playing, isTrue);
      expect(engine.volume, 1);
    });

    test('pauses after the chosen playing time, then is off', () async {
      await handler.playEpisode(episodeId);
      handler.setSleepTimer(const SleepTimerAfter(Duration(milliseconds: 60)));
      expect(handler.sleepTimerState.isActive, isTrue);
      await ms(120);
      expect(handler.playbackState.value.playing, isFalse);
      expect(handler.sleepTimerState.isActive, isFalse);
    });

    test('paused time does not count', () async {
      await handler.playEpisode(episodeId);
      handler.setSleepTimer(const SleepTimerAfter(Duration(milliseconds: 150)));
      await ms(50);
      await handler.pause();
      final left = handler.sleepTimerState.remaining!;
      await ms(200); // longer than the whole timer
      expect(handler.sleepTimerState.remaining, left);
      expect(handler.sleepTimerState.isActive, isTrue);

      await handler.play();
      await ms(30);
      expect(handler.playbackState.value.playing, isTrue);
      await ms(200);
      expect(handler.playbackState.value.playing, isFalse);
      expect(handler.sleepTimerState.isActive, isFalse);
    });

    test('"Aus" cancels a running timer', () async {
      await handler.playEpisode(episodeId);
      handler.setSleepTimer(const SleepTimerAfter(Duration(milliseconds: 40)));
      handler.setSleepTimer(const SleepTimerOff());
      await ms(100);
      expect(handler.playbackState.value.playing, isTrue);
    });

    test('end of episode: played, but the playlist does not go on', () async {
      final playlistId = (await db.select(db.playlists).getSingle()).id;
      final ep2 = await addEpisode('2');
      await playlists.add(playlistId, episodeId);
      await playlists.add(playlistId, ep2);
      await handler.playEpisode(episodeId, playlistId: playlistId);
      handler.setSleepTimer(const SleepTimerAtEpisodeEnd());

      engine.complete();
      await pumpEventQueue();

      expect((await episode()).status, EpisodeStatus.played);
      expect(handler.currentEpisodeId, episodeId);
      expect(handler.playbackState.value.playing, isFalse);
      expect(handler.sleepTimerState.isActive, isFalse);
    });

    test('dispose ends the sleep timer stream', () async {
      var done = false;
      handler.sleepTimerStream.listen(null, onDone: () => done = true);
      await pumpEventQueue();
      await handler.dispose();
      await pumpEventQueue();
      expect(done, isTrue);
    });
  });

  group('auto sleep timer (Optionen → Auto-Sleep-Timer)', () {
    late DateTime clock;
    late bool inCar;
    late List<SleepTimer> started;

    // The chosen length (the remaining time already runs while playing).
    Duration? minutes() => switch (handler.sleepTimerState.timer) {
      SleepTimerAfter(:final duration) => duration,
      _ => null,
    };

    Future<void> configure(AutoSleepSchedule schedule) =>
        settings.set(SettingsKeys.autoSleep, schedule.encode());

    final daily = AutoSleepSchedule(
      mode: AutoSleepMode.daily,
      timer: const SleepTimerAfter(Duration(minutes: 45)),
    );

    setUp(() async {
      await handler.dispose();
      engine = FakePlayerEngine();
      clock = DateTime(2026, 11, 12, 23); // a Thursday, inside 22:00–04:00
      inCar = false;
      started = [];
      handler = PodcastAudioHandler(
        engine: engine,
        playback: PlaybackRepository(db, () => now),
        settings: settings,
        playlists: playlists,
        carConnected: () async => inCar,
        now: () => clock,
      );
      handler.autoSleepStarts.listen(started.add);
      await configure(daily);
    });

    test('Play in the app inside the window starts the timer', () async {
      await handler.playEpisode(episodeId, fromApp: true);
      expect(minutes(), const Duration(minutes: 45));
      await pumpEventQueue();
      expect(started, hasLength(1));
    });

    test('"Bis Ende der Folge" as duration', () async {
      await configure(daily.copyWith(timer: const SleepTimerAtEpisodeEnd()));
      await handler.playEpisode(episodeId, fromApp: true);
      expect(handler.sleepTimerState.timer, isA<SleepTimerAtEpisodeEnd>());
    });

    test('outside the window nothing happens', () async {
      clock = DateTime(2026, 11, 12, 4); // the end itself no longer counts
      await handler.playEpisode(episodeId, fromApp: true);
      expect(handler.sleepTimerState.isActive, isFalse);
      await pumpEventQueue();
      expect(started, isEmpty);
    });

    test('mode "Aus" never starts it', () async {
      await configure(daily.copyWith(mode: AutoSleepMode.off));
      await handler.playEpisode(episodeId, fromApp: true);
      expect(handler.sleepTimerState.isActive, isFalse);
    });

    test(
      'notification, lock screen, Bluetooth (play without fromApp)',
      () async {
        await handler.playEpisode(episodeId);
        expect(handler.sleepTimerState.isActive, isFalse);
        await handler.pause();
        await handler.play();
        expect(handler.sleepTimerState.isActive, isFalse);
      },
    );

    test('never from Android Auto', () async {
      await handler.playFromMediaId('$episodeId');
      expect(handler.playbackState.value.playing, isTrue);
      expect(handler.sleepTimerState.isActive, isFalse);
    });

    test('never while the phone is connected to the car', () async {
      inCar = true;
      await handler.playEpisode(episodeId, fromApp: true);
      expect(handler.playbackState.value.playing, isTrue);
      expect(handler.sleepTimerState.isActive, isFalse);
    });

    test('a timer set by hand stays as it is', () async {
      await handler.playEpisode(episodeId);
      handler.setSleepTimer(const SleepTimerAfter(Duration(minutes: 5)));
      await handler.pause();
      await handler.play(fromApp: true);
      expect(minutes(), const Duration(minutes: 5));
      await pumpEventQueue();
      expect(started, isEmpty);
    });

    test('a playlist going on is no new Play', () async {
      final list = await playlists.create('Liste');
      final ep2 = await addEpisode('2');
      await playlists.add(list, episodeId);
      await playlists.add(list, ep2);
      await handler.playEpisode(episodeId, playlistId: list);
      engine.complete();
      await pumpEventQueue();
      expect(handler.currentEpisodeId, ep2);
      expect(handler.sleepTimerState.isActive, isFalse);
    });

    test('switched off: not again this night, but the next', () async {
      await handler.playEpisode(episodeId, fromApp: true);
      handler.setSleepTimer(const SleepTimerOff());
      await handler.pause();

      clock = DateTime(2026, 11, 13, 2); // same night, after midnight
      await handler.play(fromApp: true);
      expect(handler.sleepTimerState.isActive, isFalse);

      await handler.pause();
      clock = DateTime(2026, 11, 13, 22, 30); // the next night
      await handler.play(fromApp: true);
      expect(handler.sleepTimerState.isActive, isTrue);
    });

    test(
      'switched off: overlapping windows (old data) are one night',
      () async {
        // Thursday 20:00–06:00 runs into Friday 00:00–05:00.
        await configure(
          AutoSleepSchedule(mode: AutoSleepMode.weekdays)
              .withDay(
                DateTime.thursday - 1,
                const AutoSleepWindow(start: 20 * 60, end: 6 * 60),
              )
              .withDay(
                DateTime.friday - 1,
                const AutoSleepWindow(start: 0, end: 5 * 60),
              ),
        );
        await handler.playEpisode(episodeId, fromApp: true); // Thu 23:00
        handler.setSleepTimer(const SleepTimerOff());
        for (final at in [
          DateTime(2026, 11, 13, 1),
          DateTime(2026, 11, 13, 5),
        ]) {
          await handler.pause();
          clock = at;
          await handler.play(fromApp: true);
          expect(handler.sleepTimerState.isActive, isFalse, reason: '$at');
        }
      },
    );

    test('"Abbrechen" in the info box counts as switched off', () async {
      await handler.playEpisode(episodeId, fromApp: true);
      handler.cancelAutoSleepTimer();
      expect(handler.sleepTimerState.isActive, isFalse);
      await handler.pause();
      await handler.play(fromApp: true);
      expect(handler.sleepTimerState.isActive, isFalse);
    });

    test('"Abbrechen" leaves a timer chosen by hand alone', () async {
      await handler.playEpisode(episodeId, fromApp: true);
      handler.setSleepTimer(const SleepTimerAfter(Duration(minutes: 5)));
      handler.cancelAutoSleepTimer();
      expect(minutes(), const Duration(minutes: 5));
    });

    test('after it ran out, the next Play starts it again', () async {
      await configure(daily.copyWith(timer: const SleepTimerAtEpisodeEnd()));
      await handler.playEpisode(episodeId, fromApp: true);
      engine.complete();
      await pumpEventQueue();
      expect(handler.sleepTimerState.isActive, isFalse);

      await handler.play(fromApp: true);
      expect(handler.sleepTimerState.isActive, isTrue);
    });

    test('per weekday: a day switched off starts nothing', () async {
      final weekly = AutoSleepSchedule(mode: AutoSleepMode.weekdays);
      // Thursday off: Thursday 23:00 and the night into Friday stay quiet.
      await configure(
        weekly.withDay(
          DateTime.thursday - 1,
          AutoSleepWindow.standard.copyWith(enabled: false),
        ),
      );
      await handler.playEpisode(episodeId, fromApp: true);
      expect(handler.sleepTimerState.isActive, isFalse);

      await handler.pause();
      clock = DateTime(2026, 11, 13, 22); // Friday night is on
      await handler.play(fromApp: true);
      expect(handler.sleepTimerState.isActive, isTrue);
    });

    test('dispose ends the start stream', () async {
      var done = false;
      handler.autoSleepStarts.listen(null, onDone: () => done = true);
      await handler.dispose();
      await pumpEventQueue();
      expect(done, isTrue);
    });
  });

  group('hang detection', () {
    const tick = Duration(milliseconds: 20);
    late List<PlaybackProblem> problems;

    setUp(() async {
      await handler.dispose();
      engine = FakePlayerEngine();
      handler = PodcastAudioHandler(
        engine: engine,
        playback: PlaybackRepository(db, () => now),
        settings: settings,
        playlists: playlists,
        stallCheckInterval: tick,
        recoveryRetryDelay: tick,
      );
      problems = [];
      handler.problems.listen(problems.add);
    });

    Future<void> wait(int ticks) =>
        Future<void>.delayed(tick * ticks + const Duration(milliseconds: 5));

    int loads() => engine.calls.where((c) => c == 'load').length;

    test('the watchdog only runs while playing', () async {
      expect(handler.watchdogActive, isFalse);
      await handler.playEpisode(episodeId);
      expect(handler.watchdogActive, isTrue);
      await handler.pause();
      expect(handler.watchdogActive, isFalse);
    });

    test('no reload while the position moves', () async {
      await handler.playEpisode(episodeId);
      for (var i = 1; i <= 8; i++) {
        engine.emitPosition(Duration(minutes: 1, seconds: i));
        await wait(1);
      }
      expect(loads(), 1);
    });

    test('a hang reloads exactly at the current position', () async {
      await handler.playEpisode(episodeId);
      engine.emitPosition(const Duration(minutes: 2));
      await wait(HangTicks.detect);

      expect(loads(), 2);
      expect(engine.loadedAt, const Duration(minutes: 2));
      expect(handler.playbackState.value.playing, isTrue);
      expect((await episode()).positionMs, 2 * 60000);
      expect(problems, isEmpty);
    });

    test('standing on a too short length while playing is neither end nor '
        'hang', () async {
      // Bug 2026-11-08: just_audio caps the position at a length that was
      // estimated too short while the audio goes on; the hang detection
      // took that for the end and started the next playlist episode.
      await handler.playEpisode(episodeId);
      engine.emitPosition(const Duration(minutes: 10)); // = reported length
      await wait(HangTicks.detect + 2);

      expect(loads(), 1);
      expect((await episode()).status, isNot(EpisodeStatus.played));
      expect(handler.currentEpisodeId, episodeId);
      expect(handler.playbackState.value.playing, isTrue);
      expect(problems, isEmpty);

      // The player's own end still counts.
      engine.complete();
      await pumpEventQueue();
      expect((await episode()).status, EpisodeStatus.played);
    });

    test('without network: retries, then stops and tells the user', () async {
      await handler.playEpisode(episodeId);
      engine.emitPosition(const Duration(minutes: 2));
      engine.failLoads = true;
      await wait(HangTicks.detect + PodcastAudioHandler.maxRecoveries + 3);

      expect(loads(), 1 + PodcastAudioHandler.maxRecoveries);
      expect(problems, [PlaybackProblem.stalled]);
      expect(handler.playbackState.value.playing, isFalse);
      expect(handler.position, const Duration(minutes: 2));
      expect((await episode()).positionMs, 2 * 60000);

      // Nothing keeps running afterwards.
      await wait(5);
      expect(loads(), 1 + PodcastAudioHandler.maxRecoveries);
    });

    test('pausing ends a pending retry', () async {
      await handler.playEpisode(episodeId);
      engine.emitPosition(const Duration(minutes: 2));
      engine.failLoads = true;
      // Pause right after the first failed reload, while a retry is pending.
      while (loads() < 2) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      await handler.pause();
      await wait(5);
      expect(loads(), 2);
      expect(problems, isEmpty);
    });

    test('player error while playing: fresh load at the same spot', () async {
      await handler.playEpisode(episodeId);
      engine.emitPosition(const Duration(minutes: 7));
      engine.emitError();
      await pumpEventQueue();

      // Not the half-dead just_audio player: stopped and loaded anew.
      expect(engine.calls.sublist(engine.calls.length - 3), [
        'stop',
        'load',
        'play',
      ]);
      expect(engine.loadedAt, const Duration(minutes: 7));
      expect(handler.playbackState.value.playing, isTrue);
      expect((await episode()).positionMs, 7 * 60000);
      expect(problems, isEmpty);

      // The position display runs again.
      final seen = <Duration>[];
      final sub = handler.positionStream.listen(seen.add);
      engine.emitPosition(const Duration(minutes: 7, seconds: 1));
      await pumpEventQueue();
      await sub.cancel();
      expect(seen.last, const Duration(minutes: 7, seconds: 1));
    });

    test('error in the background: resumes where it really was', () async {
      await handler.playEpisode(episodeId);
      // Background playback: positions stream in, but just_audio's own
      // position after the error is its last state change (start).
      engine.emitPosition(const Duration(minutes: 4, seconds: 22));
      engine.staleAfterError = const Duration(seconds: 57);
      engine.emitError();
      await pumpEventQueue();

      expect(engine.loadedAt, const Duration(minutes: 4, seconds: 22));
      expect((await episode()).positionMs, (4 * 60 + 22) * 1000);
    });

    test(
      'player error while offline: retries until the network is back',
      () async {
        await handler.playEpisode(episodeId);
        engine.emitPosition(const Duration(minutes: 7));
        engine.failLoads = true;
        engine.emitError();
        await wait(1);
        expect(handler.playbackState.value.playing, isFalse);
        expect(handler.position, const Duration(minutes: 7));

        engine.failLoads = false; // network back
        await wait(2);
        expect(handler.playbackState.value.playing, isTrue);
        expect(engine.loadedAt, const Duration(minutes: 7));
        expect(problems, isEmpty);
      },
    );

    test('player error while paused: reload only on the next Play', () async {
      await handler.playEpisode(episodeId);
      engine.emitPosition(const Duration(minutes: 7));
      await handler.pause();
      final before = loads();
      engine.emitError();
      await wait(3);
      expect(loads(), before);

      await handler.play();
      expect(loads(), before + 1);
      expect(engine.loadedAt, const Duration(minutes: 7));
      expect(handler.playbackState.value.playing, isTrue);
    });

    test('Play during a pending reload does not start a second load', () async {
      await handler.playEpisode(episodeId);
      engine.emitPosition(const Duration(minutes: 7));
      engine.loadDelay = const Duration(milliseconds: 80);
      engine.emitError(); // starts the reload (slow network)
      await Future<void>.delayed(const Duration(milliseconds: 10));
      final before = loads();
      await handler.play(); // user taps Play meanwhile
      await wait(3);
      expect(loads(), before);
      expect(handler.playbackState.value.playing, isTrue);
    });

    test('an episode that cannot be loaded reports it, never throws', () async {
      engine.failLoads = true;
      await handler.playEpisode(episodeId);
      await pumpEventQueue();
      expect(problems, [PlaybackProblem.loadFailed]);
      expect(handler.playbackState.value.playing, isFalse);
      expect(handler.watchdogActive, isFalse);
    });
  });

  group('error kinds (docs/playback.md)', () {
    const tick = Duration(milliseconds: 20);
    late List<PlaybackProblem> problems;
    late List<int> deleted;
    late StreamCheck serverSays;
    late int checks;
    late bool hasDownload;

    setUp(() async {
      await handler.dispose();
      engine = FakePlayerEngine();
      deleted = [];
      serverSays = StreamCheck.offline;
      checks = 0;
      hasDownload = false;
      handler = PodcastAudioHandler(
        engine: engine,
        playback: PlaybackRepository(db, () => now),
        settings: settings,
        playlists: playlists,
        stallCheckInterval: tick,
        recoveryRetryDelay: tick,
        localAudioFile: (id) async => hasDownload && !deleted.contains(id)
            ? File('/data/episodes/$id.mp3')
            : null,
        deleteDownload: (id) async => deleted.add(id),
        checkStream: (uri) async {
          checks++;
          return serverSays;
        },
      );
      problems = [];
      handler.problems.listen(problems.add);
    });

    int loads() => engine.calls.where((c) => c == 'load').length;
    final stream = Uri.parse('https://example.com/1.mp3');

    test('broken download: deleted, then streamed right away', () async {
      hasDownload = true;
      engine.failFileLoads = true;
      await handler.playEpisode(episodeId);
      await pumpEventQueue();

      expect(deleted, [episodeId]);
      expect(engine.loadedUri, stream);
      expect(handler.playbackState.value.playing, isTrue);
      expect(problems, [PlaybackProblem.brokenDownload]);
      expect(checks, 0, reason: 'a local file never asks the server');
    });

    test('download breaks during playback: streamed from there', () async {
      hasDownload = true;
      await handler.playEpisode(episodeId);
      engine.emitPosition(const Duration(minutes: 5));
      engine.emitError();
      await pumpEventQueue();

      expect(deleted, [episodeId]);
      expect(engine.loadedUri, stream);
      expect(engine.loadedAt, const Duration(minutes: 5));
      expect(problems, [PlaybackProblem.brokenDownload]);
    });

    test('episode gone at the provider: no retries, clear message', () async {
      serverSays = StreamCheck.gone;
      engine.failLoads = true;
      await handler.playEpisode(episodeId);
      await Future<void>.delayed(tick * 5);

      expect(problems, [PlaybackProblem.episodeGone]);
      expect(loads(), 1);
      expect(handler.playbackState.value.playing, isFalse);
    });

    test('episode disappears during playback: stops, no retries', () async {
      await handler.playEpisode(episodeId);
      engine.emitPosition(const Duration(minutes: 5));
      serverSays = StreamCheck.gone;
      engine.failLoads = true;
      engine.emitError();
      await Future<void>.delayed(tick * 5);

      expect(problems, [PlaybackProblem.episodeGone]);
      expect(loads(), 1);
      expect(handler.position, const Duration(minutes: 5));
    });

    test('decoder error: unplayable format, no retries', () async {
      engine
        ..failLoads = true
        ..loadErrorKind = EngineErrorKind.renderer;
      await handler.playEpisode(episodeId);
      await Future<void>.delayed(tick * 5);

      expect(problems, [PlaybackProblem.unsupportedFormat]);
      expect(loads(), 1);
    });

    test('server fine but loading fails twice: unplayable format', () async {
      serverSays = StreamCheck.reachable;
      engine.failLoads = true;
      await handler.playEpisode(episodeId);
      await pumpEventQueue();

      expect(loads(), 2, reason: 'one more try in case it was a hiccup');
      expect(problems, [PlaybackProblem.unsupportedFormat]);
    });

    test('server fine, hiccup on the retry: plays', () async {
      serverSays = StreamCheck.reachable;
      engine.failNextLoads = 1; // the extra try succeeds
      await handler.playEpisode(episodeId);
      await pumpEventQueue();

      expect(loads(), 2);
      expect(handler.playbackState.value.playing, isTrue);
      expect(problems, isEmpty);
    });

    group('no network: the playlist goes on with a downloaded one', () {
      late List<int> ids;
      late int list;
      late Set<int> onDevice;

      setUp(() async {
        await handler.dispose();
        engine = FakePlayerEngine();
        onDevice = {};
        handler = PodcastAudioHandler(
          engine: engine,
          playback: PlaybackRepository(db, () => now),
          settings: settings,
          playlists: playlists,
          localAudioFile: (id) async =>
              onDevice.contains(id) ? File('/data/episodes/$id.mp3') : null,
          checkStream: (_) async => serverSays,
        );
        problems = [];
        handler.problems.listen(problems.add);
        list = (await db.select(db.playlists).getSingle()).id;
        ids = [
          episodeId,
          for (final guid in ['2', '3', '4']) await addEpisode(guid),
        ];
        await playlists.addAll(list, ids);
        await handler.playEpisode(ids[0], playlistId: list);
      });

      test('at the end of an episode; the skipped ones stay', () async {
        onDevice = {ids[3]};
        engine
          ..failNextLoads = 1
          ..complete();
        await pumpEventQueue();
        expect(handler.currentEpisodeId, ids[3]);
        expect(handler.activePlaylistId, list);
        expect(handler.playbackState.value.playing, isTrue);
        expect(problems, [PlaybackProblem.skippedOffline]);
        expect((await episode(ids[1])).status, EpisodeStatus.newEpisode);
        expect([
          for (final e in await playlists.entries(list)) e.episode.id,
        ], containsAll(ids.sublist(1)));
      });

      test('also with ⏭; an episode already heard does not count', () async {
        onDevice = {ids[2], ids[3]};
        await PlaybackRepository(
          db,
          () => now,
        ).markPlayed(ids[2], keepInPlaylists: true);
        engine.failNextLoads = 1;
        await handler.skipToNext();
        await pumpEventQueue();
        expect(handler.currentEpisodeId, ids[3]);
      });

      test('nothing downloaded: stops with the message', () async {
        engine
          ..failLoads = true
          ..complete();
        await pumpEventQueue();
        expect(handler.currentEpisodeId, ids[1]);
        expect(handler.playbackState.value.playing, isFalse);
        expect(problems, [PlaybackProblem.loadFailed]);
      });

      test('an episode tapped by the user is never skipped', () async {
        onDevice = {ids[3]};
        engine.failNextLoads = 1;
        await handler.playEpisode(ids[1], playlistId: list);
        await pumpEventQueue();
        expect(handler.currentEpisodeId, ids[1]);
        expect(problems, [PlaybackProblem.loadFailed]);
        // Neither after an automatic start that failed: Play means this one.
        onDevice = {};
        engine.failLoads = true;
        await handler.skipToNext();
        onDevice = {ids[3]};
        await handler.play();
        await pumpEventQueue();
        expect(handler.currentEpisodeId, ids[2]);
      });

      test('gone at the provider: stops as before', () async {
        onDevice = {ids[3]};
        serverSays = StreamCheck.gone;
        engine
          ..failNextLoads = 1
          ..complete();
        await pumpEventQueue();
        expect(handler.currentEpisodeId, ids[1]);
        expect(problems, [PlaybackProblem.episodeGone]);
      });
    });

    test('no network when tapping Play: network message', () async {
      engine.failLoads = true;
      await handler.playEpisode(episodeId);
      await pumpEventQueue();
      expect(problems, [PlaybackProblem.loadFailed]);
      expect(deleted, isEmpty);
    });
  });

  group('sleep timer until the chapter ends (user choice 2026-12-02)', () {
    const starts = [Duration.zero, Duration(minutes: 2), Duration(minutes: 5)];
    var lookups = 0;

    Future<void> at(Duration position) async {
      engine.emitPosition(position);
      await pumpEventQueue();
    }

    setUp(() async {
      await handler.dispose();
      engine = FakePlayerEngine();
      lookups = 0;
      handler = PodcastAudioHandler(
        engine: engine,
        playback: PlaybackRepository(db, () => now),
        settings: settings,
        playlists: playlists,
        chapterStarts: (_) async {
          lookups++;
          return starts;
        },
      );
      await handler.playEpisode(episodeId);
      handler.setSleepTimer(const SleepTimerAtChapterEnd());
      await pumpEventQueue();
    });

    test('fades out in the last 30 s and pauses at the chapter end', () async {
      await at(const Duration(minutes: 1));
      expect(handler.sleepTimerState.remaining, const Duration(minutes: 1));
      expect(engine.volumes, isEmpty, reason: 'no fade before the end');

      await at(const Duration(minutes: 1, seconds: 45));
      expect(engine.volume, inExclusiveRange(0, 1));
      expect(handler.playbackState.value.playing, isTrue);

      await at(const Duration(minutes: 2));
      expect(handler.playbackState.value.playing, isFalse);
      expect(handler.sleepTimerState.isActive, isFalse);
      expect(engine.volume, 0, reason: 'full volume only with the next Play');
      expect(lookups, 1);
    });

    test('the time left follows the speed', () async {
      await handler.setSpeedChoice(2, forPodcastOnly: false);
      await at(const Duration(minutes: 1));
      expect(handler.sleepTimerState.remaining, const Duration(seconds: 30));
    });

    test('after a seek it waits for the end of the new chapter', () async {
      await at(const Duration(minutes: 1));
      await handler.seek(const Duration(minutes: 3));
      await at(const Duration(minutes: 3));
      expect(handler.sleepTimerState.remaining, const Duration(minutes: 2));
      await at(const Duration(minutes: 4, seconds: 59));
      expect(handler.playbackState.value.playing, isTrue);
      await at(const Duration(minutes: 5));
      expect(handler.playbackState.value.playing, isFalse);
    });

    test('a skipped next chapter: pauses before it, no jump', () async {
      await handler.setChapterSkipped(
        episodeId,
        2 * 60000,
        endMs: 5 * 60000,
        skipped: true,
      );
      await at(const Duration(minutes: 2));
      expect(handler.playbackState.value.playing, isFalse);
      expect(engine.position, const Duration(minutes: 2));
    });

    test('in the last chapter it ends with the episode', () async {
      final playlistId = (await db.select(db.playlists).getSingle()).id;
      final ep2 = await addEpisode('2');
      await playlists.add(playlistId, episodeId);
      await playlists.add(playlistId, ep2);
      await handler.playEpisode(episodeId, playlistId: playlistId);
      await handler.seek(const Duration(minutes: 6));
      await at(const Duration(minutes: 6));
      expect(handler.playbackState.value.playing, isTrue);

      engine.complete();
      await pumpEventQueue();
      expect((await episode()).status, EpisodeStatus.played);
      expect(handler.currentEpisodeId, episodeId, reason: 'no next episode');
      expect(handler.sleepTimerState.isActive, isFalse);
    });
  });

  group('shaking extends the sleep timer (user choice 2026-12-02)', () {
    const starts = [Duration.zero, Duration(minutes: 2), Duration(minutes: 5)];
    late StreamController<void> shakes;
    late List<SleepTimer> extended;

    Future<void> shake() async {
      shakes.add(null);
      await pumpEventQueue();
    }

    setUp(() async {
      await handler.dispose();
      engine = FakePlayerEngine();
      shakes = StreamController<void>.broadcast();
      handler = PodcastAudioHandler(
        engine: engine,
        playback: PlaybackRepository(db, () => now),
        settings: settings,
        playlists: playlists,
        chapterStarts: (_) async => starts,
        shakes: shakes.stream,
      );
      extended = [];
      handler.sleepExtensions.listen(extended.add);
      await handler.playEpisode(episodeId);
    });

    tearDown(() => shakes.close());

    test('the sensor runs only while a timer runs and audio plays', () async {
      expect(shakes.hasListener, isFalse, reason: 'no timer');
      handler.setSleepTimer(const SleepTimerAfter(Duration(minutes: 10)));
      expect(shakes.hasListener, isTrue);
      await handler.pause();
      expect(shakes.hasListener, isFalse, reason: 'paused');
      await handler.play();
      expect(shakes.hasListener, isTrue);
      handler.setSleepTimer(const SleepTimerAtEpisodeEnd());
      expect(shakes.hasListener, isFalse, reason: 'nothing to extend');
      handler.setSleepTimer(const SleepTimerAtChapterEnd());
      expect(shakes.hasListener, isTrue);
      handler.setSleepTimer(const SleepTimerOff());
      expect(shakes.hasListener, isFalse);
    });

    test('not with the setting off', () async {
      await settings.set(SettingsKeys.sleepShake, 'false');
      await pumpEventQueue();
      handler.setSleepTimer(const SleepTimerAfter(Duration(minutes: 10)));
      expect(shakes.hasListener, isFalse);
      await settings.remove(SettingsKeys.sleepShake);
      await pumpEventQueue();
      expect(shakes.hasListener, isTrue);
    });

    test('minutes start again with their full time', () async {
      handler.setSleepTimer(const SleepTimerAfter(Duration(minutes: 10)));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(
        handler.sleepTimerState.remaining,
        lessThan(const Duration(minutes: 10)),
      );
      await shake();
      expect(
        handler.sleepTimerState.remaining,
        greaterThan(const Duration(minutes: 9, seconds: 59)),
      );
      expect(extended.single, isA<SleepTimerAfter>());
    });

    test('the chapter timer waits one chapter longer, full volume', () async {
      handler.setSleepTimer(const SleepTimerAtChapterEnd());
      await pumpEventQueue();
      engine.emitPosition(const Duration(minutes: 1, seconds: 45));
      await pumpEventQueue();
      expect(engine.volume, lessThan(1));

      await shake();
      expect(engine.volume, 1);
      expect(
        handler.sleepTimerState.remaining,
        const Duration(minutes: 3, seconds: 15),
      );
      engine.emitPosition(const Duration(minutes: 2));
      await pumpEventQueue();
      expect(handler.playbackState.value.playing, isTrue);

      // In the last chapter there is nothing to add.
      await shake();
      expect(extended, hasLength(2));
      await shake();
      expect(extended, hasLength(2));
    });

    test('dispose switches the sensor off', () async {
      handler.setSleepTimer(const SleepTimerAfter(Duration(minutes: 10)));
      await handler.dispose();
      expect(shakes.hasListener, isFalse);
    });
  });

  group('intro and outro per podcast (user choice 2026-12-02)', () {
    Future<void> skips(int intro, int outro) =>
        handler.setPodcastSkips(podcastId, intro: intro, outro: outro);

    Future<int> fresh(String guid, {int? lengthMs}) async {
      final id = await addEpisode(guid);
      if (lengthMs != null) {
        await (db.update(db.episodes)..where((e) => e.id.equals(id))).write(
          EpisodesCompanion(durationMs: Value(lengthMs)),
        );
      }
      return id;
    }

    test('from the beginning it starts behind the intro', () async {
      await skips(30, 0);
      await handler.playEpisode(await fresh('n'));
      expect(engine.loadedAt, const Duration(seconds: 30));
    });

    test('started 15 s behind the intro, not at the intro\'s end', () async {
      await skips(30, 0);
      final id = await fresh('n');
      await handler.playEpisode(id);
      engine.emitPosition(const Duration(seconds: 44));
      await handler.pause();
      await pumpEventQueue();
      expect((await episode(id)).status, EpisodeStatus.newEpisode);
      // Still new, so it begins behind the intro again.
      await handler.stop();
      await handler.play();
      expect(engine.loadedAt, const Duration(seconds: 30));
      engine.emitPosition(const Duration(seconds: 45));
      await handler.pause();
      await pumpEventQueue();
      expect((await episode(id)).status, EpisodeStatus.inProgress);
    });

    test('listening into a played episode leaves it played', () async {
      await skips(30, 0);
      final id = await fresh('n');
      await PlaybackRepository(db, () => now).markPlayed(id);
      await handler.playEpisode(id);
      engine.emitPosition(const Duration(seconds: 44));
      await handler.pause();
      await pumpEventQueue();
      expect((await episode(id)).status, EpisodeStatus.played);
      await handler.play();
      engine.emitPosition(const Duration(seconds: 46));
      await handler.pause();
      await pumpEventQueue();
      expect((await episode(id)).status, EpisodeStatus.inProgress);
    });

    test('no outro by the player\'s own earlier estimate', () async {
      await skips(0, 30);
      // The feed gives no length; the stored one is the player's.
      final id = await fresh('u', lengthMs: 600000);
      await (db.update(db.episodes)..where((e) => e.id.equals(id))).write(
        const EpisodesCompanion(feedDurationMissing: Value(true)),
      );
      await handler.playEpisode(id);
      engine.emitPosition(const Duration(minutes: 9, seconds: 45));
      await pumpEventQueue();
      expect((await episode(id)).status, isNot(EpisodeStatus.played));
    });

    test('a saved place and "exactly here" stay as they are', () async {
      await skips(30, 0);
      await handler.playEpisode(episodeId);
      expect(engine.loadedAt, const Duration(seconds: 57));
      await handler.playEpisode(await fresh('n'), startAt: Duration.zero);
      expect(engine.loadedAt, Duration.zero);
    });

    test('not in episodes hardly longer than intro and outro', () async {
      await skips(30, 30);
      await handler.playEpisode(await fresh('s', lengthMs: 100000));
      expect(engine.loadedAt, Duration.zero);
    });

    test('the outro finishes the episode, the playlist goes on', () async {
      await skips(0, 30);
      final id = await fresh('n', lengthMs: 600000);
      final next = await fresh('m');
      final playlistId = (await db.select(db.playlists).getSingle()).id;
      await playlists.add(playlistId, id);
      await playlists.add(playlistId, next);
      await handler.playEpisode(id, playlistId: playlistId);

      engine.emitPosition(const Duration(minutes: 9, seconds: 29));
      await pumpEventQueue();
      expect(handler.currentEpisodeId, id);
      engine.emitPosition(const Duration(minutes: 9, seconds: 30));
      await pumpEventQueue();
      expect((await episode(id)).status, EpisodeStatus.played);
      expect(handler.currentEpisodeId, next);
    });

    test('no outro when the length is only an estimate', () async {
      await skips(0, 30);
      final id = await fresh('u'); // MP3 stream, no length in the feed
      await handler.playEpisode(id);
      engine.emitPosition(const Duration(minutes: 9, seconds: 45));
      await pumpEventQueue();
      expect((await episode(id)).status, isNot(EpisodeStatus.played));
      expect(handler.currentEpisodeId, id);
    });

    test('a change applies to the loaded episode at once', () async {
      final id = await fresh('n', lengthMs: 600000);
      await handler.playEpisode(id);
      await skips(0, 30);
      engine.emitPosition(const Duration(minutes: 9, seconds: 40));
      await pumpEventQueue();
      expect((await episode(id)).status, EpisodeStatus.played);
      final podcast = await (db.select(
        db.podcasts,
      )..where((p) => p.id.equals(podcastId))).getSingle();
      expect((podcast.skipIntroSeconds, podcast.skipOutroSeconds), (0, 30));
    });
  });

  group('skipped chapters (in memory)', () {
    Future<void> skip(int startMin, int? endMin, [int? id]) =>
        handler.setChapterSkipped(
          id ?? episodeId,
          startMin * 60000,
          endMs: endMin == null ? null : endMin * 60000,
          skipped: true,
        );

    test('entering a skipped chapter jumps to its end', () async {
      await handler.playEpisode(episodeId);
      await skip(2, 4);
      engine.emitPosition(const Duration(minutes: 1, seconds: 59));
      await pumpEventQueue();
      expect(engine.position, const Duration(minutes: 1, seconds: 59));

      engine.emitPosition(const Duration(minutes: 2));
      await pumpEventQueue();
      expect(engine.position, const Duration(minutes: 4));
      expect((await episode()).positionMs, 4 * 60000);
    });

    test('skipping the current chapter jumps at once', () async {
      await handler.playEpisode(episodeId); // starts at 0:57
      await skip(0, 3);
      expect(engine.position, const Duration(minutes: 3));
    });

    test('skipping the last chapter finishes the episode', () async {
      final playlistId = (await db.select(db.playlists).getSingle()).id;
      final ep2 = await addEpisode('2');
      await playlists.add(playlistId, episodeId);
      await playlists.add(playlistId, ep2);
      await handler.playEpisode(episodeId, playlistId: playlistId);

      await skip(8, null);
      engine.emitPosition(const Duration(minutes: 8, seconds: 1));
      await pumpEventQueue();

      expect((await episode()).status, EpisodeStatus.played);
      expect(handler.currentEpisodeId, ep2);
    });

    test('skips only apply to their own episode', () async {
      final ep2 = await addEpisode('2');
      await skip(2, 4, ep2);
      await handler.playEpisode(episodeId);
      engine.emitPosition(const Duration(minutes: 3));
      await pumpEventQueue();
      expect(engine.position, const Duration(minutes: 3));
    });
  });

  group('playlists (docs/playlists.md)', () {
    late int playlistId;
    late int ep2;
    late int ep3;

    Future<List<int>> itemsOf(int id) async =>
        (await playlists.entries(id)).map((e) => e.episode.id).toList();

    setUp(() async {
      playlistId = (await db.select(db.playlists).getSingle()).id;
      ep2 = await addEpisode('2');
      ep3 = await addEpisode('3');
      for (final id in [episodeId, ep2, ep3]) {
        await playlists.add(playlistId, id);
      }
      // These tests check the leaving itself: "Sofort". The default (after
      // 5 minutes) has its own test below.
      await settings.set(SettingsKeys.removeFinished, 'now');
    });

    test('default: a finished episode stays 5 minutes, next starts', () async {
      await settings.remove(SettingsKeys.removeFinished);
      await handler.playEpisode(episodeId, playlistId: playlistId);
      engine.complete();
      await pumpEventQueue();
      expect(handler.currentEpisodeId, ep2);
      expect(await itemsOf(playlistId), [episodeId, ep2, ep3]);
    });

    test(
      'finished episode is played, removed and the next one starts',
      () async {
        await handler.playEpisode(episodeId, playlistId: playlistId);
        engine.complete();
        await pumpEventQueue();

        expect((await episode()).status, EpisodeStatus.played);
        expect(await itemsOf(playlistId), [ep2, ep3]);
        expect(handler.currentEpisodeId, ep2);
        expect(engine.loadedUri, Uri.parse('https://example.com/2.mp3'));
        expect(handler.playbackState.value.playing, isTrue);
      },
    );

    test('stays in the playlist until the very end', () async {
      await handler.playEpisode(episodeId, playlistId: playlistId);
      engine.emitPosition(const Duration(minutes: 9, seconds: 59));
      await pumpEventQueue();
      expect(await itemsOf(playlistId), [episodeId, ep2, ep3]);
      expect(handler.activePlaylistId, playlistId);

      engine.complete();
      await pumpEventQueue();
      expect(await itemsOf(playlistId), [ep2, ep3]);
      expect(handler.currentEpisodeId, ep2);
    });

    test('reordered meanwhile: the end continues with the new next', () async {
      await handler.playEpisode(episodeId, playlistId: playlistId);
      // Move the current episode behind ep2: next is ep3 now.
      await playlists.move(playlistId, 0, 1);
      engine.complete();
      await pumpEventQueue();
      expect(handler.currentEpisodeId, ep3);
    });

    test('an episode added during playback is played too', () async {
      await handler.playEpisode(ep3, playlistId: playlistId);
      final added = await addEpisode('4');
      await playlists.add(playlistId, added);

      engine.complete();
      await pumpEventQueue();
      expect(handler.currentEpisodeId, added);
    });

    test('starts after the played episode, not at the top', () async {
      await handler.playEpisode(ep2, playlistId: playlistId);
      engine.complete();
      await pumpEventQueue();
      expect(handler.currentEpisodeId, ep3);
    });

    test('playback stops at the end of the playlist', () async {
      await handler.playEpisode(ep3, playlistId: playlistId);
      engine.complete();
      await pumpEventQueue();
      expect(handler.currentEpisodeId, ep3);
      expect(handler.playbackState.value.playing, isFalse);
      expect(await itemsOf(playlistId), [episodeId, ep2]);
    });

    test('outside any playlist nothing follows', () async {
      final loose = await addEpisode('lose');
      await handler.playEpisode(loose);
      expect(handler.activePlaylistId, isNull);
      engine.complete();
      await pumpEventQueue();
      expect(handler.currentEpisodeId, loose);
      expect(handler.playbackState.value.playing, isFalse);
    });

    test(
      'in exactly one playlist: started elsewhere, it is only offered',
      () async {
        await handler.playEpisode(episodeId);
        expect(handler.activePlaylistId, isNull);
        expect(handler.suggestedPlaylistId, playlistId);
        final extras = handler.mediaItem.value?.extras;
        expect(
          (extras?['playlistId'], extras?['suggestedPlaylistId']),
          (null, playlistId),
        );
        expect(
          handler.playbackState.value.controls,
          isNot(contains(MediaControl.skipToNext)),
        );
        // Not tapped: playback stops at the end.
        engine.complete();
        await pumpEventQueue();
        expect(handler.currentEpisodeId, episodeId);
        expect(handler.playbackState.value.playing, isFalse);
      },
    );

    test('offered playlist tapped: it continues there', () async {
      await handler.playEpisode(episodeId);
      await handler.continueWithSuggestedPlaylist();
      expect(handler.activePlaylistId, playlistId);
      expect(handler.suggestedPlaylistId, isNull);
      expect(handler.mediaItem.value?.extras?['playlistId'], playlistId);
      expect(await playlists.resumeEpisode(playlistId), episodeId);
      engine.complete();
      await pumpEventQueue();
      expect(handler.currentEpisodeId, ep2);
      // Played episodes leave all playlists.
      expect(await itemsOf(playlistId), [ep2, ep3]);
    });

    test('adding and removing during playback updates the playlist', () async {
      Future<void> settle() => pumpEventQueue();
      int? shown() => handler.mediaItem.value?.extras?['playlistId'] as int?;
      await handler.playEpisode(episodeId, playlistId: playlistId);
      await settle();
      expect((handler.activePlaylistId, shown()), (playlistId, playlistId));

      // Also added elsewhere: the active playlist stays.
      final other = await playlists.create('Unterwegs');
      await playlists.add(other, episodeId);
      await settle();
      expect(handler.activePlaylistId, playlistId);

      // Removed from the active one: the only remaining playlist is offered.
      await playlists.remove(playlistId, episodeId);
      await settle();
      expect((handler.activePlaylistId, shown()), (null, null));
      expect(handler.suggestedPlaylistId, other);

      // Removed from all: no playlist.
      await playlists.remove(other, episodeId);
      await settle();
      expect(
        (handler.activePlaylistId, handler.suggestedPlaylistId),
        (null, null),
      );

      // Added to one again: offered, active only after a tap.
      await playlists.add(playlistId, episodeId);
      await settle();
      expect(
        (handler.activePlaylistId, handler.suggestedPlaylistId),
        (null, playlistId),
      );
      await handler.continueWithSuggestedPlaylist();
      expect(handler.activePlaylistId, playlistId);
    });

    test('last episode of the playlist: stops, playlist done', () async {
      await handler.playEpisode(ep3, playlistId: playlistId);
      await pumpEventQueue();
      engine.complete();
      await pumpEventQueue();
      expect(handler.currentEpisodeId, ep3);
      expect(handler.playbackState.value.playing, isFalse);
      expect(await itemsOf(playlistId), [episodeId, ep2]);
    });

    test('in two playlists: started elsewhere, none is active', () async {
      final other = await playlists.create('Unterwegs');
      await playlists.add(other, episodeId);
      await handler.playEpisode(episodeId);
      expect(handler.activePlaylistId, isNull);
      engine.complete();
      await pumpEventQueue();
      expect(handler.playbackState.value.playing, isFalse);
    });

    test('skip: next starts, skipped stays unplayed in the playlist', () async {
      await handler.playEpisode(episodeId, playlistId: playlistId);
      expect(
        handler.playbackState.value.controls,
        contains(MediaControl.skipToNext),
      );
      await handler.skipToNext();

      expect(handler.currentEpisodeId, ep2);
      expect((await episode()).status, isNot(EpisodeStatus.played));
      expect(await itemsOf(playlistId), [episodeId, ep2, ep3]);
    });

    test('previous: the episode before in the active playlist', () async {
      await handler.playEpisode(ep3, playlistId: playlistId);
      await handler.skipToPrevious();
      expect(handler.currentEpisodeId, ep2);
      expect(handler.activePlaylistId, playlistId);
      await handler.skipToPrevious();
      expect(handler.currentEpisodeId, episodeId);
      // At the start: nothing happens.
      await handler.skipToPrevious();
      expect(handler.currentEpisodeId, episodeId);
      expect(await itemsOf(playlistId), [episodeId, ep2, ep3]);
      // Bluetooth "back" key: a system action, not a notification button.
      expect(
        handler.playbackState.value.systemActions,
        contains(MediaAction.skipToPrevious),
      );
      expect(
        handler.playbackState.value.controls,
        isNot(contains(MediaControl.skipToPrevious)),
      );
    });

    test('⏭ skips an episode that is already played', () async {
      await (db.update(db.episodes)..where((e) => e.id.equals(ep2))).write(
        const EpisodesCompanion(status: Value(EpisodeStatus.played)),
      );
      await handler.playEpisode(episodeId, playlistId: playlistId);
      await handler.skipToNext();
      expect(handler.currentEpisodeId, ep3);
      // ⏮ still reaches it.
      await handler.skipToPrevious();
      expect(handler.currentEpisodeId, ep2);
    });

    test('previous without an active playlist does nothing', () async {
      await handler.playEpisode(ep2);
      expect(
        handler.playbackState.value.systemActions,
        isNot(contains(MediaAction.skipToPrevious)),
      );
      await handler.skipToPrevious();
      expect(handler.currentEpisodeId, ep2);
    });

    group('stopping in the last 3 seconds counts as the end', () {
      setUp(() => settings.remove(SettingsKeys.removeFinished));

      test(
        'pause 2 s before the end: played, shows the end, no next',
        () async {
          await handler.playEpisode(episodeId, playlistId: playlistId);
          engine.emitPosition(const Duration(minutes: 9, seconds: 58));
          await pumpEventQueue();
          await handler.pause();
          await pumpEventQueue();

          expect((await episode()).status, EpisodeStatus.played);
          expect(handler.position, const Duration(minutes: 10));
          expect(handler.currentEpisodeId, episodeId);
          expect(handler.playbackState.value.playing, isFalse);
          // Default "after 5 minutes": still in the playlist for now.
          expect(await itemsOf(playlistId), [episodeId, ep2, ep3]);
        },
      );

      test('paused by another app (audio focus) works the same', () async {
        await handler.playEpisode(episodeId, playlistId: playlistId);
        engine.emitPosition(const Duration(minutes: 9, seconds: 59));
        await pumpEventQueue();
        await engine.pause(); // just_audio pauses itself
        await pumpEventQueue();
        expect((await episode()).status, EpisodeStatus.played);
      });

      test('a pause behind a too short length is just a pause', () async {
        // just_audio reports the real place on pause, beyond the length.
        await handler.playEpisode(episodeId, playlistId: playlistId);
        engine.emitPosition(const Duration(minutes: 12));
        await pumpEventQueue();
        await handler.pause();
        await pumpEventQueue();
        expect((await episode()).status, EpisodeStatus.inProgress);
        expect(handler.currentEpisodeId, episodeId);
        expect(await itemsOf(playlistId), [episodeId, ep2, ep3]);
      });

      test('a pause 10 s before the end is just a pause', () async {
        await handler.playEpisode(episodeId, playlistId: playlistId);
        engine.emitPosition(const Duration(minutes: 9, seconds: 50));
        await pumpEventQueue();
        await handler.pause();
        await pumpEventQueue();
        expect((await episode()).status, EpisodeStatus.inProgress);
        expect(handler.position, const Duration(minutes: 9, seconds: 50));
      });

      test(
        'an error in the last seconds ends it, the playlist goes on',
        () async {
          await handler.playEpisode(episodeId, playlistId: playlistId);
          engine.emitPosition(const Duration(minutes: 9, seconds: 59));
          await pumpEventQueue();
          engine.emitError();
          await pumpEventQueue();
          expect((await episode()).status, EpisodeStatus.played);
          expect(handler.currentEpisodeId, ep2);
        },
      );
    });

    test('setting "never": finished stays in the list, next starts', () async {
      await settings.set(SettingsKeys.removeFinished, 'never');
      await handler.playEpisode(episodeId, playlistId: playlistId);
      engine.complete();
      await pumpEventQueue();
      expect(handler.currentEpisodeId, ep2);
      expect(await itemsOf(playlistId), [episodeId, ep2, ep3]);
      expect((await episode()).status, EpisodeStatus.played);
      // ⏮ goes back to the finished one; it is not finished there any more.
      await handler.skipToPrevious();
      expect(handler.currentEpisodeId, episodeId);
      final item =
          await (db.select(db.playlistItems)..where(
                (i) =>
                    i.playlistId.equals(playlistId) &
                    i.episodeId.equals(episodeId),
              ))
              .getSingle();
      expect(item.finishedAt, isNull);
    });

    test(
      'a due finished item stays while its episode is in the player',
      () async {
        await settings.remove(SettingsKeys.removeFinished); // 5 minutes
        final clock = [now];
        final timedPlaylists = PlaylistRepository(db, () => clock.first);
        await handler.dispose();
        engine = FakePlayerEngine();
        handler = PodcastAudioHandler(
          engine: engine,
          playback: PlaybackRepository(db, () => clock.first),
          settings: settings,
          playlists: timedPlaylists,
        );
        await handler.playEpisode(ep3, playlistId: playlistId);
        engine.complete(); // last one: stays in the player, finished
        await pumpEventQueue();
        expect(handler.currentEpisodeId, ep3);

        clock[0] = now.add(const Duration(minutes: 11));
        await handler.cleanUpFinishedPlaylistItems();
        expect(await itemsOf(playlistId), contains(ep3));

        // Another episode comes into the player: now it goes.
        await handler.playEpisode(episodeId);
        await pumpEventQueue();
        expect(await itemsOf(playlistId), isNot(contains(ep3)));
      },
    );

    test('setting "now" again removes earlier finished items', () async {
      await settings.set(SettingsKeys.removeFinished, 'after5Minutes');
      await handler.playEpisode(episodeId, playlistId: playlistId);
      engine.complete();
      await pumpEventQueue();
      expect(await itemsOf(playlistId), [episodeId, ep2, ep3]);

      await settings.set(SettingsKeys.removeFinished, 'now');
      await handler.cleanUpFinishedPlaylistItems();
      expect(await itemsOf(playlistId), [ep2, ep3]);
    });

    test('played to the end: leaves only the active playlist', () async {
      final other = await playlists.create('Unterwegs');
      await playlists.add(other, episodeId);
      await handler.playEpisode(episodeId, playlistId: playlistId);
      engine.complete();
      await pumpEventQueue();
      expect(await itemsOf(playlistId), [ep2, ep3]);
      expect(await itemsOf(other), [episodeId]);
      expect((await episode()).status, EpisodeStatus.played);
    });

    test('played to the end without active playlist: leaves all', () async {
      final other = await playlists.create('Unterwegs');
      await playlists.add(other, episodeId);
      await handler.playEpisode(episodeId);
      engine.complete();
      await pumpEventQueue();
      expect(await itemsOf(playlistId), [ep2, ep3]);
      expect(await itemsOf(other), isEmpty);
      expect((await episode()).status, EpisodeStatus.played);
    });

    test('heard from Start: finished in its playlist, also when the offered '
        'playlist is tapped after the end', () async {
      await settings.remove(SettingsKeys.removeFinished); // 5 minutes
      Future<DateTime?> mark() async => (await (db.select(
        db.playlistItems,
      )..where((i) => i.episodeId.equals(episodeId))).getSingle()).finishedAt;
      await handler.playEpisode(episodeId);
      expect(handler.suggestedPlaylistId, playlistId);
      engine.complete();
      await pumpEventQueue();
      expect(await itemsOf(playlistId), [episodeId, ep2, ep3]);
      expect(await mark(), isNotNull);

      await handler.continueWithSuggestedPlaylist();
      expect(handler.activePlaylistId, playlistId);
      expect(await mark(), isNotNull);
    });

    test('marked played by hand: leaves ALL playlists', () async {
      final other = await playlists.create('Unterwegs');
      await playlists.add(other, episodeId);
      await PlaybackRepository(db, () => now).markPlayed(episodeId);
      expect(await itemsOf(playlistId), [ep2, ep3]);
      expect(await itemsOf(other), isEmpty);
    });

    group('marked played by hand follows "remove finished episodes"', () {
      Future<List<int>> finishedMarks(int list, int id) async => [
        for (final i
            in await (db.select(db.playlistItems)..where(
                  (i) => i.playlistId.equals(list) & i.episodeId.equals(id),
                ))
                .get())
          if (i.finishedAt != null) i.episodeId,
      ];

      test('default (5 minutes): stays, finished in ALL playlists', () async {
        await settings.remove(SettingsKeys.removeFinished);
        final other = await playlists.create('Unterwegs');
        await playlists.add(other, episodeId);
        await handler.markEpisodePlayed(episodeId);
        expect((await episode()).status, EpisodeStatus.played);
        expect(await itemsOf(playlistId), [episodeId, ep2, ep3]);
        expect(await itemsOf(other), [episodeId]);
        expect(await finishedMarks(playlistId, episodeId), hasLength(1));
        expect(await finishedMarks(other, episodeId), hasLength(1));
        // ⏭ skips it like any played one.
        expect((await playlists.nextAfter(playlistId, -1))?.episodeId, ep2);
      });

      test('"never": stays for good', () async {
        await settings.set(SettingsKeys.removeFinished, 'never');
        await handler.markEpisodePlayed(episodeId);
        await handler.cleanUpFinishedPlaylistItems();
        expect(await itemsOf(playlistId), [episodeId, ep2, ep3]);
      });

      test('"now": leaves ALL playlists at once', () async {
        await settings.set(SettingsKeys.removeFinished, 'now');
        final other = await playlists.create('Unterwegs');
        await playlists.add(other, episodeId);
        await handler.markEpisodePlayed(episodeId);
        expect(await itemsOf(playlistId), [ep2, ep3]);
        expect(await itemsOf(other), isEmpty);
      });

      test('after 5 minutes it is removed by the clean-up', () async {
        await settings.remove(SettingsKeys.removeFinished);
        final clock = [now];
        await handler.dispose();
        engine = FakePlayerEngine();
        handler = PodcastAudioHandler(
          engine: engine,
          playback: PlaybackRepository(db, () => clock.first),
          settings: settings,
          playlists: PlaylistRepository(db, () => clock.first),
        );
        await handler.markEpisodePlayed(episodeId);
        clock[0] = now.add(const Duration(minutes: 4));
        await handler.cleanUpFinishedPlaylistItems();
        expect(await itemsOf(playlistId), contains(episodeId));
        clock[0] = now.add(const Duration(minutes: 6));
        await handler.cleanUpFinishedPlaylistItems();
        expect(await itemsOf(playlistId), [ep2, ep3]);
      });

      test('"all" and "up to …" follow the setting too', () async {
        await settings.remove(SettingsKeys.removeFinished);
        final podcastId = (await episode()).podcastId;
        expect(await handler.markAllPlayed(podcastId), greaterThan(0));
        expect(await itemsOf(playlistId), [episodeId, ep2, ep3]);

        await settings.set(SettingsKeys.removeFinished, 'now');
        await PlaybackRepository(db, () => now).markAllUnplayed(podcastId);
        // "Up to …" skips undated episodes.
        await (db.update(db.episodes))
            .write(EpisodesCompanion(pubDate: Value(DateTime.utc(2026))));
        expect(
          await handler.markPlayedUntil(podcastId, DateTime.utc(2100)),
          greaterThan(0),
        );
        expect(await itemsOf(playlistId), isEmpty);
      });
    });

    test('"Resume" continues with the episode last played there', () async {
      Future<int?> resume() => playlists.resumeEpisode(playlistId);
      expect(await resume(), episodeId, reason: 'nothing played yet: top');

      await handler.playEpisode(ep2, playlistId: playlistId);
      await handler.pause();
      expect(await resume(), ep2);

      // Played outside the playlist while it is in two playlists (so no
      // playlist becomes active): the playlist still remembers ep2.
      final other = await playlists.create('Unterwegs');
      await playlists.add(other, episodeId);
      await handler.playEpisode(episodeId);
      await handler.pause();
      expect(await resume(), ep2);
      await playlists.remove(other, episodeId);

      // Automatic advance counts as played from the playlist.
      await handler.playEpisode(ep2, playlistId: playlistId);
      engine.complete();
      await pumpEventQueue();
      expect(handler.currentEpisodeId, ep3);
      expect(await resume(), ep3);

      // The remembered episode left the playlist (played) → top again.
      engine.complete();
      await pumpEventQueue();
      expect(await itemsOf(playlistId), [episodeId]);
      expect(await resume(), episodeId);
    });

    test('active playlist survives an app restart', () async {
      await handler.playEpisode(episodeId, playlistId: playlistId);
      await handler.stop();

      final restarted = PodcastAudioHandler(
        engine: FakePlayerEngine(),
        playback: PlaybackRepository(db, () => now),
        settings: settings,
        playlists: playlists,
      );
      addTearDown(restarted.dispose);
      await restarted.restoreLastEpisode();
      expect(restarted.activePlaylistId, playlistId);
      expect(restarted.mediaItem.value!.extras!['playlistId'], playlistId);
    });
  });

  group('Android Auto', () {
    test('from a playlist: plays and makes the playlist active', () async {
      final list = await playlists.create('Liste');
      await playlists.add(list, episodeId);

      await handler.playFromMediaId('$episodeId@$list');
      expect(engine.loadedUri, Uri.parse('https://example.com/1.mp3'));
      expect(handler.playbackState.value.playing, isTrue);
      expect(handler.activePlaylistId, list);
      expect(
        handler.playbackState.value.systemActions,
        contains(MediaAction.skipToNext),
      );
    });

    test(
      'elsewhere: like a tap in the app, the playlist is not active',
      () async {
        final list = await playlists.create('Liste');
        await playlists.add(list, episodeId);

        await handler.playFromMediaId('$episodeId');
        expect(handler.playbackState.value.playing, isTrue);
        expect(handler.activePlaylistId, isNull);
        // "Next" would do nothing: no ⏭ in the car.
        expect(
          handler.playbackState.value.systemActions,
          isNot(contains(MediaAction.skipToNext)),
        );
      },
    );

    group('with the car menu', () {
      late StreamCheck serverSays;

      setUp(() async {
        await handler.dispose();
        engine = FakePlayerEngine();
        serverSays = StreamCheck.gone;
        handler = PodcastAudioHandler(
          engine: engine,
          playback: PlaybackRepository(db, () => now),
          settings: settings,
          playlists: playlists,
          checkStream: (_) async => serverSays,
          car: CarBrowser(
            cars: CarRepository(db),
            playlists: playlists,
            playback: PlaybackRepository(db, () => now),
            settings: settings,
            l10n: () async => lookupAppLocalizations(const Locale('de')),
            coverUri: (_) async => null,
            bookmarks: BookmarkRepository(db, () => now),
            now: () => DateTime(2026, 12, 2, 21, 40),
          ),
        );
      });

      MediaControl? bookmarkButton() => handler.playbackState.value.controls
          .where(
            (c) => c.customAction?.name == PodcastAudioHandler.bookmarkAction,
          )
          .firstOrNull;

      test(
        'bookmark button: date and time as the note, confirmation in the car '
        '(user wish 2026-12-02)',
        () async {
          // Nothing loaded: no button, and a tap does nothing.
          expect(bookmarkButton(), isNull);
          await handler.customAction(PodcastAudioHandler.bookmarkAction);
          expect(await db.select(db.bookmarks).get(), isEmpty);

          await handler.playEpisode(episodeId);
          final button = bookmarkButton()!;
          expect(button.label, 'Lesezeichen setzen');
          expect(button.androidIcon, PodcastAudioHandler.bookmarkIcon);

          engine.emitPosition(const Duration(minutes: 12, seconds: 34));
          await handler.customAction(PodcastAudioHandler.bookmarkAction);
          final bookmark = await db.select(db.bookmarks).getSingle();
          expect(bookmark.episodeId, episodeId);
          expect(
            bookmark.positionMs,
            const Duration(minutes: 12, seconds: 34).inMilliseconds,
          );
          expect(bookmark.note, '2.12.2026 21:40');
          final state = handler.playbackState.value;
          expect(state.errorMessage, 'Lesezeichen bei 12:34 gesetzt');
          // Only a notice: playback goes on.
          expect(state.playing, isTrue);
          expect(state.processingState, isNot(AudioProcessingState.error));

          // Other custom actions are not bookmarks.
          await handler.customAction('other');
          expect(await db.select(db.bookmarks).get(), hasLength(1));
        },
      );

      test(
        '"Hey Google, spiele AuralListen": the last episode goes on',
        () async {
          await settings.set(SettingsKeys.lastEpisodeId, '$episodeId');
          await handler.playFromSearch('');
          expect(handler.playbackState.value.playing, isTrue);
          expect(engine.loadedUri, Uri.parse('https://example.com/1.mp3'));
        },
      );

      test('nothing played yet: the car says so', () async {
        await handler.playFromSearch('');
        expect(handler.playbackState.value.playing, isFalse);
        expect(
          handler.playbackState.value.errorMessage,
          'Noch nichts gehört – bitte eine Folge auswählen',
        );
      });

      test('a podcast by name: its next unplayed episode', () async {
        await handler.playFromSearch('spiele testpodcast');
        expect(handler.mediaItem.value!.id, '$episodeId');
        expect(handler.playbackState.value.playing, isTrue);
      });

      test('an unknown name: message in the car, then gone on Play', () async {
        await handler.playFromSearch('Unbekannt');
        expect(
          handler.playbackState.value.errorMessage,
          'Nichts gefunden für „Unbekannt“',
        );
        await handler.playEpisode(episodeId);
        expect(handler.playbackState.value.errorMessage, isNull);
      });

      test('playback stops for good: the car shows the reason', () async {
        engine.failLoads = true;
        await handler.playEpisode(episodeId);
        await pumpEventQueue();
        final state = handler.playbackState.value;
        expect(state.playing, isFalse);
        expect(state.errorCode, CarBrowser.errorApp);
        expect(state.errorMessage, isNotNull);
      });
    });

    test(
      'folders and unknown ids play nothing; no menu without a car',
      () async {
        await handler.playFromMediaId('podcast:$podcastId');
        expect(engine.calls, isEmpty);
        expect(
          await handler.getChildren(AudioService.browsableRootId),
          isEmpty,
        );
      },
    );
  });

  group('requests during a slow load (bug 2026-12-01)', () {
    late int other;

    setUp(() async {
      other = await addEpisode('2');
      engine.holdLoads = true;
    });

    test(
      'another episode during the load: that one plays, not the first',
      () async {
        unawaited(handler.playEpisode(episodeId));
        await pumpEventQueue();
        expect(engine.loadHeld, isTrue);

        unawaited(handler.playEpisode(other));
        await pumpEventQueue();
        engine.finishLoad();
        await pumpEventQueue();

        expect(engine.loadedUri, Uri.parse('https://example.com/2.mp3'));
        expect(handler.mediaItem.value!.title, 'Folge 2');
        expect(handler.currentEpisodeId, other);
        expect(engine.state.playing, isTrue);
        // Positions now belong to the second episode only.
        engine.emitPosition(const Duration(minutes: 3));
        await handler.pause();
        expect((await episode(other)).positionMs, 180000);
        expect((await episode()).positionMs, 60000);
      },
    );

    test('a pause during the load wins: nothing plays afterwards', () async {
      unawaited(handler.playEpisode(episodeId));
      await pumpEventQueue();
      await handler.pause();
      engine.finishLoad();
      await pumpEventQueue();
      expect(engine.calls, isNot(contains('play')));
      expect(engine.state.playing, isFalse);
    });

    test('a skip during the load is applied when it is done', () async {
      unawaited(handler.playEpisode(episodeId)); // starts at 57 s
      await pumpEventQueue();
      await handler.fastForward(); // 60 s shown + 30 s
      engine.finishLoad();
      await pumpEventQueue();
      expect(engine.position, const Duration(seconds: 90));
      expect(engine.state.playing, isTrue);
    });

    test('a stop during the load is no failure (download kept)', () async {
      final deleted = <int>[];
      final problems = <PlaybackProblem>[];
      await handler.dispose();
      engine = FakePlayerEngine()..holdLoads = true;
      handler = PodcastAudioHandler(
        engine: engine,
        playback: PlaybackRepository(db, () => now),
        settings: settings,
        localAudioFile: (id) async => File('/data/episodes/$id.mp3'),
        deleteDownload: (id) async => deleted.add(id),
      );
      final sub = handler.problems.listen(problems.add);
      unawaited(handler.playEpisode(episodeId));
      await pumpEventQueue();
      await handler.stop();
      await pumpEventQueue();
      expect(deleted, isEmpty);
      expect(problems, isEmpty);
      expect(engine.state.playing, isFalse);
      await sub.cancel();
    });
  });

  group('paused by the system (headphones, Bluetooth, other app)', () {
    test(
      'stores the place and releases the player after the pause time',
      () async {
        await handler.playEpisode(episodeId);
        engine.emitPosition(const Duration(minutes: 2));
        await engine.pause(); // just_audio itself, not through the handler
        await Future<void>.delayed(const Duration(milliseconds: 100));
        expect((await episode()).positionMs, 120000);
        expect(engine.calls.last, 'stop');
      },
    );

    test('playing again on its own (after a call) keeps the player', () async {
      await handler.playEpisode(episodeId);
      await engine.pause();
      await engine.play();
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(engine.calls.last, isNot('stop'));
      expect(engine.state.playing, isTrue);
    });
  });

  test('a skip button released while the audio stops ends the scan', () async {
    await handler.playEpisode(episodeId);
    final scan = handler.startScan(forward: true);
    await handler.stopScan(); // let go at once
    await scan;
    expect(handler.isScanning, isFalse);
    final position = handler.position;
    await Future<void>.delayed(const Duration(milliseconds: 250));
    expect(handler.isScanning, isFalse);
    expect(engine.state.playing, isTrue); // plays on
    expect(handler.position - position, lessThan(PodcastAudioHandler.scanStep));
  });

  test(
    'Play right after a cold start (media button) plays the last episode',
    () async {
      await settings.set(SettingsKeys.lastEpisodeId, '$episodeId');
      // No restoreLastEpisode() before: the media button was faster.
      await handler.play();
      expect(engine.loadedUri, Uri.parse('https://example.com/1.mp3'));
      expect(engine.state.playing, isTrue);
    },
  );
}

/// Ticks until a hang is detected (checks without progress, plus one to
/// register the starting position).
abstract final class HangTicks {
  static const detect = PodcastAudioHandler.stallChecks + 2;
}
