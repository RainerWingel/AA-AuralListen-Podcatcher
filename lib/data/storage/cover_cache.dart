import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Disk cache for cover images with hard limits (see docs/eviction.md).
class CoverCacheManager extends CacheManager with ImageCacheManager {
  CoverCacheManager._()
    : super(
        Config(
          key,
          stalePeriod: const Duration(days: 30),
          maxNrOfCacheObjects: 300,
        ),
      );

  static const key = 'coverCache';

  /// Covers can be 1–5 MB each (3000 px feed images): besides the count,
  /// the cache is trimmed to this size at app start (docs/eviction.md).
  static const maxBytes = 150 * 1024 * 1024;

  /// Deletes the least recently used covers until the cache fits [limit].
  /// Returns the bytes freed.
  Future<int> trimToSize([int limit = maxBytes]) async {
    final repo = config.repo;
    await repo.open();
    final entries = <CoverCacheEntry>[];
    for (final object in await repo.getAllObjects()) {
      final file = await config.fileSystem.createFile(object.relativePath);
      entries.add((
        key: object.key,
        bytes: file.existsSync() ? file.lengthSync() : 0,
        touched: object.touched,
      ));
    }
    var freed = 0;
    for (final entry in coversToEvict(entries, limit)) {
      await removeFile(entry.key);
      freed += entry.bytes;
    }
    return freed;
  }

  /// One instance for the whole app; the cache manager keeps its own DB connection.
  static final CoverCacheManager instance = CoverCacheManager._();

  /// Authority of `CoverProvider` (Kotlin, AndroidManifest.xml), which serves
  /// files of this cache to Android Auto.
  static const carAuthority = 'io.github.rainerwingel.aurallisten.covers';

  /// A `content://` address of the cached cover of [url] for Android Auto,
  /// or null when it is not cached – nothing is downloaded for the car.
  Future<Uri?> carCoverUri(String url) async {
    final cached = await getFileFromCache(url);
    if (cached == null) return null;
    return Uri(
      scheme: 'content',
      host: carAuthority,
      pathSegments: [cached.file.basename],
    );
  }
}

/// Lets the repository drop cached covers without depending on Flutter caching code.
abstract interface class CoverCache {
  Future<void> evict(String url);
}

class DefaultCoverCache implements CoverCache {
  const DefaultCoverCache();

  @override
  Future<void> evict(String url) => CoverCacheManager.instance.removeFile(url);
}

/// One cached cover: its key (address), size on disk and last use.
typedef CoverCacheEntry = ({String key, int bytes, DateTime? touched});

/// The covers to delete so that the rest fits [limit]: least recently used
/// first (never used counts as oldest).
List<CoverCacheEntry> coversToEvict(List<CoverCacheEntry> entries, int limit) {
  var total = entries.fold(0, (sum, e) => sum + e.bytes);
  if (total <= limit) return const [];
  final oldestFirst = [...entries]
    ..sort((a, b) {
      final never = DateTime.fromMillisecondsSinceEpoch(0);
      return (a.touched ?? never).compareTo(b.touched ?? never);
    });
  final evict = <CoverCacheEntry>[];
  for (final entry in oldestFirst) {
    if (total <= limit) break;
    evict.add(entry);
    total -= entry.bytes;
  }
  return evict;
}
