import 'package:aapodcastguru/audio/custom_speeds.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses comma and dot, rounds to two decimals', () {
    expect(CustomSpeeds.parse('4,3'), 4.3);
    expect(CustomSpeeds.parse('1.25'), 1.25);
    expect(CustomSpeeds.parse('3'), 3);
    expect(CustomSpeeds.parse('1.259'), 1.26);
    expect(CustomSpeeds.parse('0,5'), 0.5);
    expect(CustomSpeeds.parse('5'), 5);
  });

  test('rejects nonsense and values outside the range', () {
    for (final input in ['', ',', '1,2,3', 'abc', '0', '0,49', '5,1', '-1']) {
      expect(CustomSpeeds.parse(input), isNull, reason: input);
    }
  });

  test('one more than the maximum pushes out the first entered', () {
    var speeds = <double>[];
    for (final s in [4.3, 1.25, 0.8, 3.7, 2.2]) {
      speeds = CustomSpeeds.add(speeds, s);
    }
    expect(speeds, [4.3, 1.25, 0.8, 3.7, 2.2]);
    // Entered again: nothing changes, also not the order.
    expect(CustomSpeeds.add(speeds, 4.3), speeds);
    expect(CustomSpeeds.add(speeds, 1.1), [1.25, 0.8, 3.7, 2.2, 1.1]);
  });

  test('stored text survives a round trip, broken parts are skipped', () {
    expect(CustomSpeeds.decode(CustomSpeeds.encode([1.25, 4.3])), [1.25, 4.3]);
    expect(CustomSpeeds.decode(null), isEmpty);
    expect(CustomSpeeds.decode(''), isEmpty);
    expect(CustomSpeeds.decode('x,1.1,99'), [1.1]);
  });
}
