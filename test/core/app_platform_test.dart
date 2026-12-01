import 'package:aapodcastguru/core/app_platform.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('web pages and e-mail are opened', () {
    expect(isOpenableUrl('https://example.com/folge'), isTrue);
    expect(isOpenableUrl('HTTP://example.com'), isTrue);
    expect(isOpenableUrl('mailto:podcast@example.com'), isTrue);
  });

  test('anything else from a feed is not', () {
    for (final url in [
      'tel:+491234',
      'market://details?id=x',
      'intent://scan/#Intent;scheme=zxing;end',
      'file:///data/data/x',
      'javascript:alert(1)',
      'content://x/y',
      'https://',
      'mailto:',
      'kein Link',
      '',
    ]) {
      expect(isOpenableUrl(url), isFalse, reason: url);
    }
  });
}
