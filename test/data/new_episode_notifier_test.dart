import 'package:aapodcastguru/data/background_search.dart';
import 'package:aapodcastguru/data/db/app_database.dart';
import 'package:aapodcastguru/data/new_episode_notifier.dart';
import 'package:aapodcastguru/data/settings_keys.dart';
import 'package:aapodcastguru/data/settings_repository.dart';
import 'package:aapodcastguru/l10n/app_localizations_de.dart';
import 'package:aapodcastguru/l10n/app_localizations_ru.dart';
import 'package:drift/drift.dart' hide isNull;
import 'package:drift/native.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  late AppDatabase db;
  late SettingsRepository settings;
  late NewEpisodeNotifier notifier;
  late DateTime now;
  final start = DateTime(2026, 12, 30, 12);
  var guid = 0;

  void show(AppLifecycleState state) =>
      binding.handleAppLifecycleStateChanged(state);

  Future<int> podcast(
    String title, {
    DateTime? subscribedAt,
    bool provisional = false,
    String? themes,
  }) => db
      .into(db.podcasts)
      .insert(
        PodcastsCompanion.insert(
          feedUrl: 'https://example.com/$title',
          title: title,
          subscribedAt: subscribedAt ?? DateTime(2026),
          provisional: Value(provisional),
          autoDownloadThemes: Value(themes),
        ),
      );

  /// Found by a refresh right now, published an hour ago.
  Future<int> episode(
    int podcastId,
    String title, {
    Duration age = const Duration(hours: 1),
    String? theme,
    EpisodeStatus status = EpisodeStatus.newEpisode,
  }) => db
      .into(db.episodes)
      .insert(
        EpisodesCompanion.insert(
          podcastId: podcastId,
          guid: '${guid++}',
          title: title,
          audioUrl: 'https://example.com/a.mp3',
          pubDate: Value(now.subtract(age)),
          theme: Value(theme),
          status: Value(status),
          addedAt: now,
        ),
      );

  void later([Duration time = const Duration(hours: 3)]) => now = now.add(time);

  Future<NewEpisodesMessage?> collect({bool showing = false}) async {
    later(const Duration(seconds: 5));
    return notifier.collect(showing: showing);
  }

  setUp(() async {
    now = start;
    db = AppDatabase.forTesting(NativeDatabase.memory());
    settings = SettingsRepository(db);
    notifier = NewEpisodeNotifier(
      db: db,
      settings: settings,
      clock: () => now,
      l10n: () async => AppLocalizationsDe(),
    );
    await settings.set(
      SettingsKeys.backgroundSearch,
      const BackgroundSearch(on: true, notify: true).encode(),
    );
    show(AppLifecycleState.paused);
    await notifier.seen();
    later();
  });

  tearDown(() async {
    notifier.dispose();
    await db.close();
  });

  test('one episode: podcast and title', () async {
    await episode(await podcast('Freak Show'), 'FS300');
    final message = (await collect())!;
    expect(message.title, '1 neue Folge');
    expect(message.text, 'Freak Show: FS300');
    expect(message.channel, 'Neue Folgen');
    expect(message.more, isNull);
  });

  test('several: the podcasts, one line each, the rest as a number', () async {
    final a = await podcast('A');
    final b = await podcast('B');
    for (var i = 1; i <= 6; i++) {
      await episode(a, 'a$i', age: Duration(hours: i));
    }
    await episode(b, 'b', age: const Duration(minutes: 1));
    final message = (await collect())!;
    expect(message.title, '7 neue Folgen');
    expect(message.text, 'B, A');
    expect(message.lines, ['B: b', 'A: a1', 'A: a2', 'A: a3', 'A: a4']);
    expect(message.more, '+ 2 weitere');
  });

  test('Russian has its own plural forms', () {
    final ru = AppLocalizationsRu();
    expect(ru.notifyTitle(1), '1 новый выпуск');
    expect(ru.notifyTitle(3), '3 новых выпуска');
    expect(ru.notifyTitle(5), '5 новых выпусков');
  });

  test('off unless both switches are on', () async {
    await episode(await podcast('P'), 'E');
    for (final search in const [
      BackgroundSearch(),
      BackgroundSearch(on: true),
      BackgroundSearch(notify: true),
    ]) {
      await settings.set(SettingsKeys.backgroundSearch, search.encode());
      expect(await collect(), isNull);
    }
  });

  test('not reported: a podcast switched off, only looked at, or just '
      'subscribed; deselected topics; played or old episodes', () async {
    final off = await podcast('off');
    await db
        .update(db.podcasts)
        .write(const PodcastsCompanion(notifyNew: Value(false)));
    await episode(off, 'E');
    await episode(await podcast('looked at', provisional: true), 'E');
    await episode(await podcast('subscribed', subscribedAt: now), 'E');
    final themed = await podcast('themed', themes: '["ja"]');
    await episode(themed, 'E', theme: 'nein');
    await episode(themed, 'E');
    final p = await podcast('P');
    await episode(p, 'played', status: EpisodeStatus.played);
    await episode(p, 'reissued', age: const Duration(days: 30));
    expect(await collect(), isNull);

    await episode(themed, 'wanted', theme: 'ja');
    expect((await collect())!.text, 'themed: wanted');
  });

  test('refreshed only every 50 days: episodes since then are news', () async {
    final id = await podcast('Selten');
    await episode(id, 'alt', age: const Duration(days: 40));
    expect(await collect(), isNull);
    await (db.update(db.podcasts)..where((p) => p.id.equals(id))).write(
      const PodcastsCompanion(refreshEveryDays: Value(50)),
    );
    await episode(id, 'uralt', age: const Duration(days: 60));
    final message = (await collect())!;
    expect(message.text, 'Selten: alt');
  });

  test('the next search adds to a notification still there, but keeps quiet '
      'if it found nothing', () async {
    final p = await podcast('P');
    await episode(p, 'first');
    expect((await collect())!.title, '1 neue Folge');
    later();
    expect(await collect(showing: true), isNull);
    later();
    await episode(p, 'second');
    expect((await collect(showing: true))!.lines, ['P: second', 'P: first']);
  });

  test('removed by the user: its episodes do not come back', () async {
    final p = await podcast('P');
    await episode(p, 'first');
    await collect();
    later();
    expect(await collect(), isNull);
    await episode(p, 'second');
    expect((await collect())!.text, 'P: second');
  });

  test('found while the app is on screen = seen', () async {
    notifier.start();
    show(AppLifecycleState.resumed);
    final p = await podcast('P');
    later();
    await episode(p, 'on screen');
    expect(await collect(), isNull, reason: 'app is open');
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      show(state);
    }
    await pumpEventQueue();
    later();
    expect(await collect(), isNull, reason: 'seen before it was left');
    await episode(p, 'afterwards');
    expect((await collect())!.text, 'P: afterwards');
  });

  test('never opened since the update: no flood, counting starts', () async {
    await settings.remove(SettingsKeys.newEpisodesSeenAt);
    final p = await podcast('P');
    await episode(p, 'old');
    expect(await collect(), isNull);
    later();
    await episode(p, 'new');
    expect((await collect())!.text, 'P: new');
  });
}
