import 'package:aapodcastguru/core/text_utils.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('converts HTML to plain text', () {
    expect(
      htmlToPlainText(
        '<p>Hallo&nbsp;<b>Welt</b></p><p>Gr&uuml;&szlig;e &amp; &#8211; &#x263A;</p>',
      ),
      'Hallo Welt\nGrüße & – ☺',
    );
  });

  test('collapses whitespace and blank lines', () {
    expect(htmlToPlainText('a   b<br><br><br><br>c'), 'a b\n\nc');
  });

  test('caps the length', () {
    final text = htmlToPlainText('x' * 50, maxLength: 10);
    expect(text, '${'x' * 10}…');
  });

  test('titles: entities decoded, spaces collapsed, tags kept', () {
    expect(cleanTitle('A&nbsp;B'), 'A B');
    expect(cleanTitle('Folge 12 &#8211; Titel'), 'Folge 12 – Titel');
    expect(cleanTitle('K&auml;se &amp; Brot'), 'Käse & Brot');
    expect(cleanTitle('  C<3   Liebe '), 'C<3 Liebe');
    // Unknown or impossible entities stay as they are (no crash).
    expect(cleanTitle('x &foo; &#99999999; y'), 'x &foo; &#99999999; y');
  });

  test('entities escaped twice are decoded (Freak Show, 2026-10-04)', () {
    expect(
      decodeHtmlEntities('Feature-&amp;Uuml;berblick &amp;quot;U30&amp;quot;'),
      'Feature-Überblick "U30"',
    );
    expect(decodeHtmlEntities('K&amp;auml;se &amp;#8211; Brot'), 'Käse – Brot');
    // An unknown name is plain text: only the outer "&amp;" is decoded.
    expect(decodeHtmlEntities('a &amp;foo; b'), 'a &foo; b');
    // Only one extra level is undone, and a decoded "&" never starts a new
    // entity: three times escaped stays readable as "&lt;".
    expect(decodeHtmlEntities('&amp;amp;lt;'), '&lt;');
  });

  test('typographic and Latin-1 entities', () {
    expect(
      decodeHtmlEntities(
        '&rsquo;s &ldquo;x&rdquo; &bdquo;y&ldquo; &laquo;z&raquo; 50 &euro; '
        '&sect; 3 &pound; Caf&eacute; Espa&ntilde;a &copy;',
      ),
      '’s “x” „y“ «z» 50 € § 3 £ Café España ©',
    );
    // Non-breaking and thin spaces become plain spaces, soft hyphens go.
    expect(decodeHtmlEntities('a&nbsp;b&thinsp;c&shy;d'), 'a b cd');
  });

  group('show notes', () {
    test('keeps web links, drops other markup', () {
      final notes = htmlToNotes(
        '<p>Intro <b>fett</b></p>'
        '<ul><li><a href="https://a.example/x?y=1&amp;z=2">Link A</a></li>'
        '<li><a href="javascript:alert(1)">Böse</a></li>'
        '<li><a href="https://b.example">https://b.example</a></li></ul>',
      );
      expect(
        notes,
        'Intro fett\n• \uE000Link A\uE001https://a.example/x?y=1&z=2\uE002\n'
        '• Böse\n• https://b.example',
      );
      expect(parseNotes(notes), [
        (text: 'Intro fett\n• ', url: null, at: null),
        (text: 'Link A', url: 'https://a.example/x?y=1&z=2', at: null),
        (text: '\n• Böse\n• ', url: null, at: null),
        (text: 'https://b.example', url: 'https://b.example', at: null),
      ]);
    });

    test('list items stay compact, bullet on the same line', () {
      expect(
        htmlToNotes(
          '<p>Gäste</p>\n<ul>\n<li>\n<p>Linus</p>\n</li>\n'
          '<li>\n<p><a href="https://l.example">l.example</a></p>\n</li>\n</ul>',
        ),
        'Gäste\n• Linus\n• \uE000l.example\uE001https://l.example\uE002',
      );
    });

    test('older stored notes are compacted on display', () {
      expect(parseNotes('Gäste\n\n•\nLinus\n\n• Tim'), [
        (text: 'Gäste\n• Linus\n• Tim', url: null, at: null),
      ]);
    });

    test('bare addresses in plain text become links', () {
      expect(parseNotes('Siehe https://x.example/a. Danke'), [
        (text: 'Siehe ', url: null, at: null),
        (text: 'https://x.example/a', url: 'https://x.example/a', at: null),
        (text: '. Danke', url: null, at: null),
      ]);
    });

    test('times become jump marks only when asked for', () {
      const notes =
          'Ab 12:34 Interview, 1:02:03 Ende. Live um 20:15 Uhr, '
          'Version 1.12:30 nicht, 99:99 nicht.';
      expect(parseNotes(notes).single.at, isNull);
      final parts = parseNotes(notes, timestamps: true);
      expect(
        [
          for (final p in parts)
            if (p.at != null) (p.text, p.at),
        ],
        [
          ('12:34', const Duration(minutes: 12, seconds: 34)),
          ('1:02:03', const Duration(hours: 1, minutes: 2, seconds: 3)),
        ],
      );
      expect(parts.map((p) => p.text).join(), notes);
    });

    test('times after the end and inside links stay text', () {
      final parts = parseNotes(
        '05:00 und 45:00 \uE00012:00 Link\uE001https://x.example\uE002',
        timestamps: true,
        maxPosition: const Duration(minutes: 30),
      );
      expect(parts.where((p) => p.at != null).map((p) => p.text), ['05:00']);
      expect(parts.last, (
        text: '12:00 Link',
        url: 'https://x.example',
        at: null,
      ));
    });

    test('chapter lists in the notes', () {
      expect(
        chaptersFromNotes(
          'Kapitel:\n(00:00) Intro\n- 05:30 | Thema\n102:15 Langes Ende\n'
          'Danke an 12:00 Leute',
        ),
        [
          (start: Duration.zero, title: 'Intro'),
          (start: const Duration(minutes: 5, seconds: 30), title: 'Thema'),
          (
            start: const Duration(minutes: 102, seconds: 15),
            title: 'Langes Ende',
          ),
        ],
      );
      // Two lines are no chapter list yet.
      expect(chaptersFromNotes('00:00 A\n01:00 B'), isEmpty);
    });

    test('cutting never splits a link', () {
      final notes = htmlToNotes(
        'abc <a href="https://x.example/long">Linktext</a>',
        maxLength: 10,
      );
      expect(notes, 'abc…');
      // Marker characters from the feed itself are removed.
      expect(htmlToNotes('a\uE000b\uE002c'), 'abc');
    });
  });
}
