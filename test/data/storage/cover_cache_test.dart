import 'package:aapodcastguru/data/storage/cover_cache.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  CoverCacheEntry entry(String key, int bytes, int? day) => (
    key: key,
    bytes: bytes,
    touched: day == null ? null : DateTime(2026, 11, day),
  );

  test('within the limit nothing is deleted', () {
    expect(coversToEvict([entry('a', 40, 1), entry('b', 60, 2)], 100), isEmpty);
  });

  test('least recently used go first, only as many as needed', () {
    final evict = coversToEvict([
      entry('new', 50, 20),
      entry('old', 50, 1),
      entry('middle', 50, 10),
      entry('never', 10, null),
    ], 100);
    expect(evict.map((e) => e.key), ['never', 'old']);
  });
}
