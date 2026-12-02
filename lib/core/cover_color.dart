import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'image_luminance.dart';

/// Main color of a cover for the player's control panel (user choice
/// 2026-12-02, research "D2", docs/ui-ux.md): Optionen → Design →
/// "Farbe des Bedienfelds: Aus dem Cover". Measured on a 24 px copy; null
/// when the picture cannot be loaded or is too pale (grey, black and white
/// covers keep the app color).
Future<Color?> coverSeedColor(ImageProvider provider) async {
  final rgba = await tinyRgba(provider, width: 24);
  return rgba == null ? null : seedFromRgba(rgba);
}

/// Pixels with less saturation (HSV) count as grey.
const coverMinSaturation = 0.25;

/// Pixels darker or lighter than this (HSV value) do not count: the hue of
/// near-black or near-white is noise.
const coverMinValue = 0.15;
const coverMaxValue = 0.98;

/// At least this share of the picture must be colorful, otherwise null.
const coverMinColorfulShare = 0.08;

/// Hue buckets of 15°.
const _buckets = 24;

/// The dominant color of raw RGBA pixels: the hue range holding most
/// colorful pixels (weighted by saturation), averaged there. Null for a
/// pale picture. How bright or vivid the result is does not matter much:
/// `ColorScheme.fromSeed` keeps only the hue and tames the chroma.
Color? seedFromRgba(List<int> rgba) {
  final weight = List<double>.filled(_buckets, 0);
  final red = List<double>.filled(_buckets, 0);
  final green = List<double>.filled(_buckets, 0);
  final blue = List<double>.filled(_buckets, 0);
  var pixels = 0;
  var colorful = 0;
  for (var i = 0; i + 3 < rgba.length; i += 4) {
    if (rgba[i + 3] < 128) continue; // transparent
    pixels++;
    final r = rgba[i] / 255, g = rgba[i + 1] / 255, b = rgba[i + 2] / 255;
    final maxC = math.max(r, math.max(g, b));
    final minC = math.min(r, math.min(g, b));
    final saturation = maxC == 0 ? 0.0 : (maxC - minC) / maxC;
    if (saturation < coverMinSaturation ||
        maxC < coverMinValue ||
        (maxC > coverMaxValue && saturation < 0.5)) {
      continue;
    }
    colorful++;
    final hue = HSVColor.fromColor(
      Color.fromARGB(255, rgba[i], rgba[i + 1], rgba[i + 2]),
    ).hue;
    final bucket = (hue / 360 * _buckets).floor() % _buckets;
    weight[bucket] += saturation;
    red[bucket] += r * saturation;
    green[bucket] += g * saturation;
    blue[bucket] += b * saturation;
  }
  if (pixels == 0 || colorful / pixels < coverMinColorfulShare) return null;
  // The strongest bucket together with its neighbours (a hue on a border).
  var best = 0;
  var bestWeight = -1.0;
  for (var k = 0; k < _buckets; k++) {
    final w =
        weight[k] +
        0.5 *
            (weight[(k + 1) % _buckets] +
                weight[(k + _buckets - 1) % _buckets]);
    if (w > bestWeight) {
      bestWeight = w;
      best = k;
    }
  }
  final w = weight[best];
  if (w == 0) return null;
  return Color.from(
    alpha: 1,
    red: red[best] / w,
    green: green[best] / w,
    blue: blue[best] / w,
  );
}

/// [theme] with all colors derived from [seed] the same way as the app's
/// own theme (`AppTheme`, `ColorScheme.fromSeed`).
ThemeData themeWithSeed(ThemeData theme, Color seed) => theme.copyWith(
  colorScheme: ColorScheme.fromSeed(
    seedColor: seed,
    brightness: theme.brightness,
  ),
);
