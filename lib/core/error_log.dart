import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';

import 'app_info.dart';

/// Errors nobody handled, kept in a small file on the device (think: a
/// rolling log file). Nothing is sent anywhere – the user can save the file
/// via Optionen → Info and pass it on (docs/eviction.md, docs/datenschutz.md).
///
/// At most two files of [maxBytes] each: when `errors.log` is full it
/// becomes `errors.log.1` (replacing the older one) and a new one starts.
class ErrorLog {
  ErrorLog(
    this._directory, {
    DateTime Function()? now,
    this.maxBytes = 128 * 1024,
  }) : _now = now ?? DateTime.now;

  /// The app's own folder; the log lives in `logs/` below it.
  final Future<Directory> Function() _directory;
  final DateTime Function() _now;
  final int maxBytes;

  static const fileName = 'errors.log';

  /// Longest error text and number of stack lines kept per entry.
  static const maxMessageLength = 1000;
  static const maxStackLines = 15;

  /// The same error again within this time is counted, not written again
  /// (e.g. a failing write every few seconds).
  static const repeatWindow = Duration(minutes: 1);

  /// Writes one after the other; only the last pending write is held.
  Future<void> _pending = Future.value();
  String? _lastKey;
  DateTime? _lastAt;

  /// Adds an entry (never throws, returns at once). [source]: where it was
  /// caught, e.g. `flutter`, `async`, `startup`.
  void record(Object error, StackTrace? stack, {required String source}) {
    final now = _now();
    final message = _shorten(error.toString());
    final key = '$source|$message';
    if (key == _lastKey &&
        _lastAt != null &&
        now.difference(_lastAt!) < repeatWindow) {
      return;
    }
    _lastKey = key;
    _lastAt = now;
    final lines = (stack?.toString() ?? '')
        .split('\n')
        .where((l) => l.trim().isNotEmpty)
        .take(maxStackLines);
    final entry = StringBuffer()
      ..writeln('${now.toUtc().toIso8601String()} [$source] $appVersion')
      ..writeln(message);
    for (final line in lines) {
      entry.writeln('  $line');
    }
    entry.writeln();
    _pending = _pending
        .then((_) => _append(entry.toString()))
        .catchError(
          // No room or no access: the log is only a help, never a new error.
          (Object _) {},
        );
  }

  /// Completes when everything recorded so far is written (tests).
  Future<void> get flushed => _pending;

  /// Both files, older part first; null when nothing was recorded.
  Future<Uint8List?> read() async {
    await _pending;
    final file = await _file();
    final bytes = BytesBuilder(copy: false);
    for (final part in [File('${file.path}.1'), file]) {
      if (part.existsSync()) bytes.add(await part.readAsBytes());
    }
    return bytes.isEmpty ? null : bytes.takeBytes();
  }

  /// Deletes the log (after it was saved, on request).
  Future<void> clear() async {
    await _pending;
    final file = await _file();
    for (final part in [File('${file.path}.1'), file]) {
      if (part.existsSync()) await part.delete();
    }
  }

  Future<File> _file() async =>
      File('${(await _directory()).path}/logs/$fileName');

  Future<void> _append(String entry) async {
    final file = await _file();
    if (!file.parent.existsSync()) await file.parent.create(recursive: true);
    if (file.existsSync() && file.lengthSync() + entry.length > maxBytes) {
      await file.rename('${file.path}.1');
    }
    await file.writeAsString(entry, mode: FileMode.append);
  }

  static String _shorten(String text) => text.length <= maxMessageLength
      ? text
      : '${text.substring(0, maxMessageLength)}…';
}

/// The app's error log; `main()` overrides it with the instance that also
/// receives the global error handlers.
final errorLogProvider = Provider<ErrorLog>(
  (ref) => ErrorLog(getApplicationSupportDirectory),
);
