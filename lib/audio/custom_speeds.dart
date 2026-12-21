/// The user's own playback speeds next to the offered ones (issue 32), stored
/// in `settings['player.customSpeeds']` as "1.25,4.3", oldest first.
abstract final class CustomSpeeds {
  /// Most speeds kept; one more pushes out the one entered first.
  static const maxCount = 5;

  /// Allowed range. The player itself could do up to 8.
  static const min = 0.5;
  static const max = 5.0;

  static List<double> decode(String? stored) => [
    for (final part in (stored ?? '').split(',')) ?parse(part),
  ];

  static String encode(List<double> speeds) => speeds.join(',');

  /// [speeds] with [speed] at the end; unchanged if it is there already.
  static List<double> add(List<double> speeds, double speed) {
    if (speeds.contains(speed)) return speeds;
    final all = [...speeds, speed];
    return all.length > maxCount ? all.sublist(all.length - maxCount) : all;
  }

  /// "4,3" or "4.3" as a speed (two decimals), null if it is not one or
  /// outside the range.
  static double? parse(String input) {
    final value = double.tryParse(input.trim().replaceAll(',', '.'));
    if (value == null || !value.isFinite) return null;
    final rounded = (value * 100).round() / 100;
    return rounded < min || rounded > max ? null : rounded;
  }
}
