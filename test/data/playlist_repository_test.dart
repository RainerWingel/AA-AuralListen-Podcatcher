import 'package:aapodcastguru/data/db/app_database.dart';
import 'package:aapodcastguru/data/playback_repository.dart';
import 'package:aapodcastguru/data/playlist_repository.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late PlaylistRepository repo;
  late int podcastId;
  final now = DateTime.utc(2026, 9, 27);

  Future<int> addEpisode(String guid, {int? durationMs, DateTime? pubDate}) =>
      db
          .into(db.episodes)
          .insert(
            EpisodesCompanion.insert(
              podcastId: podcastId,
              guid: guid,
              title: guid,
              audioUrl: 'https://example.com/$guid.mp3',
              durationMs: Value(durationMs),
              pubDate: Value(pubDate),
              addedAt: now,
            ),
          );

  Future<List<String>> titles(int playlistId) async =>
      (await repo.entries(playlistId)).map((e) => e.episode.title).toList();

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    repo = PlaylistRepository(db, () => now);
    podcastId = await db
        .into(db.podcasts)
        .insert(
          PodcastsCompanion.insert(
            feedUrl: 'https://example.com/feed',
            title: 'P',
            subscribedAt: now,
          ),
        );
  });

  tearDown(() => db.close());

  test('a fresh database has the default playlist', () async {
    final all = await repo.playlists();
    expect(all.single.name, 'Wiedergabeliste');
  });

  test('add appends, no duplicates, remove and move', () async {
    final list = await repo.create('  Unterwegs ');
    final a = await addEpisode('A');
    final b = await addEpisode('B');
    final c = await addEpisode('C');

    expect(await repo.add(list, a), isTrue);
    await repo.add(list, b);
    await repo.add(list, c);
    expect(await repo.add(list, a), isFalse);
    expect(await titles(list), ['A', 'B', 'C']);

    await repo.move(list, 0, 2); // A to the end
    expect(await titles(list), ['B', 'C', 'A']);
    await repo.move(list, 2, 0); // A back to the top
    expect(await titles(list), ['A', 'B', 'C']);

    await repo.remove(list, b);
    expect(await titles(list), ['A', 'C']);
    expect((await repo.playlists()).last.name, 'Unterwegs');
  });

  test('insertAfter: "play next" adds or moves behind an episode', () async {
    final list = await repo.create('Q');
    final a = await addEpisode('A');
    final b = await addEpisode('B');
    final c = await addEpisode('C');
    final d = await addEpisode('D');
    await repo.addAll(list, [a, b, c]);

    await repo.insertAfter(list, d, afterEpisodeId: a); // new one
    expect(await titles(list), ['A', 'D', 'B', 'C']);
    await repo.insertAfter(list, c, afterEpisodeId: a); // moved forward
    expect(await titles(list), ['A', 'C', 'D', 'B']);
    await repo.insertAfter(list, a, afterEpisodeId: b); // moved back
    expect(await titles(list), ['C', 'D', 'B', 'A']);
    final e = await addEpisode('E');
    await repo.insertAfter(list, e, afterEpisodeId: 9999); // unknown: end
    expect(await titles(list), ['C', 'D', 'B', 'A', 'E']);
  });

  test(
    'insertAfter: a played episode is new again, so it comes next',
    () async {
      final list = await repo.create('Q');
      final a = await addEpisode('A');
      final b = await addEpisode('B');
      final old = await addEpisode('Old');
      await repo.addAll(list, [a, b]);
      await PlaybackRepository(db, () => now).markPlayed(old);

      await repo.insertAfter(list, old, afterEpisodeId: a);
      final position = (await repo.positionOf(list, a))!;
      expect((await repo.nextAfter(list, position))!.episodeId, old);
      final episode = await (db.select(
        db.episodes,
      )..where((e) => e.id.equals(old))).getSingle();
      expect(
        (episode.status, episode.playedAt),
        (EpisodeStatus.newEpisode, null),
      );
    },
  );

  test('addAll appends in order and skips episodes already there', () async {
    final playlistId = (await db.select(db.playlists).getSingle()).id;
    final a = await addEpisode('a');
    final b = await addEpisode('b');
    final c = await addEpisode('c');
    await repo.add(playlistId, b);

    expect(await repo.addAll(playlistId, [a, b, c]), [a, c]);
    expect((await repo.entries(playlistId)).map((e) => e.episode.id), [
      b,
      a,
      c,
    ]);
  });

  test('compareTitles: case, umlauts, numbers by value', () {
    final titles = ['Folge 10', 'über alles', 'Folge 2', 'Apfel', 'Ärger'];
    titles.sort(compareTitles);
    expect(titles, ['Apfel', 'Ärger', 'Folge 2', 'Folge 10', 'über alles']);
  });

  test('sort by date both ways (undated last) and by name', () async {
    final playlistId = (await db.select(db.playlists).getSingle()).id;
    for (final (guid, date) in [
      ('Zebra', DateTime.utc(2026, 5)),
      ('ohne Datum', null),
      ('Mango', DateTime.utc(2025)),
      ('Apfel', DateTime.utc(2026, 9)),
    ]) {
      await repo.add(playlistId, await addEpisode(guid, pubDate: date));
    }

    await repo.sort(playlistId, PlaylistSort.dateAscending);
    expect(await titles(playlistId), ['Mango', 'Zebra', 'Apfel', 'ohne Datum']);
    await repo.sort(playlistId, PlaylistSort.dateDescending);
    expect(await titles(playlistId), ['Apfel', 'Zebra', 'Mango', 'ohne Datum']);
    await repo.sort(playlistId, PlaylistSort.nameAscending);
    expect(await titles(playlistId), ['Apfel', 'Mango', 'ohne Datum', 'Zebra']);
  });

  test('summary counts episodes and sums durations', () async {
    final list = (await repo.playlists()).single.id;
    await repo.add(list, await addEpisode('A', durationMs: 60000));
    await repo.add(list, await addEpisode('B', durationMs: 120000));
    final summary = (await repo.watchPlaylists().first).single;
    expect(summary.count, 2);
    expect(summary.duration, const Duration(minutes: 3));
  });

  test('rename, reorder and delete playlists; episodes stay', () async {
    final first = (await repo.playlists()).single.id;
    final second = await repo.create('Zweite');
    final a = await addEpisode('A');
    await repo.add(second, a);

    await repo.rename(first, 'Erste');
    await repo.reorderPlaylists([second, first]);
    expect((await repo.playlists()).map((p) => p.name), ['Zweite', 'Erste']);

    await repo.delete(second);
    expect((await repo.playlists()).map((p) => p.name), ['Erste']);
    expect(await db.select(db.playlistItems).get(), isEmpty);
    expect(await db.select(db.episodes).get(), hasLength(1));
  });

  test('marking as played removes the episode from all playlists', () async {
    final first = (await repo.playlists()).single.id;
    final second = await repo.create('Zweite');
    final a = await addEpisode('A');
    await repo.add(first, a);
    await repo.add(second, a);

    await PlaybackRepository(db, () => now).markPlayed(a);
    expect(await db.select(db.playlistItems).get(), isEmpty);
  });

  test(
    'resumeEpisode: remembered one while in the list, else the top',
    () async {
      final list = await repo.create('Unterwegs');
      expect(await repo.resumeEpisode(list), isNull, reason: 'empty');
      final a = await addEpisode('A');
      final b = await addEpisode('B');
      await repo.addAll(list, [a, b]);
      expect(await repo.resumeEpisode(list), a);

      await repo.setLastEpisode(list, b);
      expect(await repo.resumeEpisode(list), b);
      // Another playlist remembers its own episode.
      final other = await repo.create('Abends');
      await repo.add(other, a);
      expect(await repo.resumeEpisode(other), a);

      await repo.remove(list, b);
      expect(await repo.resumeEpisode(list), a);
    },
  );

  group('finished items kept in the playlist (setting)', () {
    late DateTime clock;
    late PlaybackRepository playback;
    late int list;
    late int a;
    late int b;
    late int c;

    setUp(() async {
      clock = now;
      repo = PlaylistRepository(db, () => clock);
      playback = PlaybackRepository(db, () => clock);
      list = await repo.create('Liste');
      a = await addEpisode('A');
      b = await addEpisode('B');
      c = await addEpisode('C');
      await repo.addAll(list, [a, b, c]);
    });

    test('kept, skipped by "next" and "resume", ⏮ still finds it', () async {
      await playback.markFinished(a, playlistId: list, keepInPlaylist: true);
      expect(await titles(list), ['A', 'B', 'C']);
      expect((await repo.nextAfter(list, -1))!.episodeId, b);
      await repo.setLastEpisode(list, a);
      expect(await repo.resumeEpisode(list), b);
      final positionOfB = (await repo.positionOf(list, b))!;
      expect((await repo.previousBefore(list, positionOfB))!.episodeId, a);
    });

    test('an episode played elsewhere is skipped by "next" too', () async {
      await playback.markPlayed(b); // removes it from all playlists …
      await repo.add(list, b); // … so it comes back played (user report)
      await repo.move(list, 2, 1); // order again: A, B, C
      expect(await titles(list), ['A', 'B', 'C']);
      final positionOfA = (await repo.positionOf(list, a))!;
      expect((await repo.nextAfter(list, positionOfA))!.episodeId, c);
      await repo.setLastEpisode(list, b);
      expect(await repo.resumeEpisode(list), c);
    });

    test('"resume" goes on behind the last one, however it left', () async {
      final d = await addEpisode('D');
      await repo.add(list, d);
      // Finished and cleaned up later.
      await repo.setLastEpisode(list, b);
      await playback.markFinished(b, playlistId: list, keepInPlaylist: true);
      await repo.removeFinished(FinishedRemoval.now);
      expect(await repo.resumeEpisode(list), c);
      // Marked as played by hand; the next one was played elsewhere.
      await playback.markPlayed(d);
      await repo.add(list, d);
      await playback.markPlayed(c);
      expect(await titles(list), ['A', 'D']);
      expect(await repo.resumeEpisode(list), a, reason: 'none left behind it');
      // Taken out by hand.
      await repo.add(list, c);
      await playback.markUnplayed(c);
      await repo.setLastEpisode(list, a);
      await repo.remove(list, a);
      expect(await repo.resumeEpisode(list), c);
    });

    test('played again after "unplayed": the time starts anew', () async {
      Future<int> clean() => repo.removeFinished(FinishedRemoval.after5Minutes);
      await playback.markPlayed(a, keepInPlaylists: true);
      await playback.markUnplayed(a);
      clock = clock.add(const Duration(days: 1));
      await playback.markPlayed(a, keepInPlaylists: true);
      expect(await clean(), 0);
      // The same when it was then heard from elsewhere.
      await playback.markUnplayed(a);
      clock = clock.add(const Duration(days: 1));
      await playback.markFinished(a, keepInPlaylist: true);
      expect(await clean(), 0);
      clock = clock.add(const Duration(minutes: 5));
      expect(await clean(), 1);
      expect(await titles(list), ['B', 'C']);
    });

    test('removed by mode and age; "never" keeps it', () async {
      await playback.markFinished(a, playlistId: list, keepInPlaylist: true);
      expect(await repo.removeFinished(FinishedRemoval.never), 0);
      clock = clock.add(const Duration(minutes: 4));
      expect(await repo.removeFinished(FinishedRemoval.after5Minutes), 0);
      clock = clock.add(const Duration(minutes: 1));
      expect(await repo.removeFinished(FinishedRemoval.after5Minutes), 1);
      expect(await titles(list), ['B', 'C']);

      await playback.markFinished(b, playlistId: list, keepInPlaylist: true);
      expect(await repo.removeFinished(FinishedRemoval.now), 1);
      expect(await titles(list), ['C']);
    });

    test('the episode in the player is kept until it leaves it', () async {
      await playback.markFinished(a, playlistId: list, keepInPlaylist: true);
      clock = clock.add(const Duration(minutes: 11));
      expect(
        await repo.removeFinished(
          FinishedRemoval.after5Minutes,
          keepEpisodeId: a,
        ),
        0,
      );
      expect(await repo.removeFinished(FinishedRemoval.after5Minutes), 1);
    });

    test('"mark as unplayed" or a replay from the list un-finishes', () async {
      await playback.markFinished(a, playlistId: list, keepInPlaylist: true);
      await playback.markUnplayed(a);
      expect((await repo.nextAfter(list, -1))!.episodeId, a);
      expect(await repo.removeFinished(FinishedRemoval.now), 0);

      await playback.markFinished(b, playlistId: list, keepInPlaylist: true);
      await repo.clearFinished(list, b);
      expect(await repo.removeFinished(FinishedRemoval.now), 0);
      expect(await titles(list), ['A', 'B', 'C']);
    });

    test('without keeping, the item leaves at once ("Sofort")', () async {
      await playback.markFinished(a, playlistId: list);
      expect(await titles(list), ['B', 'C']);
      // Default (user wish 2026-10-06; 5 instead of 10 minutes since
      // 2026-10-10): after 5 minutes. A stored old value falls back to it.
      expect(
        FinishedRemoval.fromSetting('after10Minutes'),
        FinishedRemoval.standard,
      );
      expect(FinishedRemoval.fromSetting(null), FinishedRemoval.after5Minutes);
      expect(FinishedRemoval.fromSetting('never'), FinishedRemoval.never);
    });
  });

  test('setColor stores and clears the category color', () async {
    final list = await repo.create('Bunt');
    Future<PlaylistColor?> color() async =>
        (await repo.playlists()).firstWhere((p) => p.id == list).color;
    expect(await color(), isNull);
    await repo.setColor(list, PlaylistColor.green);
    expect(await color(), PlaylistColor.green);
    await repo.setColor(list, null);
    expect(await color(), isNull);
  });

  test('playlistIdsWith lists the playlists containing an episode', () async {
    final a = await addEpisode('A');
    final first = (await repo.playlists()).single.id;
    final second = await repo.create('Zweite');
    expect(await repo.playlistIdsWith(a), isEmpty);
    await repo.add(second, a);
    expect(await repo.playlistIdsWith(a), {second});
    await repo.add(first, a);
    expect(await repo.playlistIdsWith(a), {first, second});
  });

  test('nextAfter reads the current state', () async {
    final list = (await repo.playlists()).single.id;
    final a = await addEpisode('A');
    final b = await addEpisode('B');
    await repo.add(list, a);
    expect(await repo.nextAfter(list, 0), isNull);
    await repo.add(list, b);
    expect((await repo.nextAfter(list, 0))!.episodeId, b);
  });

  group('changes at the same time (review 2026-12-01)', () {
    test('two adds of different episodes get different places', () async {
      final list = await repo.create('L');
      final a = await addEpisode('a');
      final b = await addEpisode('b');
      await Future.wait([repo.add(list, a), repo.add(list, b)]);
      final positions = (await repo.entries(list)).map((e) => e.item.position);
      expect(positions.toSet(), hasLength(2));
    });

    test('the same episode twice: added once, no error', () async {
      final list = await repo.create('L');
      final a = await addEpisode('a');
      final added = await Future.wait([repo.add(list, a), repo.add(list, a)]);
      expect(added.where((x) => x), hasLength(1));
      expect(await titles(list), ['a']);
    });

    test('two playlists created at once get different places', () async {
      final ids = await Future.wait([repo.create('X'), repo.create('Y')]);
      final orders = (await repo.playlists())
          .where((p) => ids.contains(p.id))
          .map((p) => p.sortOrder);
      expect(orders.toSet(), hasLength(2));
    });
  });
}
