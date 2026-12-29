import 'dart:async';

import 'package:aapodcastguru/data/background_search.dart';
import 'package:aapodcastguru/data/new_episode_notifier.dart';
import 'package:aapodcastguru/data/podcast_repository.dart' show RefreshSummary;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('settings', () {
    test('missing or broken = off, every 6 hours, Wi-Fi only', () {
      for (final stored in [null, '', '{', '[]', '{"hours":5}']) {
        expect(
          BackgroundSearch.decode(stored),
          const BackgroundSearch(),
          reason: '$stored',
        );
      }
      expect(const BackgroundSearch().on, isFalse);
    });

    test('survive being stored', () {
      const settings = BackgroundSearch(
        on: true,
        hours: 12,
        wifiOnly: false,
        notify: true,
      );
      expect(BackgroundSearch.decode(settings.encode()), settings);
    });
  });

  group('Android', () {
    const android = AndroidBackgroundSearchScheduler();
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(
      () => messenger.setMockMethodCallHandler(
        BackgroundSearchRunner.channel,
        null,
      ),
    );

    test('without it (tests, no screen) nothing happens', () async {
      await android.apply(const BackgroundSearch(on: true));
      expect(await android.runs(), isEmpty);
    });

    test('is told to schedule or to cancel', () async {
      final calls = <(String, Object?)>[];
      messenger.setMockMethodCallHandler(BackgroundSearchRunner.channel, (
        call,
      ) async {
        calls.add((call.method, call.arguments));
        return null;
      });
      await android.apply(const BackgroundSearch(on: true, hours: 3));
      await android.apply(const BackgroundSearch());
      expect(calls.first.$1, 'schedule');
      expect(calls.first.$2, {'hours': 3, 'wifiOnly': true});
      expect(calls.last, ('cancel', null));
    });

    test('runs: newest first; one without an end has no duration', () {
      final runs = AndroidBackgroundSearchScheduler.decodeRuns(
        '[{"start":1000,"outcome":"ok","ms":2500},'
        '{"start":2000,"outcome":"running"},'
        '{"start":3000,"outcome":"something new","ms":1}]',
      );
      expect(runs.map((r) => r.outcome), [
        BackgroundRunOutcome.aborted,
        BackgroundRunOutcome.running,
        BackgroundRunOutcome.ok,
      ]);
      expect(runs[1].duration, isNull);
      expect(runs.last.duration, const Duration(milliseconds: 2500));
      expect(runs.last.start, DateTime.fromMillisecondsSinceEpoch(1000));
    });
  });

  group('runner', () {
    const good = (succeeded: 2, failed: 1, moved: <String>[]);
    const offline = (succeeded: 0, failed: 3, moved: <String>[]);
    const noPodcasts = (succeeded: 0, failed: 0, moved: <String>[]);

    test('started by Android: waits for the app start, no second run; '
        'later requests refresh', () async {
      final appStart = Completer<RefreshSummary?>();
      var refreshes = 0;
      final runner = BackgroundSearchRunner(
        appStart: appStart.future,
        refresh: () async {
          refreshes++;
          return good;
        },
        inUse: () => false,
        newEpisodes: ({required showing}) async => null,
      );
      final first = runner.search();
      appStart.complete(good);
      expect(await first, BackgroundRunOutcome.ok);
      expect(refreshes, 0);
      expect(await runner.search(), BackgroundRunOutcome.ok);
      expect(refreshes, 1);
    });

    test('all feeds failed = failed; one that worked is enough', () async {
      for (final (summary, outcome) in [
        (null, BackgroundRunOutcome.failed),
        (offline, BackgroundRunOutcome.failed),
        (good, BackgroundRunOutcome.ok),
        (noPodcasts, BackgroundRunOutcome.ok),
      ]) {
        final runner = BackgroundSearchRunner(
          appStart: Future.value(summary),
          refresh: () async => summary,
          inUse: () => false,
          newEpisodes: ({required showing}) async => null,
        );
        expect(await runner.search(), outcome);
      }
    });

    test('answers Android; the notification only after a search that '
        'worked', () async {
      final asked = <bool>[];
      var result = good;
      BackgroundSearchRunner(
        appStart: Future.value(good),
        refresh: () async => result,
        inUse: () => true,
        newEpisodes: ({required showing}) async {
          asked.add(showing);
          return const NewEpisodesMessage(
            channel: 'c',
            title: 't',
            text: 'x',
            lines: ['x'],
          );
        },
      ).listen();
      addTearDown(
        () => BackgroundSearchRunner.channel.setMethodCallHandler(null),
      );
      Future<Object?> ask(String method, [Object? arguments]) async {
        const codec = StandardMethodCodec();
        final answer = Completer<ByteData?>();
        await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .handlePlatformMessage(
              BackgroundSearchRunner.channel.name,
              codec.encodeMethodCall(MethodCall(method, arguments)),
              answer.complete,
            );
        return codec.decodeEnvelope((await answer.future)!);
      }

      expect(await ask('search', {'showing': true}), {
        'outcome': 'ok',
        'message': {
          'channel': 'c',
          'title': 't',
          'text': 'x',
          'lines': ['x'],
          'more': null,
        },
      });
      expect(asked, [true]);
      result = offline;
      expect(await ask('search'), {'outcome': 'failed', 'message': null});
      expect(asked, [true]);
      expect(await ask('inUse'), true);
    });
  });
}
