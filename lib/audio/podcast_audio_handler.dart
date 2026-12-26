import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';

import '../data/db/app_database.dart';
import '../data/playback_repository.dart';
import '../data/playlist_repository.dart';
import '../data/settings_keys.dart';
import '../data/settings_repository.dart';
import 'auto_sleep_timer.dart';
import 'car_browser.dart';
import 'chapter_skips.dart';
import 'custom_speeds.dart';
import 'player_engine.dart';
import 'sleep_timer.dart';
import 'stream_check.dart';

/// The app's single player (see docs/playback.md).
///
/// audio_service calls the overridden methods (play, pause, rewind …) from the
/// notification, lock screen and Bluetooth buttons; the UI calls the same
/// methods. The handler keeps the database in sync with what is playing.
class PodcastAudioHandler extends BaseAudioHandler with SeekHandler {
  PodcastAudioHandler({
    required this._engine,
    required this._playback,
    required this._settings,
    this._localAudioFile,
    this._playlists,
    this._checkStream,
    this._deleteDownload,
    this._onFinished,
    this._car,
    this._carConnected,
    this._chapterStarts,
    this._shakes,
    DateTime Function()? now,
    this.stopAfterPause = const Duration(minutes: 10),
    this.stallCheckInterval = const Duration(seconds: 10),
    this.recoveryRetryDelay = const Duration(seconds: 15),
    this.sleepFadeDuration = const Duration(seconds: 30),
    this.sleepIdleExpiry = const Duration(hours: 1),
  }) : _now = now ?? DateTime.now {
    _subscriptions
      ..add(_engine.stateStream.listen(_onEngineState))
      ..add(
        _engine.positionStream.listen((p) {
          if (_loaded) {
            _knownPosition = p;
            _positions.add(p);
          }
          unawaited(_onPosition(p));
        }),
      )
      ..add(_engine.durationStream.listen(_onDuration))
      ..add(_engine.errorStream.listen((e) => unawaited(_onEngineError(e))));
    if (_shakes != null) {
      _subscriptions.add(
        _settings.watch(SettingsKeys.sleepShake).listen((value) {
          _shakeEnabled = value != 'false';
          _updateShakeListening(_engine.state.playing && _loaded);
        }),
      );
    }
    _broadcastState();
  }

  final PlayerEngine _engine;
  final PlaybackRepository _playback;
  final SettingsRepository _settings;

  /// Returns the downloaded file of an episode, if any (DownloadService).
  final Future<File?> Function(int episodeId)? _localAudioFile;

  /// Needed for "continue with the next playlist episode" (docs/playlists.md).
  final PlaylistRepository? _playlists;

  /// Asks the server why a stream failed (only on errors; docs/playback.md).
  final Future<StreamCheck> Function(Uri uri)? _checkStream;

  /// Deletes a broken download (DownloadService.delete).
  final Future<void> Function(int episodeId)? _deleteDownload;

  /// Called when an episode was played to the end ("Abspielverlauf").
  final Future<void> Function(int episodeId)? _onFinished;

  /// Menu for Android Auto; null in tests that do not need it.
  final CarBrowser? _car;

  /// Whether the phone is connected to Android Auto (CarConnection); the
  /// Auto-Sleep-Timer never starts then. Null = never connected (tests).
  final Future<bool> Function()? _carConnected;

  /// Chapter starts of an episode (ChapterService.chapterStarts), for the
  /// sleep timer "Bis Ende des Kapitels". Null in tests that do not need it.
  final Future<List<Duration>> Function(int episodeId)? _chapterStarts;

  /// Shakes of the phone (ShakeSensor.shakes); listening switches the
  /// sensor on. Null in tests that do not need it.
  final Stream<void>? _shakes;

  /// Wall-clock time (tests set it).
  final DateTime Function() _now;

  /// Message the car shows (Android Auto has no info box of the app); kept
  /// until the next Play.
  ({int code, String message})? _carError;

  static const rewindInterval = Duration(seconds: 15);
  static const fastForwardInterval = Duration(seconds: 30);

  /// Holding a skip button: every [scanTick] the shown position moves by
  /// [scanStep] (user wish 2026-10-20).
  static const scanTick = Duration(milliseconds: 100);
  static const scanStep = Duration(seconds: 15);

  /// When resuming, jump back a little to regain context.
  static const resumeRewind = Duration(seconds: 3);

  /// Where a new play of an episode saved at [saved] begins: under
  /// [PlaybackRepository.inProgressFrom] (15 s) from the start – it did not
  /// count as started – otherwise [resumeRewind] before the saved position.
  static Duration resumeStart(Duration saved) =>
      saved < PlaybackRepository.inProgressFrom
      ? Duration.zero
      : saved - resumeRewind;

  /// Minimum distance between two position writes to the database.
  static const saveInterval = Duration(seconds: 5);

  /// A long pause releases the player and ends the foreground service.
  final Duration stopAfterPause;

  /// Minimum difference between feed and player duration that counts as a
  /// wrong estimate (besides 10 % of the length; ads inserted by the
  /// server make files a bit longer than the feed says).
  static const estimatedDurationTolerance = Duration(minutes: 1);

  /// Duration change between two loads of the same stream that means the
  /// server delivered a different file (decoders vary by a few frames).
  static const streamVariesTolerance = Duration(seconds: 2);

  /// At most this many episodes are remembered for the stream checks.
  static const maxStreamChecks = 50;

  /// Hang detection (docs/playback.md): while playing, the position is
  /// checked this often; [stallChecks] checks without progress = hanging.
  final Duration stallCheckInterval;
  static const stallChecks = 3;

  /// Reload attempts before giving up, and the wait after a failed load.
  static const maxRecoveries = 3;
  final Duration recoveryRetryDelay;

  Timer? _watchdog;
  Timer? _retryTimer;
  Duration? _watchdogPosition;
  int _stalledChecks = 0;
  int _recoveries = 0;
  bool _recovering = false;

  /// What was loaded last (to tell a broken download from a network error).
  Uri? _source;
  bool _sourceIsLocal = false;

  /// Episode whose download turned out broken: stream it instead.
  int? _noLocalFileFor;

  /// A load failed although the server answered: try once more, then it
  /// counts as an unplayable format.
  bool _retriedReachable = false;

  /// The load in progress and its episode, shared by concurrent callers of
  /// the same episode (user taps Play while a recovery is loading) – never
  /// two loads at once. A load of another episode is interrupted first.
  ({int id, Future<void> future})? _loadInFlight;

  /// Counts play, pause and stop requests. A play that waited for a load
  /// starts playback only if nothing newer came meanwhile (bug 2026-12-01:
  /// a pause during a slow load was ignored, an episode switch played the
  /// old episode).
  int _playIntent = 0;

  /// Seek while a load is running: applied when the load is done (the load
  /// read its start position before).
  Duration? _seekAfterLoad;

  /// [restoreLastEpisode] in progress (app start and a cold start by a
  /// media button may ask at the same time).
  Future<void>? _restoring;

  /// A load or a recovery is running (the video picture is gone meanwhile).
  bool get isLoading => _loadInFlight != null || _recovering;

  final _problems = StreamController<PlaybackProblem>.broadcast();

  // Sleep timer: counts playing time only; one Timer while playing.
  SleepTimer _sleepTimer = const SleepTimerOff();
  final _sleepPlayed = Stopwatch();
  Timer? _sleepAlarm;

  /// Sleep timer: the last [sleepFadeDuration] fade the volume to 0.
  final Duration sleepFadeDuration;
  Timer? _sleepFade;

  /// A sleep timer is dropped once playback has been stopped this long
  /// (it must not wake up with the next day's first episode).
  final Duration sleepIdleExpiry;

  /// Since when playback stands still; null while playing. Checked lazily
  /// (no timer): see [_sleepTimerStale].
  DateTime? _sleepIdleSince;
  bool _volumeLowered = false;
  double? _fadeVolumeSet;
  bool _sleepAlarmRunning = false;

  // Sleep timer "Bis Ende des Kapitels": the chapter starts of one episode
  // (only the current one is kept) and which of them ends the timer.
  List<Duration> _sleepStarts = const [];
  int? _sleepStartsOf;
  Future<void>? _sleepStartsLoading;

  /// Index into [_sleepStarts] of the start that ends the timer; the length
  /// means the end of the episode; null = decide at the next position
  /// (after setting the timer, a seek or new chapters).
  int? _sleepEndIndex;
  final _sleepStates = StreamController<SleepTimerState>.broadcast();

  // Shaking extends the sleep timer (setting "Schütteln verlängert …").
  bool _shakeEnabled = true;
  StreamSubscription<void>? _shakeSubscription;
  final _sleepExtensions = StreamController<SleepTimer>.broadcast();

  /// Auto-Sleep-Timer: the night whose timer is running (null = the current
  /// timer was not set automatically) …
  AutoSleepNight? _autoSleepNight;

  /// … and the end of the night in which the user switched it off: no new
  /// automatic timer before then.
  DateTime? _autoSleepCancelledUntil;
  final _autoSleepStarts = StreamController<SleepTimer>.broadcast();

  /// Whether the hang-detection timer runs (only while playing).
  @visibleForTesting
  bool get watchdogActive => _watchdog != null;

  /// Problems the user should be told about (info box in the app shell).
  Stream<PlaybackProblem> get problems => _problems.stream;

  final _subscriptions = <StreamSubscription<Object?>>[];

  /// Playlist membership of the current episode (only one at a time).
  StreamSubscription<Set<int>>? _membership;

  /// Follows the current episode's "played" mark: set elsewhere (episode
  /// menu, "Alle als gespielt markieren" …) it stops playback at the end.
  StreamSubscription<DateTime?>? _playedMark;

  /// Removes finished playlist items 5 minutes after their end (setting).
  Timer? _finishedCleanUp;
  Timer? _pauseTimer;

  int? _episodeId;

  /// Playlist the current episode was started from, and the episode's
  /// position in it (kept after the episode left it at its end).
  int? _activePlaylistId;

  /// Playlist containing the episode although it was started elsewhere:
  /// only offered (dimmed "Aus Playlist …"); it becomes active – playback
  /// continues there at the end – only when the user taps it.
  int? _suggestedPlaylistId;
  int _playlistPosition = -1;

  bool _loaded = false;
  bool _markedPlayed = false;

  /// The 90 % "heard" mark is already set for the loaded episode.
  bool _heardMarked = false;

  /// A played episode is being replayed but has not reached
  /// [PlaybackRepository.inProgressFrom] yet: it stays "played" until then.
  bool _replayOfPlayed = false;

  /// Episode started behind its podcast's intro, and where: the 15 s until
  /// it counts as started run from there (kept across a reload).
  ({int episodeId, Duration start})? _introStart;

  Duration _countingFrom(int episodeId) =>
      _introStart?.episodeId == episodeId ? _introStart!.start : Duration.zero;
  bool _completing = false;
  bool _skipping = false;

  /// Chapters marked "Skip" – in memory only (docs/playback.md).
  final chapterSkips = ChapterSkips();

  /// Intro and outro skipped in the loaded episode: its podcast's setting
  /// (docs/playback.md "Intro/Outro überspringen").
  Duration _introSkip = Duration.zero;
  Duration _outroSkip = Duration.zero;

  /// Intro and outro are skipped only in episodes at least this much
  /// longer than both together (short news, trailers).
  static const skipMinRest = Duration(seconds: 60);

  /// An MP3 stream's length counts as exact for the outro only if it agrees
  /// with the feed's this closely.
  static const outroLengthTolerance = Duration(seconds: 5);
  Duration _lastSaved = Duration.zero;

  /// Last position the player reported while loaded. After a playback error
  /// just_audio's own `position` falls back to its last *state* change –
  /// in the background that can be minutes (or the whole episode) earlier
  /// (bug 2026-09-28: recovery restarted from the beginning).
  Duration _knownPosition = Duration.zero;

  /// Episode row as it was before the current load (feed duration).
  Episode? _loadingEpisode;

  /// The load has settled which duration counts (after the exact reload of
  /// an MP3 that looked estimated): from then on the player's value is
  /// stored and shown even if it differs from the feed's.
  bool _durationDecided = false;

  /// Streamed episodes: duration of their first load in this app session,
  /// to notice a server that builds the file anew per request (ads).
  /// Bounded like everything kept in memory (docs/eviction.md).
  final _streamDurations = <int, Duration>{};

  /// Episodes that got the "download instead" hint in this session.
  final _streamHints = <int>{};

  /// Position shown while no audio is loaded (after app start, after stop).
  Duration _idlePosition = Duration.zero;

  /// The user moved the position while unloaded: start exactly there
  /// instead of [resumeRewind] earlier.
  bool _exactStart = false;

  final _positions = StreamController<Duration>.broadcast();

  int? get currentEpisodeId => _episodeId;

  int? get activePlaylistId => _activePlaylistId;

  /// See [_suggestedPlaylistId].
  int? get suggestedPlaylistId => _suggestedPlaylistId;

  /// The user tapped the dimmed "Aus Playlist …": continue with that
  /// playlist when the episode ends.
  Future<void> continueWithSuggestedPlaylist() async {
    final id = _episodeId;
    final suggested = _suggestedPlaylistId;
    if (id == null || suggested == null) return;
    _suggestedPlaylistId = null;
    // Tapped after its end: it stays finished there until it plays again.
    await _setActivePlaylist(id, suggested, starting: _loaded);
    mediaItem.add(_withPlaylist(mediaItem.value));
    _broadcastState();
  }

  /// Current position – also correct while no audio is loaded.
  Duration get position => _loaded ? _engine.position : _idlePosition;

  /// Position updates for progress bars. Starts with the current position,
  /// so a freshly opened player shows the right place immediately.
  Stream<Duration> get positionStream async* {
    yield position;
    yield* _positions.stream;
  }

  // ------------------------------------------------------------ public API

  /// Current sleep timer with the playing time left.
  SleepTimerState get sleepTimerState => _sleepTimerStale
      ? SleepTimerState.off
      : switch (_sleepTimer) {
          SleepTimerAfter(:final duration) => SleepTimerState(
            _sleepTimer,
            remaining: duration > _sleepPlayed.elapsed
                ? duration - _sleepPlayed.elapsed
                : Duration.zero,
          ),
          SleepTimerAtChapterEnd() => SleepTimerState(
            _sleepTimer,
            remaining: _chapterSleepLeft(position, orEpisodeEnd: true),
          ),
          final timer => SleepTimerState(timer),
        };

  /// Sleep timer now and after every change (not every second – the UI
  /// computes the countdown from [sleepTimerState] while it is visible).
  Stream<SleepTimerState> get sleepTimerStream async* {
    yield sleepTimerState;
    yield* _sleepStates.stream;
  }

  /// Intro/outro skipping of a podcast (its settings sheet), in seconds; 0
  /// = off, null = unchanged. Applies at once if one of its episodes is
  /// loaded.
  Future<void> setPodcastSkips(int podcastId, {int? intro, int? outro}) async {
    await _playback.setPodcastSkips(podcastId, intro: intro, outro: outro);
    if (_currentPodcastId != podcastId) return;
    if (intro != null) _introSkip = Duration(seconds: intro);
    if (outro != null) _outroSkip = Duration(seconds: outro);
  }

  /// The Auto-Sleep-Timer started a timer (info box with "Abbrechen").
  Stream<SleepTimer> get autoSleepStarts => _autoSleepStarts.stream;

  /// Shaking extended the sleep timer (info box, short haptic feedback).
  Stream<SleepTimer> get sleepExtensions => _sleepExtensions.stream;

  /// Sets or clears the sleep timer by the user (docs/playback.md). Minutes
  /// count only while playing; [SleepTimerAtEpisodeEnd] stops after this
  /// episode. Switching an automatic timer off means "not again tonight".
  void setSleepTimer(SleepTimer timer) {
    if (timer is SleepTimerOff && _autoSleepNight != null) {
      _autoSleepCancelledUntil = _autoSleepNight!.end;
    }
    _applySleepTimer(timer);
  }

  /// "Abbrechen" in the info box: switches the timer off only if it is still
  /// the automatic one.
  void cancelAutoSleepTimer() {
    if (_autoSleepNight != null) setSleepTimer(const SleepTimerOff());
  }

  /// Sets the timer without counting as a user decision (expiry, end of
  /// the episode, Auto-Sleep-Timer).
  void _applySleepTimer(SleepTimer timer, {AutoSleepNight? autoNight}) {
    _autoSleepNight = autoNight;
    _cancelSleepTimers();
    // While paused the volume stays down until the next Play (see _tryPlay):
    // raising it right after a pause lets the audio buffer blip loudly.
    if (_engine.state.playing && _loaded) _restoreVolume();
    _sleepPlayed
      ..stop()
      ..reset();
    _sleepIdleSince = null; // a new timer starts the idle clock afresh
    _sleepTimer = timer;
    _sleepEndIndex = null;
    if (timer is SleepTimerAtChapterEnd) {
      // Read anew: chapters may have arrived since (JSON after notes).
      if (_episodeId case final id?) _loadSleepStarts(id, force: true);
    }
    _updateSleepTimer(_engine.state.playing && _loaded);
    _emitSleepState();
  }

  /// Shows the last episode in the mini player after an app start, without
  /// loading audio (no network until the user presses play).
  Future<void> restoreLastEpisode() => _restoring ??= _restoreLastEpisode()
      .whenComplete(() => _restoring = null);

  Future<void> _restoreLastEpisode() async {
    final id = await _settings.getInt(SettingsKeys.lastEpisodeId);
    if (id == null || _episodeId != null) {
      // Finished playlist items whose time ran out while the app was closed.
      return cleanUpFinishedPlaylistItems();
    }
    final row = await _playback.load(id);
    // Something started meanwhile (car, media button): it wins.
    if (row == null || _episodeId != null) {
      return cleanUpFinishedPlaylistItems();
    }
    _episodeId = id;
    _watchMembership(id);
    final saved = (await _settings.get(SettingsKeys.activePlaylistId))
        ?.split(':');
    if (saved != null && saved.length == 2) {
      _activePlaylistId = int.tryParse(saved[0]);
      _playlistPosition = int.tryParse(saved[1]) ?? -1;
    }
    // Due finished items go now; the restored episode stays while shown.
    await cleanUpFinishedPlaylistItems();
    mediaItem.add(_withPlaylist(_toMediaItem(row)));
    // A finished episode shows its end, not 0:00 (user wish 2026-10-04);
    // Play still starts it over.
    final played = row.episode.status == EpisodeStatus.played;
    _setIdlePosition(
      played && row.episode.durationMs != null
          ? Duration(milliseconds: row.episode.durationMs!)
          : _savedPosition(row.episode),
    );
    _broadcastState();
  }

  /// Starts [episodeId] (resuming at its saved position, or exactly at
  /// [startAt], e.g. a bookmark). With [playlistId] – or without it, when the
  /// episode is in exactly one playlist – that playlist becomes active: when
  /// the episode ends, its next one starts. Otherwise playback stops at the end.
  ///
  /// [fromApp]: the user started it in the app (not the car, notification,
  /// lock screen or a Bluetooth key) – only then the Auto-Sleep-Timer may
  /// start.
  Future<void> playEpisode(
    int episodeId, {
    int? playlistId,
    Duration? startAt,
    bool fromApp = false,
  }) async {
    await _finishScan();
    _resetRecovery();
    // The old episode's membership watcher must not act while switching.
    await _stopWatching();
    // Started elsewhere (Home, Downloads …) but in exactly one playlist:
    // that playlist is only offered; it continues there only after the user
    // taps "Aus Playlist …" (user wish 2026-10-03, before: automatically).
    // With several playlists it is unclear which one is meant – then none.
    // Tapping the episode playing right now keeps its playlist state.
    final same = episodeId == _episodeId;
    if (playlistId != null || !same) {
      _suggestedPlaylistId = playlistId == null
          ? await _onlyPlaylistOf(episodeId)
          : null;
      await _setActivePlaylist(episodeId, playlistId);
    }
    if (same && _loaded) {
      _watchMembership(episodeId);
      mediaItem.add(_withPlaylist(mediaItem.value));
      if (startAt != null) await seek(startAt);
      return play(fromApp: fromApp);
    }

    await _saveCurrentPosition();
    var row = await _playback.load(episodeId);
    if (row == null) return;

    final provisional = row.podcast.provisional;
    if (startAt != null && !provisional) {
      // E.g. from a bookmark: start exactly there (played episodes too).
      if (row.episode.status == EpisodeStatus.played) {
        await _playback.restartPlayed(episodeId);
      }
      await _playback.savePosition(episodeId, startAt);
      row = await _playback.load(episodeId);
      if (row == null) return;
    }

    _episodeId = episodeId;
    // A play still waiting for the previous episode's load must not start it.
    _playIntent++;
    _watchMembership(episodeId);
    // The previous episode may have stayed only because it was in the
    // player: its finished item goes now if it is due.
    unawaited(cleanUpFinishedPlaylistItems());
    _loaded = false;
    _exactStart = startAt != null;
    _seekAfterLoad = null;
    mediaItem.add(_withPlaylist(_toMediaItem(row)));
    // Provisional podcasts do not store [startAt]: it lives on here.
    _setIdlePosition(startAt ?? _savedPosition(row.episode));
    // Provisional podcasts leave no trace (also not "last episode").
    if (!provisional) {
      await _settings.set(SettingsKeys.lastEpisodeId, '$episodeId');
    }
    await play(fromApp: fromApp);
  }

  /// Offered playback speeds (user wish 2026-10-03, above 2 since issue 32);
  /// 1 = off. Others can be entered ([CustomSpeeds]).
  static const speeds = <double>[1, 1.2, 1.5, 2, 2.5, 3];

  /// Effective playback speed of the current episode: its podcast's own
  /// speed, else the global one from the settings.
  double get speed => _speed;
  double _speed = 1;

  /// The current podcast's own speed (null = none, the global one counts).
  double? _ownSpeed;

  /// Speed from the system (notification, Bluetooth): for the current
  /// podcast if it has its own speed, otherwise globally.
  @override
  Future<void> setSpeed(double speed) =>
      setSpeedChoice(speed, forPodcastOnly: _ownSpeed != null);

  /// Applies a new speed: for the current podcast only, or globally (user
  /// wish 2026-10-20, like [setBoost]). Choosing globally removes the
  /// podcast's own speed. A provisional podcast never gets an own speed.
  Future<void> setSpeedChoice(
    double speed, {
    required bool forPodcastOnly,
  }) async {
    final podcastId = _currentPodcastId;
    final id = _episodeId;
    final provisional = id != null && await _playback.isProvisional(id);
    if (forPodcastOnly && podcastId != null && !provisional) {
      await _playback.setPodcastSpeed(podcastId, speed);
      _ownSpeed = speed;
    } else {
      await _settings.set(SettingsKeys.playbackSpeed, '$speed');
      if (podcastId != null && !provisional) {
        await _playback.setPodcastSpeed(podcastId, null);
      }
      _ownSpeed = null;
    }
    _speed = speed;
    await _engine.setSpeed(speed);
    _broadcastState();
  }

  /// Applies a speed the user entered and remembers it, unless it is one of
  /// the offered [speeds].
  Future<void> setCustomSpeed(
    double speed, {
    required bool forPodcastOnly,
  }) async {
    if (!speeds.contains(speed)) {
      final stored = CustomSpeeds.decode(
        await _settings.get(SettingsKeys.customSpeeds),
      );
      await _settings.set(
        SettingsKeys.customSpeeds,
        CustomSpeeds.encode(CustomSpeeds.add(stored, speed)),
      );
    }
    await setSpeedChoice(speed, forPodcastOnly: forPodcastOnly);
  }

  /// Removes the current podcast's own speed; the global one counts again.
  Future<void> clearPodcastSpeed() async {
    final podcastId = _currentPodcastId;
    final id = _episodeId;
    if (podcastId == null || id == null || await _playback.isProvisional(id)) {
      return;
    }
    await _playback.setPodcastSpeed(podcastId, null);
    _ownSpeed = null;
    _speed = await _settings.getDouble(SettingsKeys.playbackSpeed) ?? 1;
    await _engine.setSpeed(_speed);
    _broadcastState();
  }

  /// Applies a new boost level: for the current podcast only, or globally.
  /// Provisional podcast: only for now, nothing is stored.
  Future<void> setBoost(double db, {required bool forPodcastOnly}) async {
    final podcastId = _currentPodcastId;
    if (_episodeId case final id? when await _playback.isProvisional(id)) {
      // Nothing stored for provisional podcasts.
    } else if (forPodcastOnly && podcastId != null) {
      await _playback.setPodcastBoost(podcastId, db);
    } else {
      await _settings.set(SettingsKeys.boostDb, '$db');
      if (podcastId != null) await _playback.setPodcastBoost(podcastId, null);
    }
    await _engine.setBoostDb(db);
  }

  /// After a backup was restored: forget the current episode (its id may now
  /// mean something else) and show the restored "last episode" instead.
  Future<void> resetAfterRestore() async {
    await stop();
    _episodeId = null;
    await _stopWatching();
    _activePlaylistId = null;
    _suggestedPlaylistId = null;
    _playlistPosition = -1;
    _introStart = null; // episode ids may mean others now
    _setIdlePosition(Duration.zero);
    mediaItem.add(null);
    _broadcastState();
    await restoreLastEpisode();
  }

  /// Marks a chapter as skipped (or not). If playback is inside it right
  /// now, it jumps ahead at once. [endMs]: next chapter's start, null for
  /// the last chapter (skipping it ends the episode).
  Future<void> setChapterSkipped(
    int episodeId,
    int startMs, {
    required int? endMs,
    required bool skipped,
  }) async {
    chapterSkips.setSkipped(episodeId, startMs, endMs: endMs, skipped: skipped);
    if (skipped && episodeId == _episodeId && _loaded) {
      await _onPosition(_engine.position);
    }
  }

  /// Removes the podcast's own boost; the global default applies again.
  Future<void> clearPodcastBoost() async {
    final podcastId = _currentPodcastId;
    if (podcastId == null) return;
    if (_episodeId case final id? when await _playback.isProvisional(id)) {
      return;
    }
    await _playback.setPodcastBoost(podcastId, null);
    await _engine.setBoostDb(
      await _settings.getDouble(SettingsKeys.boostDb) ?? 0,
    );
  }

  // ------------------------------------------------ audio_service overrides

  /// "Next" in the notification / full player: next playlist episode. The
  /// current one is NOT marked as played and stays in the playlist.
  // ------------------------------------------------------------ Android Auto

  @override
  Future<List<MediaItem>> getChildren(
    String parentMediaId, [
    Map<String, dynamic>? options,
  ]) async => await _car?.children(parentMediaId) ?? const [];

  @override
  Future<MediaItem?> getMediaItem(String mediaId) async => _car?.item(mediaId);

  /// The car started an episode: from a playlist that playlist becomes
  /// active, otherwise the same rules as a tap in the app.
  @override
  Future<void> playFromMediaId(
    String mediaId, [
    Map<String, dynamic>? extras,
  ]) async {
    final playable = CarBrowser.parsePlayable(mediaId);
    if (playable == null) return;
    await playEpisode(playable.episodeId, playlistId: playable.playlistId);
  }

  /// Voice command in the car ("Hey Google, spiele … in AuralListen"):
  /// without words it goes on with the last episode, otherwise it plays the
  /// playlist or podcast named (docs/playback.md → Android Auto).
  @override
  Future<void> playFromSearch(
    String query, [
    Map<String, dynamic>? extras,
  ]) async {
    final car = _car;
    if (query.trim().isEmpty || car == null) {
      if (_episodeId == null) await restoreLastEpisode();
      if (_episodeId == null) {
        return _showInCar(await car?.nothingToPlayMessage());
      }
      return play();
    }
    final found = await car.search(query);
    if (found == null) return _showInCar(await car.notFoundMessage(query));
    await playEpisode(found.episodeId, playlistId: found.playlistId);
  }

  Future<void> _showInCar(
    String? message, {
    int code = CarBrowser.errorApp,
  }) async {
    if (message == null) return;
    _carError = (code: code, message: message);
    _broadcastState();
  }

  /// Name of the car's bookmark button ([MediaControl.custom]).
  static const bookmarkAction = 'bookmark';

  /// Its icon (`res/drawable`, kept by `res/raw/keep.xml`).
  static const bookmarkIcon = 'drawable/ic_car_bookmark';

  /// How long the car shows "Lesezeichen bei … gesetzt".
  static const carNoticeDuration = Duration(seconds: 4);

  Timer? _carNoticeTimer;

  @override
  Future<dynamic> customAction(
    String name, [
    Map<String, dynamic>? extras,
  ]) async {
    if (name != bookmarkAction) return super.customAction(name, extras);
    final episodeId = _episodeId;
    final car = _car;
    if (episodeId == null || !_loaded || car == null) return null;
    // The position of the tap, before the database work.
    final message = await car.addBookmark(episodeId, position);
    await _showInCar(message);
    // A confirmation, not an error: gone again after a moment, so the car
    // does not show it with every later state change.
    _carNoticeTimer?.cancel();
    _carNoticeTimer = Timer(carNoticeDuration, () {
      _carNoticeTimer = null;
      if (_carError?.message != message) return;
      _carError = null;
      _broadcastState();
    });
    return null;
  }

  @override
  Future<void> skipToNext() async {
    final next = await _nextInPlaylist();
    if (next != null) await _advanceTo(next);
  }

  /// The episode the active playlist is going on to, while it is started.
  int? _advancingTo;

  /// Goes on in the active playlist (end of an episode or ⏭). If [next]
  /// cannot be loaded, the next downloaded one plays instead
  /// ([_handleFailure]) – unlike an episode the user tapped.
  Future<void> _advanceTo(int next) async {
    _advancingTo = next;
    try {
      await playEpisode(next, playlistId: _activePlaylistId);
    } finally {
      if (_advancingTo == next) _advancingTo = null;
    }
  }

  /// The next unplayed episode of the active playlist that is on the device.
  Future<int?> _nextDownloadedInPlaylist() async {
    final playlistId = _activePlaylistId;
    final current = _episodeId;
    final playlists = _playlists;
    if (playlistId == null || current == null || playlists == null) return null;
    var position = await playlists.positionOf(playlistId, current);
    while (position != null) {
      final next = await playlists.nextAfter(playlistId, position);
      if (next == null) return null;
      if (await _localAudioFile?.call(next.episodeId) != null) {
        return next.episodeId;
      }
      position = next.position;
    }
    return null;
  }

  /// ⏮ in the full player's playlist row and the Bluetooth "back" key: the
  /// episode before this one in the active playlist (user wish 2026-10-06).
  /// Like "next", the current one keeps its state.
  @override
  Future<void> skipToPrevious() async {
    final playlistId = _activePlaylistId;
    final current = _episodeId;
    final playlists = _playlists;
    if (playlistId == null || current == null || playlists == null) return;
    final position = await playlists.positionOf(playlistId, current);
    if (position == null) return;
    final previous = await playlists.previousBefore(playlistId, position);
    if (previous != null) {
      await playEpisode(previous.episodeId, playlistId: playlistId);
    }
  }

  Timer? _scanTimer;

  /// [startScan] is still stopping the audio; [stopScan] clears it.
  bool _scanRequested = false;

  /// Playback was running when the scan began: it goes on when it ends.
  bool _scanResume = false;

  /// A skip button is being held (see [startScan]).
  bool get isScanning => _scanTimer != null;

  /// Hold of a skip button: the audio stops and is unloaded (nothing is read
  /// or played while scanning – also no stream requests), only the shown
  /// position runs on, [scanStep] every [scanTick], backwards or [forward].
  /// [stopScan] stores the place once and – if it was playing before – plays
  /// on from exactly there.
  Future<void> startScan({required bool forward}) async {
    if (_episodeId == null || _scanTimer != null || _scanRequested) return;
    _scanRequested = true;
    _scanResume = _loaded && _engine.state.playing;
    if (_loaded) await stop();
    if (!_scanRequested) {
      // Released while the audio was being stopped (bug 2026-12-01: the
      // scan then ran on for good): like a scan that moved nothing.
      final resume = _scanResume;
      _scanResume = false;
      if (resume && _episodeId != null) await play();
      return;
    }
    _scanRequested = false;
    if (_episodeId == null) return;
    _exactStart = true;
    _scanTimer = Timer.periodic(scanTick, (_) {
      // Only the position display moves (no state broadcast, no database).
      final step = forward ? scanStep : -scanStep;
      _setIdlePosition(_scanClamp(_idlePosition + step));
    });
  }

  /// Ends a scan begun with [startScan]: the position is stored, playback
  /// goes on if it was running before the scan.
  Future<void> stopScan() async {
    if (_scanTimer == null) {
      // Still stopping the audio: [startScan] ends right there.
      _scanRequested = false;
      return;
    }
    final resume = _scanResume;
    await _finishScan();
    if (resume) await play();
  }

  /// Stops the scan timer and stores where it ended. Also used when
  /// something else takes over (play, a new episode).
  Future<void> _finishScan() async {
    final timer = _scanTimer;
    if (timer == null) return;
    timer.cancel();
    _scanTimer = null;
    _scanResume = false;
    final id = _episodeId;
    if (id == null) return;
    _exactStart = true;
    _broadcastState();
    if (!await _playback.isProvisional(id)) {
      await _playback.savePosition(id, _idlePosition);
    }
  }

  /// A scan stays one second before the end, so it never ends the episode.
  Duration _scanClamp(Duration position) {
    final max = mediaItem.value?.duration;
    if (position < Duration.zero) return Duration.zero;
    if (max != null && max > const Duration(seconds: 1)) {
      final last = max - const Duration(seconds: 1);
      if (position > last) return last;
    }
    return position;
  }

  /// [fromApp]: Play in the app itself – see [playEpisode]. audio_service
  /// (car, notification, lock screen, Bluetooth) calls it without.
  @override
  Future<void> play({bool fromApp = false}) async {
    _carError = null;
    // A Play by hand is a fresh attempt; a pending retry would interrupt it.
    _retryTimer?.cancel();
    _retryTimer = null;
    await _finishScan();
    // Cold start by a media button or the car: the app start has not shown
    // the last episode yet (docs/playback.md).
    if (_episodeId == null) await restoreLastEpisode();
    final error = await _tryPlay();
    if (error != null) return _handleFailure(error, _Retry.none);
    if (fromApp) await _startAutoSleepTimer();
  }

  // ---------------------------------------------------- auto sleep timer

  /// Auto-Sleep-Timer (docs/playback.md): a Play in the app inside the night
  /// window starts the chosen sleep timer – unless one runs already, the
  /// user switched it off this night, or the phone is in the car.
  Future<void> _startAutoSleepTimer() async {
    if (!_loaded || !_engine.state.playing) return;
    if (sleepTimerState.isActive) return;
    final schedule = AutoSleepSchedule.decode(
      await _settings.get(SettingsKeys.autoSleep),
    );
    final now = _now();
    final night = schedule.nightAt(now);
    if (night == null) return;
    if (_autoSleepCancelledUntil case final until? when now.isBefore(until)) {
      return;
    }
    if (await _carConnected?.call() ?? false) return;
    // Still nothing set while the settings were read?
    if (sleepTimerState.isActive || !_engine.state.playing) return;
    _applySleepTimer(schedule.timer, autoNight: night);
    if (!_autoSleepStarts.isClosed) _autoSleepStarts.add(schedule.timer);
  }

  /// Loads if needed and plays. Returns the load error (null = playing or
  /// nothing to play) – never throws.
  Future<Object?> _tryPlay() async {
    if (_episodeId == null) return null;
    final intent = ++_playIntent;
    _pauseTimer?.cancel();
    if (_sleepTimerStale) _applySleepTimer(const SleepTimerOff());
    while (!_loaded) {
      final id = _episodeId;
      // Paused, stopped or another play/episode meanwhile: that one counts.
      if (id == null || intent != _playIntent) return null;
      try {
        await _loadEpisode(id);
      } on Exception catch (e) {
        // Stopped or replaced by a newer request (checked above), or the
        // failure of a load nobody waits for any more: does not count.
        if (e is EngineException && e.kind == EngineErrorKind.interrupted) {
          continue;
        }
        if (intent != _playIntent || _episodeId != id) continue;
        _loaded = false;
        _broadcastState();
        return e;
      }
      if (_episodeId != id) continue; // switched during the load
      if (!_loaded) return null; // episode vanished (e.g. unsubscribed)
    }
    if (intent != _playIntent) return null;
    await _volumeBeforePlay();
    if (intent != _playIntent) return null;
    _pauseTimer?.cancel();
    await _engine.play();
    // just_audio emits no event if it was already playing (e.g. when switching
    // episodes), so report the state ourselves.
    _broadcastState();
    return null;
  }

  @override
  Future<void> pause() async {
    _playIntent++; // a play waiting for its load does not start
    _resetRecovery();
    _pausing = true;
    try {
      await _engine.pause();
    } finally {
      _pausing = false;
    }
    _broadcastState();
    await _afterPause();
  }

  /// After every pause – by the user or by the system (headphones unplugged,
  /// Bluetooth gone, another app took the audio): store the place and
  /// release the player after [stopAfterPause] (docs/eviction.md).
  Future<void> _afterPause({bool bySystem = false}) async {
    if (!bySystem) {
      await _saveCurrentPosition();
    } else if (_episodeId case final id? when _loaded && !_markedPlayed) {
      // The last reported place: after a player error (which also ends in
      // "not playing") just_audio's own position may be far behind.
      _lastSaved = _knownPosition;
      await _persistPosition(id, _knownPosition);
    }
    // Already stored when the episode started; again here so the paused
    // episode is always the one "Resume" continues with.
    if ((_activePlaylistId, _episodeId) case (final int p, final int e)) {
      await _playlists?.setLastEpisode(p, e);
    }
    _pauseTimer?.cancel();
    _pauseTimer = null;
    // Playing again meanwhile (e.g. resumed by itself): nothing to release.
    if (_engine.state.playing) return;
    _pauseTimer = Timer(stopAfterPause, () => unawaited(stop()));
  }

  @override
  Future<void> seek(Duration position) async {
    final id = _episodeId;
    if (id == null) return;
    _sleepEndIndex = null; // the chapter timer follows to the new chapter
    if (_loaded) {
      _knownPosition = position;
      try {
        await _engine.seek(position);
      } on Exception {
        return; // player failed (e.g. offline) – the error handling reloads
      }
      await _saveCurrentPosition();
      return;
    }
    // Nothing loaded (e.g. after app start): just move the saved position.
    final target = _clamp(position);
    _exactStart = true;
    // A running load has read its start already: it moves there afterwards.
    if (_loadInFlight != null) _seekAfterLoad = target;
    _setIdlePosition(target);
    _broadcastState();
    if (!await _playback.isProvisional(id)) {
      await _playback.savePosition(id, target);
    }
  }

  @override
  Future<void> rewind() => seek(_clamp(position - rewindInterval));

  @override
  Future<void> fastForward() => seek(_clamp(position + fastForwardInterval));

  @override
  Future<void> stop() async {
    _playIntent++; // a play waiting for its load does not start
    _pauseTimer?.cancel();
    _resetRecovery();
    await _saveCurrentPosition();
    // Keep showing where playback stopped – the end if the episode was
    // finished (user wish 2026-10-04; before: 0:00). Play starts it over.
    _setIdlePosition(
      _markedPlayed
          ? _engine.duration ?? mediaItem.value?.duration ?? _engine.position
          : _engine.position,
    );
    await _engine.stop();
    _loaded = false;
    _broadcastState();
  }

  /// App swiped away in the task switcher: keep playing, otherwise clean up.
  @override
  Future<void> onTaskRemoved() async {
    if (!_engine.state.playing) await stop();
  }

  /// Releases everything (tests and app shutdown).
  Future<void> dispose() async {
    _scanTimer?.cancel();
    _carNoticeTimer?.cancel();
    _pauseTimer?.cancel();
    _finishedCleanUp?.cancel();
    _cancelSleepTimers();
    await _shakeSubscription?.cancel();
    _shakeSubscription = null;
    _watchdog?.cancel();
    _retryTimer?.cancel();
    for (final s in _subscriptions) {
      await s.cancel();
    }
    _subscriptions.clear();
    await _stopWatching();
    await _positions.close();
    await _problems.close();
    await _sleepStates.close();
    await _autoSleepStarts.close();
    await _sleepExtensions.close();
    await chapterSkips.dispose();
    await _engine.dispose();
  }

  // --------------------------------------------------------------- internals

  /// Follows the current episode being added to or removed from playlists
  /// while it plays, so "Aus Playlist …" and what comes next stay right.
  Future<FinishedRemoval> _finishedRemoval() async =>
      FinishedRemoval.fromSetting(
        await _settings.get(SettingsKeys.removeFinished),
      );

  /// "Als gespielt markieren" by hand (menu on an episode): follows the
  /// setting "Fertige Folgen aus Playlist entfernen" like an episode played
  /// to the end – removed from the playlists at once, after 5 minutes or
  /// never (user wish 2026-10-10).
  Future<void> markEpisodePlayed(int episodeId) => _markPlayedByHand(
    (keep) => _playback.markPlayed(episodeId, keepInPlaylists: keep),
  );

  /// "Als gespielt markieren bis …": same rule for many episodes. Returns the
  /// number marked.
  Future<int> markPlayedUntil(int podcastId, DateTime until) =>
      _markPlayedByHand(
        (keep) =>
            _playback.markPlayedUntil(podcastId, until, keepInPlaylists: keep),
      );

  /// "Alle als gespielt markieren" (podcast, topic or season).
  Future<int> markAllPlayed(int podcastId, {String? theme, int? season}) =>
      _markPlayedByHand(
        (keep) => _playback.markAllPlayed(
          podcastId,
          theme: theme,
          season: season,
          keepInPlaylists: keep,
        ),
      );

  Future<T> _markPlayedByHand<T>(
    Future<T> Function(bool keepInPlaylists) mark,
  ) async {
    final removal = await _finishedRemoval();
    final result = await mark(removal != FinishedRemoval.now);
    // Arms the timer for the items that just started waiting.
    await cleanUpFinishedPlaylistItems();
    return result;
  }

  /// Applies "Fertige Folgen aus Playlist entfernen" to items finished
  /// earlier: at app start, on every episode change and after the setting
  /// changed. With "after 5 minutes" a timer is set for the next item that
  /// becomes due – only if one is waiting (the one in the player never is).
  Future<void> cleanUpFinishedPlaylistItems() async {
    _finishedCleanUp?.cancel();
    _finishedCleanUp = null;
    final playlists = _playlists;
    if (playlists == null) return;
    final removal = await _finishedRemoval();
    final current = _episodeId;
    await playlists.removeFinished(removal, keepEpisodeId: current);
    final dueIn = await playlists.nextFinishedDueIn(
      removal,
      exceptEpisodeId: current,
    );
    if (dueIn == null) return;
    _finishedCleanUp = Timer(
      dueIn + const Duration(seconds: 1),
      () => unawaited(cleanUpFinishedPlaylistItems()),
    );
  }

  Future<void> _stopWatching() async {
    await _membership?.cancel();
    _membership = null;
    await _playedMark?.cancel();
    _playedMark = null;
  }

  void _watchMembership(int episodeId) {
    _watchPlayedMark(episodeId);
    unawaited(_membership?.cancel());
    _membership = _playlists
        ?.watchPlaylistIdsWith(episodeId)
        // The database re-reports on every playlist change; react only when
        // this episode's playlists actually changed.
        .distinct(setEquals)
        .listen((ids) => _onMembership(episodeId, ids));
  }

  /// Marked as played from outside while it is the current episode (user
  /// wish 2026-10-06): stop, show the end – like playing to the end, but the
  /// playlist does not continue. The first value is only the starting point;
  /// a new `playedAt` is a new mark (also for an already played replay).
  void _watchPlayedMark(int episodeId) {
    unawaited(_playedMark?.cancel());
    var first = true;
    DateTime? last;
    _playedMark = _playback.watchPlayedAt(episodeId).listen((at) {
      final changed = !first && at != null && at != last;
      first = false;
      last = at;
      if (changed) unawaited(_onMarkedPlayed(episodeId));
    });
  }

  Future<void> _onMarkedPlayed(int episodeId) async {
    // Own marks (end of file) set [_markedPlayed] before writing.
    if (episodeId != _episodeId || _markedPlayed || _completing) return;
    _markedPlayed = true; // no more position saves
    await stop(); // shows the end because of [_markedPlayed]
  }

  /// Same rules as when starting: the active playlist stays while it still
  /// contains the episode; otherwise the only playlist containing it is
  /// offered (not active until the user taps it), or none.
  Future<void> _onMembership(int episodeId, Set<int> ids) async {
    if (episodeId != _episodeId) return;
    final active = _activePlaylistId;
    if (active != null && ids.contains(active)) return;
    final only = ids.length == 1 ? ids.single : null;
    if (active == null && only == _suggestedPlaylistId) return;
    if (active != null) await _setActivePlaylist(episodeId, null);
    _suggestedPlaylistId = only;
    mediaItem.add(_withPlaylist(mediaItem.value));
    _broadcastState();
  }

  Future<int?> _onlyPlaylistOf(int episodeId) async {
    final ids = await _playlists?.playlistIdsWith(episodeId);
    return ids != null && ids.length == 1 ? ids.single : null;
  }

  /// [starting]: [episodeId] starts to play from [playlistId] now.
  Future<void> _setActivePlaylist(
    int episodeId,
    int? playlistId, {
    bool starting = true,
  }) async {
    final position = playlistId == null
        ? null
        : await _playlists?.positionOf(playlistId, episodeId);
    if (playlistId == null || position == null) {
      _activePlaylistId = null;
      _playlistPosition = -1;
      await _settings.remove(SettingsKeys.activePlaylistId);
    } else {
      _activePlaylistId = playlistId;
      _playlistPosition = position;
      // Started (again) from there: no longer a finished item.
      if (starting) await _playlists?.clearFinished(playlistId, episodeId);
      // "Resume" in the playlist continues with this episode.
      await _playlists?.setLastEpisode(playlistId, episodeId);
      await _settings.set(
        SettingsKeys.activePlaylistId,
        '$playlistId:$position',
      );
    }
  }

  /// Next episode of the active playlist, read from the DB right now.
  Future<int?> _nextInPlaylist() async {
    final playlistId = _activePlaylistId;
    final current = _episodeId;
    if (playlistId == null || _playlists == null) return null;
    if (current != null) {
      final position = await _playlists.positionOf(playlistId, current);
      if (position != null) _playlistPosition = position;
    }
    return (await _playlists.nextAfter(
      playlistId,
      _playlistPosition,
    ))?.episodeId;
  }

  MediaItem? _withPlaylist(MediaItem? item) => item?.copyWith(
    extras: {
      ...?item.extras,
      'playlistId': _activePlaylistId,
      'suggestedPlaylistId': _suggestedPlaylistId,
    },
  );

  int? get _currentPodcastId => mediaItem.value?.extras?['podcastId'] as int?;

  Duration _clamp(Duration position) {
    final max = _loaded ? _engine.duration : mediaItem.value?.duration;
    if (position < Duration.zero) return Duration.zero;
    if (max != null && position > max) return max;
    return position;
  }

  /// Loads [id], sharing a running load of the same episode. A running
  /// load of another episode is interrupted first and waited for, so two
  /// loads never mix their state (bug 2026-12-01: a switch during a slow load
  /// played the old episode under the new one's title).
  Future<void> _loadEpisode(int id) async {
    for (var running = _loadInFlight; running != null;) {
      if (running.id == id) return running.future;
      await _engine.stop(); // its waiters see "interrupted"
      try {
        await running.future;
      } on Object {
        // Handled by those who waited for it.
      }
      running = _loadInFlight;
    }
    late final Future<void> future;
    future = _load(id).whenComplete(() {
      if (identical(_loadInFlight?.future, future)) _loadInFlight = null;
    });
    _loadInFlight = (id: id, future: future);
    return future;
  }

  /// Loads [id] into the player. Does nothing more once another episode
  /// became current meanwhile.
  Future<void> _load(int id) async {
    final row = await _playback.load(id);
    if (row == null || _episodeId != id) return;

    final episode = row.episode;
    // Replaying starts over; it becomes "in progress" only from 15 s on.
    _replayOfPlayed = episode.status == EpisodeStatus.played;
    // After a scan, an interruption or a seek while unloaded the shown idle
    // position is the one to continue from. So it is for provisional
    // podcasts, which store no position at all (bug 2026-11-12: a scan
    // there went back to 0:00). A replay under 15 s is not stored either.
    final saved = _exactStart || row.podcast.provisional
        ? _idlePosition
        : episode.status == EpisodeStatus.inProgress
        ? Duration(milliseconds: episode.positionMs)
        : Duration.zero;
    // Exact after an interruption or a seek while unloaded; otherwise
    // [resumeStart] (under 15 s → from the beginning).
    _introSkip = Duration(seconds: row.podcast.skipIntroSeconds);
    _outroSkip = Duration(seconds: row.podcast.skipOutroSeconds);
    // From the beginning: behind the intro – but not after "exactly here"
    // (a seek or a jump mark to 0:00).
    final start = _exactStart
        ? saved
        : _behindIntro(resumeStart(saved), episode.durationMs);
    if (!_exactStart) {
      _introStart = start == resumeStart(saved)
          ? null
          : (episodeId: id, start: start);
    }
    _exactStart = false;
    _seekAfterLoad = null; // already part of [start]

    // Downloaded file first (unless it turned out broken), otherwise stream.
    final local = _noLocalFileFor == id
        ? null
        : await _localAudioFile?.call(id);
    final source = local != null
        ? Uri.file(local.path)
        : Uri.parse(episode.audioUrl);
    _source = source;
    _sourceIsLocal = local != null;
    // Feed length of this episode, read before the player can report its
    // own (an estimate must neither be stored nor compared with itself).
    _loadingEpisode = episode;
    _durationDecided = false;
    Duration? duration;
    if (_sourceIsLocal && _isMp3(episode)) {
      // A downloaded MP3 is read exactly right away: the length comes from
      // its VBR header, not from an estimate (which may be far too short
      // when the feed gives no length to compare with), and seeking ahead
      // only reads the local file (docs/playback.md "VBR-MP3").
      _durationDecided = true;
      duration = await _engine.load(
        source,
        initialPosition: start,
        exactMp3Seeking: true,
      );
      // No VBR header: constant bitrate, the normal load is exact.
      duration ??= await _engine.load(source, initialPosition: start);
    } else {
      duration = await _engine.load(source, initialPosition: start);
    }
    if (!_durationDecided && _durationLooksEstimated(duration, episode)) {
      // ExoPlayer guessed the length of a VBR MP3 from its first frame:
      // every seek (resume, reload after a pause) lands elsewhere. Load
      // again with exact seeking (docs/playback.md "VBR-MP3").
      duration = await _engine.load(
        source,
        initialPosition: start,
        exactMp3Seeking: true,
      );
      // From here on the player's value counts, not the feed's: if the
      // exact load still differs from the feed, the feed is out of date.
      _durationDecided = true;
      // A file without any VBR header (plain constant bitrate, e.g. a
      // replaced file under the old feed length): index seeking cannot tell
      // its length, the first (normal) load could – and its constant-bitrate
      // seeking is exact for such a file.
      duration ??= await _engine.load(source, initialPosition: start);
      if (_episodeId != id) return;
      if (duration != null) await _onDuration(duration);
    }
    if (_episodeId != id) return;
    if (!_sourceIsLocal) await _checkStreamVaries(id, row.podcast, duration);
    _knownPosition = start;
    _retriedReachable = false;
    await _engine.setBoostDb(await _boostFor(row.podcast));
    _ownSpeed = row.podcast.speed;
    _speed =
        _ownSpeed ?? await _settings.getDouble(SettingsKeys.playbackSpeed) ?? 1;
    await _engine.setSpeed(_speed);
    if (_episodeId != id) return;

    // Moved (e.g. +30) while loading: the load began at the older place.
    var position = start;
    if (_seekAfterLoad case final target?) {
      _seekAfterLoad = null;
      _exactStart = false;
      await _engine.seek(target);
      position = target;
    }
    _knownPosition = position;
    _loaded = true;
    _broadcastState();
    _markedPlayed = false;
    _heardMarked = false;
    _lastSaved = position;
  }

  /// Notices a server that delivers a stream differently on each request
  /// (e.g. newly inserted ads): the saved time then points elsewhere in the
  /// new file. Marks the podcast and recommends downloading – right away if
  /// it just happened, otherwise once per episode for marked podcasts.
  Future<void> _checkStreamVaries(
    int id,
    Podcast podcast,
    Duration? duration,
  ) async {
    if (duration != null && duration > Duration.zero) {
      final first = _streamDurations[id];
      if (first == null) {
        if (_streamDurations.length >= maxStreamChecks) {
          _streamDurations.remove(_streamDurations.keys.first);
        }
        _streamDurations[id] = duration;
      } else if ((duration - first).abs() > streamVariesTolerance) {
        _streamDurations[id] = duration;
        if (!podcast.streamVaries && !podcast.provisional) {
          await _playback.markStreamVaries(podcast.id);
        }
        _rememberHint(id);
        _emitProblem(PlaybackProblem.streamChanged);
        return;
      }
    }
    if (podcast.streamVaries && !_streamHints.contains(id)) {
      _rememberHint(id);
      _emitProblem(PlaybackProblem.streamVaries);
    }
  }

  void _rememberHint(int id) {
    if (_streamHints.length >= maxStreamChecks) {
      _streamHints.remove(_streamHints.first);
    }
    _streamHints.add(id);
  }

  /// True if the player's duration is far off the feed's for an MP3 – the
  /// sign of ExoPlayer's constant-bitrate estimate for a VBR file without
  /// a seek table (it takes the first frame's bitrate, often silence).
  static bool _durationLooksEstimated(Duration? reported, Episode episode) {
    final expectedMs = episode.durationMs;
    if (reported == null || expectedMs == null || expectedMs <= 0) {
      return false;
    }
    if (!_isMp3(episode)) return false;
    final diffMs = (reported.inMilliseconds - expectedMs).abs();
    return diffMs >
        max(estimatedDurationTolerance.inMilliseconds, expectedMs ~/ 10);
  }

  /// MP3 by its MIME type; unknown counts as MP3 (most podcasts). Not
  /// `video/mpeg` or an HLS playlist (`application/x-mpegurl`).
  static bool _isMp3(Episode episode) {
    final mime = episode.audioMimeType?.toLowerCase();
    return mime == null ||
        (mime.startsWith('audio/') &&
            !mime.contains('mpegurl') &&
            (mime.contains('mpeg') || mime.contains('mp3')));
  }

  /// Position shown before loading: new and played episodes (heard for less
  /// than 15 s) start over, so they show 0:00.
  Duration _savedPosition(Episode episode) {
    final saved = Duration(milliseconds: episode.positionMs);
    return episode.status != EpisodeStatus.inProgress ||
            saved < PlaybackRepository.inProgressFrom
        ? Duration.zero
        : saved;
  }

  /// Stores [position] – except while replaying a played episode under
  /// 15 s: that one stays "played" (and starts over next time) until then.
  Future<void> _persistPosition(int id, Duration position) async {
    if (await _playback.isProvisional(id)) return;
    final startedAt = _countingFrom(id);
    if (_replayOfPlayed) {
      if (position < startedAt + PlaybackRepository.inProgressFrom) return;
      _replayOfPlayed = false;
      await _playback.restartPlayed(id);
    }
    final heard = !_heardMarked && _reachedHeardShare(position);
    await _playback.savePosition(
      id,
      position,
      heard: heard,
      startedAt: startedAt,
    );
    if (heard) _heardMarked = true;
  }

  /// "Heard" for the 🔥 on Start already from [heardShare] of the length –
  /// many skip the outro (user wish 2026-10-09). Does not mark as played.
  static const heardShare = 0.9;

  bool _reachedHeardShare(Duration position) {
    final duration = _engine.duration ?? mediaItem.value?.duration;
    return duration != null &&
        duration > Duration.zero &&
        position.inMilliseconds >= duration.inMilliseconds * heardShare;
  }

  void _setIdlePosition(Duration position) {
    _idlePosition = position;
    if (!_positions.isClosed) _positions.add(position);
  }

  Future<double> _boostFor(Podcast podcast) async =>
      podcast.boostDb ?? await _settings.getDouble(SettingsKeys.boostDb) ?? 0;

  Future<void> _saveCurrentPosition() async {
    final id = _episodeId;
    if (id == null || !_loaded || _markedPlayed) return;
    final position = _engine.position;
    _lastSaved = position;
    await _persistPosition(id, position);
  }

  Future<void> _onPosition(Duration position) async {
    final id = _episodeId;
    if (id == null || !_loaded || _markedPlayed) return;

    final duration = _engine.duration;
    // Before the chapter skip: a skipped next chapter still ends the
    // chapter that is playing.
    if (_sleepTimer is SleepTimerAtChapterEnd &&
        _engine.state.playing &&
        _chapterSleepReached(id, position)) {
      return _onSleepAlarm();
    }
    // Outro reached: finished there, like a skipped last chapter.
    if (!_skipping &&
        _outroSkip > Duration.zero &&
        _engine.state.playing &&
        duration != null &&
        _skipsFit(duration) &&
        position >= duration - _outroSkip &&
        _lengthTrusted) {
      return _skipTo(null, duration);
    }
    if (!_skipping) {
      final skip = chapterSkips.target(id, position);
      if (skip != null) return _skipTo(skip.to, duration);
    }
    if ((position - _lastSaved).abs() >= saveInterval) {
      _lastSaved = position;
      await _persistPosition(id, position);
    }
  }

  /// [start] or, from the beginning of an episode long enough, the end of
  /// the podcast's intro.
  Duration _behindIntro(Duration start, int? lengthMs) =>
      start == Duration.zero &&
          _introSkip > Duration.zero &&
          _skipsFit(lengthMs == null ? null : Duration(milliseconds: lengthMs))
      ? _introSkip
      : start;

  /// Unknown length, or long enough to skip intro and outro.
  bool _skipsFit(Duration? length) =>
      length == null ||
      length <= Duration.zero ||
      length > _introSkip + _outroSkip + skipMinRest;

  /// The player's length is exact enough to end the episode by it before
  /// its end (outro): an exact MP3 load (downloads, estimated streams after
  /// the reload), other formats, or an MP3 stream that agrees with the
  /// feed. A wrong estimate would otherwise cut minutes off – so an earlier
  /// value of the player does not count as the feed's.
  bool get _lengthTrusted {
    if (_durationDecided || _sourceIsLocal) return true;
    final episode = _loadingEpisode;
    if (episode == null) return false;
    if (!_isMp3(episode)) return true;
    final feedMs = episode.durationMs;
    final length = _engine.duration;
    return feedMs != null &&
        !episode.feedDurationMissing &&
        length != null &&
        (length.inMilliseconds - feedMs).abs() <=
            outroLengthTolerance.inMilliseconds;
  }

  /// Leaves a skipped chapter: seek behind it, or finish the episode if it
  /// was the last one (counts as played, playlist continues).
  Future<void> _skipTo(Duration? to, Duration? duration) async {
    _skipping = true;
    try {
      if (to == null || (duration != null && to >= duration)) {
        await _complete();
      } else {
        await _engine.seek(to);
        await _saveCurrentPosition();
        _broadcastState();
      }
    } finally {
      _skipping = false;
    }
  }

  Future<void> _onDuration(Duration? duration) async {
    final id = _episodeId;
    final item = mediaItem.value;
    if (id == null || duration == null || duration <= Duration.zero) return;
    // A wrong estimate (VBR MP3) is replaced by the exact load right after;
    // storing it would also hide the mismatch next time.
    if (_loadingEpisode case final episode? when episode.id == id) {
      if (!_durationDecided && _durationLooksEstimated(duration, episode)) {
        return;
      }
    }
    if (item != null && item.duration != duration) {
      mediaItem.add(item.copyWith(duration: duration));
    }
    if (await _playback.isProvisional(id)) return;
    await _playback.updateDuration(id, duration);
  }

  /// Playback that stops this close to the end counts as played to the end
  /// (user wish 2026-10-06: an episode paused one second before its end
  /// stayed unplayed). Covers pauses, interruptions, errors and hangs.
  static const endTolerance = Duration(seconds: 3);

  bool _wasPlaying = false;

  /// [pause] is pausing the player: its state event is not a system pause.
  bool _pausing = false;

  bool get _nearEnd {
    final duration = _engine.duration;
    if (!_loaded || duration == null || duration <= endTolerance) return false;
    final left = duration - _engine.position;
    // Beyond the length (paused after it): the length was too short.
    return !left.isNegative && left <= endTolerance;
  }

  /// Still playing with the position standing exactly on the length: the
  /// player reported too short a length (VBR MP3 without a length in the
  /// feed), just_audio caps the position there, and the audio goes on
  /// (bug 2026-11-08, Sternenkraft). Only the player's own end counts then.
  bool get _cappedAtLength {
    final duration = _engine.duration;
    final state = _engine.state;
    return _loaded &&
        state.playing &&
        state.processing == EngineProcessing.ready &&
        duration != null &&
        _engine.position >= duration;
  }

  Future<void> _onEngineState(EngineState state) async {
    final completed = state.processing == EngineProcessing.completed;
    final stopped = _wasPlaying && !state.playing && !completed && !_recovering;
    final stoppedNearEnd = stopped && _nearEnd;
    // Paused by the player itself, not through [pause] (headphones
    // unplugged, Bluetooth gone, lasting audio focus loss): the same
    // follow-up as a pause (bug 2026-12-01: the player was never released).
    // A stop unloads (idle) and has its own handling.
    final pausedBySystem =
        stopped &&
        !stoppedNearEnd &&
        !_pausing &&
        _loaded &&
        state.processing != EngineProcessing.idle;
    _wasPlaying = state.playing && !completed;
    // Playing again (e.g. on its own after a phone call): no release.
    if (state.playing) _pauseTimer?.cancel();
    _broadcastState();
    if (completed) {
      await _complete();
    } else if (stoppedNearEnd) {
      // Paused on purpose (or by another app): finished, but do not start
      // the next playlist episode.
      await _complete(continuePlaylist: false);
    } else if (pausedBySystem) {
      await _afterPause(bySystem: true);
    }
  }

  /// End of the file – only then an episode counts as played (user rule
  /// 2026-10-03, before: from 98 %). Order matters: read the next playlist
  /// episode first, because marking played removes this one from the
  /// active playlist (only that one); then mark, unload, continue.
  Future<void> _complete({bool continuePlaylist = true}) async {
    if (_completing) return;
    _completing = true;
    try {
      final id = _episodeId;
      // Sleep timer "Bis Ende der Folge": stay stopped, then it is off.
      // The chapter timer in the last chapter ends with the episode too.
      final sleepAtEnd =
          _sleepTimer is SleepTimerAtEpisodeEnd ||
          _sleepTimer is SleepTimerAtChapterEnd;
      final next = sleepAtEnd || !continuePlaylist
          ? null
          : await _nextInPlaylist();
      // Leaving the playlist now is intended, not a membership change.
      await _stopWatching();
      if (id != null && !_markedPlayed) {
        _markedPlayed = true;
        // Provisional podcast: not "played", not in the history.
        if (!await _playback.isProvisional(id)) {
          final removal = await _finishedRemoval();
          await _playback.markFinished(
            id,
            playlistId: _activePlaylistId,
            keepInPlaylist: removal != FinishedRemoval.now,
          );
          await _onFinished?.call(id);
        }
      }
      await stop();
      if (sleepAtEnd) {
        _applySleepTimer(const SleepTimerOff());
      } else if (next != null) {
        await _advanceTo(next);
        return;
      }
      // Stays the shown episode: follow its playlists again.
      if (id != null && id == _episodeId) _watchMembership(id);
    } finally {
      _completing = false;
    }
  }

  // --------------------------------------------------------- sleep timer

  /// Counts playing time: the stopwatch and the timers run only while
  /// playing. The fade-out starts [sleepFadeDuration] before the end.
  void _updateSleepTimer(bool playing) {
    _sleepIdleSince = playing ? null : (_sleepIdleSince ?? DateTime.now());
    _updateShakeListening(playing);
    final timer = _sleepTimer;
    if (timer is! SleepTimerAfter) return;
    if (playing && !_sleepPlayed.isRunning) {
      _sleepPlayed.start();
      final untilFade =
          timer.duration - _sleepPlayed.elapsed - sleepFadeDuration;
      _sleepAlarm = Timer(
        untilFade > Duration.zero ? untilFade : Duration.zero,
        _startSleepFade,
      );
    } else if (!playing && _sleepPlayed.isRunning) {
      _sleepPlayed.stop();
      _cancelSleepTimers();
      _emitSleepState(); // remaining time is frozen now
    }
  }

  /// Lowers the volume in small steps (100 per fade: every 0.3 s for 30 s)
  /// until the timer ends.
  void _startSleepFade() {
    _sleepFade?.cancel();
    _sleepFade = Timer.periodic(
      sleepFadeDuration ~/ 100,
      (_) => _sleepFadeStep(),
    );
    _sleepFadeStep();
  }

  void _sleepFadeStep() {
    final timer = _sleepTimer;
    if (timer is! SleepTimerAfter) return;
    final left = timer.duration - _sleepPlayed.elapsed;
    if (left <= Duration.zero) {
      _cancelSleepTimers();
      unawaited(_onSleepAlarm());
      return;
    }
    _volumeLowered = true;
    unawaited(_engine.setVolume(_fadeVolumeFor(left)));
  }

  /// The fade reaches 0 % one second (1/30 of the fade) before the end: the
  /// last second plays silently, so nothing is audible when it pauses.
  Duration get _silentTail => sleepFadeDuration ~/ 30;

  double _fadeVolumeFor(Duration left) {
    final fadeLeft = left - _silentTail;
    final fadeLength = sleepFadeDuration - _silentTail;
    return sleepFadeVolume(fadeLeft.inMicroseconds / fadeLength.inMicroseconds);
  }

  /// Right before playing: the volume the sleep timer wants now – full, or
  /// the fade level if playback resumes inside the fade.
  Future<void> _volumeBeforePlay() async {
    if (!_volumeLowered) return;
    final timer = _sleepTimer;
    final left = switch (timer) {
      SleepTimerAfter(:final duration) => duration - _sleepPlayed.elapsed,
      SleepTimerAtChapterEnd() => _chapterSleepLeft(position),
      _ => null,
    };
    _fadeVolumeSet = null;
    if (left != null && left <= sleepFadeDuration) {
      await _engine.setVolume(_fadeVolumeFor(left));
    } else {
      _volumeLowered = false;
      await _engine.setVolume(1);
    }
  }

  /// Volume for the [share] (1 → 0) of the fade that is left. Cubic, because
  /// hearing is logarithmic: a linear fade sounds unchanged until the last
  /// seconds (user report). Half-way this is −18 dB, at a quarter −36 dB.
  static double sleepFadeVolume(double share) {
    final s = share.clamp(0.0, 1.0);
    return s * s * s;
  }

  /// The timer was set, but nothing has played for [sleepIdleExpiry].
  bool get _sleepTimerStale {
    final since = _sleepIdleSince;
    return _sleepTimer is! SleepTimerOff &&
        since != null &&
        DateTime.now().difference(since) >= sleepIdleExpiry;
  }

  /// Pause (the volume is 0 already), then switch the timer off. Full volume
  /// comes back with the next Play.
  Future<void> _onSleepAlarm() async {
    // Position updates keep coming until the pause has taken effect.
    if (_sleepAlarmRunning) return;
    _sleepAlarmRunning = true;
    try {
      await pause();
      _applySleepTimer(const SleepTimerOff());
    } finally {
      _sleepAlarmRunning = false;
    }
  }

  /// Sleep timer "Bis Ende des Kapitels" while playing: fades out in the
  /// last [sleepFadeDuration] before the chapter end; true when the end is
  /// reached. Position based, so speed and seeking are taken into account
  /// without a timer of its own.
  bool _chapterSleepReached(int id, Duration position) {
    if (_sleepStartsOf != id) {
      _loadSleepStarts(id);
      return false;
    }
    final left = _chapterSleepLeft(position);
    if (left == null) return false; // ends with the episode (_complete)
    if (left <= sleepFadeDuration) {
      final volume = left <= Duration.zero ? 0.0 : _fadeVolumeFor(left);
      final set = _fadeVolumeSet;
      // Position updates come many times per second: only real steps.
      if (set == null ||
          (set - volume).abs() >= 0.005 ||
          (volume == 0 && set > 0)) {
        _fadeVolumeSet = volume;
        _volumeLowered = true;
        unawaited(_engine.setVolume(volume));
      }
    }
    // Silent before the pause even if the updates came sparsely.
    return left <= Duration.zero;
  }

  /// Playing time (at the current speed) until the chapter end the timer
  /// waits for. Null when that is the end of the episode – with
  /// [orEpisodeEnd] the time until then, if the length is known – or when
  /// the chapters are not read yet.
  Duration? _chapterSleepLeft(Duration position, {bool orEpisodeEnd = false}) {
    if (_sleepStartsOf != _episodeId) return null;
    final starts = _sleepStarts;
    final index = _sleepEndIndex ??= switch (starts.indexWhere(
      (s) => s > position,
    )) {
      -1 => starts.length,
      final i => i,
    };
    final Duration end;
    if (index < starts.length) {
      end = starts[index];
    } else {
      final duration = _engine.duration ?? mediaItem.value?.duration;
      if (!orEpisodeEnd || duration == null) return null;
      end = duration;
    }
    final left = end - position;
    return left.isNegative ? Duration.zero : left * (1 / _speed);
  }

  /// Reads the chapter starts of [id] for the chapter timer (only one list
  /// is kept: the current episode's).
  void _loadSleepStarts(int id, {bool force = false}) {
    final source = _chapterStarts;
    if (source == null || _sleepStartsLoading != null) return;
    if (!force && _sleepStartsOf == id) return;
    _sleepStartsLoading = () async {
      try {
        final starts = await source(id);
        if (_episodeId != id) return;
        _sleepStarts = starts;
        _sleepStartsOf = id;
        _sleepEndIndex = null;
        _emitSleepState();
      } on Exception {
        // Chapters are optional: the timer then ends with the episode.
        if (_episodeId == id) {
          _sleepStarts = const [];
          _sleepStartsOf = id;
        }
      } finally {
        _sleepStartsLoading = null;
      }
    }();
  }

  /// The shake sensor runs only while a minutes or chapter timer is set and
  /// audio plays, and only with the setting on (docs/eviction.md).
  void _updateShakeListening(bool playing) {
    final shakes = _shakes;
    final wanted =
        shakes != null &&
        _shakeEnabled &&
        playing &&
        (_sleepTimer is SleepTimerAfter ||
            _sleepTimer is SleepTimerAtChapterEnd);
    if (wanted) {
      _shakeSubscription ??= shakes.listen((_) => _onShake());
    } else if (_shakeSubscription case final subscription?) {
      _shakeSubscription = null;
      unawaited(subscription.cancel());
    }
  }

  /// Shaking (research "I2"): minutes start again with their full time; the
  /// chapter timer waits one chapter longer. Full volume comes back at once.
  void _onShake() {
    if (_sleepAlarmRunning) return; // pausing already
    final timer = _sleepTimer;
    switch (timer) {
      case SleepTimerAfter():
        _applySleepTimer(timer, autoNight: _autoSleepNight);
      case SleepTimerAtChapterEnd():
        if (_chapterSleepLeft(position) == null) return; // last chapter
        _sleepEndIndex = _sleepEndIndex! + 1;
        _restoreVolume();
        _emitSleepState();
      default:
        return;
    }
    if (!_sleepExtensions.isClosed) _sleepExtensions.add(timer);
  }

  void _cancelSleepTimers() {
    _sleepAlarm?.cancel();
    _sleepAlarm = null;
    _sleepFade?.cancel();
    _sleepFade = null;
  }

  void _restoreVolume() {
    if (!_volumeLowered) return;
    _volumeLowered = false;
    _fadeVolumeSet = null;
    unawaited(_engine.setVolume(1));
  }

  void _emitSleepState() {
    if (!_sleepStates.isClosed) _sleepStates.add(sleepTimerState);
  }

  // ------------------------------------------------------ hang detection

  /// Runs the watchdog timer only while audio is playing (no cost otherwise).
  void _updateWatchdog(bool playing) {
    if (playing) {
      _watchdog ??= Timer.periodic(stallCheckInterval, (_) => _checkStall());
    } else {
      _watchdog?.cancel();
      _watchdog = null;
      _watchdogPosition = null;
      _stalledChecks = 0;
    }
  }

  void _checkStall() {
    if (_recovering || _completing || !_loaded) return;
    final position = _engine.position;
    if (position != _watchdogPosition) {
      _watchdogPosition = position;
      _stalledChecks = 0;
      _recoveries = 0; // it plays again: a later hang gets fresh attempts
      return;
    }
    // Audio still flows behind a too short length: neither end nor hang.
    if (_cappedAtLength) {
      _stalledChecks = 0;
      return;
    }
    // No progress in the last seconds: that was the end, not a hang.
    if (_nearEnd) {
      unawaited(_complete());
      return;
    }
    if (++_stalledChecks >= stallChecks) {
      _stalledChecks = 0;
      unawaited(_recover());
    }
  }

  /// The player failed (e.g. network timeout while streaming). just_audio
  /// then shuts its native player down; resuming that one later plays audio
  /// but freezes the position. So: keep the position, release the player
  /// and load fresh – right away if it was playing (with the hang
  /// detection's retries), otherwise on the next Play.
  Future<void> _onEngineError(EngineException error) async {
    final id = _episodeId;
    if (id == null || !_loaded || _recovering) return;
    // Failing in the last seconds (e.g. the stream ends early): that was
    // the end – no reload.
    if (_nearEnd) return _complete();
    // Read before just_audio pauses itself in reaction to the error.
    final wasPlaying = _engine.state.playing || _watchdog != null;
    final position = _knownPosition;
    if (!_markedPlayed) await _persistPosition(id, position);
    await _engine.stop();
    _loaded = false;
    _exactStart = true;
    _setIdlePosition(position);
    _broadcastState();
    if (wasPlaying) await _handleFailure(error, _Retry.now);
  }

  // ------------------------------------------------------- error kinds

  /// Reacts to a failed load or playback error by its cause:
  /// broken download → delete it and stream; episode gone / unplayable
  /// format → stop and say so; network → retry per [retry], or, while the
  /// playlist goes on by itself, its next downloaded episode.
  Future<void> _handleFailure(Object error, _Retry retry) async {
    final id = _episodeId;
    if (id == null) return;
    final intent = _playIntent;
    final kind = error is EngineException ? error.kind : EngineErrorKind.other;
    switch (await _classify(kind, midPlayback: retry == _Retry.now)) {
      case _Failure.brokenDownload:
        _noLocalFileFor = id;
        await _deleteDownload?.call(id);
        _emitProblem(PlaybackProblem.brokenDownload);
        final again = await _tryPlay(); // streams now
        if (again != null) await _handleFailure(again, retry);
      case _Failure.retryOnce:
        _retriedReachable = true;
        final again = await _tryPlay();
        if (again != null) await _handleFailure(again, retry);
      case _Failure.gone:
        _stopFor(PlaybackProblem.episodeGone);
      case _Failure.unsupported:
        _stopFor(PlaybackProblem.unsupportedFormat);
      case _Failure.network:
        switch (retry) {
          case _Retry.none:
            final next = _advancingTo == id
                ? await _nextDownloadedInPlaylist()
                : null;
            // Paused or another episode chosen meanwhile: that one counts.
            if (intent != _playIntent) return;
            if (next == null) {
              _emitProblem(PlaybackProblem.loadFailed);
            } else {
              _emitProblem(PlaybackProblem.skippedOffline);
              await _advanceTo(next);
            }
          case _Retry.now:
            await _recover();
          case _Retry.later:
            _retryTimer = Timer(
              recoveryRetryDelay,
              () => unawaited(_recover()),
            );
        }
    }
  }

  Future<_Failure> _classify(
    EngineErrorKind kind, {
    required bool midPlayback,
  }) async {
    // A local file never needs the network.
    if (_sourceIsLocal) return _Failure.brokenDownload;
    if (kind == EngineErrorKind.renderer) return _Failure.unsupported;
    final source = _source;
    final check = _checkStream;
    if (source == null || check == null) return _Failure.network;
    return switch (await check(source)) {
      StreamCheck.gone => _Failure.gone,
      StreamCheck.offline || StreamCheck.serverError => _Failure.network,
      // Server fine: mid-playback it was a hiccup (retry); a load failing
      // twice although the server answers means the data is unplayable.
      StreamCheck.reachable =>
        midPlayback
            ? _Failure.network
            : _retriedReachable
            ? _Failure.unsupported
            : _Failure.retryOnce,
    };
  }

  /// No retry makes sense: stay stopped (position kept) and tell the user.
  void _stopFor(PlaybackProblem problem) {
    _resetRecovery();
    _broadcastState();
    _emitProblem(problem);
  }

  /// Reloads the episode at the current position. Gives up after
  /// [maxRecoveries] attempts: stops cleanly and tells the user.
  Future<void> _recover() async {
    _retryTimer?.cancel();
    final id = _episodeId;
    if (id == null || _recovering) return;
    _recovering = true;
    try {
      if (_recoveries >= maxRecoveries) {
        _resetRecovery();
        // Loaded: stop saves the position. Not loaded (every reload failed):
        // the position is already saved and shown – just report "stopped".
        if (_loaded) {
          await stop();
        } else {
          _broadcastState();
        }
        _emitProblem(PlaybackProblem.stalled);
        return;
      }
      _recoveries++;
      final position = _loaded ? _knownPosition : _idlePosition;
      if (!_markedPlayed) await _persistPosition(id, position);
      await _engine.stop();
      _loaded = false;
      _setIdlePosition(position);
      _exactStart = true;
      final error = await _tryPlay();
      if (error != null) await _handleFailure(error, _Retry.later);
    } finally {
      _recovering = false;
    }
  }

  /// A user action (pause, stop, other episode) ends any recovery.
  void _resetRecovery() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _recoveries = 0;
    _stalledChecks = 0;
  }

  void _emitProblem(PlaybackProblem problem) {
    if (!_problems.isClosed) _problems.add(problem);
    final car = _car;
    if (car != null && CarBrowser.stopsPlayback(problem)) {
      unawaited(
        car
            .problemMessage(problem)
            .then(
              (m) => _showInCar(
                m,
                code: problem == PlaybackProblem.unsupportedFormat
                    ? CarBrowser.errorNotSupported
                    : CarBrowser.errorApp,
              ),
            ),
      );
    }
  }

  void _broadcastState() {
    final state = _engine.state;
    final playing = state.playing && _loaded;
    _updateWatchdog(playing);
    _updateSleepTimer(playing);
    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.rewind,
          if (playing) MediaControl.pause else MediaControl.play,
          MediaControl.fastForward,
          if (_activePlaylistId != null) MediaControl.skipToNext,
          // Android Auto's bookmark button (user wish 2026-12-02); a custom
          // action, so it is no notification button on older Android.
          if (_car case final car? when _loaded)
            MediaControl.custom(
              androidIcon: bookmarkIcon,
              label: car.bookmarkLabel,
              name: bookmarkAction,
            ),
        ],
        systemActions: {
          MediaAction.seek,
          MediaAction.seekForward,
          MediaAction.seekBackward,
          MediaAction.rewind,
          MediaAction.fastForward,
          // Without an active playlist "next" does nothing: no ⏭ in the
          // car or the system's media controls then (docs/playback.md).
          if (_activePlaylistId != null) MediaAction.skipToNext,
          // Bluetooth "back" key → previous playlist episode (user wish
          // 2026-10-06); only with an active playlist, like ⏮ in the player.
          if (_activePlaylistId != null) MediaAction.skipToPrevious,
        },
        androidCompactActionIndices: const [0, 1, 2],
        processingState: !_loaded
            ? AudioProcessingState.idle
            : switch (state.processing) {
                EngineProcessing.idle => AudioProcessingState.idle,
                EngineProcessing.loading => AudioProcessingState.loading,
                EngineProcessing.buffering => AudioProcessingState.buffering,
                EngineProcessing.ready => AudioProcessingState.ready,
                EngineProcessing.completed => AudioProcessingState.completed,
              },
        playing: playing,
        // Lets the notification's progress bar run at the right pace.
        speed: _speed,
        // Android Auto shows it as a short message (non-fatal error).
        errorCode: _carError?.code,
        errorMessage: _carError?.message,
        updatePosition: position,
        bufferedPosition: _engine.bufferedPosition,
      ),
    );
  }

  MediaItem _toMediaItem(EpisodeWithPodcast row) {
    final e = row.episode;
    final p = row.podcast;
    final image = e.imageUrl ?? p.imageUrl;
    return MediaItem(
      id: '${e.id}',
      title: e.title,
      album: p.title,
      artist: p.author ?? p.title,
      artUri: image == null ? null : Uri.tryParse(image),
      duration: e.durationMs == null
          ? null
          : Duration(milliseconds: e.durationMs!),
      extras: {
        'episodeId': e.id,
        'podcastId': p.id,
        // No download offer for provisional podcasts (stream only).
        'provisional': p.provisional,
        // Shown above the show notes in the player.
        'pubDateMs': e.pubDate?.millisecondsSinceEpoch,
      },
    );
  }
}

/// Why playback could not continue (shown as an info box).
enum PlaybackProblem {
  /// The episode could not be loaded (no network, server error).
  loadFailed,

  /// The playlist could not load its next episode (no network) and went on
  /// with the next downloaded one.
  skippedOffline,

  /// Playback hung and reloading did not help.
  stalled,

  /// The downloaded file was broken; it was deleted and is streamed now.
  brokenDownload,

  /// The server no longer offers the episode (404/410 …).
  episodeGone,

  /// The file cannot be played (format/decoder).
  unsupportedFormat,

  /// A reload got a differently built stream (e.g. other ads): the place
  /// may be off. Downloading avoids it.
  streamChanged,

  /// Streaming an episode of a podcast known for [streamChanged].
  streamVaries,
}

/// Cause of a failure, see [PodcastAudioHandler._handleFailure].
enum _Failure { brokenDownload, retryOnce, gone, unsupported, network }

/// When to retry network failures: not at all (user tapped Play – just
/// report it), now (error during playback), or after a pause (reload failed).
enum _Retry { none, now, later }
