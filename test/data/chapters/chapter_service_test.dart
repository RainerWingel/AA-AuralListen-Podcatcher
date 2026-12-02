import 'dart:async';
import 'dart:io';

import 'package:aapodcastguru/core/app_info.dart';
import 'package:aapodcastguru/data/chapters/chapter_image_store.dart';
import 'package:aapodcastguru/data/chapters/chapter_service.dart';
import 'package:aapodcastguru/data/db/app_database.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import '../../support/id3_builder.dart';

void main() {
  late AppDatabase db;
  late int podcastId;
  late List<String> requests;
  late Map<String, http.Response Function(http.Request)> server;
  File? localFile;
  late Directory imagesDir;
  late ChapterImageStore store;
  final now = DateTime.utc(2026, 9, 27);

  Uint8List mp3WithChapters() {
    final b = Id3Builder(4);
    final tag = b.tag([
      b.chap('c1', 0, [b.tit2('Anfang')]),
      b.chap('c2', 90000, [b.tit2('Mitte')]),
    ]);
    return Uint8List.fromList([...tag, ...List.filled(5000, 0xFF)]);
  }

  /// Serves [bytes] and honours "Range: bytes=0-N" like a CDN.
  http.Response ranged(Uint8List bytes, http.Request request) {
    final match = RegExp(r'bytes=0-(\d+)')
        .firstMatch(request.headers['Range'] ?? '');
    if (match == null) return http.Response.bytes(bytes, 200);
    final end = int.parse(match[1]!) + 1;
    return http.Response.bytes(
      bytes.sublist(0, end.clamp(0, bytes.length)),
      206,
    );
  }

  ChapterService service() => ChapterService(
    db: db,
    client: MockClient((request) async {
      requests.add('${request.url}|${request.headers['Range'] ?? ''}');
      final handler = server[request.url.toString()];
      return handler == null ? http.Response('', 404) : handler(request);
    }),
    localFile: (id) async => localFile,
    images: store,
  );

  Future<int> addEpisode({String? chaptersUrl}) => db
      .into(db.episodes)
      .insert(
        EpisodesCompanion.insert(
          podcastId: podcastId,
          guid: 'g${DateTime.now().microsecondsSinceEpoch}',
          title: 'Folge',
          audioUrl: 'https://cdn.example.com/folge.mp3',
          chaptersUrl: Value(chaptersUrl),
          addedAt: now,
        ),
      );

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    requests = [];
    server = {};
    localFile = null;
    imagesDir = Directory.systemTemp.createTempSync('chapter_images_');
    store = ChapterImageStore(() async => imagesDir);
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

  tearDown(() async {
    await db.close();
    if (imagesDir.existsSync()) imagesDir.deleteSync(recursive: true);
  });

  test('JSON chapters file is used first', () async {
    final id = await addEpisode(chaptersUrl: 'https://example.com/c.json');
    server['https://example.com/c.json'] = (_) => http.Response(
      '{"chapters":[{"startTime":0,"title":"Intro"},{"startTime":61,"title":"Thema"}]}',
      200,
    );
    final s = service();
    await s.ensureLoaded(id);
    final chapters = await s.watch(id).first;
    expect(chapters.map((c) => (c.startMs, c.title)), [
      (0, 'Intro'),
      (61000, 'Thema'),
    ]);
  });

  test('broken JSON link (404 page) falls back to the MP3 tag – only the '
      'tag is downloaded', () async {
    final id = await addEpisode(chaptersUrl: 'https://example.com/404.json');
    final mp3 = mp3WithChapters();
    server['https://cdn.example.com/folge.mp3'] = (r) => ranged(mp3, r);

    final s = service();
    await s.ensureLoaded(id);
    expect((await s.watch(id).first).map((c) => c.title), ['Anfang', 'Mitte']);

    final audioRequests = requests.where((r) => r.contains('folge.mp3'));
    expect(audioRequests, hasLength(2)); // header, then exactly the tag
    expect(audioRequests.first, endsWith('bytes=0-9'));
    final tagLength = mp3.length - 5000;
    expect(audioRequests.last, endsWith('bytes=0-${tagLength - 1}'));
  });

  test('server ignoring the range: reading stops after the tag', () async {
    final id = await addEpisode();
    final mp3 = mp3WithChapters();
    server['https://cdn.example.com/folge.mp3'] = (_) =>
        http.Response.bytes(mp3, 200);
    final s = service();
    await s.ensureLoaded(id);
    expect(await s.watch(id).first, hasLength(2));
  });

  test('downloaded file is read locally, no network', () async {
    final id = await addEpisode();
    final dir = Directory.systemTemp.createTempSync('chapters_');
    addTearDown(() => dir.deleteSync(recursive: true));
    localFile = File('${dir.path}/$id.mp3')
      ..writeAsBytesSync(mp3WithChapters());

    final s = service();
    await s.ensureLoaded(id);
    expect(await s.watch(id).first, hasLength(2));
    expect(requests, isEmpty);
  });

  test(
    'stored chapters (from the feed) need no loading; lookups happen once',
    () async {
      final withChapters = await addEpisode(chaptersUrl: 'https://x/c.json');
      await db
          .into(db.chapters)
          .insert(
            ChaptersCompanion.insert(
              episodeId: withChapters,
              startMs: 0,
              title: 'Aus dem Feed',
            ),
          );
      final none = await addEpisode();

      final s = service();
      await s.ensureLoaded(withChapters);
      await s.ensureLoaded(none);
      await s.ensureLoaded(none);
      expect(requests.where((r) => r.contains('c.json')), isEmpty);
      // "none" was tried once (header request), not twice.
      expect(requests.where((r) => r.contains('folge.mp3')), hasLength(1));
    },
  );

  test('oversized JSON file: download stopped, app User-Agent sent', () async {
    final id = await addEpisode(chaptersUrl: 'https://example.com/big.json');
    var cancelled = false;
    final agents = <String?>[];
    final s = ChapterService(
      db: db,
      client: MockClient.streaming((request, _) async {
        agents.add(request.headers['User-Agent']);
        if (!request.url.path.endsWith('.json')) {
          return http.StreamedResponse(const Stream.empty(), 404);
        }
        late final StreamController<List<int>> body;
        body = StreamController<List<int>>(
          onListen: () => body.add(List.filled(1024 * 1024 + 1, 32)),
          onCancel: () {
            cancelled = true;
            return body.close();
          },
        );
        return http.StreamedResponse(body.stream, 200);
      }),
      localFile: (id) async => null,
      images: store,
    );
    await s.ensureLoaded(id);
    expect(cancelled, isTrue);
    expect(await s.watch(id).first, isEmpty);
    expect(agents, everyElement(appUserAgent));
  });

  test('never throws; after a failure the next call tries again', () async {
    final id = await addEpisode();
    var lookups = 0;
    final s = ChapterService(
      db: db,
      client: MockClient((_) async => http.Response('', 404)),
      localFile: (id) async {
        lookups++;
        if (lookups == 1) throw const FileSystemException('storage gone');
        return File('${imagesDir.path}/missing.mp3'); // open() fails
      },
      images: store,
    );
    await s.ensureLoaded(id);
    await s.ensureLoaded(id);
    expect(lookups, 2);
    expect(await s.watch(id).first, isEmpty);
  });

  group('chapters from times in the show notes (user wish 2026-12-02)', () {
    Future<void> notes(int id, String text) => db
        .into(db.episodeNotes)
        .insert(
          EpisodeNotesCompanion.insert(episodeId: Value(id), notes: text),
        );

    test('used when nothing else has chapters, never stored', () async {
      final id = await addEpisode();
      await notes(
        id,
        'Heute:\n00:00 Intro\n• 12:34 – Interview mit '
        '\uE000Anna\uE001https://a.example\uE002\n[1:02:03] Ende',
      );
      final s = service();
      await s.ensureLoaded(id);
      final chapters = await s.watch(id).first;
      expect(chapters.map((c) => (c.startMs, c.title)), [
        (0, 'Intro'),
        (754000, 'Interview mit Anna'),
        (3723000, 'Ende'),
      ]);
      expect(await db.select(db.chapters).get(), isEmpty);
      expect(await s.chapterStarts(id), [
        Duration.zero,
        const Duration(minutes: 12, seconds: 34),
        const Duration(hours: 1, minutes: 2, seconds: 3),
      ]);
    });

    test('real chapters win', () async {
      final id = await addEpisode(chaptersUrl: 'https://example.com/c.json');
      await notes(id, '00:00 A\n01:00 B\n02:00 C');
      server['https://example.com/c.json'] = (_) =>
          http.Response('{"chapters":[{"startTime":0,"title":"Echt"}]}', 200);
      final s = service();
      await s.ensureLoaded(id);
      expect((await s.watch(id).first).map((c) => c.title), ['Echt']);
    });

    test('too few, out of order or beyond the end: none', () async {
      final s = service();
      final few = await addEpisode();
      await notes(few, '00:00 A\n01:00 B');
      final unordered = await addEpisode();
      await notes(unordered, '00:00 A\n05:00 B\n02:00 C');
      final beyond = await addEpisode();
      await (db.update(db.episodes)..where((e) => e.id.equals(beyond))).write(
        const EpisodesCompanion(durationMs: Value(120000)),
      );
      await notes(beyond, '00:00 A\n01:00 B\n03:00 C');
      for (final id in [few, unordered, beyond]) {
        await s.ensureLoaded(id);
        expect(await s.watch(id).first, isEmpty, reason: '$id');
      }
    });
  });

  test('currentChapter picks the last chapter that started', () {
    Chapter c(int ms) => Chapter(episodeId: 1, startMs: ms, title: '$ms');
    final chapters = [c(0), c(60000), c(120000)];
    expect(currentChapter(chapters, Duration.zero)!.startMs, 0);
    expect(
      currentChapter(chapters, const Duration(seconds: 90))!.startMs,
      60000,
    );
    expect(currentChapter(chapters, const Duration(hours: 1))!.startMs, 120000);
    expect(currentChapter(const [], Duration.zero), isNull);
  });

  group('chapter pictures', () {
    Uint8List mp3WithPictures() {
      final b = Id3Builder(3);
      final tag = b.tag([
        b.chap('c1', 0, [b.tit2('Eruption'), b.apic(Id3Builder.jpegBytes)]),
        b.chap('c2', 1255000, [b.tit2('SoFi'), b.apic(Id3Builder.pngBytes)]),
        b.chap('c3', 1900000, [b.tit2('Ohne Bild')]),
      ]);
      return Uint8List.fromList([...tag, ...List.filled(5000, 0xFF)]);
    }

    Future<int> episodeWithPictures() async {
      final id = await addEpisode();
      final mp3 = mp3WithPictures();
      server['https://cdn.example.com/folge.mp3'] = (r) => ranged(mp3, r);
      return id;
    }

    test(
      'embedded pictures become files, the chapter keeps a reference',
      () async {
        final id = await episodeWithPictures();
        final s = service();
        await s.ensureLoaded(id);
        final chapters = await s.watch(id).first;
        expect(chapters.map((c) => c.imageUrl), [
          'chapter:$id/0.jpg',
          'chapter:$id/1255000.png',
          null,
        ]);
        final file = await store.file(chapters[1].imageUrl!);
        expect(file!.readAsBytesSync(), Id3Builder.pngBytes);
      },
    );

    test(
      'pictures that were cleaned up are read again, chapters stay',
      () async {
        final id = await episodeWithPictures();
        final s = service();
        await s.ensureLoaded(id);
        await store.deleteEpisode(id);
        expect(await store.file('chapter:$id/0.jpg'), isNull);

        // A new session: the lookup runs again and brings the files back.
        final again = service();
        await again.ensureLoaded(id);
        expect(await store.file('chapter:$id/0.jpg'), isNotNull);
        expect(await again.watch(id).first, hasLength(3));
      },
    );

    test('after a restore all pictures go and are read again in the same '
        'session', () async {
      final id = await episodeWithPictures();
      final s = service();
      await s.ensureLoaded(id);
      await s.resetAfterRestore();
      expect(imagesDir.existsSync(), isFalse);
      // Same service (no app restart): looked up again, pictures are back.
      await s.ensureLoaded(id);
      expect(await store.file('chapter:$id/0.jpg'), isNotNull);
    });

    test('offline: chapters stay although their pictures are gone', () async {
      final id = await episodeWithPictures();
      await service().ensureLoaded(id);
      await store.deleteEpisode(id);
      server.clear(); // nothing answers any more
      final again = service();
      await again.ensureLoaded(id);
      expect(await again.watch(id).first, hasLength(3));
    });

    test('clean-up: pictures of gone episodes and above the limit', () async {
      final id = await episodeWithPictures();
      await service().ensureLoaded(id);
      // A folder of an episode that no longer exists.
      await store.save(
        9999,
        0,
        Uint8List.fromList(Id3Builder.jpegBytes),
        'jpg',
      );
      expect(imagesDir.listSync(), hasLength(2));

      await service().cleanUpImages();
      expect(
        imagesDir.listSync().map(
          (e) => e.uri.pathSegments[e.uri.pathSegments.length - 2],
        ),
        ['$id'],
      );

      // Over the limit: the oldest whole episode goes.
      expect(await store.cleanUp({id}, limit: 1), 1);
      expect(imagesDir.listSync(), isEmpty);
    });

    test('references from a JSON file stay web addresses', () async {
      final id = await addEpisode(chaptersUrl: 'https://example.com/c.json');
      server['https://example.com/c.json'] = (_) => http.Response(
        '{"chapters":[{"startTime":0,"title":"A","img":"https://example.com/a.jpg"}]}',
        200,
      );
      final s = service();
      await s.ensureLoaded(id);
      expect(
        (await s.watch(id).first).single.imageUrl,
        'https://example.com/a.jpg',
      );
      expect(ChapterImageStore.isLocal('https://example.com/a.jpg'), isFalse);
    });
  });
}
