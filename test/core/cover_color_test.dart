import 'package:aapodcastguru/core/cover_color.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// Main color of a cover for the control panel (user choice 2026-12-02, "D2").
void main() {
  /// [count] pixels of [color] as RGBA.
  List<int> px(Color color, int count) => [
    for (var i = 0; i < count; i++) ...[
      (color.r * 255).round(),
      (color.g * 255).round(),
      (color.b * 255).round(),
      (color.a * 255).round(),
    ],
  ];

  double hueOf(Color c) => HSVColor.fromColor(c).hue;

  test('grey, black and white covers keep the app color', () {
    expect(seedFromRgba(px(const Color(0xFF808080), 100)), isNull);
    expect(
      seedFromRgba([...px(Colors.black, 50), ...px(Colors.white, 50)]),
      isNull,
    );
    expect(seedFromRgba(const []), isNull);
    expect(seedFromRgba(px(const Color(0x00FF0000), 100)), isNull);
  });

  test('a little color on a grey cover is not enough', () {
    final rgba = [
      ...px(const Color(0xFF606060), 95),
      ...px(const Color(0xFFE53935), 5),
    ];
    expect(seedFromRgba(rgba), isNull);
  });

  test('the color covering most of the picture wins', () {
    final seed = seedFromRgba([
      ...px(const Color(0xFF1E88E5), 50), // blue
      ...px(const Color(0xFFE53935), 30), // red
      ...px(const Color(0xFF202020), 20), // dark grey
    ])!;
    expect(hueOf(seed), closeTo(hueOf(const Color(0xFF1E88E5)), 2));
  });

  test('a stronger color counts more than a washed-out one', () {
    final seed = seedFromRgba([
      ...px(const Color(0xFFB0C4B0), 40), // pale green, saturation ~0.1
      ...px(const Color(0xFFFF9800), 30), // orange
    ])!;
    expect(hueOf(seed), closeTo(hueOf(const Color(0xFFFF9800)), 2));
  });

  test('shades of one hue are averaged', () {
    final seed = seedFromRgba([
      ...px(const Color(0xFF8E24AA), 30),
      ...px(const Color(0xFFBA68C8), 30),
    ])!;
    expect(hueOf(seed), inInclusiveRange(285, 295));
  });

  test('the panel theme follows the seed, keeping light/dark', () {
    final dark = ThemeData(brightness: Brightness.dark);
    final themed = themeWithSeed(dark, const Color(0xFF1E88E5));
    expect(themed.brightness, Brightness.dark);
    expect(
      themed.colorScheme.primary,
      ColorScheme.fromSeed(
        seedColor: const Color(0xFF1E88E5),
        brightness: Brightness.dark,
      ).primary,
    );
  });
}
