import 'dart:async';
import 'dart:math';

import 'package:drift/drift.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../l10n/app_localizations.dart';
import 'background_search.dart';
import 'db/app_database.dart';
import 'podcast_repository.dart' show autoDownloadThemesOf;
import 'settings_keys.dart';
import 'settings_repository.dart';

/// Content of the one notification about new episodes.
class NewEpisodesMessage {
  const NewEpisodesMessage({
    required this.channel,
    required this.title,
    required this.text,
    this.lines = const [],
    this.more,
  });

  /// Name of the notification category in the Android settings.
  final String channel;
  final String title;

  /// Collapsed: the episode, or the podcasts if there are several episodes.
  final String text;

  /// Expanded: one line per episode, at most [NewEpisodeNotifier.maxLines].
  final List<String> lines;

  /// "+ 3 more" for the episodes without a line.
  final String? more;

  Map<String, Object?> toMap() => {
    'channel': channel,
    'title': title,
    'text': text,
    'lines': lines,
    'more': more,
  };
}

/// Decides what the notification about new episodes says (off by default,
/// docs/background-search.md). Reported are episodes a refresh found since
/// the app was last on screen – not the old ones of a new subscription, not
/// topics deselected for auto-download, nothing already played.
class NewEpisodeNotifier {
  NewEpisodeNotifier({
    required this._db,
    required this._settings,
    required this._clock,
    required this._l10n,
  });

  final AppDatabase _db;
  final SettingsRepository _settings;
  final DateTime Function() _clock;
  final Future<AppLocalizations> Function() _l10n;

  static const maxLines = 5;

  /// Published longer than this before the app was last open: an old episode
  /// that only looks new, e.g. because the feed gave it another id. A podcast
  /// refreshed only every n days gets these on top.
  static const maxAge = Duration(days: 7);

  AppLifecycleListener? _lifecycle;

  /// From now on, whatever is found while the app is on screen counts as
  /// seen. MainActivity.kt removes the notification then.
  void start() {
    _lifecycle ??= AppLifecycleListener(
      onStateChange: (state) {
        if (state == AppLifecycleState.resumed ||
            state == AppLifecycleState.hidden) {
          unawaited(seen());
        }
      },
    );
    if (_onScreen) unawaited(seen());
  }

  void dispose() {
    _lifecycle?.dispose();
    _lifecycle = null;
  }

  static bool get _onScreen => switch (WidgetsBinding.instance.lifecycleState) {
    AppLifecycleState.resumed || AppLifecycleState.inactive => true,
    _ => false, // also null: started by Android, without a screen
  };

  Future<void> seen() => _store(SettingsKeys.newEpisodesSeenAt, _clock());

  Future<void> _store(String key, DateTime time) =>
      _settings.set(key, '${time.millisecondsSinceEpoch}');

  Future<DateTime?> _time(String key) async {
    final ms = await _settings.getInt(key);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// The notification after a search, null = leave everything as it is.
  /// [showing]: the previous one is still there – the new one replaces it, so
  /// it has to contain its episodes too. If the user removed it, those are
  /// done.
  Future<NewEpisodesMessage?> collect({required bool showing}) async {
    final search = BackgroundSearch.decode(
      await _settings.get(SettingsKeys.backgroundSearch),
    );
    if (!search.on || !search.notify || _onScreen) return null;
    final now = _clock();
    final seenAt = await _time(SettingsKeys.newEpisodesSeenAt);
    if (seenAt == null) {
      await seen();
      return null;
    }
    final postedAt = await _time(SettingsKeys.newEpisodesPostedAt) ?? seenAt;
    final reported = postedAt.isAfter(seenAt) ? postedAt : seenAt;
    final found = await _foundSince(showing ? seenAt : reported, seenAt);
    if (!found.any((e) => e.episode.addedAt.isAfter(reported))) return null;
    await _store(SettingsKeys.newEpisodesPostedAt, now);
    return _message(await _l10n(), found);
  }

  /// Newest first.
  Future<List<EpisodeWithPodcast>> _foundSince(
    DateTime since,
    DateTime seenAt,
  ) async {
    final e = _db.episodes;
    final p = _db.podcasts;
    final rows =
        await (_db.select(e).join([innerJoin(p, p.id.equalsExp(e.podcastId))])
              ..where(
                e.addedAt.isBiggerThanValue(since) &
                    e.addedAt.isBiggerThan(p.subscribedAt) &
                    e.status.equalsValue(EpisodeStatus.newEpisode) &
                    p.notifyNew.equals(true) &
                    p.provisional.equals(false),
              )
              ..orderBy([
                OrderingTerm(
                  expression: e.pubDate,
                  mode: OrderingMode.desc,
                  nulls: NullsOrder.last,
                ),
                OrderingTerm.desc(e.id),
              ]))
            .get();
    return [
      for (final row in rows)
        if ((episode: row.readTable(e), podcast: row.readTable(p))
            case final item when _recent(item, seenAt) && _themeWanted(item))
          item,
    ];
  }

  static bool _recent(EpisodeWithPodcast item, DateTime seenAt) {
    final published = item.episode.pubDate;
    final every = Duration(days: item.podcast.refreshEveryDays ?? 0);
    return published == null ||
        !published.isBefore(seenAt.subtract(maxAge + every));
  }

  static bool _themeWanted(EpisodeWithPodcast item) {
    final themes = autoDownloadThemesOf(item.podcast);
    return themes == null || themes.contains(item.episode.theme);
  }

  static NewEpisodesMessage _message(
    AppLocalizations l10n,
    List<EpisodeWithPodcast> found,
  ) {
    String line(EpisodeWithPodcast e) =>
        '${e.podcast.title}: ${e.episode.title}';
    final more = max(0, found.length - maxLines);
    return NewEpisodesMessage(
      channel: l10n.notifyChannel,
      title: l10n.notifyTitle(found.length),
      text: found.length == 1
          ? line(found.single)
          : {for (final e in found) e.podcast.title}.take(maxLines).join(', '),
      lines: [for (final e in found.take(maxLines)) line(e)],
      more: more == 0 ? null : l10n.notifyMore(more),
    );
  }
}

/// Android's permission to show notifications (asked for only when the user
/// switches them on).
abstract interface class NotificationAccess {
  Future<bool> isAllowed();

  /// Asks the user if Android still lets the app ask; true = allowed.
  Future<bool> request();

  Future<void> openSettings();
}

/// Talks to MainActivity.kt.
class AndroidNotificationAccess implements NotificationAccess {
  const AndroidNotificationAccess();

  static const _channel = MethodChannel('aurallisten/notifications');

  @override
  Future<bool> isAllowed() => _ask('isAllowed');

  @override
  Future<bool> request() => _ask('request');

  @override
  Future<void> openSettings() => _ask('openSettings');

  Future<bool> _ask(String method) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } on MissingPluginException {
      return true; // not on Android
    }
  }
}
