import 'package:aapodcastguru/data/db/app_database.dart';
import 'package:aapodcastguru/data/feed/feed_fetcher.dart';
import 'package:aapodcastguru/data/podcast_repository.dart';
import 'package:aapodcastguru/data/podcast_tags.dart';
import 'package:aapodcastguru/data/storage/cover_cache.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _NoCoverCache implements CoverCache {
  @override
  Future<void> evict(String url) async {}
}

void main() {
  late AppDatabase db;
  late PodcastTagRepository tags;
  late PodcastRepository podcasts;
  late DateTime now;
  late List<String> requested;
  late Set<String> broken;

  Future<int> podcast(String name, {DateTime? refreshedAt}) => db
      .into(db.podcasts)
      .insert(
        PodcastsCompanion.insert(
          feedUrl: 'https://example.com/$name',
          title: name,
          subscribedAt: DateTime(2026),
          lastRefreshAt: Value(refreshedAt),
        ),
      );

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    tags = PodcastTagRepository(db);
    now = DateTime(2026, 12, 30, 9);
    requested = [];
    broken = {};
    podcasts = PodcastRepository(
      db: db,
      fetcher: FeedFetcher(
        MockClient((request) async {
          final name = request.url.path.substring(1);
          requested.add(name);
          return http.Response('', broken.contains(name) ? 500 : 304);
        }),
      ),
      clock: () => now,
      coverCache: _NoCoverCache(),
    );
  });

  tearDown(() => db.close());

  test('tags are shared by spelling and gone with the last podcast', () async {
    final a = await podcast('a');
    final b = await podcast('b');
    await tags.add(a, '  Lange   Folgen ');
    await tags.add(b, 'lange folgen'); // the known spelling is used
    await tags.add(b, 'lange folgen'); // twice: no error
    await tags.add(b, 'News');
    await tags.add(b, '   ');
    await tags.setRefreshEvery(b, 50);
    var all = await tags.watchAll().first;
    expect(all, {
      a: {const UserTag('Lange Folgen')},
      b: {
        const UserTag('Lange Folgen'),
        const UserTag('News'),
        const RefreshEveryTag(50),
      },
    });

    await tags.remove(a, 'Lange Folgen');
    await tags.setRefreshEvery(b, null);
    all = await tags.watchAll().first;
    expect(all.keys, [b]);
    await podcasts.unsubscribe(b);
    expect(await tags.watchAll().first, isEmpty);
    expect(await db.select(db.podcastTags).get(), isEmpty);
  });

  test('unsubscribing updates the open list', () async {
    final id = await podcast('a');
    await tags.add(id, 'News');
    final seen = expectLater(
      tags.watchAll(),
      emitsInOrder([
        {
          id: {const UserTag('News')},
        },
        isEmpty,
      ]),
    );
    await pumpEventQueue();
    await podcasts.unsubscribe(id);
    await seen;
  });

  test('order: own tags by name, then the functions by days', () {
    expect(
      sortedTags({
        1: {const RefreshEveryTag(150), const UserTag('news')},
        2: {
          const RefreshEveryTag(20),
          const UserTag('Lang'),
          const UserTag('news'),
        },
      }),
      [
        const UserTag('Lang'),
        const UserTag('news'),
        const RefreshEveryTag(20),
        const RefreshEveryTag(150),
      ],
    );
  });

  test('due after that many calendar days, never by the hour', () async {
    final id = await podcast('a', refreshedAt: DateTime(2026, 12, 10, 23, 30));
    Future<bool> due() async => isRefreshDue(
      await (db.select(db.podcasts)..where((p) => p.id.equals(id))).getSingle(),
      now,
    );
    expect(await due(), isTrue); // no tag
    await tags.setRefreshEvery(id, 20);
    now = DateTime(2026, 12, 29, 23, 59);
    expect(await due(), isFalse);
    now = DateTime(2026, 12, 30, 0, 1);
    expect(await due(), isTrue);
    // The clock was in the future at the last refresh.
    now = DateTime(2026, 12);
    expect(await due(), isTrue);
  });

  test('"refresh all" leaves out what is not due, a filter does not', () async {
    final yesterday = now.subtract(const Duration(days: 1));
    await podcast('always', refreshedAt: yesterday);
    final rare = await podcast('rare', refreshedAt: yesterday);
    await tags.setRefreshEvery(rare, 50);

    await podcasts.refreshAll();
    expect(requested, ['always']);

    requested.clear();
    await podcasts.refreshOnly({rare});
    expect(requested, ['rare']);

    // Counted from the refresh by hand.
    requested.clear();
    now = now.add(const Duration(days: 49));
    await podcasts.refreshAll();
    expect(requested, ['always']);
    requested.clear();
    now = now.add(const Duration(days: 1));
    await podcasts.refreshAll();
    expect(requested, unorderedEquals(['always', 'rare']));
  });

  test('a failed refresh is tried again before the next interval', () async {
    final id = await podcast(
      'rare',
      refreshedAt: now.subtract(const Duration(days: 50)),
    );
    await tags.setRefreshEvery(id, 50);
    broken = {'rare'};
    await podcasts.refreshAll();
    broken = {};
    await podcasts.refreshAll();
    await podcasts.refreshAll();
    expect(requested, ['rare', 'rare']);
  });

  test('a filtered refresh during "refresh all" is not swallowed', () async {
    final yesterday = now.subtract(const Duration(days: 1));
    await podcast('always', refreshedAt: yesterday);
    final rare = await podcast('rare', refreshedAt: yesterday);
    await tags.setRefreshEvery(rare, 50);
    final results = await Future.wait([
      podcasts.refreshAll(),
      podcasts.refreshOnly({rare}),
      podcasts.refreshAll(), // shares the first run
    ]);
    expect(requested, ['always', 'rare']);
    expect(results.map((r) => r.succeeded), [1, 1, 1]);
  });
}
