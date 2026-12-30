import 'package:drift/drift.dart';

/// Auto-download setting per podcast (used from M4 on).
enum AutoDownloadMode { off, wifiOnly, always }

/// Lifecycle of a download (see docs/eviction.md).
enum DownloadState { queued, running, done, failed }

/// Listening state of an episode. See docs/data-model.md.
/// Stored by name (textEnum), so renaming a value needs a migration.
enum EpisodeStatus { newEpisode, inProgress, played }

/// Category color of a playlist (rainbow order). Stored by name (textEnum),
/// so renaming a value needs a migration. RGB values: playlist_colors.dart.
enum PlaylistColor { red, orange, yellow, green, blue, indigo, violet }

@DataClassName('Podcast')
class Podcasts extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get feedUrl => text().unique()();
  TextColumn get title => text()();
  TextColumn get author => text().nullable()();
  TextColumn get description => text().nullable()();
  TextColumn get imageUrl => text().nullable()();
  TextColumn get websiteUrl => text().nullable()();

  /// `itunes:type` is `serial` (v18): told in order, so lists, "play all"
  /// and auto-download go oldest first (by season and episode).
  BoolColumn get serial => boolean().withDefault(const Constant(false))();

  /// "Support" link from `podcast:funding` and its text (v17).
  TextColumn get fundingUrl => text().nullable()();
  TextColumn get fundingLabel => text().nullable()();

  /// The user's rating, 1–5 stars; 0 = not rated (v22). The Abos list is
  /// sorted by it, then by title.
  IntColumn get rating => integer().withDefault(const Constant(0))();

  /// Added via "+" or the directory but not subscribed yet (v23): can be
  /// streamed, but no downloads, playlists or settings; shown greyed out
  /// above the subscriptions until "Abonnieren" (docs/ui-ux.md).
  BoolColumn get provisional => boolean().withDefault(const Constant(false))();

  // HTTP caching for conditional GET.
  TextColumn get etag => text().nullable()();
  TextColumn get lastModified => text().nullable()();
  DateTimeColumn get lastRefreshAt => dateTime().nullable()();

  /// Last refresh error as a short technical message; null when the last refresh succeeded.
  TextColumn get lastError => text().nullable()();

  DateTimeColumn get subscribedAt => dateTime()();

  // Per-podcast settings (used from M3/M4 on).
  TextColumn get autoDownloadMode => textEnum<AutoDownloadMode>().withDefault(
    Constant(AutoDownloadMode.off.name),
  )();

  /// Themes that are auto-downloaded (JSON list of theme keys, v5);
  /// null = all episodes regardless of theme.
  TextColumn get autoDownloadThemes => text().nullable()();

  /// Themes whose new episodes are marked as played when fetched (JSON list
  /// of theme keys, v25; null = none). Set per topic in its long-press menu.
  TextColumn get autoPlayedThemes => text().nullable()();
  IntColumn get autoDownloadMaxEpisodes =>
      integer().withDefault(const Constant(3))();
  BoolColumn get autoDeletePlayed =>
      boolean().withDefault(const Constant(true))();

  /// Loudness boost in dB; null = use the global default.
  RealColumn get boostDb => real().nullable()();

  /// Playback speed of this podcast (v29); null = use the global speed.
  RealColumn get speed => real().nullable()();

  /// Seconds skipped at the start of each episode (v31, docs/playback.md
  /// "Intro/Outro überspringen"); 0 = off.
  IntColumn get skipIntroSeconds => integer().withDefault(const Constant(0))();

  /// Seconds skipped at the end: the episode counts as finished there
  /// (v31); 0 = off.
  IntColumn get skipOutroSeconds => integer().withDefault(const Constant(0))();

  /// Auto-downloaded episodes are also added to this playlist – schema v10.
  /// Null = none. No foreign key on purpose: if the playlist was deleted,
  /// the next auto-download creates it again under [autoPlaylistName].
  IntColumn get autoPlaylistId => integer().nullable()();
  TextColumn get autoPlaylistName => text().nullable()();

  /// Episode number on the covers (v11, docs/ui-ux.md): on/off and the
  /// offset added to the app's own count (not to the feed's numbers).
  BoolColumn get episodeCounter =>
      boolean().withDefault(const Constant(true))();
  IntColumn get episodeNumberOffset =>
      integer().withDefault(const Constant(0))();

  /// Count by date even if the feed numbers its episodes (v12); only then the
  /// offset applies to such feeds.
  BoolColumn get episodeOwnCount =>
      boolean().withDefault(const Constant(false))();

  /// The server delivered a streamed episode differently on a reload (e.g.
  /// newly inserted ads), so resuming a stream can land elsewhere (v16).
  /// Set by the player; the app then recommends downloading (playback.md).
  BoolColumn get streamVaries => boolean().withDefault(const Constant(false))();

  /// Its new episodes are part of the notification, if that is switched on
  /// at all (v35, docs/background-search.md).
  BoolColumn get notifyNew => boolean().withDefault(const Constant(true))();

  /// Tag "Alle n Tage aktualisieren" (v36, docs/tags.md); null = always.
  IntColumn get refreshEveryDays => integer().nullable()();
}

/// The user's own tags of a podcast (v36, docs/tags.md). A tag exists as long
/// as a podcast has it.
@DataClassName('PodcastTagRow')
class PodcastTags extends Table {
  IntColumn get podcastId =>
      integer().references(Podcasts, #id, onDelete: KeyAction.cascade)();
  TextColumn get name => text()();

  @override
  Set<Column> get primaryKey => {podcastId, name};
}

@DataClassName('Episode')
@TableIndex(name: 'episodes_pub_date', columns: {#pubDate})
class Episodes extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get podcastId =>
      integer().references(Podcasts, #id, onDelete: KeyAction.cascade)();

  /// Feed guid, falling back to the enclosure URL. Unique per podcast.
  TextColumn get guid => text()();
  TextColumn get title => text()();

  /// Unused since v13 (always NULL): show notes live in [EpisodeNotes], so
  /// episode lists do not load them into memory. Kept because dropping a
  /// column would rebuild the table (foreign keys of downloads, playlists …).
  TextColumn get description => text().nullable()();
  TextColumn get audioUrl => text()();
  TextColumn get audioMimeType => text().nullable()();
  IntColumn get audioSizeBytes => integer().nullable()();
  IntColumn get durationMs => integer().nullable()();
  DateTimeColumn get pubDate => dateTime().nullable()();
  TextColumn get imageUrl => text().nullable()();
  TextColumn get chaptersUrl => text().nullable()();

  /// Sub-series of a network feed, e.g. `zum-thema` (v5). See feeds-and-directories.md.
  TextColumn get theme => text().nullable()();

  /// The feed's own episode number (`itunes:episode`), v11.
  IntColumn get episodeNumber => integer().nullable()();

  /// `itunes:season` (v18): seasons are shown ("S2·5"), filtered and – for
  /// serial podcasts – ordered by (docs/ui-ux.md "Staffeln").
  IntColumn get season => integer().nullable()();

  TextColumn get status => textEnum<EpisodeStatus>().withDefault(
    Constant(EpisodeStatus.newEpisode.name),
  )();
  IntColumn get positionMs => integer().withDefault(const Constant(0))();
  DateTimeColumn get playedAt => dateTime().nullable()();

  /// Heard to at least 90 % once (v26; until v27: to the end) – unlike
  /// "played", which a manual "mark as played" also sets. Basis of the 🔥 on
  /// Start (docs/ui-ux.md).
  BoolColumn get finishedListening =>
      boolean().withDefault(const Constant(false))();

  /// Was put into the podcast's target playlist once (v33). A later
  /// auto-download does not add it again if it was removed by hand.
  BoolColumn get playlistOffered =>
      boolean().withDefault(const Constant(false))();

  /// Its download was deleted or canceled by hand while unplayed (v34):
  /// auto-download leaves it alone until it is downloaded by hand again.
  BoolColumn get downloadDeclined =>
      boolean().withDefault(const Constant(false))();

  /// The feed gives no length (v34): [durationMs] then comes from the player
  /// only and may be its estimate (docs/playback.md "VBR-MP3").
  BoolColumn get feedDurationMissing =>
      boolean().withDefault(const Constant(false))();
  DateTimeColumn get addedAt => dateTime()();

  @override
  List<Set<Column>> get uniqueKeys => [
    {podcastId, guid},
  ];
}

/// Simple key/value store for app settings and player state (schema v2).
/// Keys are defined in `lib/data/settings_keys.dart`.
@DataClassName('Setting')
class Settings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// One row per downloaded (or downloading) episode – schema v3.
/// The file lives at `<app support>/episodes/<relativePath>`.
@DataClassName('Download')
class Downloads extends Table {
  IntColumn get episodeId =>
      integer().references(Episodes, #id, onDelete: KeyAction.cascade)();

  /// File name inside the episodes directory, e.g. `42.mp3`.
  TextColumn get relativePath => text()();
  TextColumn get state => textEnum<DownloadState>()();
  IntColumn get sizeBytes => integer().nullable()();

  /// Auto-downloads are queued with "Wi-Fi only" when the podcast says so.
  BoolColumn get wifiOnly => boolean().withDefault(const Constant(false))();

  /// How often this download ended as failed (schema v21). Auto-download
  /// retries failed episodes up to `DownloadService.maxAutoAttempts`.
  IntColumn get failedAttempts => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get completedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {episodeId};
}

/// User playlists (Castbox-like, filled manually) – schema v4.
@DataClassName('Playlist')
class Playlists extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text()();

  /// Order in the Playlists tab (ascending).
  IntColumn get sortOrder => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();

  /// Episode last played from this playlist ("Resume") – schema v7. No
  /// foreign key: it may point to an episode that has left the playlist
  /// meanwhile; see `keepResumePlaces` (docs/playlists.md).
  IntColumn get lastEpisodeId => integer().nullable()();

  /// Category color (background in the lists) – schema v9. Null = none.
  TextColumn get color => textEnum<PlaylistColor>().nullable()();
}

/// Episodes in a playlist. An episode appears at most once per playlist.
@DataClassName('PlaylistItem')
class PlaylistItems extends Table {
  IntColumn get playlistId =>
      integer().references(Playlists, #id, onDelete: KeyAction.cascade)();
  IntColumn get episodeId =>
      integer().references(Episodes, #id, onDelete: KeyAction.cascade)();

  /// Order inside the playlist (ascending). New items get max + 1.
  IntColumn get position => integer()();
  DateTimeColumn get addedAt => dateTime()();

  /// Played to the end from this playlist but kept in it (setting "Fertige
  /// Folgen aus Playlist entfernen": after 10 minutes / never; v24). Counts
  /// only while the episode is still played (docs/playlists.md).
  DateTimeColumn get finishedAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {playlistId, episodeId};
}

/// Chapters of an episode (schema v6). Sources: feed (Podlove), JSON file,
/// ID3 tag of the MP3 – see docs/playback.md.
@DataClassName('Chapter')
class Chapters extends Table {
  IntColumn get episodeId =>
      integer().references(Episodes, #id, onDelete: KeyAction.cascade)();
  IntColumn get startMs => integer()();
  TextColumn get title => text()();
  TextColumn get url => text().nullable()();
  TextColumn get imageUrl => text().nullable()();

  @override
  Set<Column> get primaryKey => {episodeId, startMs};
}

/// Show notes per episode (schema v13), read only when shown (episode menu,
/// player). Plain text plus links, see `htmlToNotes` in core/text_utils.dart.
@DataClassName('EpisodeNote')
class EpisodeNotes extends Table {
  IntColumn get episodeId =>
      integer().references(Episodes, #id, onDelete: KeyAction.cascade)();
  TextColumn get notes => text()();

  @override
  Set<Column> get primaryKey => {episodeId};
}

/// Bookmarks with an optional note (schema v6). Kept when the audio file is
/// evicted; deleted with the episode (unsubscribe).
@DataClassName('Bookmark')
class Bookmarks extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get episodeId =>
      integer().references(Episodes, #id, onDelete: KeyAction.cascade)();
  IntColumn get positionMs => integer()();
  TextColumn get note => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
}

/// Episodes played to the end, newest first, at most
/// [HistoryRepository.maxEntries] (schema v19, docs/data-model.md). A copy of
/// the shown data without a foreign key: entries stay when a subscription
/// ends (user wish 2026-10-03). Identified by feed address + guid, so a
/// replay moves the entry up instead of adding a second one.
@DataClassName('HistoryEntry')
class PlayHistory extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get feedUrl => text()();
  TextColumn get guid => text()();
  TextColumn get episodeTitle => text()();
  TextColumn get podcastTitle => text()();
  TextColumn get imageUrl => text().nullable()();
  IntColumn get durationMs => integer().nullable()();
  DateTimeColumn get playedAt => dateTime()();
}

/// Hosts and guests from `<podcast:person>` (schema v32, user wish
/// 2026-12-02, docs/feeds-and-directories.md). [episodeId] null = the
/// podcast's regular people; rows of an episode replace them for that
/// episode. Rewritten by the feed refresh only when they change.
@DataClassName('Person')
@TableIndex(name: 'people_episode', columns: {#episodeId})
@TableIndex(name: 'people_podcast', columns: {#podcastId})
class People extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get podcastId =>
      integer().references(Podcasts, #id, onDelete: KeyAction.cascade)();
  IntColumn get episodeId => integer().nullable().references(
    Episodes,
    #id,
    onDelete: KeyAction.cascade,
  )();

  /// Order in the feed (0, 1, …).
  IntColumn get position => integer()();
  TextColumn get name => text()();

  /// Lower case, e.g. `host`, `guest`.
  TextColumn get role => text()();

  /// Photo, http/https only; loaded through the cover cache.
  TextColumn get imageUrl => text().nullable()();

  /// Page about the person, http/https only.
  TextColumn get url => text().nullable()();
}
