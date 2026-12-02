import 'dart:math' as math;

import 'package:flutter/material.dart';

/// One chapter piece of the seek bar.
typedef ChapterSegment = ({Rect rect, bool current, bool skipped});

/// Seek bar track split into the episode's chapters (user choice
/// 2026-12-02, research "D1", docs/ui-ux.md): small gaps between chapters,
/// the chapter playing a little thicker, chapters marked "Skip" faint.
/// Only used for episodes with chapters; otherwise the normal track.
class ChapterTrackShape extends SliderTrackShape with BaseSliderTrackShape {
  const ChapterTrackShape({
    required this.startsMs,
    required this.totalMs,
    this.skippedStarts = const {},
  });

  /// Chapter starts in ms, ascending (as stored).
  final List<int> startsMs;
  final int totalMs;

  /// Starts of the chapters marked "Skip".
  final Set<int> skippedStarts;

  /// Gap between two chapters (logical pixels).
  static const gap = 2.0;

  /// Narrower pieces get no gap: many short chapters would leave only gaps.
  static const minWidthForGap = 6.0;

  /// The chapter playing is this much thicker.
  static const currentExtra = 2.0;

  /// Faint colour share of skipped chapters.
  static const skippedOpacity = 0.35;

  @override
  bool get isRounded => true;

  /// The pieces of [track] (ltr or rtl), with the thumb at [thumbX].
  static List<ChapterSegment> segments({
    required Rect track,
    required List<int> startsMs,
    required int totalMs,
    required Set<int> skippedStarts,
    required double thumbX,
    TextDirection textDirection = TextDirection.ltr,
  }) {
    if (totalMs <= 0 || track.width <= 0) return const [];
    final points = <int>[
      0,
      for (final s in startsMs)
        if (s > 0 && s < totalMs) s,
      totalMs,
    ];
    double x(int ms) {
      final share = ms / totalMs * track.width;
      return textDirection == TextDirection.ltr
          ? track.left + share
          : track.right - share;
    }

    final widths = [
      for (var i = 0; i + 1 < points.length; i++)
        (x(points[i + 1]) - x(points[i])).abs(),
    ];
    final result = <ChapterSegment>[];
    for (var i = 0; i < widths.length; i++) {
      final a = x(points[i]);
      final b = x(points[i + 1]);
      var left = math.min(a, b);
      var right = math.max(a, b);
      final current =
          thumbX >= left && (thumbX < right || i == widths.length - 1);
      // Half a gap on each side that has a neighbour wide enough.
      final hasBefore = i > 0 && widths[i - 1] >= minWidthForGap;
      final hasAfter = i + 1 < widths.length && widths[i + 1] >= minWidthForGap;
      if (widths[i] >= minWidthForGap) {
        final ltr = textDirection == TextDirection.ltr;
        if (ltr ? hasBefore : hasAfter) left += gap / 2;
        if (ltr ? hasAfter : hasBefore) right -= gap / 2;
      }
      final height = track.height + (current ? currentExtra : 0);
      result.add((
        rect: Rect.fromLTRB(
          left,
          track.center.dy - height / 2,
          right,
          track.center.dy + height / 2,
        ),
        current: current,
        skipped: skippedStarts.contains(points[i]),
      ));
    }
    return result;
  }

  @override
  void paint(
    PaintingContext context,
    Offset offset, {
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required Animation<double> enableAnimation,
    required TextDirection textDirection,
    required Offset thumbCenter,
    Offset? secondaryOffset,
    bool isEnabled = false,
    bool isDiscrete = false,
  }) {
    final track = getPreferredRect(
      parentBox: parentBox,
      offset: offset,
      sliderTheme: sliderTheme,
      isEnabled: isEnabled,
      isDiscrete: isDiscrete,
    );
    final active = ColorTween(
      begin: sliderTheme.disabledActiveTrackColor,
      end: sliderTheme.activeTrackColor,
    ).evaluate(enableAnimation);
    final inactive = ColorTween(
      begin: sliderTheme.disabledInactiveTrackColor,
      end: sliderTheme.inactiveTrackColor,
    ).evaluate(enableAnimation);
    if (active == null || inactive == null) return;
    final canvas = context.canvas;
    final ltr = textDirection == TextDirection.ltr;
    for (final s in segments(
      track: track,
      startsMs: startsMs,
      totalMs: totalMs,
      skippedStarts: skippedStarts,
      thumbX: thumbCenter.dx,
      textDirection: textDirection,
    )) {
      final rect = s.rect;
      if (rect.width <= 0) continue;
      final radius = Radius.circular(rect.height / 2);
      Color faint(Color c) =>
          s.skipped ? c.withValues(alpha: c.a * skippedOpacity) : c;
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, radius),
        Paint()..color = faint(inactive),
      );
      // The heard part (towards the start of the episode).
      final heard = ltr
          ? Rect.fromLTRB(
              rect.left,
              rect.top,
              thumbCenter.dx.clamp(rect.left, rect.right),
              rect.bottom,
            )
          : Rect.fromLTRB(
              thumbCenter.dx.clamp(rect.left, rect.right),
              rect.top,
              rect.right,
              rect.bottom,
            );
      if (heard.width > 0) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(heard, radius),
          Paint()..color = faint(active),
        );
      }
    }
  }
}
