import 'package:drift/drift.dart';

import 'db/app_database.dart';

/// Runs [removal], which takes entries out of playlists, and keeps the place
/// of "Resume": where the episode last played from a playlist goes, the next
/// unplayed one behind it is remembered instead (docs/playlists.md). Without
/// this, resuming started at the top of the list again. No unplayed one
/// behind it: nothing is remembered, so the top is right.
Future<T> keepResumePlaces<T>(AppDatabase db, Future<T> Function() removal) =>
    db.transaction(() async {
      final items = db.playlistItems;
      final places = await (db.select(db.playlists).join([
        innerJoin(
          items,
          items.playlistId.equalsExp(db.playlists.id) &
              items.episodeId.equalsExp(db.playlists.lastEpisodeId),
        ),
      ])).map((row) => row.readTable(items)).get();
      final result = await removal();
      for (final place in places) {
        final later =
            await (db.select(items).join([
                    innerJoin(
                      db.episodes,
                      db.episodes.id.equalsExp(items.episodeId),
                    ),
                  ])
                  ..where(
                    items.playlistId.equals(place.playlistId) &
                        items.position.isBiggerOrEqualValue(place.position) &
                        (items.episodeId.equals(place.episodeId) |
                            db.episodes.status
                                .equalsValue(EpisodeStatus.played)
                                .not()),
                  )
                  ..orderBy([OrderingTerm.asc(items.position)])
                  ..limit(1))
                .map((row) => row.readTable(items).episodeId)
                .getSingleOrNull();
        if (later == place.episodeId) continue; // still there
        await (db.update(db.playlists)
              ..where((p) => p.id.equals(place.playlistId)))
            .write(PlaylistsCompanion(lastEpisodeId: Value(later)));
      }
      return result;
    });
