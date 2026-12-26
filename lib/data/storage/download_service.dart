import 'dart:async';
import 'dart:io';

import 'package:drift/drift.dart';

import '../../core/clock.dart';
import '../db/app_database.dart';
import '../playlist_repository.dart';
import '../podcast_repository.dart'
    show
        NewEpisodePlaylister,
        PodcastFilesCleaner,
        PodcastRepository,
        autoDownloadThemesOf;
import '../settings_keys.dart';
import '../video_episodes.dart';
import 'download_engine.dart';

/// A download row with its episode and podcast, for the Downloads tab.
typedef DownloadItem = ({Download download, Episode episode, Podcast podcast});

/// Result of one maintenance run (reconcile + evict + auto-download).
typedef MaintenanceResult = ({int freedBytes, int queued});

/// Downloads, the files on disk and all eviction rules (docs/eviction.md).
///
/// Invariants: the database is the only truth; every audio file in the
/// episodes directory has a `downloads` row with state `done` and vice versa.
/// Everything else is removed by [reconcile].
class DownloadService implements PodcastFilesCleaner, NewEpisodePlaylister {
  DownloadService({
    required this._db,
    required this._engine,
    required this._clock,
    required this._episodesDirectory,
    required this._downloaderTempDirectories,
    required this._currentEpisodeId,
    this._playlists,
  }) {
    // Listen right away so no completion event can be missed.
    _subscription = _engine.events.listen(_onEvent);
  }

  final AppDatabase _db;
  final DownloadEngine _engine;
  final Clock _clock;
  final Future<Directory> Function() _episodesDirectory;

  /// Where background_downloader keeps its partial files (app cache and app
  /// support directory). Leftovers there are deleted by [reconcile].
  final Future<List<Directory>> Function() _downloaderTempDirectories;

  /// Name prefix of background_downloader's partial files
  /// (`DownloadTaskRunner.kt`: `com.bbflight.background_downloader<random>`).
  static const downloaderTempPrefix = 'com.bbflight.background_downloader';

  /// The episode loaded in the player – never deleted automatically.
  final int? Function() _currentEpisodeId;

  /// For the per-podcast target playlist of auto-downloads (optional).
  final PlaylistRepository? _playlists;

  /// Played downloads are deleted this long after they were played.
  static const deletePlayedAfter = Duration(hours: 96);

  static const defaultLimitBytes = 5 * 1024 * 1024 * 1024;

  /// Auto-download tries a failed episode again at the next maintenance runs,
  /// this many failures in total (each with the engine's own retries). After
  /// that it gives up (e.g. a dead link) and takes the next episode instead.
  static const maxAutoAttempts = 3;

  /// Downloads restarted by [downloadNow]: the "canceled" event of the old
  /// task must not set the new one (already running) back to "queued".
  final _replacing = <int>{};

  /// Episodes being handed to the engine right now ([download],
  /// [downloadNow]): the row exists, but the engine does not know the task
  /// yet (resolving redirects can take seconds). [reconcile] must not remove
  /// such a row, and a second call must not enqueue the same task again (the
  /// engine would start a second worker). Each id is removed in `finally`.
  final _enqueuing = <int>{};

  /// Counts every start of an enqueue, so [reconcile] notices one that began
  /// and ended while it was asking the engine for its tasks.
  var _enqueueStarts = 0;

  /// Serialises [_targetPlaylist], so a deleted playlist is created only once.
  Future<void> _playlistLock = Future.value();

  final _progress = <int, double>{};
  final _progressController = StreamController<Map<int, double>>.broadcast();
  late final StreamSubscription<DownloadEvent> _subscription;
  Future<MaintenanceResult>? _runningMaintenance;

  /// Progress (0…1) of running downloads by episode id.
  Stream<Map<int, double>> get progress async* {
    yield Map.unmodifiable(_progress);
    yield* _progressController.stream;
  }

  // -------------------------------------------------------------- lifecycle

  /// Fetches events that happened while the app was not running.
  Future<void> start() => _engine.start();

  Future<void> dispose() async {
    await _subscription.cancel();
    await _progressController.close();
  }

  // ---------------------------------------------------------------- queries

  /// Download row per episode id, read once (e.g. "Alles downloaden").
  Future<Map<int, Download>> states() async => {
    for (final r in await _db.select(_db.downloads).get()) r.episodeId: r,
  };

  Stream<Map<int, Download>> watchStates() => _db
      .select(_db.downloads)
      .watch()
      .map((rows) => {for (final r in rows) r.episodeId: r});

  Stream<List<DownloadItem>> watchAll() {
    final query =
        _db.select(_db.downloads).join([
          innerJoin(
            _db.episodes,
            _db.episodes.id.equalsExp(_db.downloads.episodeId),
          ),
          innerJoin(
            _db.podcasts,
            _db.podcasts.id.equalsExp(_db.episodes.podcastId),
          ),
        ])..orderBy([
          OrderingTerm.desc(_db.downloads.completedAt),
          OrderingTerm.desc(_db.downloads.createdAt),
        ]);
    return query.watch().map(
      (rows) => [
        for (final row in rows)
          (
            download: row.readTable(_db.downloads),
            episode: row.readTable(_db.episodes),
            podcast: row.readTable(_db.podcasts),
          ),
      ],
    );
  }

  /// The downloaded file, or null (then the episode is streamed).
  Future<File?> localFile(int episodeId) async {
    final row = await _row(episodeId);
    if (row == null || row.state != DownloadState.done) return null;
    final file = await _file(row.relativePath);
    if (file.existsSync()) return file;
    await _deleteRow(episodeId); // file vanished – reconcile the DB
    return null;
  }

  Future<int> totalBytes() async {
    final sum = _db.downloads.sizeBytes.sum();
    final query = _db.selectOnly(_db.downloads)
      ..addColumns([sum])
      ..where(_db.downloads.state.equalsValue(DownloadState.done));
    return await query.map((r) => r.read(sum)).getSingle() ?? 0;
  }

  /// Expected size (from the feed) of downloads queued or running: their
  /// space is taken, e.g. while they wait for Wi-Fi.
  Future<int> _waitingBytes() async {
    final sum = _db.episodes.audioSizeBytes.sum();
    final query =
        _db.selectOnly(_db.downloads).join([
            innerJoin(
              _db.episodes,
              _db.episodes.id.equalsExp(_db.downloads.episodeId),
              useColumns: false,
            ),
          ])
          ..addColumns([sum])
          ..where(
            _db.downloads.state.isInValues([
              DownloadState.queued,
              DownloadState.running,
            ]),
          );
    return await query.map((r) => r.read(sum)).getSingle() ?? 0;
  }

  Future<int> limitBytes() async {
    final row =
        await (_db.select(_db.settings)
              ..where((s) => s.key.equals(SettingsKeys.downloadLimitBytes)))
            .getSingleOrNull();
    return int.tryParse(row?.value ?? '') ?? defaultLimitBytes;
  }

  // ---------------------------------------------------------------- actions

  /// Queues a download. Does nothing if it is already queued or done.
  Future<void> download(int episodeId, {bool wifiOnly = false}) async {
    // Already being enqueued (e.g. auto-download and "download all" at once).
    if (!_startEnqueuing(episodeId)) return;
    try {
      final existing = await _row(episodeId);
      if (existing != null && existing.state != DownloadState.failed) return;
      final episode = await (_db.select(
        _db.episodes,
      )..where((e) => e.id.equals(episodeId))).getSingleOrNull();
      if (episode == null) return;
      // Provisional podcasts can only be streamed (docs/ui-ux.md).
      if (await _isProvisional(episode.podcastId)) return;
      // Auto-download never comes here with a declined one: it is wanted.
      if (episode.downloadDeclined) await _setDeclined(episodeId, false);

      final fileName = '$episodeId.${audioFileExtension(episode)}';
      // A retry keeps the failure count (not part of the companion).
      await _db
          .into(_db.downloads)
          .insertOnConflictUpdate(
            DownloadsCompanion.insert(
              episodeId: Value(episodeId),
              relativePath: fileName,
              state: DownloadState.queued,
              wifiOnly: Value(wifiOnly),
              createdAt: _clock(),
            ),
          );
      await _enqueue(episode, fileName, wifiOnly: wifiOnly);
    } finally {
      _enqueuing.remove(episodeId);
    }
  }

  /// "Herunterladen" in an episode's menu: also appends it to the podcast's
  /// target playlist, if one is set (issue 32). Skipped if it is there
  /// already or its theme is not selected.
  Future<void> downloadByHand(int episodeId, {bool wifiOnly = false}) async {
    await download(episodeId, wifiOnly: wifiOnly);
    final episode = await (_db.select(
      _db.episodes,
    )..where((e) => e.id.equals(episodeId))).getSingleOrNull();
    if (episode == null) return;
    final podcast = await (_db.select(
      _db.podcasts,
    )..where((p) => p.id.equals(episode.podcastId))).getSingleOrNull();
    if (podcast == null || podcast.provisional) return;
    final themes = autoDownloadThemesOf(podcast);
    if (themes != null && !themes.contains(episode.theme)) return;
    await addNewToPlaylist(podcast, [episodeId]);
  }

  /// A download waiting for Wi-Fi starts right away over any network
  /// (user wish 2026-10-05). The engine cannot change a queued task, so it
  /// is canceled and queued again.
  Future<void> downloadNow(int episodeId) async {
    if (!_startEnqueuing(episodeId)) return;
    try {
      final row = await _row(episodeId);
      if (row == null || row.state != DownloadState.queued || !row.wifiOnly) {
        return;
      }
      final episode = await (_db.select(
        _db.episodes,
      )..where((e) => e.id.equals(episodeId))).getSingleOrNull();
      if (episode == null) return;

      _replacing.add(episodeId);
      await _engine.cancel(episodeId);
      await (_db.update(
        _db.downloads,
      )..where((d) => d.episodeId.equals(episodeId))).write(
        const DownloadsCompanion(
          state: Value(DownloadState.queued),
          wifiOnly: Value(false),
        ),
      );
      await _enqueue(episode, row.relativePath, wifiOnly: false);
    } finally {
      _enqueuing.remove(episodeId);
    }
  }

  /// Marks [episodeId] as being enqueued; false if it already is. The caller
  /// removes it again in `finally`.
  bool _startEnqueuing(int episodeId) {
    if (!_enqueuing.add(episodeId)) return false;
    _enqueueStarts++;
    return true;
  }

  Future<void> _enqueue(
    Episode episode,
    String fileName, {
    required bool wifiOnly,
  }) async {
    final accepted = await _engine.enqueue(
      episodeId: episode.id,
      url: episode.audioUrl,
      fileName: fileName,
      wifiOnly: wifiOnly,
    );
    if (!accepted) await _fail(episode.id);
  }

  /// Stops a running download and removes everything belonging to it.
  Future<void> cancel(int episodeId) async {
    await _engine.cancel(episodeId);
    await delete(episodeId);
  }

  /// Deleted or canceled by the user: like [cancel] / [delete], and
  /// auto-download does not bring an unplayed episode back
  /// ([Episodes.downloadDeclined]).
  Future<void> removeByHand(int episodeId) async {
    // First, so a maintenance running right now does not queue it again.
    await _setDeclined(episodeId, true);
    final row = await _row(episodeId);
    await (row?.state == DownloadState.done
        ? delete(episodeId)
        : cancel(episodeId));
  }

  /// Only for unplayed episodes: deleting a played one is tidying up, and
  /// auto-download never takes those.
  Future<void> _setDeclined(int episodeId, bool declined) =>
      (_db.update(_db.episodes)..where(
            (e) =>
                e.id.equals(episodeId) &
                (declined
                    ? e.status.equalsValue(EpisodeStatus.played).not()
                    : const Constant(true)),
          ))
          .write(EpisodesCompanion(downloadDeclined: Value(declined)));

  /// Deletes the file and the row.
  Future<void> delete(int episodeId) async {
    final row = await _row(episodeId);
    if (row != null) await _deleteFile(row.relativePath);
    await _deleteRow(episodeId);
  }

  /// Stops all running downloads (before a backup is restored).
  Future<void> cancelAll() async {
    for (final id in await _engine.activeEpisodeIds()) {
      await _engine.cancel(id);
    }
  }

  /// Called before a podcast is unsubscribed.
  @override
  Future<void> deleteForPodcast(int podcastId) async {
    final rows = await _rowsWhere(_db.episodes.podcastId.equals(podcastId));
    for (final row in rows) {
      if (row.state == DownloadState.queued ||
          row.state == DownloadState.running) {
        await _engine.cancel(row.episodeId);
      }
      await delete(row.episodeId);
    }
  }

  // ------------------------------------------------------------ maintenance

  /// Reconcile, delete played downloads, enforce the limit, auto-download.
  /// Runs at app start and after every refresh. Concurrent calls share a run.
  Future<MaintenanceResult> runMaintenance() => _runningMaintenance ??=
      _maintenance().whenComplete(() => _runningMaintenance = null);

  Future<MaintenanceResult> _maintenance() async {
    var freed = await reconcile();
    freed += await evictPlayed();
    freed += await enforceLimit();
    final queued = await autoDownload();
    return (freedBytes: freed, queued: queued);
  }

  /// Makes disk and database agree. Returns the number of bytes freed.
  Future<int> reconcile() async {
    final dir = await _episodesDirectory();
    final active = await _engine.activeEpisodeIds();
    final rows = {
      for (final r in await _db.select(_db.downloads).get()) r.relativePath: r,
    };

    // 1. Files without a matching row → delete (orphans, leftovers).
    var freed = 0;
    if (dir.existsSync()) {
      for (final entity in dir.listSync()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        final row = rows[name];
        // Files only appear here once complete (the engine moves them in at
        // the end), so any file with a non-failed row is valid; step 2 marks
        // it "done" if the completion event was missed.
        final keep = row != null && row.state != DownloadState.failed;
        if (!keep) {
          freed += entity.lengthSync();
          entity.deleteSync();
        }
      }
    }

    // 2. Rows without a file / without a running task → fix or remove.
    // Rows being enqueued right now count as running (the engine learns
    // about the task only at the end of the enqueue).
    bool unknownTask(int id, Set<int> active) =>
        !active.contains(id) && !_enqueuing.contains(id);
    final orphanedTasks = <Download>[];
    for (final row in rows.values) {
      final file = await _file(row.relativePath);
      switch (row.state) {
        case DownloadState.done when !file.existsSync():
          await _deleteRow(row.episodeId);
        case DownloadState.queued || DownloadState.running
            when unknownTask(row.episodeId, active):
          orphanedTasks.add(row);
        default:
          break;
      }
    }
    if (orphanedTasks.isNotEmpty) {
      // Ask again: an enqueue may have finished since the first answer.
      final activeNow = await _engine.activeEpisodeIds();
      for (final row in orphanedTasks) {
        if (!unknownTask(row.episodeId, activeNow)) continue;
        final file = await _file(row.relativePath);
        if (file.existsSync()) {
          await _markDone(row.episodeId, file);
        } else {
          await _deleteRow(row.episodeId);
        }
      }
    }

    // 3. Partial files of background_downloader. It deletes them itself,
    // except after a final failure it could resume (server accepts ranges,
    // > 1 MB) and when the process dies mid-download – then they stay forever.
    // Only safe while no download runs at all.
    freed += await _deleteDownloaderTempFiles();
    return freed;
  }

  /// Deletes background_downloader's leftover partial files if no download
  /// is running or being enqueued. Returns the bytes freed.
  Future<int> _deleteDownloaderTempFiles() async {
    final dirs = await _downloaderTempDirectories();
    final starts = _enqueueStarts;
    if (_enqueuing.isNotEmpty) return 0;
    if ((await _engine.activeEpisodeIds()).isNotEmpty) return 0;
    // An enqueue started meanwhile: its task may already be writing.
    if (_enqueuing.isNotEmpty || _enqueueStarts != starts) return 0;
    // From here on synchronous: nothing can be enqueued in between.
    var freed = 0;
    for (final dir in dirs) {
      if (!dir.existsSync()) continue;
      for (final entity in dir.listSync(followLinks: false)) {
        if (entity is! File) continue;
        if (!entity.uri.pathSegments.last.startsWith(downloaderTempPrefix)) {
          continue;
        }
        freed += entity.lengthSync();
        entity.deleteSync();
      }
    }
    return freed;
  }

  /// Deletes played downloads 96 h after they were played (per-podcast
  /// switch) – except episodes still in a playlist (played to the end from
  /// another one, docs/eviction.md) and those downloaded again since, which
  /// get 96 h from then on.
  Future<int> evictPlayed() async {
    final cutoff = _clock().subtract(deletePlayedAfter);
    final rows = await _rowsWhere(
      _db.downloads.state.equalsValue(DownloadState.done) &
          _db.episodes.status.equalsValue(EpisodeStatus.played) &
          _db.episodes.playedAt.isSmallerOrEqualValue(cutoff) &
          _db.podcasts.autoDeletePlayed.equals(true) &
          _downloadedAgainSince(cutoff).not() &
          _notInAnyPlaylist(),
    );
    return _deleteAll(rows);
  }

  /// Over the limit: delete played downloads, oldest first. Unplayed
  /// downloads and episodes still in a playlist are never deleted
  /// automatically, played ones downloaded again not in the first 96 h.
  Future<int> enforceLimit() async {
    var excess = await totalBytes() - await limitBytes();
    if (excess <= 0) return 0;
    final rows = await _rowsWhere(
      _db.downloads.state.equalsValue(DownloadState.done) &
          _db.episodes.status.equalsValue(EpisodeStatus.played) &
          _downloadedAgainSince(_clock().subtract(deletePlayedAfter)).not() &
          _notInAnyPlaylist(),
      orderBy: OrderingTerm.asc(_db.episodes.playedAt),
    );
    final toDelete = <Download>[];
    for (final row in rows) {
      if (excess <= 0) break;
      if (row.episodeId == _currentEpisodeId()) continue;
      toDelete.add(row);
      excess -= row.sizeBytes ?? 0;
    }
    return _deleteAll(toDelete);
  }

  /// Queues unplayed episodes of podcasts with auto-download, up to their
  /// limit, as long as the storage limit allows: first those waiting in the
  /// podcast's target playlist, in playing order, then the newest. Failed
  /// ones among them are tried again (max. [maxAutoAttempts] failures).
  /// Returns the count.
  Future<int> autoDownload() async {
    var budget =
        await limitBytes() - await totalBytes() - await _waitingBytes();
    if (budget <= 0) return 0;

    final podcasts =
        await (_db.select(_db.podcasts)..where(
              (p) =>
                  p.autoDownloadMode.equalsValue(AutoDownloadMode.off).not() &
                  p.provisional.equals(false),
            ))
            .get();

    var queued = 0;
    for (final podcast in podcasts) {
      // Optional theme filter (network feeds): only selected sub-series.
      final themes = autoDownloadThemesOf(podcast);
      if (themes != null && themes.isEmpty) continue;
      Expression<bool> inThemes(GeneratedColumn<String> column) =>
          themes == null ? const Constant(true) : column.isIn(themes);

      final existing = await _rowsWhere(
        _db.episodes.podcastId.equals(podcast.id) &
            inThemes(_db.episodes.theme) &
            _db.episodes.status.equalsValue(EpisodeStatus.played).not() &
            _db.downloads.state.equalsValue(DownloadState.failed).not(),
      );
      final missing = podcast.autoDownloadMaxEpisodes - existing.length;
      if (missing <= 0) continue;

      final candidates =
          await (_db.select(_db.episodes)
                ..where(
                  (e) =>
                      e.podcastId.equals(podcast.id) &
                      inThemes(e.theme) &
                      // Started ones only if they wait in the target playlist
                      // (user wish 2026-12-26).
                      (e.status.equalsValue(EpisodeStatus.newEpisode) |
                          (podcast.autoPlaylistId == null
                              ? const Constant(false)
                              : e.status.equalsValue(EpisodeStatus.inProgress) &
                                    _positionIn(
                                      podcast.autoPlaylistId!,
                                      e.id,
                                    ).isNotNull())) &
                      e.downloadDeclined.equals(false) &
                      // No download yet – or a failed one that is tried
                      // again (up to maxAutoAttempts failures).
                      e.id.isNotInQuery(
                        _db.selectOnly(_db.downloads)
                          ..addColumns([_db.downloads.episodeId])
                          ..where(
                            _db.downloads.state
                                    .equalsValue(DownloadState.failed)
                                    .not() |
                                _db.downloads.failedAttempts
                                    .isBiggerOrEqualValue(maxAutoAttempts),
                          ),
                      ),
                )
                // The next ones in the target playlist first (user wish
                // 2026-12-26). Then for serial podcasts the next ones to hear
                // (oldest in listening order); otherwise the newest.
                ..orderBy([
                  if (podcast.autoPlaylistId case final playlistId?)
                    (e) => OrderingTerm(
                      expression: _positionIn(playlistId, e.id),
                      nulls: NullsOrder.last,
                    ),
                  if (podcast.serial)
                    ...PodcastRepository.serialOrder
                  else
                    (e) => OrderingTerm(
                      expression: e.pubDate,
                      mode: OrderingMode.desc,
                      nulls: NullsOrder.last,
                    ),
                ])
                ..limit(missing))
              .get();

      // Too large for the rest of the limit: only this one waits, smaller
      // ones and the other podcasts go on.
      final chosen = <Episode>[];
      for (final episode in candidates) {
        final size = episode.audioSizeBytes ?? 0;
        if (size > budget) continue;
        budget -= size;
        chosen.add(episode);
      }
      if (chosen.isEmpty) continue;

      // Optional per podcast: older episodes join the playlist now; new ones
      // did on arrival and stay out if removed by hand since. Oldest first
      // like everywhere in playlists (serial: already in listening order).
      final joining = [
        for (final e in podcast.serial ? chosen : chosen.reversed)
          if (!e.playlistOffered) e.id,
      ];
      if (joining.isNotEmpty) await addNewToPlaylist(podcast, joining);

      for (final episode in chosen) {
        await download(
          episode.id,
          // Videos are many times larger: never over mobile data on their
          // own (docs/eviction.md).
          wifiOnly:
              podcast.autoDownloadMode == AutoDownloadMode.wifiOnly ||
              episode.isVideo,
        );
        queued++;
      }
    }
    return queued;
  }

  /// Appends episodes to the podcast's target playlist, if it has one, and
  /// remembers that ([Episodes.playlistOffered]). Those a refresh just fetched
  /// come here without a download (user wish 2026-10-10).
  @override
  Future<void> addNewToPlaylist(Podcast podcast, List<int> episodeIds) async {
    if (await _targetPlaylist(podcast) case final playlistId?) {
      await _db.transaction(() async {
        await _playlists?.addAll(playlistId, episodeIds);
        await (_db.update(_db.episodes)..where((e) => e.id.isIn(episodeIds)))
            .write(const EpisodesCompanion(playlistOffered: Value(true)));
      });
    }
  }

  // --------------------------------------------------------------- internals

  /// The podcast's target playlist for auto-downloads (null = none). A
  /// renamed playlist updates the stored name; a deleted one is created again
  /// under the stored name (user wish 2026-09-30). One call at a time, so
  /// two podcasts sharing a deleted playlist do not create it twice.
  Future<int?> _targetPlaylist(Podcast podcast) {
    final result = _playlistLock.then((_) => _resolveTargetPlaylist(podcast));
    // The lock only waits for the end; errors go to the caller.
    _playlistLock = result.then((_) {}, onError: (Object _) {});
    return result;
  }

  Future<int?> _resolveTargetPlaylist(Podcast stale) async {
    final playlists = _playlists;
    if (playlists == null) return null;
    // Read again: an earlier call may have pointed it to a new playlist.
    final podcast = await (_db.select(
      _db.podcasts,
    )..where((p) => p.id.equals(stale.id))).getSingleOrNull();
    final id = podcast?.autoPlaylistId;
    final name = podcast?.autoPlaylistName;
    if (podcast == null || id == null || name == null) return null;
    final all = await playlists.playlists();
    final existing = all.where((p) => p.id == id).firstOrNull;
    if (existing != null) {
      if (existing.name != name) {
        await _setAutoPlaylist(podcast.id, existing.id, existing.name);
      }
      return existing.id;
    }
    // Deleted: reuse a playlist with that name, else create it – once for
    // every podcast that pointed to the deleted one.
    final target =
        all.where((p) => p.name == name).firstOrNull?.id ??
        await playlists.create(name);
    await (_db.update(
      _db.podcasts,
    )..where((p) => p.autoPlaylistId.equals(id))).write(
      PodcastsCompanion(
        autoPlaylistId: Value(target),
        autoPlaylistName: Value(name),
      ),
    );
    return target;
  }

  Future<void> _setAutoPlaylist(int podcastId, int id, String name) =>
      (_db.update(_db.podcasts)..where((p) => p.id.equals(podcastId))).write(
        PodcastsCompanion(
          autoPlaylistId: Value(id),
          autoPlaylistName: Value(name),
        ),
      );

  Future<void> _onEvent(DownloadEvent event) async {
    final id = event.episodeId;
    // The replaced task's "canceled" is ignored once; any other event comes
    // from the new task, so a "canceled" that never came is forgotten.
    if (event is DownloadCanceled && _replacing.remove(id)) return;
    _replacing.remove(id);
    switch (event) {
      case DownloadStarted():
        await _setState(id, DownloadState.running);
      case DownloadWaiting():
        await _backToQueued(id);
      case DownloadProgress(:final fraction):
        _progress[id] = fraction;
        _emitProgress();
      case DownloadCompleted():
        _clearProgress(id);
        final row = await _row(id);
        if (row == null) {
          // Row was deleted meanwhile (canceled / unsubscribed): drop the file.
          await reconcile();
          return;
        }
        final file = await _file(row.relativePath);
        if (file.existsSync()) {
          await _markDone(id, file);
        } else {
          await _fail(id);
        }
      case DownloadFailed():
        _clearProgress(id);
        await _fail(id);
      case DownloadCanceled():
        // Not a cancel by the user: our own cancel paths (cancel,
        // deleteForPodcast, downloadNow) remove or replace the row themselves.
        // The plugin also reports "canceled" when Android stops the worker,
        // e.g. because the network is gone – WorkManager starts it again
        // later. Deleting the row here showed the episode as not downloading,
        // a new tap then started a second worker (bug 2026-10-21, docs/eviction.md).
        await _backToQueued(id);
    }
  }

  /// Back to "queued" (e.g. connection lost, retry pending); the old progress
  /// is no longer current. Done/failed rows stay as they are.
  Future<void> _backToQueued(int id) async {
    _clearProgress(id);
    await (_db.update(_db.downloads)..where(
          (d) =>
              d.episodeId.equals(id) &
              d.state.equalsValue(DownloadState.running),
        ))
        .write(const DownloadsCompanion(state: Value(DownloadState.queued)));
  }

  void _emitProgress() {
    if (!_progressController.isClosed) {
      _progressController.add(Map.unmodifiable(_progress));
    }
  }

  void _clearProgress(int id) {
    if (_progress.remove(id) != null) _emitProgress();
  }

  Future<Download?> _row(int episodeId) => (_db.select(
    _db.downloads,
  )..where((d) => d.episodeId.equals(episodeId))).getSingleOrNull();

  Future<bool> _isProvisional(int podcastId) async =>
      (await (_db.select(
            _db.podcasts,
          )..where((p) => p.id.equals(podcastId))).getSingleOrNull())
          ?.provisional ??
      false;

  /// Position of the queried episode in a playlist, null if it is not there.
  Expression<int> _positionIn(int playlistId, Expression<int> episodeId) =>
      subqueryExpression(
        _db.selectOnly(_db.playlistItems)
          ..addColumns([_db.playlistItems.position])
          ..where(
            _db.playlistItems.playlistId.equals(playlistId) &
                _db.playlistItems.episodeId.equalsExp(episodeId),
          ),
      );

  /// The joined episode is in no playlist – except as a finished item kept
  /// there (setting "after 10 minutes" / "never"): that one does not protect
  /// the download (user decision 2026-10-06).
  Expression<bool> _notInAnyPlaylist() => notExistsQuery(
    _db.selectOnly(_db.playlistItems)
      ..addColumns([_db.playlistItems.episodeId])
      ..where(
        _db.playlistItems.episodeId.equalsExp(_db.episodes.id) &
            _db.playlistItems.finishedAt.isNull(),
      ),
  );

  /// The joined played episode was downloaded after it was played (by hand,
  /// to hear it again) and after [cutoff].
  Expression<bool> _downloadedAgainSince(DateTime cutoff) =>
      _db.downloads.completedAt.isNotNull() &
      (_db.episodes.playedAt.isNull() |
          _db.downloads.completedAt.isBiggerThan(_db.episodes.playedAt)) &
      _db.downloads.completedAt.isBiggerThanValue(cutoff);

  Future<List<Download>> _rowsWhere(
    Expression<bool> where, {
    OrderingTerm? orderBy,
  }) async {
    final query = _db.select(_db.downloads).join([
      innerJoin(
        _db.episodes,
        _db.episodes.id.equalsExp(_db.downloads.episodeId),
      ),
      innerJoin(
        _db.podcasts,
        _db.podcasts.id.equalsExp(_db.episodes.podcastId),
      ),
    ])..where(where);
    if (orderBy != null) query.orderBy([orderBy]);
    return (await query.get()).map((r) => r.readTable(_db.downloads)).toList();
  }

  Future<int> _deleteAll(Iterable<Download> rows) async {
    var freed = 0;
    for (final row in rows) {
      if (row.episodeId == _currentEpisodeId()) continue;
      freed += row.sizeBytes ?? 0;
      await delete(row.episodeId);
    }
    return freed;
  }

  Future<void> _setState(int episodeId, DownloadState state) =>
      (_db.update(_db.downloads)..where((d) => d.episodeId.equals(episodeId)))
          .write(DownloadsCompanion(state: Value(state)));

  /// Marks the download failed and counts the failure.
  Future<void> _fail(int episodeId) => _db.customUpdate(
    'UPDATE downloads SET state = ?, failed_attempts = failed_attempts + 1 '
    'WHERE episode_id = ?',
    variables: [
      Variable.withString(DownloadState.failed.name),
      Variable.withInt(episodeId),
    ],
    updates: {_db.downloads},
  );

  Future<void> _markDone(int episodeId, File file) =>
      (_db.update(
        _db.downloads,
      )..where((d) => d.episodeId.equals(episodeId))).write(
        DownloadsCompanion(
          state: const Value(DownloadState.done),
          sizeBytes: Value(file.lengthSync()),
          completedAt: Value(_clock()),
        ),
      );

  Future<void> _deleteRow(int episodeId) => (_db.delete(
    _db.downloads,
  )..where((d) => d.episodeId.equals(episodeId))).go();

  Future<File> _file(String relativePath) async =>
      File('${(await _episodesDirectory()).path}/$relativePath');

  Future<void> _deleteFile(String relativePath) async {
    final file = await _file(relativePath);
    if (file.existsSync()) file.deleteSync();
  }
}

const _extensionsByMime = {
  'audio/mpeg': 'mp3',
  'audio/mp3': 'mp3',
  'audio/mp4': 'm4a',
  'audio/x-m4a': 'm4a',
  'audio/m4a': 'm4a',
  'audio/aac': 'aac',
  'audio/ogg': 'ogg',
  'audio/opus': 'opus',
  'audio/wav': 'wav',
  'audio/x-wav': 'wav',
  'video/mp4': 'mp4',
  'video/x-m4v': 'm4v',
  'video/quicktime': 'mov',
  'video/webm': 'webm',
};

/// File extension for an episode: from the MIME type, else the URL, else mp3.
String audioFileExtension(Episode episode) {
  final byMime = _extensionsByMime[episode.audioMimeType];
  if (byMime != null) return byMime;
  final path = Uri.tryParse(episode.audioUrl)?.path.toLowerCase() ?? '';
  final dot = path.lastIndexOf('.');
  final ext = dot < 0 ? '' : path.substring(dot + 1);
  return _extensionsByMime.values.contains(ext) ? ext : 'mp3';
}
