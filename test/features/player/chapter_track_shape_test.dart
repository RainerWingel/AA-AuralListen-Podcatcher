import 'package:aapodcastguru/features/player/chapter_track_shape.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Chapter pieces of the seek bar (user choice 2026-12-02, research "D1").
void main() {
  const track = Rect.fromLTRB(0, 10, 100, 14); // 4 high, like the slider
  const gap = ChapterTrackShape.gap;

  List<ChapterSegment> split(
    List<int> starts, {
    int total = 1000,
    double thumbX = 0,
    Set<int> skipped = const {},
    TextDirection direction = TextDirection.ltr,
  }) => ChapterTrackShape.segments(
    track: track,
    startsMs: starts,
    totalMs: total,
    skippedStarts: skipped,
    thumbX: thumbX,
    textDirection: direction,
  );

  test('one piece per chapter, with a small gap between them', () {
    final pieces = split([0, 250, 750]);
    expect(pieces.map((p) => (p.rect.left, p.rect.right)), [
      (0, 25 - gap / 2),
      (25 + gap / 2, 75 - gap / 2),
      (75 + gap / 2, 100),
    ]);
  });

  test('the chapter playing is thicker', () {
    final pieces = split([0, 250, 750], thumbX: 50);
    expect(pieces.map((p) => p.current), [false, true, false]);
    expect(pieces[1].rect.height, 4 + ChapterTrackShape.currentExtra);
    expect(pieces[0].rect.height, 4);
    expect(pieces[1].rect.center.dy, track.center.dy);
    // At the very end the last chapter is the current one.
    expect(split([0, 250, 750], thumbX: 100).last.current, isTrue);
  });

  test('skipped chapters are marked', () {
    final pieces = split([0, 250, 750], skipped: {250});
    expect(pieces.map((p) => p.skipped), [false, true, false]);
  });

  test('time before the first chapter is a piece of its own', () {
    final pieces = split([300, 600]);
    expect(pieces, hasLength(3));
    expect(pieces.first.rect.left, 0);
    expect(pieces.first.skipped, isFalse);
  });

  test('chapters after the end are ignored', () {
    expect(split([0, 500, 2000], total: 1000), hasLength(2));
  });

  test('very short chapters get no gaps', () {
    // 50 chapters on 100 pixels: 2 px each.
    final pieces = split([for (var i = 0; i < 50; i++) i * 20]);
    expect(pieces, hasLength(50));
    for (var i = 0; i + 1 < pieces.length; i++) {
      expect(pieces[i].rect.right, pieces[i + 1].rect.left);
    }
  });

  test('right to left: the start is on the right', () {
    final pieces = split([0, 250], direction: TextDirection.rtl);
    expect(pieces.first.rect.right, 100);
    expect(pieces.first.rect.left, 75 + gap / 2);
    expect(pieces.last.rect.left, 0);
  });

  test('no length, no pieces', () {
    expect(split([0, 250], total: 0), isEmpty);
  });
}
