import 'dart:async';
import 'dart:io';

import 'package:dynamic_color/dynamic_color.dart';
import 'package:flutter/material.dart' show Color, ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:path_provider/path_provider.dart';

import '../audio/audio_providers.dart';
import '../core/app_color.dart';
import '../core/app_language.dart';
import '../core/clock.dart';
import '../core/panel_design.dart';
import 'background_search.dart';
import 'backup/backup_service.dart';
import 'bookmark_repository.dart';
import 'chapters/chapter_image_store.dart';
import 'chapters/chapter_service.dart';
import 'db/app_database.dart';
import 'directory/directory_search.dart';
import 'feed/feed_fetcher.dart';
import 'history_repository.dart';
import 'hot_sources.dart';
import 'new_episode_notifier.dart';
import 'opml_importer.dart';
import 'playback_repository.dart';
import 'playlist_repository.dart';
import 'podcast_repository.dart';
import 'podcast_tags.dart';
import 'settings_keys.dart';
import 'settings_repository.dart';
import 'storage/cover_cache.dart';
import 'storage/download_engine.dart';
import 'storage/download_service.dart';

// App-wide singletons (think: services registered in a DI container).
// Each one closes its resources in ref.onDispose – see docs/eviction.md.

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final httpClientProvider = Provider<http.Client>((ref) {
  // A server that never answers the connection attempt must not hold a
  // request for minutes (docs/feeds-and-directories.md).
  final client = IOClient(
    HttpClient()..connectionTimeout = const Duration(seconds: 15),
  );
  ref.onDispose(client.close);
  return client;
});

final coverCacheProvider = Provider<CoverCache>(
  (ref) => const DefaultCoverCache(),
);

final podcastRepositoryProvider = Provider<PodcastRepository>((ref) {
  final repository = PodcastRepository(
    db: ref.watch(databaseProvider),
    fetcher: FeedFetcher(ref.watch(httpClientProvider)),
    clock: ref.watch(clockProvider),
    coverCache: ref.watch(coverCacheProvider),
    filesCleaner: ref.watch(downloadServiceProvider),
    newEpisodePlaylister: ref.watch(downloadServiceProvider),
  );
  ref.onDispose(repository.dispose);
  return repository;
});

/// "2 of 11 · Podcast" while all feeds are refreshed; null otherwise.
final refreshProgressProvider = StreamProvider<RefreshProgress?>(
  (ref) => ref.watch(podcastRepositoryProvider).watchRefreshProgress(),
);

/// Native downloader; tests override it with a fake.
final downloadEngineProvider = Provider<DownloadEngine>((ref) {
  final engine = BackgroundDownloadEngine(ref.watch(httpClientProvider));
  ref.onDispose(engine.dispose);
  return engine;
});

/// Where downloaded episodes live (app-private, no permission needed).
Future<Directory> defaultEpisodesDirectory() async =>
    Directory('${(await getApplicationSupportDirectory()).path}/episodes');

final episodesDirectoryProvider = Provider<Future<Directory> Function()>(
  (ref) => defaultEpisodesDirectory,
);

final downloadServiceProvider = Provider<DownloadService>((ref) {
  final episodesDirectory = ref.watch(episodesDirectoryProvider);
  final service = DownloadService(
    db: ref.watch(databaseProvider),
    engine: ref.watch(downloadEngineProvider),
    clock: ref.watch(clockProvider),
    episodesDirectory: episodesDirectory,
    // background_downloader's partial files: app support directory (parent of
    // episodes/) and app cache. On Android both sit in the app's data
    // directory (files/, cache/ = getTemporaryDirectory()); derived without a
    // plugin call so tests that replace the episodes folder stay offline.
    downloaderTempDirectories: () async {
      final support = (await episodesDirectory()).parent;
      return [support, Directory('${support.parent.path}/cache')];
    },
    currentEpisodeId: () => ref.read(audioHandlerProvider).currentEpisodeId,
    playlists: ref.watch(playlistRepositoryProvider),
  );
  ref.onDispose(service.dispose);
  return service;
});

/// Download row per episode id (small: only downloaded episodes).
final downloadStatesProvider = StreamProvider<Map<int, Download>>(
  (ref) => ref.watch(downloadServiceProvider).watchStates(),
);

/// Progress 0…1 of running downloads by episode id.
final downloadProgressProvider = StreamProvider.autoDispose<Map<int, double>>(
  (ref) => ref.watch(downloadServiceProvider).progress,
);

final downloadItemsProvider = StreamProvider.autoDispose<List<DownloadItem>>(
  (ref) => ref.watch(downloadServiceProvider).watchAll(),
);

final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => SettingsRepository(ref.watch(databaseProvider)),
);

/// Optionen → Suche im Hintergrund.
final backgroundSearchProvider = StreamProvider<BackgroundSearch>(
  (ref) => ref
      .watch(settingsRepositoryProvider)
      .watch(SettingsKeys.backgroundSearch)
      .map(BackgroundSearch.decode),
);

/// Android's scheduler for it (fake in tests).
final backgroundSearchSchedulerProvider = Provider<BackgroundSearchScheduler>(
  (ref) => const AndroidBackgroundSearchScheduler(),
);

/// Android's permission for notifications (fake in tests).
final notificationAccessProvider = Provider<NotificationAccess>(
  (ref) => const AndroidNotificationAccess(),
);

final notificationsAllowedProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.watch(notificationAccessProvider).isAllowed(),
);

final backgroundRunsProvider = FutureProvider.autoDispose<List<BackgroundRun>>(
  (ref) => ref.watch(backgroundSearchSchedulerProvider).runs(),
);

final playbackRepositoryProvider = Provider<PlaybackRepository>(
  (ref) =>
      PlaybackRepository(ref.watch(databaseProvider), ref.watch(clockProvider)),
);

final playlistRepositoryProvider = Provider<PlaylistRepository>(
  (ref) =>
      PlaylistRepository(ref.watch(databaseProvider), ref.watch(clockProvider)),
);

final playlistsProvider = StreamProvider.autoDispose<List<PlaylistSummary>>(
  (ref) => ref.watch(playlistRepositoryProvider).watchPlaylists(),
);

final playlistProvider = StreamProvider.autoDispose.family<Playlist?, int>(
  (ref, id) => ref.watch(playlistRepositoryProvider).watchPlaylist(id),
);

final playlistEntriesProvider = StreamProvider.autoDispose
    .family<List<PlaylistEntry>, int>(
      (ref, id) => ref.watch(playlistRepositoryProvider).watchEntries(id),
    );

/// Episodes in at least one playlist (playlist mark in the episode rows).
final episodesInPlaylistsProvider = StreamProvider.autoDispose<Set<int>>(
  (ref) => ref.watch(playlistRepositoryProvider).watchEpisodeIdsInPlaylists(),
);

final directorySearchProvider = Provider<DirectorySearch>((ref) {
  final client = ref.watch(httpClientProvider);
  return DirectorySearch([ItunesDirectory(client), FyydDirectory(client)]);
});

final opmlImporterProvider = Provider<OpmlImporter>(
  (ref) => OpmlImporter(ref.watch(podcastRepositoryProvider)),
);

// Screen-level data streams. autoDispose cancels the DB query when no
// widget listens any more.

final podcastsProvider = StreamProvider.autoDispose<List<Podcast>>(
  (ref) => ref.watch(podcastRepositoryProvider).watchPodcasts(),
);

final podcastTagRepositoryProvider = Provider<PodcastTagRepository>(
  (ref) => PodcastTagRepository(ref.watch(databaseProvider)),
);

/// Tags by podcast id (docs/tags.md).
final podcastTagsProvider =
    StreamProvider.autoDispose<Map<int, Set<PodcastTag>>>(
      (ref) => ref.watch(podcastTagRepositoryProvider).watchAll(),
    );

/// Episodes found by the search in the Abos tab (docs/ui-ux.md).
final subscriptionEpisodeSearchProvider = FutureProvider.autoDispose
    .family<List<EpisodeWithPodcast>, String>(
      (ref, query) =>
          ref.watch(podcastRepositoryProvider).searchEpisodes(query),
    );

/// Cover numbers of a podcast's episodes (episode id → number).
/// Show notes of one episode (episode menu, player "Description" section);
/// loaded only while shown, dropped again afterwards (autoDispose).
final episodeNotesProvider = FutureProvider.autoDispose.family<String?, int>(
  (ref, episodeId) =>
      ref.watch(podcastRepositoryProvider).episodeNotes(episodeId),
);

/// Hosts and guests of one episode (`podcast:person`, docs/ui-ux.md); read
/// only while the description is shown.
final episodePeopleProvider = FutureProvider.autoDispose
    .family<List<Person>, int>(
      (ref, episodeId) =>
          ref.watch(podcastRepositoryProvider).episodePeople(episodeId),
    );

final episodeNumbersProvider = StreamProvider.autoDispose
    .family<Map<int, String>, int>(
      (ref, podcastId) =>
          ref.watch(podcastRepositoryProvider).watchEpisodeNumbers(podcastId),
    );

/// Seasons of a podcast, ascending; empty = no seasons (docs/ui-ux.md).
final podcastSeasonsProvider = StreamProvider.autoDispose
    .family<List<int>, int>(
      (ref, podcastId) =>
          ref.watch(podcastRepositoryProvider).watchSeasons(podcastId),
    );

final hasFeedNumbersProvider = StreamProvider.autoDispose.family<bool, int>(
  (ref, podcastId) =>
      ref.watch(podcastRepositoryProvider).watchHasFeedNumbers(podcastId),
);

/// Unplayed episodes per podcast id (badges in the subscriptions grid).
final unplayedCountsProvider = StreamProvider.autoDispose<Map<int, int>>(
  (ref) => ref.watch(podcastRepositoryProvider).watchUnplayedCounts(),
);

final podcastProvider = StreamProvider.autoDispose.family<Podcast?, int>(
  (ref, id) => ref.watch(podcastRepositoryProvider).watchPodcast(id),
);

final podcastEpisodesProvider = StreamProvider.autoDispose
    .family<List<Episode>, int>((ref, podcastId) {
      // Serial podcasts list in listening order (docs/ui-ux.md "Staffeln").
      final serial = ref.watch(
        podcastProvider(podcastId).select((p) => p.value?.serial ?? false),
      );
      return ref
          .watch(podcastRepositoryProvider)
          .watchEpisodes(podcastId, serial: serial);
    });

final latestEpisodesProvider =
    StreamProvider.autoDispose<List<EpisodeWithPodcast>>(
      (ref) => ref.watch(podcastRepositoryProvider).watchLatestEpisodes(),
    );

/// Comparison keys of all subscribed feed URLs (see [feedUrlKey]),
/// used to mark search results as "already subscribed".
final subscribedFeedKeysProvider = Provider.autoDispose<Set<String>>((ref) {
  final podcasts = ref.watch(podcastsProvider).value ?? const <Podcast>[];
  return {for (final p in podcasts) feedUrlKey(p.feedUrl)};
});

/// Directory search for one term; cached while the search screen shows it.
final directorySearchResultsProvider = FutureProvider.autoDispose
    .family<DirectorySearchOutcome, String>(
      (ref, term) => ref.watch(directorySearchProvider).search(term),
    );

/// The most popular podcasts (Apple's chart) of the app language's country
/// ([AppLanguage.chartCountry]).
final directoryTopProvider = FutureProvider.autoDispose<DirectorySearchOutcome>(
  (ref) {
    final language = ref.watch(appLanguageProvider).value ?? AppLanguage.de;
    return ref.watch(directorySearchProvider).top(language.chartCountry);
  },
);

/// Freshly added podcasts (fyyd) in the language of the app.
final directoryLatestProvider =
    FutureProvider.autoDispose<DirectorySearchOutcome>((ref) {
      final language = ref.watch(appLanguageProvider).value ?? AppLanguage.de;
      return ref.watch(directorySearchProvider).latest(language.name);
    });

/// Storage limit for downloads in bytes (setting, default 5 GB).
final downloadLimitProvider = StreamProvider.autoDispose<int>(
  (ref) => ref
      .watch(settingsRepositoryProvider)
      .watch(SettingsKeys.downloadLimitBytes)
      .map((v) => int.tryParse(v ?? '') ?? DownloadService.defaultLimitBytes),
);

final podcastThemesProvider = StreamProvider.autoDispose
    .family<List<PodcastTheme>, int>(
      (ref, podcastId) =>
          ref.watch(podcastRepositoryProvider).watchThemes(podcastId),
    );

/// Where pictures embedded in MP3 chapters are kept (app-private).
Future<Directory> defaultChapterImagesDirectory() async => Directory(
  '${(await getApplicationSupportDirectory()).path}/chapter_images',
);

final chapterImagesDirectoryProvider = Provider<Future<Directory> Function()>(
  (ref) => defaultChapterImagesDirectory,
);

final chapterImageStoreProvider = Provider<ChapterImageStore>(
  (ref) => ChapterImageStore(ref.watch(chapterImagesDirectoryProvider)),
);

/// The file of a chapter picture stored locally (null: gone).
final chapterImageFileProvider = FutureProvider.autoDispose
    .family<File?, String>(
      (ref, reference) => ref.watch(chapterImageStoreProvider).file(reference),
    );

final chapterServiceProvider = Provider<ChapterService>(
  (ref) => ChapterService(
    db: ref.watch(databaseProvider),
    client: ref.watch(httpClientProvider),
    localFile: (id) => ref.read(downloadServiceProvider).localFile(id),
    images: ref.watch(chapterImageStoreProvider),
  ),
);

/// Chapters of an episode; triggers loading from JSON/ID3 on first use.
final chaptersProvider = StreamProvider.autoDispose.family<List<Chapter>, int>((
  ref,
  episodeId,
) {
  final service = ref.watch(chapterServiceProvider);
  unawaited(service.ensureLoaded(episodeId));
  return service.watch(episodeId);
});

final historyRepositoryProvider = Provider<HistoryRepository>(
  (ref) =>
      HistoryRepository(ref.watch(databaseProvider), ref.watch(clockProvider)),
);

/// "Abspielverlauf", newest first.
final playHistoryProvider = StreamProvider.autoDispose<List<HistoryEntry>>(
  (ref) => ref.watch(historyRepositoryProvider).watchAll(),
);

final bookmarkRepositoryProvider = Provider<BookmarkRepository>(
  (ref) =>
      BookmarkRepository(ref.watch(databaseProvider), ref.watch(clockProvider)),
);

final episodeBookmarksProvider = StreamProvider.autoDispose
    .family<List<Bookmark>, int>(
      (ref, episodeId) =>
          ref.watch(bookmarkRepositoryProvider).watchForEpisode(episodeId),
    );

final allBookmarksProvider = StreamProvider.autoDispose<List<BookmarkEntry>>(
  (ref) => ref.watch(bookmarkRepositoryProvider).watchAll(),
);

/// Directory for short-lived files (backup snapshots); overridden in tests.
final tempDirectoryProvider = Provider<Future<Directory> Function()>(
  (ref) =>
      () async =>
          Directory('${(await getTemporaryDirectory()).path}/aapodcastguru'),
);

final backupServiceProvider = Provider<BackupService>(
  (ref) => BackupService(
    db: ref.watch(databaseProvider),
    clock: ref.watch(clockProvider),
    tempDirectory: ref.watch(tempDirectoryProvider),
  ),
);

/// UI language chosen by the user; null = not chosen yet (first start).
final appLanguageProvider = StreamProvider<AppLanguage?>(
  (ref) => ref
      .watch(settingsRepositoryProvider)
      .watch(SettingsKeys.language)
      .map(AppLanguage.fromSetting),
);

/// Main color chosen in Optionen (default: orange).
final appColorProvider = StreamProvider<AppColor>(
  (ref) => ref
      .watch(settingsRepositoryProvider)
      .watch(SettingsKeys.appColor)
      .map(AppColor.fromSetting),
);

/// Main color of the phone's wallpaper (Android 12+ "Material You"); null
/// where the system offers none (older Android, tests). Read once in
/// `main.dart` before the first frame ([readWallpaperColor]) and passed in
/// as an override, so the app never flashes orange at start.
final wallpaperColorProvider = Provider<Color?>((ref) => null);

Future<Color?> readWallpaperColor() async {
  try {
    return (await DynamicColorPlugin.getCorePalette())?.toColorScheme().primary;
  } on Object {
    return null;
  }
}

/// The color actually in use: "wallpaper" becomes [AppColor.fallback] on
/// phones without wallpaper colors.
final effectiveAppColorProvider = Provider<AppColor>((ref) {
  final chosen = ref.watch(appColorProvider).value ?? AppColor.standard;
  return chosen == AppColor.wallpaper &&
          ref.watch(wallpaperColorProvider) == null
      ? AppColor.fallback
      : chosen;
});

/// The seed the app's palette is built from right now.
final seedColorProvider = Provider<Color>(
  (ref) =>
      ref.watch(effectiveAppColorProvider).seed ??
      ref.watch(wallpaperColorProvider) ??
      AppColor.fallback.seed!,
);

/// Player: total length instead of the remaining time (tap toggles it).
/// Podcasts and topics whose new episodes get a 🔥 on Start.
final hotSourcesProvider = StreamProvider.autoDispose<HotSources>(
  (ref) => ref.watch(podcastRepositoryProvider).watchHotSources(),
);

/// Setting "Fertige Folgen aus Playlist entfernen" (default: after 10 min).
final finishedRemovalProvider = StreamProvider.autoDispose<FinishedRemoval>(
  (ref) => ref
      .watch(settingsRepositoryProvider)
      .watch(SettingsKeys.removeFinished)
      .map(FinishedRemoval.fromSetting),
);

final showTotalTimeProvider = StreamProvider<bool>(
  (ref) => ref
      .watch(settingsRepositoryProvider)
      .watch(SettingsKeys.showTotalTime)
      .map((v) => v == 'true'),
);

/// Background design of the player's control panel (Optionen → Design).
final panelDesignProvider = StreamProvider<PanelDesign>(
  (ref) => ref
      .watch(settingsRepositoryProvider)
      .watch(SettingsKeys.panelDesign)
      .map(PanelDesign.fromSetting),
);

/// The player's control panel takes the cover's main color (Optionen →
/// Design; default, user wish 2026-12-02); false = app color.
final panelColorFromCoverProvider = StreamProvider<bool>(
  (ref) => ref
      .watch(settingsRepositoryProvider)
      .watch(SettingsKeys.panelColor)
      .map((value) => value != 'app'),
);

/// Light/dark mode chosen in Optionen (default: follow the system).
final themeModeProvider = StreamProvider<ThemeMode>(
  (ref) => ref
      .watch(settingsRepositoryProvider)
      .watch(SettingsKeys.themeMode)
      .map(
        (v) => ThemeMode.values.firstWhere(
          (m) => m.name == v,
          orElse: () => ThemeMode.system,
        ),
      ),
);
