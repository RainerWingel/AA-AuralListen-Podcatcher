import 'dart:io';
import 'dart:isolate';

import 'package:background_downloader/src/isolate_owner.dart';
import 'package:flutter_test/flutter_test.dart';

/// Our copy of background_downloader (third_party/background_downloader,
/// PATCH.md): its helper isolates must end with the app, otherwise about
/// 50 MB stay in memory each time (bug 2026-12-26).
void _helper((SendPort, SendPort?) message) {
  final (test, owner) = message;
  if (owner != null) endWithOwner(owner);
  RawReceivePort((_) {}); // alive until somebody ends it
  test.send(Isolate.current.controlPort);
}

Future<void> _app((SendPort, bool) message) async {
  final (test, patched) = message;
  RawReceivePort((_) {});
  await Isolate.spawn(_helper, (
    test,
    patched ? Isolate.current.controlPort : null,
  ));
}

/// Whether the helper isolate ended after the isolate that started it did.
Future<bool> _helperEnds({required bool patched}) async {
  final started = ReceivePort();
  final app = await Isolate.spawn(_app, (started.sendPort, patched));
  final helper = Isolate(await started.first as SendPort);
  final ended = ReceivePort();
  helper.addOnExitListener(ended.sendPort);
  app.kill(priority: Isolate.immediate);
  final result = await ended.first
      .then((_) => true)
      .timeout(const Duration(seconds: 2), onTimeout: () => false);
  ended.close();
  helper.kill(priority: Isolate.immediate);
  return result;
}

void main() {
  test('a helper isolate ends with its owner – only with the patch', () async {
    expect(await _helperEnds(patched: false), isFalse);
    expect(await _helperEnds(patched: true), isTrue);
  });

  test('every helper isolate of the package has the patch', () {
    var spawned = 0;
    for (final file in Directory(
      'third_party/background_downloader/lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (file.path.contains('/desktop/')) continue; // not on Android
      final source = file.readAsStringSync();
      final spawns = 'Isolate.spawn('.allMatches(source).length;
      spawned += spawns;
      expect(
        'endWithOwner(owner);'.allMatches(source).length,
        spawns,
        reason: file.path,
      );
    }
    expect(spawned, 2);
  });
}
