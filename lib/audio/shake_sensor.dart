import 'dart:async';

import 'package:flutter/services.dart';

/// Shaking the phone (MainActivity.kt → ShakeDetector.kt), for "Schütteln
/// verlängert den Sleep-Timer" (docs/playback.md). No package, no
/// permission.
///
/// The sensor runs only while [shakes] has a listener: the first listener
/// switches it on, the last one leaving switches it off (docs/eviction.md).
/// One per app (created in main.dart, lives as long as the app).
class ShakeSensor {
  ShakeSensor() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'shake' && !_shakes.isClosed) _shakes.add(null);
    });
  }

  static const _channel = MethodChannel('aurallisten/shake');

  late final _shakes = StreamController<void>.broadcast(
    onListen: () => unawaited(_call('start')),
    onCancel: () => unawaited(_call('stop')),
  );

  Stream<void> get shakes => _shakes.stream;

  static Future<void> _call(String method) async {
    try {
      await _channel.invokeMethod<Object?>(method);
    } on MissingPluginException {
      // Not on Android (tests): no shaking.
    } on PlatformException {
      // No accelerometer: no shaking.
    }
  }
}
