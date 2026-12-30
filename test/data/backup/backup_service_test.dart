import 'dart:convert';
import 'dart:io';

import 'package:aapodcastguru/data/backup/backup_service.dart';
import 'package:aapodcastguru/data/db/app_database.dart';
import 'package:aapodcastguru/data/settings_keys.dart';
import 'package:archive/archive.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../generated_migrations/schema.dart';

void main() {
  late Directory temp;
  final now = DateTime.utc(2026, 9, 27, 12);

  BackupService serviceFor(AppDatabase db) =>
      BackupService(db: db, clock: () => now, tempDirectory: () async => temp);

  /// A database with one of everything.
  Future<AppDatabase> filledDb({String title = 'Original'}) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final podcastId = await db
        .into(db.podcasts)
        .insert(
          PodcastsCompanion.insert(
            feedUrl: 'https://example.com/$title',
            title: title,
            subscribedAt: now,
            autoDownloadThemes: const Value('["zum-thema"]'),
          ),
        );
    final episodeId = await db
        .into(db.episodes)
        .insert(
          EpisodesCompanion.insert(
            podcastId: podcastId,
            guid: 'g',
            title: '$title-Folge',
            audioUrl: 'https://example.com/a.mp3',
            theme: const Value('zum-thema'),
            positionMs: const Value(42000),
            status: const Value(EpisodeStatus.inProgress),
            addedAt: now,
          ),
        );
    await db
        .into(db.chapters)
        .insert(
          ChaptersCompanion.insert(
            episodeId: episodeId,
            startMs: 0,
            title: 'Kapitel',
          ),
        );
    await db
        .into(db.people)
        .insert(
          PeopleCompanion.insert(
            podcastId: podcastId,
            episodeId: Value(episodeId),
            position: 0,
            name: 'Gast',
            role: 'guest',
          ),
        );
    await db
        .into(db.podcastTags)
        .insert(PodcastTagsCompanion.insert(podcastId: podcastId, name: 'Tag'));
    await db
        .into(db.playHistory)
        .insert(
          PlayHistoryCompanion.insert(
            feedUrl: 'https://example.com/$title',
            guid: 'g',
            episodeTitle: 'Verlauf',
            podcastTitle: title,
            playedAt: now,
          ),
        );
    await db
        .into(db.episodeNotes)
        .insert(
          EpisodeNotesCompanion.insert(
            episodeId: Value(episodeId),
            notes: 'Shownotes',
          ),
        );
    await db
        .into(db.bookmarks)
        .insert(
          BookmarksCompanion.insert(
            episodeId: episodeId,
            positionMs: 1000,
            note: const Value('Notiz'),
            createdAt: now,
          ),
        );
    final playlistId = (await db.select(db.playlists).getSingle()).id;
    await db
        .into(db.playlistItems)
        .insert(
          PlaylistItemsCompanion.insert(
            playlistId: playlistId,
            episodeId: episodeId,
            position: 0,
            addedAt: now,
          ),
        );
    await db
        .into(db.settings)
        .insert(SettingsCompanion.insert(key: 'player.boostDb', value: '6'));
    await db
        .into(db.downloads)
        .insert(
          DownloadsCompanion.insert(
            episodeId: Value(episodeId),
            relativePath: '$episodeId.mp3',
            state: DownloadState.done,
            createdAt: now,
          ),
        );
    return db;
  }

  setUp(() => temp = Directory.systemTemp.createTempSync('backup_test_'));
  tearDown(() => temp.deleteSync(recursive: true));

  test('backup → restore into a database with other data', () async {
    final source = await filledDb();
    final bytes = await serviceFor(source).createBackup();
    await source.close();
    expect(temp.listSync(), isEmpty, reason: 'no temp files left behind');

    final target = await filledDb(title: 'Andere');
    final service = serviceFor(target);
    final updates = <List<Podcast>>[];
    final sub = target.select(target.podcasts).watch().listen(updates.add);

    final preview = await service.inspect(bytes);
    expect(
      (
        preview.podcasts,
        preview.episodes,
        preview.playlists,
        preview.bookmarks,
      ),
      (1, 1, 1, 1),
    );
    expect(preview.createdAt!.isAtSameMomentAs(now), isTrue);

    await service.restore(preview);
    await Future<void>.delayed(Duration.zero);

    final podcast = await target.select(target.podcasts).getSingle();
    expect(podcast.title, 'Original');
    expect(podcast.autoDownloadThemes, '["zum-thema"]');
    final episode = await target.select(target.episodes).getSingle();
    expect(
      (episode.title, episode.positionMs, episode.theme),
      ('Original-Folge', 42000, 'zum-thema'),
    );
    expect((await target.select(target.chapters).getSingle()).title, 'Kapitel');
    expect((await target.select(target.bookmarks).getSingle()).note, 'Notiz');
    expect((await target.select(target.people).getSingle()).name, 'Gast');
    expect((await target.select(target.podcastTags).getSingle()).name, 'Tag');
    expect(
      (await target.select(target.episodeNotes).getSingle()).notes,
      'Shownotes',
    );
    expect(
      (await target.select(target.playHistory).getSingle()).episodeTitle,
      'Verlauf',
    );
    expect(await target.select(target.playlistItems).get(), hasLength(1));
    expect((await target.select(target.settings).getSingle()).value, '6');
    // Audio files are not part of a backup.
    expect(await target.select(target.downloads).get(), isEmpty);
    // The UI is told about the change.
    expect(updates.last.single.title, 'Original');
    expect(temp.listSync(), isEmpty);

    await sub.cancel();
    await target.close();
  });

  test(
    'the UI language survives a backup without one, else it is restored',
    () async {
      Future<String?> languageOf(AppDatabase db) async =>
          (await (db.select(db.settings)
                    ..where((s) => s.key.equals(SettingsKeys.language)))
                  .getSingleOrNull())
              ?.value;
      Future<void> setLanguage(AppDatabase db, String value) => db
          .into(db.settings)
          .insertOnConflictUpdate(
            SettingsCompanion.insert(key: SettingsKeys.language, value: value),
          );

      // Backup made before the language setting existed.
      final old = await filledDb();
      final oldBackup = await serviceFor(old).createBackup();
      // Backup with a language.
      await setLanguage(old, 'de');
      final newBackup = await serviceFor(old).createBackup();
      await old.close();

      final target = await filledDb(title: 'Andere');
      await setLanguage(target, 'en');
      final service = serviceFor(target);

      await service.restore(await service.inspect(oldBackup));
      expect(await languageOf(target), 'en');
      expect(
        (await target.select(target.settings).get()).map((s) => s.key),
        unorderedEquals(['player.boostDb', SettingsKeys.language]),
      );

      await service.restore(await service.inspect(newBackup));
      expect(await languageOf(target), 'de');

      await target.close();
    },
  );

  test('a backup from an older schema is migrated on restore', () async {
    // A v20 database file (app 1.3.1/1.3.2, before downloads.failedAttempts;
    // older schemas are no longer migrated, docs/data-model.md).
    final verifier = SchemaVerifier(GeneratedHelper());
    final schema = await verifier.schemaAt(20);
    schema.rawDatabase
      ..execute(
        'INSERT INTO podcasts (feed_url, title, subscribed_at) '
        "VALUES ('https://example.com/alt', 'Alt', 1767225600)",
      )
      ..execute(
        "INSERT INTO playlists (name, created_at) VALUES ('Liste', 1767225600)",
      );
    final oldFile = File('${temp.path}/v20.sqlite');
    schema.rawDatabase.execute('VACUUM INTO ?', [oldFile.path]);
    final zip = ZipEncoder().encodeBytes(
      Archive()
        ..addFile(
          ArchiveFile.string(
            BackupService.manifestName,
            jsonEncode({
              'app': 'AA-AuralListen',
              'format': 1,
              'schemaVersion': 20,
              'createdAt': now.toIso8601String(),
            }),
          ),
        )
        ..addFile(
          ArchiveFile.bytes(
            BackupService.databaseName,
            oldFile.readAsBytesSync(),
          ),
        ),
    );
    oldFile.deleteSync();

    final target = await filledDb(title: 'Neu');
    final service = serviceFor(target);
    final preview = await service.inspect(zip);
    await service.restore(preview);

    expect((await target.select(target.podcasts).getSingle()).title, 'Alt');
    expect((await target.select(target.playlists).getSingle()).name, 'Liste');
    await target.close();
  });

  test('rejects files that are not a backup of this app', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    final service = serviceFor(db);

    Future<void> expectRejected(List<int> bytes) => expectLater(
      service.inspect(Uint8List.fromList(bytes)),
      throwsA(isA<BackupFormatException>()),
    );

    await expectRejected(utf8.encode('kein zip'));
    await expectRejected(ZipEncoder().encodeBytes(Archive()));
    Uint8List zipWith(Map<String, Object?> manifest, List<int> dbBytes) =>
        ZipEncoder().encodeBytes(
          Archive()
            ..addFile(
              ArchiveFile.string(
                BackupService.manifestName,
                jsonEncode(manifest),
              ),
            )
            ..addFile(ArchiveFile.bytes(BackupService.databaseName, dbBytes)),
        );
    await expectRejected(
      zipWith({'app': 'Andere App', 'schemaVersion': 1}, [1, 2, 3]),
    );
    await expectRejected(
      zipWith({'app': 'AA-AuralListen', 'schemaVersion': 999}, [1, 2, 3]),
    );
    await expectRejected(
      zipWith({'app': 'AA-AuralListen', 'schemaVersion': 1}, utf8.encode('x')),
    );
    expect(temp.listSync(), isEmpty, reason: 'temp copies are cleaned up');
    await db.close();
  });

  test('new backups carry the new app name', () async {
    final source = await filledDb();
    final bytes = await serviceFor(source).createBackup();
    await source.close();
    final manifest = ZipDecoder()
        .decodeBytes(bytes)
        .findFile(BackupService.manifestName)!;
    final json = jsonDecode(
      utf8.decode(manifest.content as List<int>),
    ) as Map<String, Object?>;
    expect(json['app'], 'AA-AuralListen');
  });

  test('backups of the former app "AA-PodcastGuru" are not accepted', () async {
    final source = await filledDb();
    final bytes = await serviceFor(source).createBackup();
    await source.close();
    final archive = ZipDecoder().decodeBytes(bytes);
    final renamed = Archive();
    for (final file in archive.files) {
      renamed.addFile(
        file.name == BackupService.manifestName
            ? ArchiveFile.string(
                file.name,
                utf8
                    .decode(file.content as List<int>)
                    .replaceFirst('AA-AuralListen', 'AA-PodcastGuru'),
              )
            : file,
      );
    }
    final target = await filledDb();
    await expectLater(
      serviceFor(target).inspect(ZipEncoder().encodeBytes(renamed)),
      throwsA(isA<BackupFormatException>()),
    );
    await target.close();
  });

  test('suggested file name', () async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    expect(
      serviceFor(db).suggestedFileName(),
      'AA-AuralListen-Backup-2026-09-27.zip',
    );
    await db.close();
  });
}
