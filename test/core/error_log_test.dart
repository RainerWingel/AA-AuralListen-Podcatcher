import 'dart:convert';
import 'dart:io';

import 'package:aapodcastguru/core/error_log.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory dir;
  late DateTime now;
  late ErrorLog log;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('error_log_test');
    now = DateTime.utc(2026, 12, 1, 12);
    log = ErrorLog(() async => dir, now: () => now, maxBytes: 600);
  });

  tearDown(() => dir.deleteSync(recursive: true));

  Future<String> text() async => utf8.decode(await log.read() ?? const []);

  test('nothing recorded: nothing to read', () async {
    expect(await log.read(), isNull);
  });

  test('writes time, source, error and the top of the stack', () async {
    log.record(StateError('kaputt'), StackTrace.current, source: 'async');
    final written = await text();
    expect(written, contains('2026-12-01T12:00:00.000Z [async]'));
    expect(written, contains('Bad state: kaputt'));
    expect(written, contains('error_log_test.dart'));
  });

  test('the same error again within a minute is written once', () async {
    log
      ..record(StateError('x'), null, source: 'async')
      ..record(StateError('x'), null, source: 'async');
    now = now.add(ErrorLog.repeatWindow);
    log.record(StateError('x'), null, source: 'async');
    expect(RegExp('Bad state: x').allMatches(await text()), hasLength(2));
  });

  test('never grows beyond two files of the limit', () async {
    for (var i = 0; i < 50; i++) {
      log.record(StateError('Fehler $i ${'#' * 80}'), null, source: 'flutter');
    }
    await log.flushed;
    final files = Directory('${dir.path}/logs').listSync().whereType<File>();
    expect(files.map((f) => f.uri.pathSegments.last).toSet(), {
      ErrorLog.fileName,
      '${ErrorLog.fileName}.1',
    });
    for (final f in files) {
      expect(f.lengthSync(), lessThanOrEqualTo(600));
    }
    // The newest entry is kept, the oldest went.
    final written = await text();
    expect(written, contains('Fehler 49'));
    expect(written, isNot(contains('Fehler 0 ')));
  });

  test('a very long error is shortened', () async {
    log.record(StateError('y' * 5000), null, source: 'async');
    expect((await text()).length, lessThan(ErrorLog.maxMessageLength + 200));
  });

  test('clear removes everything', () async {
    log.record(StateError('z'), null, source: 'async');
    await log.flushed;
    await log.clear();
    expect(await log.read(), isNull);
  });
}
