import 'package:drift/drift.dart';

import 'db/app_database.dart';

/// A tag of a podcast: the user's own word, or one with a function built into
/// the app. A podcast has at most one tag of each function, so two of them
/// never contradict each other. A new function is a new subclass
/// (docs/tags.md).
sealed class PodcastTag implements Comparable<PodcastTag> {
  const PodcastTag();

  /// The user's own ones by name, then those with a function.
  @override
  int compareTo(PodcastTag other) => switch ((this, other)) {
    (UserTag(name: final a), UserTag(name: final b)) =>
      a.toLowerCase().compareTo(b.toLowerCase()),
    (RefreshEveryTag(days: final a), RefreshEveryTag(days: final b)) =>
      a.compareTo(b),
    (UserTag(), RefreshEveryTag()) => -1,
    (RefreshEveryTag(), UserTag()) => 1,
  };
}

/// Any word, without a function: only to filter the Abos tab.
final class UserTag extends PodcastTag {
  const UserTag(this.name);

  final String name;

  static const maxLength = 30;

  @override
  bool operator ==(Object other) => other is UserTag && other.name == name;

  @override
  int get hashCode => name.hashCode;
}

/// "Alle n Tage aktualisieren": app start, pull-to-refresh and background
/// search leave the podcast out until then (`PodcastRepository.refreshAll`).
final class RefreshEveryTag extends PodcastTag {
  const RefreshEveryTag(this.days);

  final int days;

  static const maxDays = 365;

  @override
  bool operator ==(Object other) =>
      other is RefreshEveryTag && other.days == days;

  @override
  int get hashCode => days.hashCode;
}

/// All tags in use, each once, in their order.
List<PodcastTag> sortedTags(Map<int, Set<PodcastTag>> all) =>
    {for (final tags in all.values) ...tags}.toList()..sort();

/// Whether "refresh all" takes the podcast now: always without a
/// [RefreshEveryTag], else once that many calendar days have passed. A failed
/// refresh does not count (`lastRefreshAt` stays), so it is tried again.
bool isRefreshDue(Podcast podcast, DateTime now) {
  final every = podcast.refreshEveryDays;
  final last = podcast.lastRefreshAt?.toLocal();
  if (every == null || last == null) return true;
  final today = now.toLocal();
  final days = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(last.year, last.month, last.day)).inDays;
  // Negative: the clock was wrong at the last refresh.
  return days >= every || days < 0;
}

/// Tags of the subscriptions. The user's own ones exist as long as a podcast
/// has them: no list to maintain, nothing left behind.
class PodcastTagRepository {
  const PodcastTagRepository(this._db);

  final AppDatabase _db;

  /// Tags by podcast id; podcasts without any are missing.
  Stream<Map<int, Set<PodcastTag>>> watchAll() {
    final p = _db.podcasts;
    final t = _db.podcastTags;
    final query =
        _db.selectOnly(p).join([leftOuterJoin(t, t.podcastId.equalsExp(p.id))])
          ..addColumns([p.id, p.refreshEveryDays, t.name])
          ..where(p.refreshEveryDays.isNotNull() | t.name.isNotNull());
    return query.watch().map((rows) {
      final all = <int, Set<PodcastTag>>{};
      for (final row in rows) {
        final tags = all.putIfAbsent(row.read(p.id)!, () => {});
        if (row.read(t.name) case final name?) tags.add(UserTag(name));
        if (row.read(p.refreshEveryDays) case final days?) {
          tags.add(RefreshEveryTag(days));
        }
      }
      return all;
    });
  }

  /// Adds the user's own tag. If it exists in another spelling ("news" and
  /// "News"), the existing one is used.
  Future<void> add(int podcastId, String name) => _db.transaction(() async {
    final clean = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (clean.isEmpty) return;
    final t = _db.podcastTags;
    final names = await (_db.selectOnly(
      t,
      distinct: true,
    )..addColumns([t.name])).map((row) => row.read(t.name)!).get();
    final known = names.where((n) => n.toLowerCase() == clean.toLowerCase());
    await _db
        .into(t)
        .insert(
          PodcastTagsCompanion.insert(
            podcastId: podcastId,
            name: known.firstOrNull ?? clean,
          ),
          mode: InsertMode.insertOrIgnore,
        );
  });

  Future<void> remove(int podcastId, String name) => (_db.delete(
    _db.podcastTags,
  )..where((t) => t.podcastId.equals(podcastId) & t.name.equals(name))).go();

  /// Sets or removes (null) the [RefreshEveryTag].
  Future<void> setRefreshEvery(int podcastId, int? days) =>
      (_db.update(_db.podcasts)..where((p) => p.id.equals(podcastId))).write(
        PodcastsCompanion(
          refreshEveryDays: Value(days?.clamp(1, RefreshEveryTag.maxDays)),
        ),
      );
}
