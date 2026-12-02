import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart';
import 'package:http/http.dart' as http;

import '../../core/app_info.dart';
import '../../core/text_utils.dart';
import '../db/app_database.dart';
import 'chapter_image_store.dart';
import 'id3_chapters.dart';
import 'json_chapters.dart';
import 'parsed_chapter.dart';
import 'remote_id3.dart';

/// Chapters of an episode, loaded once and then read from the database.
///
/// Sources, in this order (docs/playback.md):
/// 1. Podlove chapters from the feed – stored during refresh already.
/// 2. Podcasting 2.0 JSON file (`chaptersUrl`).
/// 3. ID3 CHAP frames of the MP3 – from the downloaded file, otherwise only
///    the tag at the start of the remote file (HTTP range request).
///
/// Chapter pictures: a web address (JSON `img`, linked APIC frame) is stored
/// as it is; a picture embedded in the MP3 goes to the [ChapterImageStore]
/// and the chapter keeps its reference.
class ChapterService {
  ChapterService({
    required this._db,
    required this._client,
    required this._localFile,
    required this._images,
  });

  final AppDatabase _db;
  final http.Client _client;
  final Future<File?> Function(int episodeId) _localFile;
  final ChapterImageStore _images;

  static const _maxJsonBytes = 1024 * 1024;

  /// For the whole JSON download, not per chunk.
  static const _jsonTimeout = Duration(seconds: 15);

  /// Episodes already looked up in this app session (also those without
  /// chapters) – avoids repeated network requests.
  final _attempted = <int>{};

  /// Chapters of [episodeId]; without stored ones those written as times in
  /// the show notes (`chaptersFromNotes`, user wish 2026-12-02). They live
  /// only here, never in the database: real chapters (JSON, ID3) found later
  /// replace them, also after a failed lookup while offline.
  Stream<List<Chapter>> watch(int episodeId) =>
      (_db.select(_db.chapters)
            ..where((c) => c.episodeId.equals(episodeId))
            ..orderBy([(c) => OrderingTerm.asc(c.startMs)]))
          .watch()
          .asyncMap(
            (stored) async =>
                stored.isNotEmpty ? stored : await _fromNotes(episodeId),
          );

  /// Start times of the chapters of [episodeId] as [watch] has them – for
  /// the sleep timer "Bis Ende des Kapitels" (docs/playback.md).
  Future<List<Duration>> chapterStarts(int episodeId) async => [
    for (final c in await watch(episodeId).first)
      Duration(milliseconds: c.startMs),
  ];

  Future<List<Chapter>> _fromNotes(int episodeId) async {
    final notes = await (_db.select(
      _db.episodeNotes,
    )..where((n) => n.episodeId.equals(episodeId))).getSingleOrNull();
    if (notes == null) return const [];
    final durationMs =
        (await (_db.selectOnly(_db.episodes)
              ..addColumns([_db.episodes.durationMs])
              ..where(_db.episodes.id.equals(episodeId)))
            .map((r) => r.read(_db.episodes.durationMs))
            .getSingleOrNull());
    return [
      for (final c in chaptersFromNotes(
        notes.notes,
        duration: durationMs == null || durationMs <= 0
            ? null
            : Duration(milliseconds: durationMs),
      ))
        Chapter(
          episodeId: episodeId,
          startMs: c.start.inMilliseconds,
          title: c.title,
        ),
    ];
  }

  /// Loads chapters from the JSON file or the MP3 if none are stored yet.
  /// Never throws (it is called without waiting); after a failure the next
  /// call tries again.
  Future<void> ensureLoaded(int episodeId) async {
    if (!_attempted.add(episodeId)) return;
    try {
      await _load(episodeId);
    } catch (_) {
      // Database, file or picture problem: chapters are optional.
      _attempted.remove(episodeId);
    }
  }

  Future<void> _load(int episodeId) async {
    final stored = await (_db.select(
      _db.chapters,
    )..where((c) => c.episodeId.equals(episodeId))).get();
    // Chapters are there – unless their pictures were cleaned up since:
    // then they are read again, with the pictures.
    if (stored.isNotEmpty && !await _picturesMissing(stored)) return;

    final episode = await (_db.select(
      _db.episodes,
    )..where((e) => e.id.equals(episodeId))).getSingleOrNull();
    if (episode == null) return;

    var chapters = await _fromJson(episode.chaptersUrl);
    if (chapters.isEmpty) chapters = await _fromId3(episode);
    if (chapters.isEmpty) return;

    if (stored.isNotEmpty) await _images.deleteEpisode(episodeId);
    final rows = [
      for (final c in chapters)
        ChaptersCompanion.insert(
          episodeId: episodeId,
          startMs: c.start.inMilliseconds,
          title: c.title,
          url: Value(c.url),
          imageUrl: Value(await _imageReference(episodeId, c)),
        ),
    ];
    await _db.transaction(() async {
      if (stored.isNotEmpty) {
        await (_db.delete(
          _db.chapters,
        )..where((c) => c.episodeId.equals(episodeId))).go();
      }
      await _db.batch(
        (batch) => batch.insertAll(
          _db.chapters,
          rows,
          mode: InsertMode.insertOrIgnore,
        ),
      );
    });
  }

  /// What the chapter stores as its picture: a web address, a reference to
  /// the file written for an embedded picture, or null.
  Future<String?> _imageReference(int episodeId, ParsedChapter c) async {
    final bytes = c.imageBytes;
    final extension = c.imageExtension;
    if (bytes == null || extension == null) return c.imageUrl;
    try {
      return await _images.save(
        episodeId,
        c.start.inMilliseconds,
        bytes,
        extension,
      );
    } on FileSystemException {
      return c.imageUrl; // no room or no access: chapter without picture
    }
  }

  Future<bool> _picturesMissing(List<Chapter> chapters) async {
    for (final c in chapters) {
      final reference = c.imageUrl;
      if (ChapterImageStore.isLocal(reference) &&
          await _images.file(reference!) == null) {
        return true;
      }
    }
    return false;
  }

  /// After a backup was restored: the stored pictures are named by episode
  /// ids, which may now belong to other episodes (review 2026-12-01). They
  /// are deleted; chapters missing their pictures are read again when opened
  /// (also those looked up earlier in this session).
  Future<void> resetAfterRestore() async {
    _attempted.clear();
    await _images.clear();
  }

  /// Deletes chapter pictures of episodes that are gone and keeps the rest
  /// within the size limit (app start, docs/eviction.md).
  Future<void> cleanUpImages() async {
    final id = _db.chapters.episodeId;
    final withPictures =
        (await (_db.selectOnly(_db.chapters, distinct: true)
                  ..addColumns([id])
                  ..where(
                    _db.chapters.imageUrl.like('${ChapterImageStore.prefix}%'),
                  ))
                .map((r) => r.read(id)!)
                .get())
            .toSet();
    await _images.cleanUp(withPictures);
  }

  Future<List<ParsedChapter>> _fromJson(String? url) async {
    final uri = url == null ? null : Uri.tryParse(url);
    if (uri == null || !(uri.isScheme('http') || uri.isScheme('https'))) {
      return const [];
    }
    // Completing it aborts the request (IOClient); after the deadline or
    // at the end at the latest.
    final abort = Completer<void>();
    final deadline = Timer(_jsonTimeout, () {
      if (!abort.isCompleted) abort.complete();
    });
    try {
      final request = http.AbortableRequest(
        'GET',
        uri,
        abortTrigger: abort.future,
      )..headers['User-Agent'] = appUserAgent;
      final response = await _client.send(request).timeout(_jsonTimeout);
      if (response.statusCode != 200) {
        // E.g. Podigee answers 404 with an HTML page: not read at all.
        await response.stream.listen(null).cancel();
        return const [];
      }
      final bytes = await _readBounded(
        response.stream,
        _maxJsonBytes,
        abort.future,
      );
      if (bytes == null) return const [];
      // Same text decoding as `http.Response.body` (UTF-8 for JSON).
      final body = http.Response.bytes(
        bytes,
        200,
        headers: response.headers,
      ).body;
      return parseJsonChapters(body);
    } on Exception {
      return const [];
    } finally {
      deadline.cancel();
      if (!abort.isCompleted) abort.complete();
    }
  }

  /// Reads at most [limit] bytes; returns null (and stops the download) when
  /// the body is larger. Throws [TimeoutException] when [deadline] completes
  /// first.
  static Future<Uint8List?> _readBounded(
    Stream<List<int>> stream,
    int limit,
    Future<void> deadline,
  ) async {
    final builder = BytesBuilder(copy: false);
    final done = Completer<Uint8List?>();
    final subscription = stream.listen(
      (chunk) {
        builder.add(chunk);
        if (builder.length > limit && !done.isCompleted) done.complete(null);
      },
      onError: (Object error) {
        if (!done.isCompleted) done.completeError(error);
      },
      onDone: () {
        if (!done.isCompleted) done.complete(builder.takeBytes());
      },
      cancelOnError: true,
    );
    unawaited(
      deadline.then((_) {
        if (!done.isCompleted) {
          done.completeError(TimeoutException('Chapters download'));
        }
      }),
    );
    try {
      return await done.future;
    } finally {
      await subscription.cancel();
    }
  }

  Future<List<ParsedChapter>> _fromId3(Episode episode) async {
    final file = await _localFile(episode.id);
    final Uint8List? tag;
    if (file != null) {
      tag = await _readLocalTag(file);
    } else {
      final uri = Uri.tryParse(episode.audioUrl);
      tag = uri == null ? null : await fetchId3Tag(_client, uri);
    }
    return tag == null ? const [] : parseId3Chapters(tag);
  }

  /// Reads just the ID3 tag from the start of a downloaded file.
  Future<Uint8List?> _readLocalTag(File file) async {
    RandomAccessFile? raf;
    try {
      raf = await file.open();
      final length = id3TagLength(await raf.read(10));
      if (length == null || length > maxId3TagBytes) return null;
      await raf.setPosition(0);
      return await raf.read(length);
    } on FileSystemException {
      return null;
    } finally {
      await raf?.close();
    }
  }
}

/// The chapter that contains [position] (the last one starting before it).
Chapter? currentChapter(List<Chapter> chapters, Duration position) {
  Chapter? current;
  for (final c in chapters) {
    if (c.startMs > position.inMilliseconds) break;
    current = c;
  }
  return current;
}
