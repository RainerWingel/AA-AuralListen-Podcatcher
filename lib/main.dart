import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'app/app.dart';
import 'audio/audio_providers.dart';
import 'audio/car_browser.dart';
import 'audio/car_connection.dart';
import 'audio/player_engine.dart';
import 'audio/podcast_audio_handler.dart';
import 'audio/shake_sensor.dart';
import 'audio/stream_check.dart';
import 'core/app_language.dart';
import 'core/error_log.dart';
import 'data/background_search.dart';
import 'data/bookmark_repository.dart';
import 'data/car_repository.dart';
import 'data/db/app_database.dart';
import 'data/history_repository.dart';
import 'data/new_episode_notifier.dart';
import 'data/playback_repository.dart';
import 'data/playlist_repository.dart';
import 'data/podcast_repository.dart' show RefreshSummary;
import 'data/providers.dart';
import 'data/settings_keys.dart';
import 'data/settings_repository.dart';
import 'data/storage/cover_cache.dart';
import 'l10n/app_localizations.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Errors nobody caught go to a small log file on the device (Optionen →
  // Info), besides logcat as before (docs/eviction.md).
  final errorLog = ErrorLog(getApplicationSupportDirectory);
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    errorLog.record(details.exception, details.stack, source: 'flutter');
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    errorLog.record(error, stack, source: 'async');
    return false; // still reported (logcat) as before
  };

  // The database is created first because the audio handler (which lives
  // outside the widget tree, in the playback service) needs it too.
  final db = AppDatabase();
  final settings = SettingsRepository(db);
  // The notification channel is named before the widget tree exists, so the
  // language is read here directly (null = not chosen yet → device language).
  Future<AppLocalizations> currentL10n() async => lookupAppLocalizations(
    (AppLanguage.fromSetting(await settings.get(SettingsKeys.language)) ??
            AppLanguage.forDevice(PlatformDispatcher.instance.locale))
        .locale,
  );
  final l10n = await currentL10n();
  final playlists = PlaylistRepository(db, DateTime.now);
  final playback = PlaybackRepository(db, DateTime.now);
  // Before the first frame, so the app starts right away in this color.
  final wallpaperColor = await readWallpaperColor();
  // The container is created after the handler; the handler only calls this
  // lookup when playback starts, long after both exist.
  late final ProviderContainer container;
  final handler = await AudioService.init(
    builder: () => PodcastAudioHandler(
      engine: JustAudioEngine(),
      playback: playback,
      settings: settings,
      playlists: playlists,
      localAudioFile: (id) =>
          container.read(downloadServiceProvider).localFile(id),
      // Only used when playback failed, to tell the cause (docs/playback.md).
      checkStream: (uri) =>
          checkStream(container.read(httpClientProvider), uri),
      deleteDownload: (id) =>
          container.read(downloadServiceProvider).delete(id),
      onFinished: HistoryRepository(db, DateTime.now).addFinished,
      car: CarBrowser(
        cars: CarRepository(db),
        playlists: playlists,
        playback: playback,
        settings: settings,
        // The language may change while the app runs.
        l10n: currentL10n,
        coverUri: CoverCacheManager.instance.carCoverUri,
        bookmarks: BookmarkRepository(db, DateTime.now),
        bookmarkLabel: l10n.bookmarkAdd,
      ),
      carConnected: CarConnection.isConnected,
      chapterStarts: (id) =>
          container.read(chapterServiceProvider).chapterStarts(id),
      shakes: ShakeSensor().shakes,
    ),
    // Reuse the bounded cover cache instead of a second, separate image cache.
    cacheManager: CoverCacheManager.instance,
    config: AudioServiceConfig(
      androidNotificationChannelId:
          'io.github.rainerwingel.aurallisten.playback',
      androidNotificationChannelName: l10n.notificationChannelPlayback,
      // White silhouette for the status bar (tool/icon/make_icons.py); the
      // coloured launcher icon would show up as a blank square there.
      androidNotificationIcon: 'drawable/ic_stat_podcast',
      // Keep the service in the foreground while paused: Android 12+ may forbid
      // restarting it from the background (Samsung is strict). The handler stops
      // it itself after 10 minutes of pause (docs/playback.md).
      androidStopForegroundOnPause: false,
      rewindInterval: PodcastAudioHandler.rewindInterval,
      fastForwardInterval: PodcastAudioHandler.fastForwardInterval,
      // Notification artwork is decoded small to save RAM.
      artDownscaleWidth: 512,
      artDownscaleHeight: 512,
      // Android Auto shows its menus as lists (docs/playback.md).
      androidBrowsableRootExtras: CarBrowser.rootExtras,
    ),
  );

  container = ProviderContainer(
    overrides: [
      databaseProvider.overrideWithValue(db),
      audioHandlerProvider.overrideWithValue(handler),
      wallpaperColorProvider.overrideWithValue(wallpaperColor),
      errorLogProvider.overrideWithValue(errorLog),
    ],
  );

  unawaited(handler.restoreLastEpisode());
  // Lives as long as the app, like the container.
  final notifier = NewEpisodeNotifier(
    db: db,
    settings: settings,
    clock: DateTime.now,
    l10n: currentL10n,
  )..start();
  // Android may have started the app only to search for new episodes, without
  // a screen (docs/background-search.md).
  BackgroundSearchRunner(
    appStart: _startup(container, errorLog),
    refresh: () => _refresh(container, errorLog),
    inUse: () =>
        handler.playbackState.value.processingState !=
        AudioProcessingState.idle,
    newEpisodes: ({required showing}) => _step<NewEpisodesMessage?>(
      errorLog,
      'new episodes',
      () => notifier.collect(showing: showing),
    ),
  ).listen();

  runApp(
    UncontrolledProviderScope(
      container: container,
      child: const AuralListenApp(),
    ),
  );
}

/// Background work after the UI is up: finish downloads that completed while
/// the app was closed, refresh feeds, then clean up / auto-download. Never
/// throws; returns the result of the refresh (null = failed).
Future<RefreshSummary?> _startup(
  ProviderContainer container,
  ErrorLog log,
) async {
  Future<void> step(String name, Future<void> Function() run) =>
      _step(log, name, run);
  final downloads = container.read(downloadServiceProvider);
  await step('downloads', downloads.start);
  // Chapter pictures of gone episodes / above the size limit.
  await step(
    'chapter images',
    container.read(chapterServiceProvider).cleanUpImages,
  );
  // Covers above the size limit (the count limit alone allows ~1 GB).
  await step('cover cache', CoverCacheManager.instance.trimToSize);
  return _refresh(container, log);
}

/// Refreshes all feeds, then cleans up and downloads.
Future<RefreshSummary?> _refresh(
  ProviderContainer container,
  ErrorLog log,
) async {
  final summary = await _step(
    log,
    'refresh',
    container.read(podcastRepositoryProvider).refreshAll,
  );
  await _step(
    log,
    'maintenance',
    container.read(downloadServiceProvider).runMaintenance,
  );
  return summary;
}

/// Each step runs even if one before it failed (bug 2026-12-01: one error
/// skipped the clean-up for the whole session).
Future<T?> _step<T>(ErrorLog log, String name, Future<T> Function() run) async {
  try {
    return await run();
  } on Object catch (e, stack) {
    log.record(e, stack, source: 'startup $name');
    return null;
  }
}
