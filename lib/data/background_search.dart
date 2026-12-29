import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';

import 'new_episode_notifier.dart' show NewEpisodesMessage;
import 'podcast_repository.dart' show RefreshSummary;

/// Optionen → Suche im Hintergrund (docs/background-search.md): the app looks
/// for new episodes while it is closed. Off unless the user switches it on.
class BackgroundSearch {
  const BackgroundSearch({
    this.on = false,
    this.hours = 6,
    this.wifiOnly = true,
    this.notify = false,
  });

  /// Choices for [hours].
  static const intervals = [3, 6, 12];

  final bool on;
  final int hours;
  final bool wifiOnly;

  /// Report new episodes with a notification (NewEpisodeNotifier).
  final bool notify;

  BackgroundSearch copyWith({
    bool? on,
    int? hours,
    bool? wifiOnly,
    bool? notify,
  }) => BackgroundSearch(
    on: on ?? this.on,
    hours: hours ?? this.hours,
    wifiOnly: wifiOnly ?? this.wifiOnly,
    notify: notify ?? this.notify,
  );

  String encode() => jsonEncode({
    'on': on,
    'hours': hours,
    'wifiOnly': wifiOnly,
    'notify': notify,
  });

  /// Anything unreadable counts as the default (off).
  static BackgroundSearch decode(String? stored) {
    if (stored == null) return const BackgroundSearch();
    final Object? json;
    try {
      json = jsonDecode(stored);
    } on FormatException {
      return const BackgroundSearch();
    }
    if (json is! Map) return const BackgroundSearch();
    final hours = json['hours'];
    return BackgroundSearch(
      on: json['on'] == true,
      hours: intervals.contains(hours) ? hours as int : 6,
      wifiOnly: json['wifiOnly'] != false,
      notify: json['notify'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is BackgroundSearch &&
      other.on == on &&
      other.hours == hours &&
      other.wifiOnly == wifiOnly &&
      other.notify == notify;

  @override
  int get hashCode => Object.hash(on, hours, wifiOnly, notify);
}

enum BackgroundRunOutcome { ok, failed, aborted, running }

/// One search Android started; [duration] is null while (or if) it did not
/// come to its end.
typedef BackgroundRun = ({
  DateTime start,
  BackgroundRunOutcome outcome,
  Duration? duration,
});

/// The Android side: schedules the search and remembers its latest runs.
abstract interface class BackgroundSearchScheduler {
  /// Schedules or cancels the search. Called at every app start too, so a
  /// restored backup or an app update cannot leave it out of step.
  Future<void> apply(BackgroundSearch settings);

  /// The latest runs, newest first.
  Future<List<BackgroundRun>> runs();
}

/// Talks to BackgroundSearch.kt.
class AndroidBackgroundSearchScheduler implements BackgroundSearchScheduler {
  const AndroidBackgroundSearchScheduler();

  static const _channel = MethodChannel('aurallisten/background');

  @override
  Future<void> apply(BackgroundSearch settings) async {
    try {
      await (settings.on
          ? _channel.invokeMethod<void>('schedule', {
              'hours': settings.hours,
              'wifiOnly': settings.wifiOnly,
            })
          : _channel.invokeMethod<void>('cancel'));
    } on MissingPluginException {
      // Not on Android, or the app runs without a screen (this very search).
    }
  }

  @override
  Future<List<BackgroundRun>> runs() async {
    try {
      return decodeRuns(await _channel.invokeMethod<String>('runs'));
    } on MissingPluginException {
      return const [];
    }
  }

  static List<BackgroundRun> decodeRuns(String? json) {
    if (json == null) return const [];
    return [
      for (final run in (jsonDecode(json) as List).reversed)
        (
          start: DateTime.fromMillisecondsSinceEpoch(
            ((run as Map)['start'] as num).toInt(),
          ),
          outcome:
              BackgroundRunOutcome.values.asNameMap()[run['outcome']] ??
              BackgroundRunOutcome.aborted,
          duration: switch (run['ms']) {
            final num ms => Duration(milliseconds: ms.toInt()),
            _ => null,
          },
        ),
    ];
  }
}

/// Answers Android's request to search. If Android started the app for it,
/// the app start searches already – then only its end is awaited.
class BackgroundSearchRunner {
  BackgroundSearchRunner({
    required Future<RefreshSummary?> appStart,
    required this.refresh,
    required this.inUse,
    required this.newEpisodes,
  }) : _appStart = appStart {
    unawaited(appStart.whenComplete(() => _appStart = null));
  }

  static const channel = MethodChannel('aurallisten/background');

  Future<RefreshSummary?>? _appStart;

  /// Refreshes the feeds and runs the download maintenance; null = failed.
  final Future<RefreshSummary?> Function() refresh;

  /// Whether something is loaded in the player: the app must stay then.
  final bool Function() inUse;

  /// What the notification says after a successful search, null = nothing to
  /// report. [showing]: the previous one is still there. Must not throw.
  final Future<NewEpisodesMessage?> Function({required bool showing})
  newEpisodes;

  void listen() => channel.setMethodCallHandler(
    (call) async => switch (call.method) {
      'search' => await _answerSearch(
        showing: (call.arguments as Map?)?['showing'] == true,
      ),
      'inUse' => inUse(),
      _ => throw MissingPluginException(),
    },
  );

  /// Android shows the notification itself: without a screen there is no
  /// other way from Dart to it.
  Future<Map<String, Object?>> _answerSearch({required bool showing}) async {
    final outcome = await search();
    final message = outcome == BackgroundRunOutcome.ok
        ? await newEpisodes(showing: showing)
        : null;
    return {'outcome': outcome.name, 'message': message?.toMap()};
  }

  Future<BackgroundRunOutcome> search() async {
    final summary = await (_appStart ?? refresh());
    return summary == null || (summary.succeeded == 0 && summary.failed > 0)
        ? BackgroundRunOutcome.failed
        : BackgroundRunOutcome.ok;
  }
}
